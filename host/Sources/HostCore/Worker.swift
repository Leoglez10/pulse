import Foundation

/// One worker process. Every member is used on the supervisor's queue only.
final class Worker {
    enum State { case starting, serving, retired, dead }
    typealias Completion = (Result<String, CallError>) -> Void

    let generation: Int
    let revision: Int
    var state = State.starting
    var pending: [String: Completion] = [:]
    var onReady: () -> Void = {}
    var onFault: (String) -> Void = { _ in }

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var reader = FrameReader()
    private var calls = 0

    init(executable: URL, generation: Int, revision: Int) {
        self.generation = generation
        self.revision = revision
        process.executableURL = executable
        process.environment = [:]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.standardInput = input
        process.standardOutput = output
        // The worker's diagnostics are fixed text, so the exit status says enough.
        process.standardError = FileHandle.nullDevice
    }

    var pid: Int32 { process.processIdentifier }

    func start(on queue: DispatchQueue) throws {
        // A write to a dead worker must return an error, not end the host.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            queue.async { self?.receive(data) }
        }
        try process.run()
    }

    func send(name: String, completion: @escaping Completion) -> String {
        calls += 1
        let id = "\(generation):\(calls)"
        pending[id] = completion
        // ponytail: blocking write. 16 names of at most 128 bytes fit in the smallest pipe buffer
        // (16 KiB), so a stuck worker cannot block it. Larger arguments need a writable source.
        do {
            try input.fileHandleForWriting.write(contentsOf: Wire.request(id: id, name: name))
        } catch {
            onFault("write failed")
        }
        return id
    }

    private func receive(_ data: Data) {
        guard state != .dead else { return }
        if data.isEmpty {
            onFault("exited")
            return
        }
        do {
            for body in try reader.append(data) {
                if state == .starting {
                    _ = try JSONDecoder().decode(Ready.self, from: body)
                    state = .serving
                    onReady()
                } else {
                    let reply = try JSONDecoder().decode(Reply.self, from: body)
                    guard let completion = pending.removeValue(forKey: reply.id) else {
                        throw Violation("unsolicited reply")
                    }
                    completion(reply.result)
                }
                if state == .dead { return }
            }
        } catch {
            onFault("broke the protocol")
        }
    }

    /// Lets the worker leave by itself, which it does when its input closes.
    func closeInput() {
        try? input.fileHandleForWriting.close()
    }

    func kill() {
        state = .dead
        // Both closures hold this worker. Dropping them lets it go.
        onReady = {}
        onFault = { _ in }
        closeInput()
        if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
    }
}
