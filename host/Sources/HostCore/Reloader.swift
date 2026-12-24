import CoreServices
import CryptoKit
import Foundation

/// Builds the worker after each change to its sources and offers the result to the supervisor.
/// Builds run one at a time. A result that no longer matches the sources is thrown away.
public final class Reloader {
    public typealias Offer = (
        _ executable: URL, _ revision: Int, _ isCurrent: @escaping () -> Bool,
        _ done: @escaping (Supervisor.Outcome) -> Void
    ) -> Void

    private let sources: URL
    private let output: URL
    private let trace: Trace
    private let offer: Offer
    private let queue = DispatchQueue(label: "pulse.reloader")
    private var stream: FSEventStreamRef?
    private var building: Process?
    private var seen: SHA256.Digest?
    private var revision = 0
    private var stopped = false

    public init(sources: URL, output: URL, trace: @escaping Trace = { _, _ in }, offer: @escaping Offer) {
        (self.sources, self.output, self.trace, self.offer) = (sources, output, trace, offer)
    }

    public func start() {
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            Unmanaged<Reloader>.fromOpaque(info!).takeUnretainedValue().changed()
        }, &context, [sources.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.01,
           FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer))
        FSEventStreamSetDispatchQueue(stream!, queue)
        FSEventStreamStart(stream!)
        queue.async { self.changed() }
    }

    public func stop() {
        queue.sync {
            stopped = true
            building?.terminate()
            if let stream {
                FSEventStreamStop(stream)
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
            }
            stream = nil
        }
    }

    /// The compiler also writes in this folder, so only the content of the sources counts.
    private func digest() -> SHA256.Digest {
        var hash = SHA256()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: sources.path)) ?? []
        for name in names.sorted() where name.hasSuffix(".blood") && !name.hasPrefix(".") {
            hash.update(data: Data("\(name)\0".utf8))
            hash.update(data: SHA256.hash(data: (try? Data(contentsOf: sources.appendingPathComponent(name))) ?? Data()).data)
        }
        return hash.finalize()
    }

    private func changed() {
        guard !stopped, building == nil else { return }  // The end of a build checks again.
        let now = digest()
        guard now != seen else { return }
        seen = now
        revision += 1
        trace("detected", ["revision": revision])
        build(revision, now)
    }

    private func build(_ revision: Int, _ wanted: SHA256.Digest) {
        let executable = output.appendingPathComponent("worker-\(revision)")
        let process = Process(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["blood", "build", "worker.main", "--dev", "-o", executable.path]
        process.currentDirectoryURL = sources
        let own = ProcessInfo.processInfo.environment
        process.environment = own.filter { ["PATH", "HOME"].contains($0.key) }
            .merging(["TMPDIR": output.path + "/", "BLOOD_DAEMON": "0", "BLOOD_OFFLINE": "1"]) { $1 }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        building = process
        // Not waitUntilExit: called off the main thread, it can miss the exit and wait forever.
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        trace("build_start", ["revision": revision])
        do { try process.run() } catch {
            building = nil
            return trace("build_failed", ["revision": revision, "message": "the compiler did not start"])
        }
        queue.asyncAfter(deadline: .now() + 60) { [weak process] in process?.terminate() }
        DispatchQueue.global().async { [self] in
            // For the developer's terminal. The page never sees it.
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile().prefix(4096), as: UTF8.self)
            exited.wait()
            queue.async { [self] in
                building = nil
                if process.terminationStatus == 0 {
                    trace("build_end", ["revision": revision])
                    offer(executable, revision, { [self] in digest() == wanted }) { outcome in
                        // A running worker keeps its file open, so the path is not needed for it.
                        if outcome != .promoted { try? FileManager.default.removeItem(at: executable) }
                    }
                } else {
                    trace("build_failed", ["revision": revision, "message": message])
                }
                changed()
            }
        }
    }
}

private extension SHA256.Digest {
    var data: Data { Data(self) }
}
