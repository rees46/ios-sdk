import UIKit
import WebKit
import CoreMotion

/// Акселерометр для `motion_subscribe`; в тестах — подмена.
protocol GameMotionSource: AnyObject {
    /// Доступен без запроса разрешения: на iOS акселерометр разрешения не требует.
    var isAvailable: Bool { get }
    /// Ускорение с гравитацией в м/с², как `accelerationIncludingGravity` веба; на главном потоке.
    func start(_ handler: @escaping (_ x: Double, _ y: Double, _ z: Double) -> Void)
    func stop()
}

/// CoreMotion ~30 Гц. Оси и знак — как `DeviceMotionEvent` веба: лежащий экраном вверх телефон
/// даёт `z` ≈ +9,81 (CoreMotion — −1 g).
final class GameDeviceMotion: GameMotionSource {
    static let interval: TimeInterval = 1.0 / 30
    static let gravity = 9.81

    private let manager = CMMotionManager()

    var isAvailable: Bool { manager.isAccelerometerAvailable }

    func start(_ handler: @escaping (Double, Double, Double) -> Void) {
        guard manager.isAccelerometerAvailable, !manager.isAccelerometerActive else { return }
        manager.accelerometerUpdateInterval = Self.interval
        manager.startAccelerometerUpdates(to: .main) { data, _ in
            guard let acceleration = data?.acceleration else { return }
            handler(-acceleration.x * Self.gravity, -acceleration.y * Self.gravity, -acceleration.z * Self.gravity)
        }
    }

    func stop() {
        manager.stopAccelerometerUpdates()
    }
}

/// Протокол игровой страницы без WebView: разбор сообщений игры, ответы ей и события приложению.
final class GameBridge {

    static let protocolVersion = 1
    static let handlerName = "r46game"
    /// Дольше вибрация не бывает, как в вебе.
    static let maxVibrate = 1000

    let code: String
    let source: PersonalizationGameSource
    let sourceId: String?
    /// Событие игры слушателю SDK: тип и параметры без `source` / `source_id`.
    private let emitter: (String, [String: Any]) -> Void

    /// JavaScript для страницы (`evaluateJavaScript`).
    var evaluate: (String) -> Void = { _ in }
    /// Страница ответила `ready`: свой крестик контейнера больше не нужен.
    var onReady: () -> Void = {}
    /// Закрыть контейнер (`close` страницы).
    var onClose: () -> Void = {}
    var vibrate: (Int) -> Void = { _ in }
    var share: (String, URL?) -> Void = { _, _ in }
    var openLink: (URL) -> Void = { _ in }
    var motion: GameMotionSource = GameDeviceMotion()
    /// Вибрация есть только у телефона.
    var canVibrate = UIDevice.current.userInterfaceIdiom == .phone
    var locale = GamePage.language
    private(set) var isMotionOn = false

    init(code: String, source: PersonalizationGameSource, sourceId: String?, emit: @escaping (String, [String: Any]) -> Void) {
        self.code = code
        self.source = source
        self.sourceId = sourceId
        self.emitter = emit
    }

    /// Событие слушателю SDK с откуда открыта игра (`source`, `source_id`).
    func emit(_ type: String, _ params: [String: Any]) {
        var all = params
        all["source"] = source.rawValue
        all["source_id"] = sourceId as Any
        emitter(type, all)
    }

    /// Что умеет контейнер: объект флагов, как в `init` веба (страница читает `capabilities.vibrate`…).
    var capabilities: [String: Bool] {
        ["vibrate": canVibrate, "share": true, "open_link": true, "motion": motion.isAvailable]
    }

    /// Сообщение страницы: объект из `postMessage` или его JSON-строка. Чужое — мимо.
    func receive(_ body: Any) {
        var message = body
        if let text = body as? String, let data = text.data(using: .utf8), let parsed = try? JSONSerialization.jsonObject(with: data) {
            message = parsed
        }
        guard let object = message as? [String: Any],
              (object["r46_game"] as? NSNumber)?.intValue == Self.protocolVersion,
              let type = object["type"] as? String else { return }
        let payload = object["payload"] as? [String: Any] ?? [:]
        switch type {
        case "ready":
            onReady()
            send("init", ["platform": "ios", "capabilities": capabilities, "locale": locale])
        case "started":
            emit("game_start", ["session_id": payload["session_id"] as Any])
        case "finished":
            emit("game_finish", [
                "session_id": payload["session_id"] as Any, "won": payload["won"] as Any, "outcome": payload["outcome"] as Any,
                "value": payload["value"] as Any, "score": payload["score"] as Any
            ])
        case "close":
            onClose()
        case "vibrate":
            let value = PopupV3Value.num(payload["ms"], 0)
            let ms = Int(min(max(value, 0), Double(Self.maxVibrate)))
            if ms > 0, canVibrate { vibrate(ms) }
        case "share":
            let text = payload["text"] as? String ?? ""
            share(text, Self.safeLink(payload["url"]))
        case "open_link":
            if let url = Self.safeLink(payload["url"]) { openLink(url) }
        case "motion_subscribe":
            guard !isMotionOn, motion.isAvailable else { return }
            isMotionOn = true
            motion.start { [weak self] x, y, z in self?.send("motion", ["x": x, "y": y, "z": z]) }
        default:
            break
        }
    }

    /// Сообщение игре: `window.r46GameHost.receive(<json>)`.
    func send(_ type: String, _ payload: [String: Any]) {
        let message: [String: Any] = ["r46_game": Self.protocolVersion, "type": type, "payload": payload]
        guard let data = try? JSONSerialization.data(withJSONObject: message), let json = String(data: data, encoding: .utf8) else { return }
        evaluate("window.r46GameHost && window.r46GameHost.receive(\(json))")
    }

    /// Контейнер закрыт: акселерометр стоп.
    func stop() {
        if isMotionOn { motion.stop() }
        isMotionOn = false
    }

    /// Сообщение пришло от страницы игры: главный фрейм, https и хост страницы (CDN игры). Встроенные
    /// фреймы (чужие iframe, реклама) и документ с другого адреса мостом не пользуются.
    static func isGamePage(isMainFrame: Bool, scheme: String?, host: String?, page: URL) -> Bool {
        guard isMainFrame, scheme?.lowercased() == "https", let host, !host.isEmpty, let pageHost = page.host else { return false }
        return host.caseInsensitiveCompare(pageHost) == .orderedSame
    }

    /// Только http(s).
    static func safeLink(_ value: Any?) -> URL? {
        guard let text = value as? String, let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host != nil else { return nil }
        return url
    }
}

/// Полноэкранный контейнер игры: WKWebView со страницей игры, мост протокола и запасной крестик,
/// пока страница не ответила `ready`.
final class PersonalizationGameViewController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate {

    let url: URL
    let bridge: GameBridge
    private(set) var webView: WKWebView?
    let closeButton = UIButton(type: .system)
    /// Игра закрыта — плеер сторис продолжает.
    var onClosed: (() -> Void)?
    private(set) var isClosed = false
    private var isPresented = false
    /// Закрытие экрана; `done` — экран ушёл (сразу, если его не показывали). В тестах — подмена.
    var dismissAction: (PersonalizationGameViewController, @escaping () -> Void) -> Void = { game, done in
        guard let presenting = game.presentingViewController else { return done() }
        presenting.dismiss(animated: true, completion: done)
    }
    /// Закрытая игра ещё уходит с экрана.
    private(set) var isDismissing = false
    private var afterDismissal: [() -> Void] = []
    /// Дольше ухода с экрана не ждём: UIKit не зовёт `completion`, если отказался закрывать.
    static var dismissalWait: TimeInterval = 2

    /// Уровень своего окна игры — выше окон попапов v3 (баннер normal + 1, модалка и боттомшит + 2,
    /// тост + 3): попапы, открытые до игры, остаются под ней и не закрываются.
    static let windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 4)
    /// Своё окно игры, пока она на экране; когда игра ушла, оно снимается.
    private(set) var gameWindow: UIWindow?
    /// Ключевое окно до игры: им снова становится, когда игра ушла.
    private weak var previousKeyWindow: UIWindow?

    init(url: URL, bridge: GameBridge) {
        self.url = url
        self.bridge = bridge
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
        bridge.onClose = { [weak self] in self?.close() }
        bridge.onReady = { [weak self] in self?.closeButton.isHidden = true }
        bridge.vibrate = { ms in
            UIImpactFeedbackGenerator(style: ms >= 300 ? .heavy : ms >= 100 ? .medium : .light).impactOccurred()
        }
        bridge.share = { [weak self] text, link in self?.share(text: text, url: link) }
        bridge.openLink = { UIApplication.shared.open($0) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.85)
        view.accessibilityViewIsModal = true
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Хендлер держится слабо: иначе контроллер страницы удерживал бы экран игры.
        configuration.userContentController.add(GameMessageProxy(self), name: GameBridge.handlerName)
        let web = WKWebView(frame: view.bounds, configuration: configuration)
        web.translatesAutoresizingMaskIntoConstraints = false
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        web.accessibilityLabel = GamePage.language == "ru" ? "Игра" : "Game"
        view.addSubview(web)
        webView = web
        bridge.evaluate = { [weak web] script in web?.evaluateJavaScript(script, completionHandler: nil) }

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.setTitle("×", for: .normal)
        closeButton.titleLabel?.font = .systemFont(ofSize: 28)
        closeButton.tintColor = .white
        closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        closeButton.layer.cornerRadius = 20
        closeButton.accessibilityLabel = GamePage.language == "ru" ? "Закрыть" : "Close"
        closeButton.accessibilityIdentifier = "game.close"
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        view.addSubview(closeButton)
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 40),
            closeButton.heightAnchor.constraint(equalToConstant: 40),
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            closeButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8)
        ])
        if isPresented, !isClosed { web.load(URLRequest(url: url)) }
    }

    @objc private func closeTapped() {
        close()
    }

    func didPresent() {
        guard !isClosed, !isPresented else { return }
        isPresented = true
        bridge.emit("game_open", [:])
        // Страница не должна прислать started раньше game_open.
        if !isClosed { webView?.load(URLRequest(url: url)) }
    }

    /// Закрыть игру: акселерометр, мост, экран; `game_close` и `onClosed` — один раз.
    func close() {
        guard !isClosed else { return }
        isClosed = true
        bridge.stop()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: GameBridge.handlerName)
        webView?.stopLoading()
        if PersonalizationGames.current === self { PersonalizationGames.current = nil }
        isDismissing = true
        PersonalizationGames.leaving = self
        dismissAction(self) { self.dismissed() }
        if isDismissing {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.dismissalWait) { self.dismissed() }
        }
        if isPresented { bridge.emit("game_close", [:]) }
        onClosed?()
        onClosed = nil
    }

    /// `block` — когда закрытая игра ушла с экрана; сразу, если не уходит. На главном потоке.
    func whenDismissed(_ block: @escaping () -> Void) {
        if isDismissing { afterDismissal.append(block) } else { block() }
    }

    /// Показать игру в своём окне над окнами попапов, на сцене окна `anchor` (экран приложения).
    /// Окно ключевое, пока игра на экране: ввод в странице и VoiceOver — у игры. Статус-бар — как у
    /// `host`, экрана под игрой. `completion(false)` — UIKit игру не показал.
    func presentInOwnWindow(over anchor: UIWindow, statusBarFrom host: UIViewController?, completion: @escaping (Bool) -> Void) {
        let window = anchor.windowScene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: anchor.bounds)
        window.frame = anchor.bounds
        window.windowLevel = Self.windowLevel
        window.backgroundColor = .clear
        window.overrideUserInterfaceStyle = anchor.overrideUserInterfaceStyle
        let root = GameWindowRoot(statusBarFrom: host)
        window.rootViewController = root
        previousKeyWindow = anchor.windowScene?.windows.first(where: \.isKeyWindow) ?? anchor
        gameWindow = window
        window.makeKeyAndVisible()
        var answered = false
        root.present(self, animated: true) { [weak self] in
            guard !answered else { return }
            answered = true
            completion(self?.presentingViewController != nil)
        }
        // UIKit не вызывает completion, если отказался показывать контроллер.
        if presentingViewController == nil, !answered {
            answered = true
            completion(false)
        }
    }

    /// Игра ушла с экрана: окно снимается (касаний больше не берёт), ключевым — окно до игры или,
    /// если его уже нет, видимое окно приложения.
    private func releaseWindow() {
        guard let window = gameWindow else { return }
        gameWindow = nil
        let wasKey = window.isKeyWindow
        window.isHidden = true
        window.rootViewController = nil
        guard wasKey else { return }
        let previous = previousKeyWindow.flatMap { $0.isHidden ? nil : $0 }
            ?? window.windowScene?.windows.first { !$0.isHidden && $0.windowLevel == .normal }
        previous?.makeKey()
    }

    private func dismissed() {
        guard isDismissing else { return }
        isDismissing = false
        // Сначала окно: попапы, ждавшие игру, ищут экран по ключевому окну.
        releaseWindow()
        if PersonalizationGames.leaving === self { PersonalizationGames.leaving = nil }
        let blocks = afterDismissal
        afterDismissal = []
        blocks.forEach { $0() }
        PersonalizationGames.leftScreenIfGone()
    }

    private func share(text: String, url: URL?) {
        var items: [Any] = []
        if !text.isEmpty { items.append(text) }
        if let url { items.append(url) }
        guard !items.isEmpty else { return }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == GameBridge.handlerName, !isClosed else { return }
        let frame = message.frameInfo
        guard GameBridge.isGamePage(
            isMainFrame: frame.isMainFrame, scheme: frame.securityOrigin.protocol, host: frame.securityOrigin.host, page: url
        ) else {
            SdkLogger.area(.ui, .warning, "Games: a message not from the game page is ignored")
            return
        }
        bridge.receive(message.body)
    }

    // MARK: - WKNavigationDelegate

    /// В контейнере — только страница игры; переход по ссылке на другой адрес уходит в систему.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let target = navigationAction.request.url else { return decisionHandler(.cancel) }
        if target.host == url.host || navigationAction.targetFrame?.isMainFrame == false {
            return decisionHandler(.allow)
        }
        if navigationAction.navigationType == .linkActivated, let link = GameBridge.safeLink(target.absoluteString) {
            bridge.openLink(link)
        }
        decisionHandler(.cancel)
    }
}

/// Корень окна игры: прозрачный, игра показывается от него; статус-бар — как у экрана под игрой.
private final class GameWindowRoot: UIViewController {
    private weak var host: UIViewController?

    init(statusBarFrom host: UIViewController?) {
        self.host = host
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        self.view = view
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { host?.preferredStatusBarStyle ?? .default }
    override var prefersStatusBarHidden: Bool { host?.prefersStatusBarHidden ?? false }
}

/// Слабая ссылка на получателя сообщений страницы.
private final class GameMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
