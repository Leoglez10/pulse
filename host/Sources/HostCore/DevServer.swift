import Foundation

/// The Vite process that serves the page. It is started here, never found: with a strict port,
/// Vite exits when something else already listens there.
public final class DevServer {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()

    /// Both callbacks run on the main queue. `onReady` runs once at most.
    public init(folder: URL, port: Int, onReady: @escaping () -> Void, onExit: @escaping () -> Void) throws {
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        // Vite leaves when its input ends, but only notices if something reads that input.
        process.arguments = ["node", "--import", "data:text/javascript,process.stdin.resume()", "node_modules/vite/bin/vite.js", "--host", "127.0.0.1", "--port", "\(port)", "--strictPort"]
        process.currentDirectoryURL = folder
        process.environment = ProcessInfo.processInfo.environment
            .filter { ["PATH", "HOME", "TMPDIR"].contains($0.key) }.merging(["NO_COLOR": "1"]) { $1 }
        process.standardInput = input  // This closes even if the host is killed.
        process.standardOutput = output
        process.standardError = FileHandle.standardError
        var text = "", ready = false
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            guard !ready else { return }  // Keep reading, so that Vite never blocks on a full pipe.
            text += String(decoding: data, as: UTF8.self)
            if text.contains("http://127.0.0.1:\(port)/") {
                ready = true
                DispatchQueue.main.async(execute: onReady)
            }
        }
        process.terminationHandler = { _ in DispatchQueue.main.async(execute: onExit) }
        try process.run()
    }

    public func stop() {
        process.terminationHandler = nil
        process.terminate()
    }
}
