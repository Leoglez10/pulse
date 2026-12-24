import XCTest
@testable import HostCore

final class DevServerTests: XCTestCase {
    private let ui = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../ui").standardizedFileURL

    override func setUpWithError() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: ui.appendingPathComponent("node_modules/vite").path),
                          "run bun install in ui/")
    }

    func testServesThePageWithItsPolicy() async throws {
        let ready = expectation(description: "ready")
        let server = try DevServer(folder: ui, port: 5189, onReady: { ready.fulfill() }, onExit: { XCTFail("exited") })
        defer { server.stop() }
        await fulfillment(of: [ready], timeout: 15)
        let (body, response) = try await URLSession.shared.data(from: Origin(port: 5189).page)
        let policy = (response as! HTTPURLResponse).value(forHTTPHeaderField: "Content-Security-Policy") ?? ""
        XCTAssertTrue(policy.contains("default-src 'none'; script-src 'self'; style-src 'self'"))
        XCTAssertFalse(policy.contains("unsafe"))
        XCTAssertTrue(String(decoding: body, as: UTF8.self).contains("/src/main.jsx"))
    }

    func testNeverAttachesToAnotherServer() async throws {
        let other = PageServer()
        let exited = expectation(description: "exited")
        let server = try DevServer(folder: ui, port: other.port, onReady: { XCTFail("ready") }, onExit: { exited.fulfill() })
        defer { server.stop() }
        await fulfillment(of: [exited], timeout: 15)
    }
}
