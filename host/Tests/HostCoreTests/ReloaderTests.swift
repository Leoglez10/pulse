import XCTest
@testable import HostCore

/// Uses the installed Blood compiler on a private copy of the worker.
final class ReloaderTests: XCTestCase {
    private var folder: URL!
    private var sources: URL!
    private var reloader: Reloader!
    private var supervisor: Supervisor!
    private var events: [(String, [String: Any])] = []
    private let lock = NSLock()

    override func setUpWithError() throws {
        let files = FileManager.default
        folder = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("pulse-\(UUID())")
        sources = folder.appendingPathComponent("worker")
        let output = folder.appendingPathComponent("output")
        try files.createDirectory(at: sources, withIntermediateDirectories: true)
        try files.createDirectory(at: output, withIntermediateDirectories: true)
        let original = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../worker").standardizedFileURL
        for name in try files.contentsOfDirectory(atPath: original.path) where name.hasSuffix(".blood") && !name.hasPrefix(".") {
            try files.copyItem(at: original.appendingPathComponent(name), to: sources.appendingPathComponent(name))
        }
        let trace: Trace = { [self] event, fields in lock.withLock { events.append((event, fields)) } }
        supervisor = Supervisor(trace: trace)
        reloader = Reloader(sources: sources, output: output, trace: trace, offer: supervisor.promote)
        reloader.start()
        waitUntil("the first worker") { greet() == "Hello, Leo" }
    }

    override func tearDown() {
        reloader.stop()
        supervisor.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    private func count(_ event: String) -> Int { lock.withLock { events.filter { $0.0 == event }.count } }

    private func greet() -> String {
        let done = expectation(description: "reply")
        var text = ""
        supervisor.greet("Leo") {
            switch $0 { case .success(let value): text = value; case .failure(let code): text = code.rawValue }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return text
    }

    private func waitUntil(_ what: String, _ done: () -> Bool) {
        let limit = Date() + 20
        while !done() {
            if Date() > limit { return XCTFail("never happened: \(what)") }
            RunLoop.current.run(until: Date() + 0.02)
        }
    }

    private func save(_ literal: String, atomically: Bool = true) throws {
        let file = sources.appendingPathComponent("main.blood")
        let text = try String(contentsOf: file, encoding: .utf8)
        let next = text.replacingOccurrences(of: #"    ".*\$name""#, with: "    \"\(literal), \\$name\"", options: .regularExpression)
        try next.write(to: file, atomically: atomically, encoding: .utf8)
    }

    func testStartingBuildsOnce() {
        RunLoop.current.run(until: Date() + 1)
        XCTAssertEqual(count("build_start"), 1)
    }

    func testAnEditChangesTheAnswer() throws {
        try save("Howdy")
        waitUntil("the new greeting") { greet() == "Howdy, Leo" }
        try save("Salut", atomically: false)
        waitUntil("the next greeting") { greet() == "Salut, Leo" }
    }

    func testASyntaxErrorKeepsTheLastGoodWorker() throws {
        let file = sources.appendingPathComponent("main.blood")
        let good = try String(contentsOf: file, encoding: .utf8)
        try (good + "\npub fn broken( {").write(to: file, atomically: true, encoding: .utf8)
        waitUntil("the failure") { count("build_failed") == 1 }
        XCTAssertEqual(greet(), "Hello, Leo")
        try good.replacingOccurrences(of: "Hello", with: "Fixed").write(to: file, atomically: true, encoding: .utf8)
        waitUntil("the repair") { greet() == "Fixed, Leo" }
    }

    func testRapidEditsEndWithTheLastOne() throws {
        for index in 1...5 {
            try save("Rev\(index)")
            RunLoop.current.run(until: Date() + 0.05)
        }
        waitUntil("the last edit") { greet() == "Rev5, Leo" }
        RunLoop.current.run(until: Date() + 1)
        XCTAssertEqual(greet(), "Rev5, Leo")
        XCTAssertLessThan(count("build_start"), 6)
        let promoted = lock.withLock { events.filter { $0.0 == "candidate" && $0.1["outcome"] as? String == "promoted" }.map { $0.1["revision"] as! Int } }
        XCTAssertEqual(promoted, promoted.sorted())
    }

    func testAnUnchangedSaveStartsNothing() throws {
        let before = count("build_start")
        let file = sources.appendingPathComponent("main.blood")
        for _ in 0..<3 { try Data(contentsOf: file).write(to: file, options: .atomic) }
        try Data("notes".utf8).write(to: sources.appendingPathComponent("notes.txt"))
        RunLoop.current.run(until: Date() + 1)
        XCTAssertEqual(count("build_start"), before)
    }
}
