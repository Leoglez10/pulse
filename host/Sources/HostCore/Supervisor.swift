import Foundation

public typealias Trace = (_ event: String, _ fields: [String: Any]) -> Void

/// Owns the workers. Routes each call to one of them and ends it exactly once.
public final class Supervisor {
    public enum Outcome: Equatable {
        case promoted
        case superseded
        case refused(String)
    }

    static let maxPending = 16
    static let maxRestarts = 3
    static let restartWindow: TimeInterval = 10

    /// Runs on the supervisor's queue after a worker takes over.
    public var onPromote: (_ revision: Int) -> Void = { _ in }

    private let queue = DispatchQueue(label: "pulse.supervisor")
    private let deadline: TimeInterval
    private let trace: Trace
    private var workers: [Int: Worker] = [:]
    private var active: Worker?
    private var lastGood: (executable: URL, revision: Int)?
    private var restarts: [Date] = []
    private var generation = 0
    private var stopped = false

    public init(deadline: TimeInterval = 2, trace: @escaping Trace = { _, _ in }) {
        self.deadline = deadline
        self.trace = trace
    }

    public func greet(_ name: String, completion: @escaping (Result<String, CallError>) -> Void) {
        queue.async { [self] in
            guard let worker = active else { return completion(.failure(.unavailable)) }
            guard worker.pending.count < Self.maxPending else { return completion(.failure(.busy)) }
            call(worker, name, completion)
        }
    }

    /// Starts a candidate beside the active worker. It takes over only after its ready frame and
    /// one correct reply, and only if `isCurrent` still holds. Otherwise the active worker stays.
    public func promote(
        _ executable: URL, revision: Int, isCurrent: @escaping () -> Bool = { true },
        completion: @escaping (Outcome) -> Void = { _ in }
    ) {
        queue.async { [self] in start(executable, revision, isCurrent, completion) }
    }

    /// Ends every worker and waits until none is left.
    public func stop() {
        queue.sync {
            stopped = true
            for worker in workers.values { end(worker, .restarted) }
            active = nil
        }
    }

    private func call(_ worker: Worker, _ name: String, _ completion: @escaping Worker.Completion) {
        let id = worker.send(name: name, completion: completion)
        queue.asyncAfter(deadline: .now() + deadline) { [self] in
            guard let late = worker.pending.removeValue(forKey: id) else { return }
            late(.failure(.timeout))
            fault(worker, "timed out")
        }
    }

    private func start(
        _ executable: URL, _ revision: Int, _ isCurrent: @escaping () -> Bool,
        _ completion: @escaping (Outcome) -> Void
    ) {
        if stopped { return completion(.superseded) }
        generation += 1
        let worker = Worker(executable: executable, generation: generation, revision: revision)
        var completion: ((Outcome) -> Void)? = completion
        let finish = { [self] (outcome: Outcome) in
            guard let done = completion else { return }
            completion = nil
            if outcome != .promoted { end(worker, .restarted) }
            trace("candidate", ["revision": revision, "generation": worker.generation, "outcome": "\(outcome)"])
            done(outcome)
        }
        worker.onFault = { [self] reason in
            if completion == nil { fault(worker, reason) } else { finish(.refused(reason)) }
        }
        worker.onReady = { [self] in
            trace("ready", ["revision": revision, "generation": worker.generation])
            call(worker, "Pulse") { [self] result in
                guard case .success = result else { return finish(.refused("failed its check")) }
                guard isCurrent() else { return finish(.superseded) }
                let old = active
                active = worker
                lastGood = (executable, revision)
                finish(.promoted)
                old.map(retire)
                onPromote(revision)
            }
        }
        workers[generation] = worker
        trace("launch", ["revision": revision, "generation": generation])
        do {
            try worker.start(on: queue)
        } catch {
            return finish(.refused("did not start"))
        }
        trace("spawned", ["revision": revision, "generation": generation, "pid": Int(worker.pid)])
        queue.asyncAfter(deadline: .now() + deadline) { finish(.refused("not ready in time")) }
    }

    /// The old worker answers what it already has. New calls go to its successor.
    private func retire(_ worker: Worker) {
        worker.state = .retired
        drain(worker)
    }

    // ponytail: polls every 2 ms, but only while a replaced worker still owes replies.
    private func drain(_ worker: Worker) {
        guard worker.state == .retired else { return }
        if worker.pending.isEmpty { worker.closeInput() }
        let wait = worker.pending.isEmpty ? deadline : 0.002
        queue.asyncAfter(deadline: .now() + wait) { [self] in
            if worker.state == .retired, worker.pending.isEmpty, wait == deadline {
                end(worker, .restarted)
            } else {
                drain(worker)
            }
        }
    }

    private func fault(_ worker: Worker, _ reason: String) {
        guard worker.state != .dead else { return }
        if worker.state != .retired || !worker.pending.isEmpty {
            trace("fault", ["generation": worker.generation, "reason": reason])
        }
        let wasActive = worker === active
        if wasActive { active = nil }
        end(worker, .restarted)
        if wasActive { restart() }
    }

    /// Rejects what is pending, once, and never sends it again.
    private func end(_ worker: Worker, _ code: CallError) {
        worker.kill()
        workers[worker.generation] = nil
        let pending = worker.pending.values
        worker.pending = [:]
        for completion in pending { completion(.failure(code)) }
    }

    private func restart() {
        guard let good = lastGood, !stopped else { return }
        restarts.removeAll { -$0.timeIntervalSinceNow > Self.restartWindow }
        guard restarts.count < Self.maxRestarts else { return trace("down", ["revision": good.revision]) }
        restarts.append(Date())
        start(good.executable, good.revision, { [self] in active == nil }) { [self] outcome in
            if case .refused = outcome, active == nil { restart() }
        }
    }
}
