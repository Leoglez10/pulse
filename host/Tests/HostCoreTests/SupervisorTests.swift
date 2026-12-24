import XCTest
@testable import HostCore

/// Workers written in Perl, which macOS includes, so that a test can misbehave on purpose.
final class SupervisorTests: XCTestCase {
    private var folder: URL!
    private var supervisor: Supervisor!
    private var events: [(String, [String: Any])] = []
    private let lock = NSLock()

    static let ready = #"put('{"v":1,"ready":true,"commands":["greet"]}');"#
    static let hello = #"put('{"v":1,"id":"'.$id.'","ok":true,"value":"Hello, '.$name.'"}');"#

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("pulse-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        supervisor = Supervisor(deadline: 1) { [self] event, fields in
            lock.withLock { events.append((event, fields)) }
        }
    }

    override func tearDown() {
        supervisor.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    private func worker(start: String = ready, each: String = hello) -> URL {
        let file = folder.appendingPathComponent(UUID().uuidString)
        let script = """
            #!/usr/bin/perl
            $| = 1;
            sub put { print pack("N", length $_[0]) . $_[0] }
            \(start)
            while (read(STDIN, $h, 4) == 4) {
              read(STDIN, $b, unpack("N", $h));
              ($id) = $b =~ /"id":"([^"]*)"/; ($name) = $b =~ /"name":"([^"]*)"/;
              \(each)
            }
            """
        FileManager.default.createFile(atPath: file.path, contents: Data(script.utf8), attributes: [.posixPermissions: 0o755])
        return file
    }

    @discardableResult
    private func promote(_ executable: URL, revision: Int = 1, isCurrent: @escaping () -> Bool = { true }) -> Supervisor.Outcome? {
        let done = expectation(description: "promotion")
        var result: Supervisor.Outcome?
        supervisor.promote(executable, revision: revision, isCurrent: isCurrent) { result = $0; done.fulfill() }
        wait(for: [done], timeout: 5)
        return result
    }

    private func greet(_ name: String = "Leo") -> Result<String, CallError>? {
        let done = expectation(description: "reply")
        var result: Result<String, CallError>?
        supervisor.greet(name) { result = $0; done.fulfill() }
        wait(for: [done], timeout: 5)
        return result
    }

    private func pids() -> [Int32] {
        lock.withLock { events.compactMap { $0.0 == "spawned" ? Int32($0.1["pid"] as! Int) : nil } }
    }

    private func waitUntil(_ what: String, _ done: () -> Bool) {
        let limit = Date() + 5
        while !done() {
            if Date() > limit { return XCTFail("never happened: \(what)") }
            RunLoop.current.run(until: Date() + 0.01)
        }
    }

    func testNoWorkerMeansNoGreeting() {
        XCTAssertEqual(greet(), .failure(.unavailable))
    }

    func testReplacementChangesTheAnswerAndEndsTheOldWorker() {
        XCTAssertEqual(promote(worker()), .promoted)
        XCTAssertEqual(greet(), .success("Hello, Leo"))
        XCTAssertEqual(promote(worker(each: Self.hello.replacingOccurrences(of: "Hello", with: "Howdy")), revision: 2), .promoted)
        XCTAssertEqual(greet(), .success("Howdy, Leo"))
        let old = pids()[0]
        waitUntil("the old worker is reaped") { kill(old, 0) != 0 }
    }

    func testBadCandidatesLeaveTheActiveWorkerServing() {
        promote(worker())
        let bad: [(String, URL)] = [
            ("exits", worker(start: "exit 3;")),
            ("silent", worker(start: "")),
            ("another contract", worker(start: Self.ready.replacingOccurrences(of: "greet", with: "shell"))),
            ("extra ready key", worker(start: Self.ready.replacingOccurrences(of: "\"v\"", with: "\"x\":1,\"v\""))),
            ("text on stdout", worker(start: "print \"starting up\\n\";" + Self.ready)),
            ("exits after ready", worker(start: Self.ready + "exit 0;")),
            ("fails its check", worker(each: #"put('{"v":1,"id":"'.$id.'","ok":false,"error":"INVALID_ARGUMENT"}');"#)),
            ("never answers", worker(each: "")),
            ("missing file", folder.appendingPathComponent("absent")),
        ]
        for (name, executable) in bad {
            guard case .refused = promote(executable, revision: 2) else { XCTFail("\(name) was not refused"); continue }
            XCTAssertEqual(greet(), .success("Hello, Leo"), name)
        }
        let active = pids()[0]
        for pid in pids().dropFirst() { waitUntil("a refused candidate is reaped") { kill(pid, 0) != 0 } }
        XCTAssertEqual(kill(active, 0), 0)
    }

    func testAnObsoleteCandidateIsDiscarded() {
        promote(worker())
        XCTAssertEqual(promote(worker(each: Self.hello.replacingOccurrences(of: "Hello", with: "Late")), revision: 2) { false }, .superseded)
        XCTAssertEqual(greet(), .success("Hello, Leo"))
    }

    func testMalformedAndUnsolicitedRepliesNeverReachTheCaller() {
        for (name, each) in [
            ("unknown id", Self.hello.replacingOccurrences(of: "'.$id.'", with: "9:9")),
            ("extra key", Self.hello.replacingOccurrences(of: "\"ok\"", with: "\"x\":1,\"ok\"")),
            ("wrong type", Self.hello.replacingOccurrences(of: "\"Hello, '.$name.'\"", with: "7")),
            ("oversized", "print pack(\"N\", 16385);"),
        ] {
            let healthyThenBad = "if ($name eq 'Pulse') { \(Self.hello) } else { \(each) }"
            promote(worker(each: healthyThenBad))
            XCTAssertEqual(greet(), .failure(.restarted), name)
        }
    }

    func testACrashRejectsPendingCallsOnceAndRestoresTheLastGoodWorker() {
        promote(worker(each: "if ($name eq 'wait') { next } \(Self.hello)"))
        var answers: [Result<String, CallError>] = []
        let rejected = expectation(description: "rejected")
        rejected.expectedFulfillmentCount = 5
        for _ in 0..<5 { supervisor.greet("wait") { answers.append($0); rejected.fulfill() } }
        _ = greet()
        kill(pids()[0], SIGKILL)
        wait(for: [rejected], timeout: 0.9)
        XCTAssertEqual(answers, Array(repeating: .failure(.restarted), count: 5))
        waitUntil("the last good worker is back") { greet() == .success("Hello, Leo") }
        RunLoop.current.run(until: Date() + 1.2)
        XCTAssertEqual(answers.count, 5)
    }

    func testAStuckWorkerTimesOutAndIsReplaced() {
        promote(worker(each: "if ($name eq 'stuck') { sleep 60 } \(Self.hello)"))
        XCTAssertEqual(greet("stuck"), .failure(.timeout))
        waitUntil("service returns") { greet() == .success("Hello, Leo") }
    }

    func testPendingCallsAreBounded() {
        promote(worker(each: "if ($name eq 'stuck') { sleep 60 } \(Self.hello)"))
        for _ in 0..<16 { supervisor.greet("stuck") { _ in } }
        XCTAssertEqual(greet(), .failure(.busy))
    }

    func testRestartsAreCapped() {
        promote(worker(each: "if ($name ne 'Pulse') { exit 1 } \(Self.hello)"))
        for _ in 0..<4 {
            waitUntil("a worker is active") { greet() == .failure(.restarted) }
        }
        waitUntil("the host gives up") { lock.withLock { events.contains { $0.0 == "down" } } }
        XCTAssertEqual(greet(), .failure(.unavailable))
        XCTAssertEqual(pids().count, 4)
        XCTAssertEqual(promote(worker(), revision: 2), .promoted)
        XCTAssertEqual(greet(), .success("Hello, Leo"))
    }

    func testARetiredWorkerFinishesItsCalls() {
        promote(worker(each: "if ($name eq 'slow') { select(undef, undef, undef, 0.4) } \(Self.hello)"))
        let slow = expectation(description: "slow reply")
        supervisor.greet("slow") { XCTAssertEqual($0, .success("Hello, slow")); slow.fulfill() }
        XCTAssertEqual(promote(worker(each: Self.hello.replacingOccurrences(of: "Hello", with: "Howdy")), revision: 2), .promoted)
        XCTAssertEqual(greet(), .success("Howdy, Leo"))
        wait(for: [slow], timeout: 2)
    }

    func testStopLeavesNoWorker() {
        promote(worker())
        supervisor.stop()
        waitUntil("the worker is reaped") { kill(pids()[0], 0) != 0 }
        XCTAssertEqual(greet(), .failure(.unavailable))
    }

    func testFramesSurviveAnySplit() throws {
        let stream = Wire.request(id: "1:1", name: "Leo") + Wire.request(id: "1:2", name: "Zoë 👋")
        var whole = FrameReader(), split = FrameReader()
        let expected = try whole.append(stream)
        XCTAssertEqual(expected.count, 2)
        XCTAssertEqual(try stream.flatMap { try split.append(Data([$0])) }, expected)
        XCTAssertTrue(split.isEmpty)
    }
}
