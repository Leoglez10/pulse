import Network
import WebKit
import XCTest
@testable import HostCore

/// Serves one page on a loopback port, so that the tests use real origins.
final class PageServer {
    let listener: NWListener = {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        return try! NWListener(using: parameters)
    }()
    var port: Int { Int(listener.port!.rawValue) }

    init(redirect: Int? = nil) {
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, _, _ in
                let page = "<!doctype html><title>page</title><body>page"
                let head = redirect.map { "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:\($0)/\r\nContent-Length: 0" }
                    ?? "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(page.utf8.count)"
                let reply = head + "\r\nConnection: close\r\n\r\n" + (redirect == nil ? page : "")
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: .global())
        ready.wait()
    }
}

@MainActor
final class WindowTests: XCTestCase {
    private var server: PageServer!
    private var window: Window!
    private var calls: [String] = []
    private var events: [String] = []
    private var hold: [(Result<String, CallError>) -> Void]?

    override func setUp() async throws {
        server = PageServer()
        window = Window(origin: Origin(port: server.port), trace: { [self] event, _ in events.append(event) }) { [self] name, done in
            calls.append(name)
            if hold != nil { hold!.append(done) } else { done(.success("Hello, \(name)")) }
        }
        window.load()
        try await until("the page loads") { events.contains("document") && !window.web.isLoading }
    }

    private func until(_ what: String, _ done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(done(), "never happened: \(what)")
    }

    /// Posts a JavaScript expression as a message and returns the reply or the error text.
    private func post(_ expression: String) async throws -> String {
        try await window.web.callAsyncJavaScript(
            "try { return await webkit.messageHandlers.pulse.postMessage(\(expression)) } catch (e) { return 'error ' + e.message }",
            contentWorld: .page) as? String ?? "nothing"
    }

    func testThePageCanGreet() async throws {
        let reply = try await post("{ command: 'greet', args: { name: 'Zoë 👋' } }")
        XCTAssertEqual(reply, "Hello, Zoë 👋")
        let longest = try await post("{ command: 'greet', args: { name: 'é'.repeat(64) } }")
        XCTAssertTrue(longest.hasPrefix("Hello"))
    }

    func testInvalidMessagesNeverReachTheWorker() async throws {
        for (message, code) in [
            ("{ command: 'shell', args: { name: 'Leo' } }", "DENIED"),
            ("{ command: 'greet', args: {} }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: 'Leo', admin: true } }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: 'Leo' }, origin: 'x' }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: 7 } }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: null } }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: '' } }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: 'é'.repeat(64) + 'a' } }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: 'a'.repeat(1000000) } }", "INVALID_ARGUMENT"),
            ("{ command: 'greet', args: { name: '\\ud800' } }", "INVALID_ARGUMENT"),
            ("'greet'", "INVALID_ARGUMENT"),
        ] {
            let reply = try await post(message)
            XCTAssertEqual(reply, "error \(code)", message)
        }
        XCTAssertEqual(calls, [])
    }

    func testAChildFrameCannotGreet() async throws {
        let reply = try await window.web.callAsyncJavaScript("""
            const frame = document.createElement('iframe');
            document.body.append(frame);
            try {
              return await frame.contentWindow.webkit.messageHandlers.pulse
                .postMessage({ command: 'greet', args: { name: 'Leo' } });
            } catch (e) { return 'error ' + e.message }
            """, contentWorld: .page) as? String
        XCTAssertEqual(reply, "error DENIED")
        XCTAssertEqual(calls, [])
    }

    func testOtherNavigationsAreDenied() async throws {
        let other = PageServer()
        let here = window.web.url
        for script in [
            "location.href = 'http://127.0.0.1:\(other.port)/'",
            "location.href = 'http://localhost:\(server.port)/'",
            "location.href = 'https://example.com/'",
            "location.href = '/other'",
            "const f = document.createElement('iframe'); f.src = 'http://127.0.0.1:\(server.port)/'; document.body.append(f)",
        ] {
            let before = events.filter { $0 == "navigation_denied" }.count
            _ = try await window.web.evaluateJavaScript(script + "; 0")
            try await until(script) { events.filter { $0 == "navigation_denied" }.count > before }
            XCTAssertEqual(window.web.url, here)
        }
        let opened = try await window.web.evaluateJavaScript("String(window.open('/'))") as? String
        XCTAssertEqual(opened, "null")
        XCTAssertEqual(events.filter { $0 == "document" }.count, 1)
    }

    func testARedirectToAnotherPortIsDenied() async throws {
        let other = PageServer()
        let redirecting = PageServer(redirect: other.port)
        let second = Window(origin: Origin(port: redirecting.port), trace: { [self] event, _ in events.append("second " + event) }) { _, _ in }
        second.load()
        try await until("the redirect is denied") { events.contains("second navigation_denied") }
        XCTAssertFalse(events.contains("second document"))
    }

    func testAReplyToAnEarlierDocumentIsDropped() async throws {
        hold = []
        _ = try await window.web.evaluateJavaScript(
            "webkit.messageHandlers.pulse.postMessage({ command: 'greet', args: { name: 'old' } }).catch(() => {}); 0")
        try await until("the call arrives") { hold!.count == 1 }
        window.load()
        try await until("the new document") { events.filter { $0 == "document" }.count == 2 }
        hold![0](.success("Hello, old"))
        try await until("the reply is refused") { events.contains("refused") }
        XCTAssertFalse(events.contains("reply"))
    }

    func testPatchesMatchThePage() {
        // The same text in ui/src/patches.js gives these values.
        XCTAssertEqual(patches("Hello, Zoë 👋"), [[240, 48, 208], [80, 240, 48]])
    }

    func testOnlyTheExactOriginMatches() {
        let origin = Origin(port: 5173)
        XCTAssertTrue(origin.allows(URL(string: "http://127.0.0.1:5173/")))
        for url in ["http://127.0.0.1:5174/", "https://127.0.0.1:5173/", "http://localhost:5173/",
                    "http://127.0.0.1:5173@example.com/", "http://127.0.0.1:5173/x", "about:blank"] {
            XCTAssertFalse(origin.allows(URL(string: url)), url)
        }
        XCTAssertNotEqual(origin, Origin(port: 5174))
        XCTAssertNotEqual(origin, Origin(scheme: "https", port: 5173))
    }
}
