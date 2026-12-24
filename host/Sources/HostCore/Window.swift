import AppKit
import WebKit

/// The one address that may use the bridge.
public struct Origin: Equatable {
    public let scheme: String, host: String, port: Int

    public init(scheme: String = "http", host: String = "127.0.0.1", port: Int) {
        (self.scheme, self.host, self.port) = (scheme, host, port)
    }

    init(_ origin: WKSecurityOrigin) {
        self.init(scheme: origin.protocol, host: origin.host, port: origin.port)
    }

    public var page: URL { URL(string: "\(scheme)://\(host):\(port)/")! }

    /// Only the page itself. Its scripts and styles are not navigations.
    func allows(_ url: URL?) -> Bool {
        url?.absoluteString == page.absoluteString
    }
}

/// Owns the window and decides what its page may do. Everything runs on the main thread.
@MainActor
public final class Window: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply {
    public typealias Greet = (_ name: String, _ completion: @escaping (Result<String, CallError>) -> Void) -> Void

    public let window: NSWindow
    public let web: WKWebView
    private let origin: Origin
    private let greet: Greet
    private let trace: Trace
    private var document = 0

    public init(origin: Origin, trace: @escaping Trace = { _, _ in }, greet: @escaping Greet) {
        self.origin = origin
        self.greet = greet
        self.trace = trace
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let frame = NSRect(x: 0, y: 0, width: 480, height: 560)
        web = WKWebView(frame: frame, configuration: configuration)
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        super.init()
        window.title = "Pulse"
        window.isReleasedWhenClosed = false
        window.contentView = web
        web.navigationDelegate = self
        web.uiDelegate = self
        configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "pulse")
    }

    public func load() {
        web.load(URLRequest(url: origin.page))
    }

    /// Tells the page that another revision answers now. The page decides what to call again.
    public func announce(revision: Int) {
        web.callAsyncJavaScript("dispatchEvent(new CustomEvent('pulse:revision', { detail: revision }))",
                                arguments: ["revision": revision], in: nil, in: .page)
    }

    // MARK: Bridge

    public func userContentController(
        _ controller: WKUserContentController, didReceive message: WKScriptMessage,
        replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
    ) {
        // WebKit states the sender. Nothing in the message can.
        guard message.webView === web, message.frameInfo.isMainFrame,
              Origin(message.frameInfo.securityOrigin) == origin
        else { return refuse(.denied, replyHandler) }
        switch Self.name(in: message.body) {
        case .failure(let code):
            refuse(code, replyHandler)
        case .success(let name):
            let sender = document
            greet(name) { result in
                DispatchQueue.main.async { [self] in
                    guard sender == document else { return refuse(.denied, replyHandler) }
                    switch result {
                    case .success(let value):
                        trace("reply", ["value": value])
                        replyHandler(value, nil)
                    case .failure(let code):
                        refuse(code, replyHandler)
                    }
                }
            }
        }
    }

    private func refuse(_ code: CallError, _ reply: (Any?, String?) -> Void) {
        trace("refused", ["code": code.rawValue])
        reply(nil, code.rawValue)
    }

    /// Accepts `{ command: "greet", args: { name } }` with a name of 1 to 128 UTF-8 bytes.
    static func name(in body: Any) -> Result<String, CallError> {
        guard let call = body as? [String: Any], Set(call.keys) == ["command", "args"],
              let command = call["command"] as? String
        else { return .failure(.invalidArgument) }
        guard command == "greet" else { return .failure(.denied) }
        guard let args = call["args"] as? [String: Any], Set(args.keys) == ["name"],
              let name = args["name"] as? String, (1...128).contains(name.utf8.count),
              // WebKit has already replaced any unpaired surrogate with this character.
              !name.unicodeScalars.contains("\u{FFFD}")
        else { return .failure(.invalidArgument) }
        return .success(name)
    }

    // MARK: Navigation

    public func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let allowed = action.targetFrame?.isMainFrame == true && !action.shouldPerformDownload
            && origin.allows(action.request.url)
        if !allowed { trace("navigation_denied", [:]) }
        decisionHandler(allowed ? .allow : .cancel)
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        document += 1
        trace("document", ["number": document])
    }

    public func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        trace("window_denied", [:])
        return nil
    }
}
