import AppKit
import HostCore

struct Options {
    var worker = "", ui = "", port = 5173, study = false

    init(_ arguments: ArraySlice<String>) {
        var rest = arguments
        while let name = rest.popFirst() {
            switch name {
            case "--worker": worker = rest.popFirst() ?? ""
            case "--ui": ui = rest.popFirst() ?? ""
            case "--port": port = rest.popFirst().flatMap(Int.init) ?? 0
            case "--study": study = true
            default: port = 0
            }
        }
        if worker.isEmpty || ui.isEmpty || !(1024...65535).contains(port) {
            fail("usage: pulse-host --worker FOLDER --ui FOLDER [--port 1024-65535] [--study]")
        }
    }
}

@main
@MainActor
final class App {
    private let options: Options
    private let builds: URL
    private let pixels = Pixels(trace: Events.write)
    private let supervisor: Supervisor
    private let window: Window
    private var reloader: Reloader!
    private var server: DevServer?
    private var signals: [DispatchSourceSignal] = []
    private var latest: (executable: URL, revision: Int)?

    static func main() throws {
        let app = try App(Options(CommandLine.arguments.dropFirst()))
        try app.start()
        withExtendedLifetime(app) { NSApplication.shared.run() }
    }

    private init(_ options: Options) throws {
        self.options = options
        builds = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("pulse-host-\(getpid())")
        try FileManager.default.createDirectory(at: builds, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let trace: Trace = { [pixels, study = options.study] event, fields in
            if study, event == "reply", let value = fields["value"] as? String { pixels.expect(value) }
            Events.write(event, fields)
        }
        supervisor = Supervisor(trace: trace)
        window = Window(origin: Origin(port: options.port), trace: trace, greet: supervisor.greet)
        reloader = Reloader(sources: URL(fileURLWithPath: options.worker), output: builds, trace: trace) {
            [supervisor, weak self] executable, revision, isCurrent, done in
            supervisor.promote(executable, revision: revision, isCurrent: isCurrent) { outcome in
                if outcome == .promoted {
                    DispatchQueue.main.async { self?.latest = (executable, revision) }
                }
                done(outcome)
            }
        }
        supervisor.onPromote = { [window] revision in
            DispatchQueue.main.async { window.announce(revision: revision) }
        }
    }

    private func start() throws {
        signal(SIGPIPE, SIG_IGN)
        for number in [SIGINT, SIGTERM] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.quit(0) } }
            source.resume()
            signals.append(source)
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window.window, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.quit(0) } }

        NSApplication.shared.setActivationPolicy(options.study ? .accessory : .regular)
        if options.study {
            stayBehind()
            window.window.ignoresMouseEvents = true  // Someone using the Mac must not change the page.
            listen()
        }
        let top = NSScreen.main?.visibleFrame.maxY ?? 800
        window.window.setFrameTopLeftPoint(NSPoint(x: 40, y: top - 40))
        if options.study {
            window.window.orderBack(nil)
        } else {
            window.window.orderFrontRegardless()
            NSApplication.shared.activate()
        }

        reloader.start()
        server = try DevServer(folder: URL(fileURLWithPath: options.ui), port: options.port, onReady: { [self] in
            Task { @MainActor in await show() }
        }, onExit: { [self] in
            MainActor.assumeIsolated { quit(1, "Vite stopped") }
        })
    }

    private func show() async {
        if options.study {
            do { try await pixels.start(window.window) } catch {
                quit(1, "the study needs screen recording permission")
            }
        }
        Events.write("page", ["frames_per_second": NSScreen.main?.maximumFramesPerSecond ?? 0])
        window.load()
    }

    private func quit(_ status: Int32, _ message: String? = nil) -> Never {
        reloader.stop()
        supervisor.stop()
        server?.stop()
        try? FileManager.default.removeItem(at: builds)
        Events.flush()
        if let message { fail(message) }
        exit(status)
    }

    // MARK: Study

    /// Keeps the window behind every other one, so that a study does not disturb whoever uses the Mac.
    private func stayBehind() {
        window.window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        // WebKit stops painting a covered window. This private switch exists for tests like this one.
        // The normal mode never uses it.
        let keepPainting = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        guard window.web.responds(to: keepPainting) else { quit(1, "WebKit cannot paint a covered window") }
        typealias Setter = @convention(c) (NSObject, Selector, Bool) -> Void
        unsafeBitCast(window.web.method(for: keepPainting), to: Setter.self)(window.web, keepPainting, false)
    }

    /// The study's driver sends one word per line. It is the parent process, never the page.
    private func listen() {
        Thread.detachNewThread { [weak self] in
            while let line = readLine() {
                Task { @MainActor in await self?.obey(line) }
            }
            DispatchQueue.main.async { self?.quit(0) }
        }
    }

    private func obey(_ command: String) async {
        switch command {
        case "setup":
            _ = await run("""
                const pause = () => new Promise((done) => setTimeout(done, 20));
                for (let i = 0; i < 7; i++) { document.getElementById('count').click(); await pause(); }
                document.getElementById('draft').value = 'unsaved draft';
                scrollTo(0, 120);
                await pause();
                """)
            Events.write("setup")
        case "state":
            let page = await run("""
                const text = (id) => document.getElementById(id).textContent;
                return { greeting: text('greeting'), problem: text('problem'), count: text('count'),
                  draft: document.getElementById('draft').value, scroll: scrollY,
                  nonce: document.querySelector('main').dataset.nonce };
                """)
            Events.write("state", ["page": page ?? [:], "window": window.window.windowNumber,
                                   "covered": !window.window.occlusionState.contains(.visible)])
        case "greet":
            _ = await run("document.querySelector('form button').click()")
        case "relaunch":
            guard let latest else { return }
            supervisor.promote(latest.executable, revision: latest.revision, isCurrent: { false })
        default:
            quit(1, "unknown study command")
        }
    }

    private func run(_ script: String) async -> Any? {
        try? await window.web.callAsyncJavaScript(script, contentWorld: .page)
    }
}
