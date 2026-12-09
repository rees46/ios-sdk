import UIKit

// Показ попапов v3: своё окно над приложением на каждый попап. Модалка, фуллскрин и боттомшит —
// одно окно на процесс, общее со старыми попапами SDK: v3 не открывается поверх старого и наоборот.
// Баннер — по одному сверху и снизу, модалку не ждёт; касания вне баннера уходят в приложение,
// если у него нет затемнения и `lockBackgroundScroll`. Тост — один на процесс, окно выше модалки
// и баннеров (виден поверх них независимо от порядка показа), приложение под ним доступно.

/// Слоты окон на весь процесс (все инстансы SDK).
final class PopupV3Slots {

    static let shared = PopupV3Slots()

    /// Открыта ли модалка v3 — читают и старые попапы со своей очереди.
    static var isModalOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return modalOpen
    }

    private static let lock = NSLock()
    private static var modalOpen = false

    /// Открыт ли старый попап (`NotificationWidget`) какого-нибудь инстанса.
    var legacyOpen: () -> Bool = { PopupPresenter.isAnyPresenting }

    private var open = Set<Int>()
    private var modal: Int?
    private var toast: Int?
    private var banners: [PopupV3.Placement: Int] = [:]

    func isOpen(_ id: Int) -> Bool { open.contains(id) }

    func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?) {
        if open.contains(popup.id) { return (false, "already open") }
        if popup.isModal {
            if modal != nil { return (false, "another modal is open") }
            if legacyOpen() { return (false, "an old popup is open") }
        } else if popup.isToast {
            if toast != nil { return (false, "another toast is open") }
        } else if banners[popup.placement] != nil {
            return (false, "a banner is already at the \(popup.placement.rawValue)")
        }
        return (true, nil)
    }

    func reserve(_ popup: PopupV3) {
        open.insert(popup.id)
        if popup.isModal {
            modal = popup.id
            Self.setModal(true)
        } else if popup.isToast {
            toast = popup.id
        } else {
            banners[popup.placement] = popup.id
        }
    }

    func release(_ popup: PopupV3) {
        open.remove(popup.id)
        if modal == popup.id {
            modal = nil
            Self.setModal(false)
        }
        if toast == popup.id { toast = nil }
        if !popup.isToast, banners[popup.placement] == popup.id { banners[popup.placement] = nil }
        NotificationCenter.default.post(name: .personalizationPopupsV3SlotFreed, object: nil)
    }

    /// Test-only: frees every slot. The slots are the process's, and a test host's own SDK may hold
    /// one with a popup of its live shop.
    func reset() {
        open.removeAll()
        modal = nil
        toast = nil
        banners.removeAll()
        Self.setModal(false)
    }

    private static func setModal(_ value: Bool) {
        lock.lock()
        modalOpen = value
        lock.unlock()
    }
}

extension Notification.Name {
    /// Попап v3 закрылся: старые попапы и очереди v3 других инстансов могут показываться.
    static let personalizationPopupsV3SlotFreed = Notification.Name("PersonalizationPopupsV3SlotFreed")
    /// Старый попап закрылся: очередь v3 может показываться.
    static let personalizationLegacyPopupClosed = Notification.Name("PersonalizationLegacyPopupClosed")
}

/// Окна попапов одного инстанса SDK; слоты — общие.
final class PopupV3WindowPresenter: PopupsV3Presenting {

    /// Сколько ждать сцену на экране при холодном старте.
    static var sceneTimeout: TimeInterval = 10

    private weak var sdkObject: AnyObject?
    private let appHost: () -> String
    private let linkHandler: () -> ((URL) -> Bool)?
    private let productHandler: () -> ((PersonalizationProduct) -> Bool)?
    private let slots: PopupV3Slots
    private var controllers: [Int: PopupV3ViewController] = [:]

    init(
        sdk: AnyObject?,
        appHost: @escaping () -> String,
        linkHandler: @escaping () -> ((URL) -> Bool)?,
        productHandler: @escaping () -> ((PersonalizationProduct) -> Bool)? = { nil },
        slots: PopupV3Slots = .shared
    ) {
        self.sdkObject = sdk
        self.appHost = appHost
        self.linkHandler = linkHandler
        self.productHandler = productHandler
        self.slots = slots
    }

    func isOpen(_ id: Int) -> Bool { slots.isOpen(id) }

    func canOpen(_ popup: PopupV3) -> (ok: Bool, reason: String?) { slots.canOpen(popup) }

    func present(_ presentation: PopupV3Presentation, completion: @escaping (Bool) -> Void) {
        let popup = presentation.popup
        slots.reserve(popup)
        PersonalizationStories.awaitPresenter(nil, until: Date().addingTimeInterval(Self.sceneTimeout)) { [weak self] host in
            guard let self, let host else {
                self?.slots.release(popup)
                return completion(false)
            }
            let actions = PopupV3SDKActions(
                sdk: self.sdkObject as? PersonalizationSDK, appHost: self.appHost(), linkHandler: self.linkHandler(),
                productHandler: self.productHandler(), popupId: popup.id, onEvent: presentation.onEvent
            )
            let controller = PopupV3ViewController(presentation: presentation, actions: actions, hostStatusBar: host.personalizationTopmost)
            controller.onClosed = { [weak self] in
                self?.controllers[popup.id] = nil
                self?.slots.release(popup)
                presentation.onClose()
            }
            self.controllers[popup.id] = controller
            controller.show(over: host.view.window)
            completion(true)
        }
    }
}

/// Окно попапа над приложением. Касания мимо рамки баннера без затемнения проходят в приложение.
final class PopupV3Window: UIWindow {

    var passesTouchesThrough = false
    /// Касания окна — для паузы автоскрытия тоста, пока на нём палец.
    var onTouches: ((UIEvent) -> Void)?

    override func sendEvent(_ event: UIEvent) {
        super.sendEvent(event)
        if event.type == .touches { onTouches?(event) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event) else { return nil }
        if passesTouchesThrough, hit === rootViewController?.view { return nil }
        return hit
    }
}

/// Где показан попап: своё окно над приложением или место в группе встроенных баннеров.
protocol PopupV3Container: AnyObject {
    /// Вью для тоста «Скопировано».
    var toastHost: UIView? { get }
    /// Закрыть: окно — с анимацией и освобождением слота, баннер — убрать из группы.
    func close(sendingEvent: Bool)
    /// Приложение само открыло ссылку попапа: окно закрывается без `close`, как после перехода;
    /// баннер группы — часть экрана, он остаётся.
    func linkFollowed()
    /// Кнопка «Игра» открыла игру: окно закрывается (с `close`, как в вебе), баннер группы остаётся.
    func gameOpened()
    func relayout()
    func reveal(_ view: UIView)
}

/// Действия элементов через SDK: подписка, профиль, сегмент, отзыв, ссылки и буфер обмена.
final class PopupV3SDKActions: PopupV3Actions {

    weak var controller: PopupV3Container?
    private weak var sdkObject: AnyObject?
    private let appHost: String
    private let linkHandler: ((URL) -> Bool)?
    private let productHandler: ((PersonalizationProduct) -> Bool)?
    private let onEvent: (String, String?) -> Void
    /// Попап, которому приписываются переходы по его ссылкам (`recommended_by=popup`); `nil` — без атрибуции.
    let popupId: Int?

    init(
        sdk: PersonalizationSDK?,
        appHost: String,
        linkHandler: ((URL) -> Bool)?,
        productHandler: ((PersonalizationProduct) -> Bool)? = nil,
        popupId: Int? = nil,
        onEvent: @escaping (String, String?) -> Void
    ) {
        self.sdkObject = sdk as AnyObject?
        self.appHost = appHost
        self.linkHandler = linkHandler
        self.productHandler = productHandler
        self.popupId = popupId
        self.onEvent = onEvent
    }

    var sdk: PersonalizationSDK? { sdkObject as? PersonalizationSDK }

    /// Ссылка, которую хост не взял, — системе.
    var openSystem: (URL) -> Void = { UIApplication.shared.open($0) }

    static func url(_ link: String) -> URL? {
        URL(string: link) ?? link.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
    }

    /// Ссылка элемента: хост открыл её сам — попап закрывается без `close`, как после перехода;
    /// иначе она уходит системе, попап остаётся. Переход приписывается попапу: источник `popup` на
    /// 48 ч и метки `recommended_by=popup&recommended_code=<id>` в адресе (если своего
    /// `recommended_by` в нём нет).
    func open(_ link: String) {
        guard let parsed = Self.url(link) else {
            // The link is not logged: it carries what the shop put in it.
            PopupsV3Log.log("a link of the popup is not a URL")
            return
        }
        var url = parsed
        if let popupId {
            PopupV3Attribution.remember(popupId: popupId, sdk: sdk)
            url = PopupV3Attribution.mark(parsed, popupId: popupId)
        }
        if linkHandler?(url) == true {
            controller?.linkFollowed()
            return
        }
        openSystem(url)
    }

    /// Товар ленты: хост открыл его сам — попап закрывается без `close`, как после перехода; иначе
    /// ссылка товара (`deeplink`, потом `url`) обычным путём ссылок.
    func product(_ product: PersonalizationProduct) {
        // Товар ленты — тоже переход из попапа: хост, открывший его сам, получает источник в `view`.
        if let popupId { PopupV3Attribution.remember(popupId: popupId, sdk: sdk) }
        if productHandler?(product) == true {
            controller?.linkFollowed()
            return
        }
        if let link = PopupV3Links.usable(product.deeplink) ?? PopupV3Links.usable(product.url) {
            open(link)
        }
    }

    /// Игра попапа: `source=popup`, `source_id` — id попапа, хост ЛК — хост попапов.
    var presentGame: (_ code: String, _ sdk: PersonalizationSDK, _ popupId: Int, _ appHost: String) -> Bool = { code, sdk, popupId, appHost in
        PersonalizationGames.open(code, sdk: sdk, source: .popup, sourceId: String(popupId), apiHost: appHost, from: nil, onClose: nil)
    }

    func openGame(_ code: String) -> Bool {
        guard let sdk, let popupId, presentGame(code, sdk, popupId, appHost) else { return false }
        controller?.gameOpened()
        return true
    }

    func copy(_ text: String, toast: String?) {
        UIPasteboard.general.string = text
        if let toast { PersonalizationToast.show(toast, in: controller?.toastHost) }
    }

    func event(_ name: String, channel: String?) {
        onEvent(name, channel)
    }

    func close() {
        controller?.close(sendingEvent: true)
    }

    func relayout() {
        controller?.relayout()
    }

    func reveal(_ view: UIView) {
        controller?.reveal(view)
    }

    func subscribe(email: String, consents: [String], completion: @escaping (Bool) -> Void) {
        guard let sdk else { return completion(false) }
        func flag(_ name: String) -> Bool? { consents.contains(name) ? true : nil }
        sdk.manageSubscription(
            email: email, phone: nil, userExternalId: nil, userLoyaltyId: nil, telegramId: nil,
            emailBulk: flag("email_bulk"), emailChain: flag("email_chain"), emailTransactional: flag("email_transactional"),
            smsBulk: nil, smsChain: nil, smsTransactional: nil, webPushBulk: nil, webPushChain: nil, webPushTransactional: nil,
            mobilePushBulk: nil, mobilePushChain: nil, mobilePushTransactional: nil, telegramBulk: nil, telegramChain: nil,
            telegramTransactional: nil, whatsappBulk: nil, whatsappChain: nil, whatsappTransactional: nil, maxBulk: nil,
            maxChain: nil, maxTransactional: nil, walletBulk: nil
        ) { result in
            Self.finish(result, "subscription", completion)
        }
    }

    func saveProfile(_ profile: PopupV3Profile, completion: @escaping (Bool) -> Void) {
        guard let sdk else { return completion(false) }
        var custom: [String: Any?] = profile.custom.mapValues { $0 }
        if let birthday = profile.birthday { custom["birthday"] = birthday }
        if let gender = profile.gender { custom["gender"] = gender }
        sdk.setProfileData(
            userEmail: profile.email, userPhone: profile.phone, firstName: profile.firstName, lastName: profile.lastName,
            customProperties: custom.isEmpty ? nil : custom
        ) { result in
            Self.finish(result, "profile", completion)
        }
    }

    func addToSegment(_ id: String, completion: @escaping (Bool) -> Void) {
        guard let sdk else { return completion(false) }
        sdk.addToSegment(segmentId: id, email: nil, phone: nil) { result in
            Self.finish(result, "segment \(id)", completion)
        }
    }

    func review(kind: PersonalizationStoryPoll.Scale, body: [String: Any], completion: @escaping (Bool) -> Void) {
        guard let sdk else { return completion(false) }
        StoriesPollsApi(api: StoriesApiV3(domain: appHost), sdk: sdk, sendsStream: false).review(kind: kind, body: body) { result in
            if case .failure(let error) = result { PopupsV3Log.log("\(kind.rawValue) review failed: \(SdkLogger.errorKind(error))") }
            completion((try? result.get()) != nil)
        }
    }

    private static func finish(_ result: Result<Void, SdkError>, _ what: String, _ completion: @escaping (Bool) -> Void) {
        if case .failure(let error) = result { PopupsV3Log.log("\(what) failed: \(error.logKind)") }
        let ok = (try? result.get()) != nil
        MainThread.run { completion(ok) }
    }
}

/// Корень окна попапа: затемнение, рамка, анимации, клавиатура, закрытие.
final class PopupV3ViewController: UIViewController, UIGestureRecognizerDelegate, PopupV3Container {

    let presentation: PopupV3Presentation
    let actions: PopupV3SDKActions
    let frameView: PopupV3FrameView
    let overlay = UIView()
    var onClosed: (() -> Void)?
    private(set) var window: PopupV3Window?
    private weak var hostStatusBar: UIViewController?
    private var anchor: NSLayoutConstraint!
    private var centerX: NSLayoutConstraint!
    private var keyboard: CGFloat = 0
    private(set) var isClosing = false
    private weak var previousKeyWindow: UIWindow?
    private var pan: UIPanGestureRecognizer?
    /// Начало свайп-закрытия боттомшита и тоста.
    private var swipeStartedAt: Date?
    private let clock: PopupsV3Clock
    /// Автоскрытие тоста; у прочих макетов и при 0 — `nil`.
    private(set) var autoHide: PopupV3AutoHide?

    /// «Уменьшить движение»: боттомшит и тост появляются и закрываются без анимации.
    static var reduceMotion: () -> Bool = { UIAccessibility.isReduceMotionEnabled }
    /// Объявление скринридеру: тост — live region.
    static var announce: (String) -> Void = { UIAccessibility.post(notification: .announcement, argument: $0) }

    private var popup: PopupV3 { presentation.popup }
    private var style: PopupV3FrameStyle { presentation.design.frame }

    /// Боттомшит или тост: свайп к краю с порогом, своё появление.
    private var isEdgeLayout: Bool { popup.layout == .bottomSheet || popup.layout == .toast }

    /// Затемнение: у модалки и боттомшита — по умолчанию да, у баннера и тоста — нет; фуллскрин его
    /// не видит. Явное `overlayEnabled` дизайна главнее.
    var hasOverlay: Bool {
        switch popup.layout {
        case .fullscreen: return false
        case .modal, .bottomSheet: return style.overlayEnabled ?? true
        case .banner, .toast, .inline: return style.overlayEnabled ?? false
        }
    }

    /// Касания вне рамки заблокированы: модалка и фуллскрин всегда; баннер, боттомшит и тост — с
    /// затемнением или `lockBackgroundScroll` (без ключа блокировка следует затемнению, как у веба).
    var blocksOutside: Bool {
        switch popup.layout {
        case .modal, .fullscreen, .inline: return true
        case .banner, .bottomSheet, .toast: return hasOverlay || style.lockBackgroundScroll
        }
    }

    /// Куда свайп закрывает: 1 — вниз, -1 — вверх.
    private var towardsEdge: CGFloat { popup.placement == .bottom ? 1 : -1 }

    init(
        presentation: PopupV3Presentation,
        actions: PopupV3SDKActions,
        hostStatusBar: UIViewController?,
        screenSize: CGSize = UIScreen.main.bounds.size,
        clock: PopupsV3Clock = PopupsV3SystemClock()
    ) {
        self.presentation = presentation
        self.actions = actions
        self.hostStatusBar = hostStatusBar
        self.clock = clock
        let context = PopupV3RenderContext(
            runtime: presentation.runtime, texts: .current, screenSize: screenSize,
            background: presentation.design.frame.background, clock: clock, wheels: presentation.wheels, actions: actions
        )
        frameView = PopupV3FrameView(design: presentation.design, context: context)
        super.init(nibName: nil, bundle: nil)
        actions.controller = self
        if presentation.popup.layout == .toast, presentation.design.frame.autoHideSeconds > 0 {
            autoHide = PopupV3AutoHide(seconds: presentation.design.frame.autoHideSeconds, clock: clock) { [weak self] in
                self?.close(sendingEvent: true)
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        hostStatusBar?.preferredStatusBarStyle ?? .default
    }

    override var prefersStatusBarHidden: Bool {
        hostStatusBar?.prefersStatusBarHidden ?? false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = popup.layout == .fullscreen ? style.background.uiColor : .clear
        view.accessibilityViewIsModal = blocksOutside
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.backgroundColor = hasOverlay ? style.overlayColor.with(opacity: style.overlayOpacity).uiColor : .clear
        overlay.isHidden = !blocksOutside
        view.addSubview(overlay)
        frameView.translatesAutoresizingMaskIntoConstraints = false
        frameView.accessibilityIdentifier = "popupV3.\(popup.id)"
        view.addSubview(frameView)
        switch popup.layout {
        case .modal:
            anchor = frameView.centerYAnchor.constraint(equalTo: view.topAnchor)
        case .bottomSheet:
            anchor = frameView.bottomAnchor.constraint(equalTo: view.topAnchor)
        case .banner where popup.placement == .bottom, .toast where popup.placement == .bottom:
            anchor = frameView.bottomAnchor.constraint(equalTo: view.topAnchor)
        case .banner, .toast, .fullscreen, .inline:
            anchor = frameView.topAnchor.constraint(equalTo: view.topAnchor)
        }
        centerX = frameView.centerXAnchor.constraint(equalTo: view.leadingAnchor)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            anchor, centerX
        ])
        let outside = UITapGestureRecognizer(target: self, action: #selector(tappedOutside))
        overlay.addGestureRecognizer(outside)
        // Касание по рамке убирает клавиатуру, но не мешает элементам.
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedFrame))
        tap.cancelsTouchesInView = false
        frameView.addGestureRecognizer(tap)
        if popup.layout == .banner {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
            pan.delegate = self
            frameView.addGestureRecognizer(pan)
            self.pan = pan
        }
        if isEdgeLayout {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(swiped(_:)))
            pan.delegate = self
            frameView.addGestureRecognizer(pan)
            self.pan = pan
            // Рамка не пружинит прокруткой: тянуть к краю — это закрытие.
            frameView.scrollView.bounces = false
            frameView.onEscape = { [weak self] in self?.close(sendingEvent: true) }
        }
        if popup.layout == .bottomSheet {
            // Скруглены только верхние углы.
            frameView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        }
        if popup.layout == .toast {
            frameView.accessibilityTraits.insert(.updatesFrequently)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(editingEnded(_:)), name: UITextField.textDidEndEditingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(editingEnded(_:)), name: UITextView.textDidEndEditingNotification, object: nil)
        if autoHide != nil {
            NotificationCenter.default.addObserver(self, selector: #selector(editingBegan(_:)), name: UITextField.textDidBeginEditingNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(editingBegan(_:)), name: UITextView.textDidBeginEditingNotification, object: nil)
        }
    }

    /// Фокус в поле тоста: автоскрытие на паузе.
    @objc private func editingBegan(_ note: Notification) {
        guard let field = note.object as? UIView, field.isDescendant(of: frameView) else { return }
        autoHide?.focused = true
    }

    /// Палец на тосте: автоскрытие на паузе, пока он не поднят.
    func touchesChanged(_ event: UIEvent) {
        guard let autoHide else { return }
        let touches = event.allTouches ?? []
        autoHide.held = touches.contains { touch in
            touch.phase != .ended && touch.phase != .cancelled && touch.view?.isDescendant(of: frameView) == true
        }
    }

    /// Ввод в поле попапа закончился: ключевым снова становится окно приложения (если фокус не
    /// перешёл в соседнее поле попапа).
    @objc private func editingEnded(_ note: Notification) {
        guard let field = note.object as? UIView, let window, field.window === window else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let focused = Self.firstResponder(in: self.frameView) != nil
            self.autoHide?.focused = focused
            guard let window = self.window, window.isKeyWindow, !focused else { return }
            self.previousKeyWindow?.makeKey()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        applyGeometry()
    }

    /// Размеры под нынешний экран, безопасные зоны и клавиатуру.
    var geometry: PopupV3Geometry {
        PopupV3Geometry(layout: popup.layout, placement: popup.placement, style: style, bounds: view.bounds.size, safe: safeInsets, keyboard: keyboard)
    }

    private var safeInsets: UIEdgeInsets { view.safeAreaInsets }

    private func applyGeometry() {
        let geometry = self.geometry
        frameView.apply(geometry)
        anchor.constant = geometry.anchorY
        centerX.constant = geometry.centerX
    }

    var toastHost: UIView? { view }

    func linkFollowed() {
        close(sendingEvent: false)
    }

    func gameOpened() {
        close(sendingEvent: true)
    }

    /// Содержимое поменяло высоту.
    func relayout() {
        guard isViewLoaded else { return }
        UIView.animate(withDuration: 0.2) {
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        }
    }

    /// Вью внутри прокрутки рамки — в видимую часть.
    func reveal(_ target: UIView) {
        guard isViewLoaded, target.isDescendant(of: frameView.scrollView) else { return }
        view.layoutIfNeeded()
        let scroll = frameView.scrollView
        scroll.scrollRectToVisible(target.convert(target.bounds, to: scroll).insetBy(dx: 0, dy: -8), animated: true)
    }

    // MARK: - Показ и закрытие

    func show(over host: UIWindow?) {
        let window: PopupV3Window
        if let scene = host?.windowScene {
            window = PopupV3Window(windowScene: scene)
        } else {
            window = PopupV3Window(frame: host?.bounds ?? UIScreen.main.bounds)
        }
        window.frame = host?.bounds ?? UIScreen.main.bounds
        window.windowLevel = Self.windowLevel(popup)
        window.backgroundColor = .clear
        window.passesTouchesThrough = !blocksOutside
        if autoHide != nil {
            window.onTouches = { [weak self] event in self?.touchesChanged(event) }
        }
        window.rootViewController = self
        self.window = window
        previousKeyWindow = host
        // Окно попапа не забирает статус ключевого: хост и дальше находит своё окно через
        // `keyWindow`. Ключевым оно становится только на время ввода в своё поле.
        window.isHidden = false
        view.layoutIfNeeded()
        animateIn()
        appeared()
    }

    /// Окно над приложением: баннер, выше — модалка и боттомшит, выше всех — тост.
    static func windowLevel(_ popup: PopupV3) -> UIWindow.Level {
        let above: CGFloat = popup.isToast ? 3 : popup.isModal ? 2 : 1
        return UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + above)
    }

    /// Попап на экране: тост объявляется скринридеру и запускает автоскрытие.
    func appeared() {
        guard popup.layout == .toast else { return }
        let text = Self.spokenText(in: frameView.grid)
        if !text.isEmpty { Self.announce(text) }
        autoHide?.start()
    }

    /// Текст попапа для скринридера: подписи элементов по порядку.
    static func spokenText(in view: UIView) -> String {
        var parts: [String] = []
        func walk(_ node: UIView) {
            if node.isHidden { return }
            if node.isAccessibilityElement || node is UILabel, let label = node.accessibilityLabel ?? (node as? UILabel)?.text, !label.isEmpty {
                parts.append(label)
                return
            }
            node.subviews.forEach(walk)
        }
        walk(view)
        return parts.joined(separator: ". ")
    }

    /// Сдвиг рамки за край, к которому она прижата.
    private var offscreenShift: CGFloat {
        let frame = frameView.frame
        return popup.placement == .bottom ? max(view.bounds.height - frame.minY, frame.height) + 40 : -(max(frame.maxY, frame.height) + 40)
    }

    private func animateIn() {
        let overlayView = overlay
        overlayView.alpha = 0
        if isEdgeLayout {
            // Боттомшит выезжает снизу, тост — от своего края и проявляется; 0,25 с.
            guard !Self.reduceMotion() else {
                overlayView.alpha = 1
                return
            }
            frameView.transform = CGAffineTransform(translationX: 0, y: offscreenShift)
            if popup.layout == .toast { frameView.alpha = 0 }
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
                overlayView.alpha = 1
                self.frameView.alpha = 1
                self.frameView.transform = .identity
            }
            return
        }
        switch popup.layout {
        case .banner:
            let height = frameView.bounds.height + max(0, geometry.anchorY) + 40
            frameView.transform = CGAffineTransform(translationX: 0, y: popup.placement == .bottom ? height : -height)
        case .modal, .fullscreen, .inline, .bottomSheet, .toast:
            frameView.alpha = 0
            frameView.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
            overlayView.alpha = 1
            self.frameView.alpha = 1
            self.frameView.transform = .identity
        }
    }

    /// Закрыть: событие `close` (крестик, кнопка, затемнение, свайп), анимация, освобождение слота.
    func close(sendingEvent: Bool) {
        guard !isClosing else { return }
        isClosing = true
        autoHide?.stop()
        if sendingEvent { actions.event("close", channel: nil) }
        view.endEditing(true)
        if isEdgeLayout && Self.reduceMotion() {
            return finishClose()
        }
        let offset = frameView.bounds.height + max(0, geometry.anchorY) + 40
        let edgeShift = isViewLoaded ? offscreenShift : 0
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn], animations: {
            self.overlay.alpha = 0
            switch self.popup.layout {
            case .banner:
                self.frameView.transform = CGAffineTransform(translationX: 0, y: self.popup.placement == .bottom ? offset : -offset)
            case .bottomSheet:
                self.frameView.transform = CGAffineTransform(translationX: 0, y: edgeShift)
            case .toast:
                self.frameView.alpha = 0
                self.frameView.transform = CGAffineTransform(translationX: 0, y: edgeShift)
            case .modal, .fullscreen, .inline:
                self.frameView.alpha = 0
                self.frameView.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
            }
        }, completion: { _ in
            self.finishClose()
        })
    }

    private func finishClose() {
        let wasKey = window?.isKeyWindow == true
        window?.isHidden = true
        if wasKey { previousKeyWindow?.makeKey() }
        window?.rootViewController = nil
        window = nil
        onClosed?()
        onClosed = nil
    }

    /// Касание мимо рамки: сначала убирает клавиатуру, если она есть, а без неё закрывает попап —
    /// только по затемнению. Без затемнения касание поглощается.
    @objc func tappedOutside() {
        if let responder = Self.firstResponder(in: frameView) {
            responder.resignFirstResponder()
            return
        }
        guard hasOverlay else { return }
        close(sendingEvent: true)
    }

    @objc private func tappedFrame() {
        view.endEditing(true)
    }

    // MARK: - Свайп баннера к краю

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, let pan else { return true }
        let velocity = pan.velocity(in: view)
        if isEdgeLayout {
            return Self.swipeBegins(velocity: velocity, towardsEdge: towardsEdge, atEdge: frameView.isScrolledToEdge(down: towardsEdge > 0))
        }
        // Прокрутка содержимого не закрывает попап.
        if frameView.isScrollable { return false }
        return abs(velocity.y) > abs(velocity.x)
    }

    /// Свайп-закрытие боттомшита и тоста начинается: ось — по первому сдвигу (вертикальный, иначе
    /// это листание карусели), только к краю закрытия и только с прокруткой, докрученной до края.
    static func swipeBegins(velocity: CGPoint, towardsEdge: CGFloat, atEdge: Bool) -> Bool {
        guard abs(velocity.y) > abs(velocity.x), velocity.y * towardsEdge > 0 else { return false }
        return atEdge
    }

    /// Свайп, начатый в поле ввода, не закрывает.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === pan, isEdgeLayout else { return true }
        return !Self.isInput(touch.view)
    }

    /// Закрытие идёт вместе с прокруткой рамки: та докручена до края и дальше не двигается.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        gestureRecognizer === pan && isEdgeLayout && other === frameView.scrollView.panGestureRecognizer
    }

    static func isInput(_ view: UIView?) -> Bool {
        var node = view
        while let current = node {
            if current is UITextField || current is UITextView || current is UISearchBar { return true }
            node = current.superview
        }
        return false
    }

    /// Свайп боттомшита и тоста: рамка идёт за пальцем только к краю, закрывает по порогу
    /// `PopupV3Swipe`, иначе пружиной возвращается.
    @objc private func swiped(_ pan: UIPanGestureRecognizer) {
        let shift = max(0, pan.translation(in: view).y * towardsEdge)
        switch pan.state {
        case .began:
            swipeStartedAt = clock.now
        case .changed:
            frameView.transform = CGAffineTransform(translationX: 0, y: shift * towardsEdge)
        case .ended, .cancelled:
            let elapsed = swipeStartedAt.map { clock.now.timeIntervalSince($0) } ?? 0
            swipeStartedAt = nil
            if pan.state == .ended && PopupV3Swipe.closes(shift: shift, height: frameView.bounds.height, elapsed: elapsed) {
                close(sendingEvent: true)
            } else {
                springBack()
            }
        default:
            break
        }
    }

    private func springBack() {
        UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            self.frameView.transform = .identity
        }
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        let towardsEdge: CGFloat = popup.placement == .bottom ? 1 : -1
        let shift = pan.translation(in: view).y * towardsEdge
        switch pan.state {
        case .changed:
            let distance = shift > 0 ? shift : shift / 4
            frameView.transform = CGAffineTransform(translationX: 0, y: distance * towardsEdge)
        case .ended, .cancelled:
            let speed = pan.velocity(in: view).y * towardsEdge
            if pan.state == .ended && (shift > frameView.bounds.height / 3 || speed > 600) {
                close(sendingEvent: true)
            } else {
                UIView.animate(withDuration: 0.2) { self.frameView.transform = .identity }
            }
        default:
            break
        }
    }

    // MARK: - Клавиатура

    @objc private func keyboardChanged(_ note: Notification) {
        guard let window, isViewLoaded else { return }
        let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
        let overlap = note.name == UIResponder.keyboardWillHideNotification ? 0 : max(0, window.bounds.maxY - window.convert(end, from: nil).minY)
        guard overlap != keyboard else { return }
        keyboard = overlap
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        UIView.animate(withDuration: duration, animations: {
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        }, completion: { _ in
            self.revealFirstResponder()
        })
    }

    /// Поле с клавиатурой — в видимую часть прокрутки.
    private func revealFirstResponder() {
        guard let responder = Self.firstResponder(in: frameView.grid) else { return }
        let scroll = frameView.scrollView
        let rect = responder.convert(responder.bounds, to: scroll).insetBy(dx: 0, dy: -12)
        scroll.scrollRectToVisible(rect, animated: true)
    }

    private static func firstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for subview in view.subviews {
            if let found = firstResponder(in: subview) { return found }
        }
        return nil
    }
}
