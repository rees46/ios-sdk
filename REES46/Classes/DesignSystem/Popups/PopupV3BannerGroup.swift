import UIKit

// Группа встроенных баннеров (DEV-4875): место на экране приложения, которое SDK заполняет
// in-app попапами с макетом `inline` и `banner_group.code` группы. Приложение кладёт вью на экран
// и передаёт код группы; баннеры, ротация и события — по ленте попапов v3 (`sdk.popups`).
//
//   rotation priority — один баннер с наибольшим `priority`; при равных — следующий по кругу на
//                       каждую отрисовку группы;
//   rotation carousel — все баннеры по убыванию `priority`, смена через `interval_seconds`, свайп,
//                       индикатор страниц.
//
// Отрисовка — появление группы в окне, `reload()` или новая лента, в которой состав группы другой.
// Ширина баннера — ширина группы, высота — по дизайну; пустая группа скрыта и высоты не занимает.
// `show` — когда баннер стал виден на экране (в карусели — каждый показанный), не чаще раза за
// отрисовку; тогда же пишутся частота и счётчики лимитов. Крестик убирает баннер из группы до конца
// сеанса (`close`). Триггер, экраны и конкуренция окон на группу не действуют. Группа появляется,
// когда загрузились картинки её баннеров (не дольше 3 с).

/// Группа встроенных баннеров in-app попапов v3 по коду из ЛК.
///
///     let group = PersonalizationBannerGroupView(code: "home_top")
///     stack.addArrangedSubview(group)
public final class PersonalizationBannerGroupView: UIView, PopupsV3BannerGroupObserver, UIScrollViewDelegate {

    /// Код группы в ЛК (Витрина → Попапы → Группы баннеров). Группа из storyboard или xib получает
    /// его в инспекторе атрибутов (`Code`), как группа Android — атрибутом `app:code`. Новый код —
    /// группа рисуется заново.
    @IBInspectable public var code: String {
        didSet {
            guard code != oldValue else { return }
            accessibilityIdentifier = "bannerGroup.\(code)"
            if window != nil { draw() }
        }
    }
    /// Магазин; `nil` — единственный зарегистрированный.
    public let shopId: String?
    /// Состав или высота группы изменились: баннеры появились, сменились, пропали. Для хоста,
    /// который сам считает высоту ячейки.
    public var onChange: ((PersonalizationBannerGroupView) -> Void)?
    /// Баннеры этой отрисовки — id попапов в порядке показа.
    public private(set) var bannerIds: [Int] = []
    /// Нечего показать: группа скрыта и не занимает места.
    public var isEmpty: Bool { bannerIds.isEmpty }
    /// Баннер карусели на экране.
    public private(set) var currentIndex = 0

    // MARK: - Внутреннее

    /// Таймеры карусели; в тестах — виртуальное время.
    var schedule: (TimeInterval, @escaping () -> Void) -> PopupsV3Timer = { PopupsV3SystemClock().schedule(after: $0, $1) }
    /// Экран — для высот в vh.
    var screenSize = UIScreen.main.bounds.size
    /// Автосмена карусели с анимацией прокрутки (в тестах — без неё).
    var animates = true

    let scrollView = UIScrollView()
    let pageControl = UIPageControl()
    private let content = UIView()
    private(set) var pages: [PopupV3BannerPage] = []
    private var pageConstraints: [NSLayoutConstraint] = []
    private var collapsed: NSLayoutConstraint!
    private var indicatorGap: NSLayoutConstraint!
    private var sdk: PersonalizationSDK?
    private var instanceHandle: Cancellable?
    private weak var engine: PopupsV3Engine?
    private var makeActions: ((PopupV3, @escaping (String, String?) -> Void) -> PopupV3SDKActions)?
    private var rotation: PopupV3.BannerGroup.Rotation = .priority
    private var interval = PopupV3.BannerGroup.defaultInterval
    private var drawSeq = 0
    /// Показанные в этой отрисовке.
    private(set) var shown = Set<Int>()
    private var autoTimer: PopupsV3Timer?
    private var visibilityTimer: Timer?

    public init(code: String, shopId: String? = nil, sdk: PersonalizationSDK? = nil) {
        self.code = code
        self.shopId = shopId
        super.init(frame: .zero)
        setup()
        if let sdk { attach(sdk) }
    }

    required init?(coder: NSCoder) {
        code = ""
        shopId = nil
        super.init(coder: coder)
        setup()
    }

    deinit {
        instanceHandle?.cancel()
        autoTimer?.cancel()
        visibilityTimer?.invalidate()
    }

    private func setup() {
        accessibilityIdentifier = "bannerGroup.\(code)"
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.isPagingEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        addSubview(scrollView)
        pageControl.translatesAutoresizingMaskIntoConstraints = false
        pageControl.hidesForSinglePage = true
        pageControl.isUserInteractionEnabled = false
        pageControl.pageIndicatorTintColor = UIColor.black.withAlphaComponent(0.2)
        pageControl.currentPageIndicatorTintColor = UIColor.black.withAlphaComponent(0.6)
        addSubview(pageControl)
        collapsed = heightAnchor.constraint(equalToConstant: 0)
        indicatorGap = pageControl.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            // Высота ленты — по самому высокому баннеру.
            scrollView.heightAnchor.constraint(equalToConstant: 0).withPriority(UILayoutPriority(250)),
            pageControl.topAnchor.constraint(equalTo: scrollView.bottomAnchor),
            pageControl.centerXAnchor.constraint(equalTo: centerXAnchor),
            pageControl.bottomAnchor.constraint(equalTo: bottomAnchor).withPriority(UILayoutPriority(999)),
            indicatorGap,
            collapsed
        ])
        isHidden = true
    }

    /// Явный инстанс SDK вместо резолва по `shopId`.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        let popups = sdk.popups
        attach(engine: popups.engine) { popup, onEvent in popups.bannerActions(popup, onEvent: onEvent) }
    }

    /// Движок попапов и действия баннеров (тесты подставляют свои).
    func attach(engine: PopupsV3Engine, actions: @escaping (PopupV3, @escaping (String, String?) -> Void) -> PopupV3SDKActions) {
        self.engine?.removeBannerGroup(self)
        self.engine = engine
        makeActions = actions
        engine.addBannerGroup(self)
        if window != nil { draw() }
    }

    /// Отрисовать группу заново: новый круг ротации, `show` — снова при видимости.
    public func reload() {
        draw()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            instanceHandle?.cancel()
            instanceHandle = nil
            stopTimers()
            return
        }
        guard engine != nil else {
            // Группа без явного инстанса: `attach` сам рисует её в окне — сразу или когда инстанс
            // появится. Второй отрисовки здесь нет: она сдвинула бы ротацию и запросила бы персональный
            // промокод ещё раз.
            if instanceHandle == nil { instanceHandle = connect(self) }
            return
        }
        draw()
    }

    /// Инстанс SDK по `shopId` группе без явного: `attach` — сразу или когда инстанс появится
    /// (ожидание — в возвращённом `Cancellable`). В тестах — подмена.
    var connect: (PersonalizationBannerGroupView) -> Cancellable? = { group in
        do {
            group.attach(try Rees46.instance(for: group.shopId))
            return nil
        } catch {
            return Rees46.awaitInstance(for: group.shopId) { [weak group] resolved in
                MainThread.run { group?.attach(resolved) }
            }
        }
    }

    // MARK: - Отрисовка

    /// Лента изменилась: группа перерисовывается, если её состав другой. Тот же состав остаётся на
    /// месте — без нового круга ротации и повторных `show`. Баннер, уже показанный в этой отрисовке,
    /// своим показом записан в частоту и лимиты: при сравнении они его не отсеивают, иначе он пропал бы
    /// с экрана на глазах у посетителя.
    func bannersChanged() {
        guard window != nil, let engine else { return }
        let candidates = engine.bannerCandidates(group: code, shown: shown).map(\.id)
        let same: Bool
        switch rotation {
        case .carousel: same = !bannerIds.isEmpty && candidates == bannerIds
        case .priority: same = bannerIds.count == 1 && engine.topBanners(group: code, shown: shown).map(\.id).contains(bannerIds[0])
        }
        if !same { draw() }
    }

    private func draw() {
        guard let engine else { return }
        drawSeq += 1
        let seq = drawSeq
        let banners = engine.banners(group: code)
        engine.prepareBanners(banners) { [weak self] prepared in
            guard let self, seq == self.drawSeq else { return }
            self.build(prepared)
        }
    }

    private func build(_ prepared: [(popup: PopupV3, design: PopupV3Design, runtime: [String: String])]) {
        stopTimers()
        pages.forEach { page in
            page.wheels?.dispose()
            page.removeFromSuperview()
        }
        pages = []
        shown = []
        currentIndex = 0
        rotation = prepared.first?.popup.bannerGroup?.rotation ?? .priority
        interval = prepared.first?.popup.bannerGroup?.intervalSeconds ?? PopupV3.BannerGroup.defaultInterval
        for item in prepared {
            pages.append(makePage(item.popup, design: item.design, runtime: item.runtime))
        }
        layoutPages()
        scrollView.contentOffset = .zero
        changed()
        startTimers()
        checkVisibility()
    }

    private func makePage(_ popup: PopupV3, design: PopupV3Design, runtime: [String: String]) -> PopupV3BannerPage {
        let engine = self.engine
        // Колёса баннера — на эту отрисовку: закрытие снимает их.
        let wheels = engine?.wheelSession(popupId: popup.id)
        let onEvent: (String, String?) -> Void = { event, channel in
            engine?.bannerEvent(popup, event, channel: channel, sent: wheels?.formEvent(event))
            if event == "close" { wheels?.dispose() }
        }
        let actions = makeActions?(popup, onEvent)
            ?? PopupV3SDKActions(sdk: nil, appHost: PersonalizationPopups.defaultAppHost, linkHandler: nil, popupId: popup.id, onEvent: onEvent)
        let page = PopupV3BannerPage(popup: popup, design: design, runtime: runtime, actions: actions, screenSize: screenSize, wheels: wheels)
        page.group = self
        return page
    }

    private func layoutPages() {
        NSLayoutConstraint.deactivate(pageConstraints)
        pageConstraints = []
        var previous: UIView?
        for page in pages {
            page.translatesAutoresizingMaskIntoConstraints = false
            if page.superview !== content { content.addSubview(page) }
            pageConstraints += [
                page.topAnchor.constraint(equalTo: content.topAnchor),
                page.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
                content.heightAnchor.constraint(greaterThanOrEqualTo: page.heightAnchor),
                previous.map { page.leadingAnchor.constraint(equalTo: $0.trailingAnchor) }
                    ?? page.leadingAnchor.constraint(equalTo: content.leadingAnchor)
            ]
            previous = page
        }
        if let previous { pageConstraints.append(previous.trailingAnchor.constraint(equalTo: content.trailingAnchor)) }
        NSLayoutConstraint.activate(pageConstraints)
        let carousel = rotation == .carousel && pages.count > 1
        scrollView.isScrollEnabled = carousel
        pageControl.numberOfPages = carousel ? pages.count : 0
        pageControl.currentPage = currentIndex
        indicatorGap.isActive = !carousel
        bannerIds = pages.map(\.popup.id)
        collapsed.isActive = pages.isEmpty
        isHidden = pages.isEmpty
    }

    private func changed() {
        invalidateIntrinsicContentSize()
        superview?.setNeedsLayout()
        onChange?(self)
    }

    /// Крестик баннера: он уходит из группы (событие `close` уже отправлено).
    func remove(_ page: PopupV3BannerPage) {
        guard let index = pages.firstIndex(where: { $0 === page }) else { return }
        stopTimers()
        page.removeFromSuperview()
        pages.remove(at: index)
        currentIndex = min(currentIndex, max(0, pages.count - 1))
        layoutPages()
        layoutIfNeeded()
        scrollView.contentOffset = CGPoint(x: CGFloat(currentIndex) * scrollView.bounds.width, y: 0)
        changed()
        startTimers()
        checkVisibility()
    }

    /// Баннер поменял высоту (картинка, рекомендации, экран успеха формы).
    func pageResized() {
        setNeedsLayout()
        changed()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        // Ширина группы могла смениться: карусель остаётся на своём баннере.
        let width = scrollView.bounds.width
        if width > 0, rotation == .carousel, abs(scrollView.contentOffset.x - CGFloat(currentIndex) * width) > 0.5, !scrollView.isDragging,
           !scrollView.isDecelerating {
            scrollView.contentOffset = CGPoint(x: CGFloat(currentIndex) * width, y: 0)
        }
        checkVisibility()
    }

    // MARK: - Карусель

    /// Следующий баннер карусели (по кругу).
    func advance() {
        guard rotation == .carousel, pages.count > 1 else { return }
        show(page: (currentIndex + 1) % pages.count, animated: animates)
        scheduleAdvance()
    }

    private func show(page index: Int, animated: Bool) {
        currentIndex = index
        pageControl.currentPage = index
        scrollView.setContentOffset(CGPoint(x: CGFloat(index) * scrollView.bounds.width, y: 0), animated: animated)
        checkVisibility()
    }

    private func scheduleAdvance() {
        autoTimer?.cancel()
        autoTimer = nil
        guard rotation == .carousel, pages.count > 1, window != nil else { return }
        autoTimer = schedule(interval) { [weak self] in self?.advance() }
    }

    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        autoTimer?.cancel()
        autoTimer = nil
    }

    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settle()
    }

    /// Автосмена доехала: новый баннер на экране.
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        checkVisibility()
    }

    /// Свайп закончился: баннер по смещению, отсчёт автосмены заново.
    func settle() {
        let width = scrollView.bounds.width
        guard width > 0 else { return }
        currentIndex = max(0, min(pages.count - 1, Int((scrollView.contentOffset.x / width).rounded())))
        pageControl.currentPage = currentIndex
        checkVisibility()
        scheduleAdvance()
    }

    // MARK: - Видимость и `show`

    private func startTimers() {
        scheduleAdvance()
        guard window != nil, visibilityTimer == nil, !pages.isEmpty else { return }
        // Прокрутка хоста не сообщает о себе: видимость проверяется и по таймеру, пока есть непоказанные.
        visibilityTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.checkVisibility() }
    }

    private func stopTimers() {
        autoTimer?.cancel()
        autoTimer = nil
        visibilityTimer?.invalidate()
        visibilityTimer = nil
    }

    /// Баннер на экране стал видимым — `show`, один раз за отрисовку.
    func checkVisibility() {
        guard let engine, pages.indices.contains(currentIndex) else { return }
        let page = pages[currentIndex]
        guard !shown.contains(page.popup.id), Self.isVisible(page) else { return }
        shown.insert(page.popup.id)
        engine.bannerShown(page.popup)
        if pages.allSatisfy({ shown.contains($0.popup.id) }) {
            visibilityTimer?.invalidate()
            visibilityTimer = nil
        }
    }

    /// Вью видна: в окне, не скрыта, и её часть попадает в окно с учётом обрезки предками.
    static func isVisible(_ view: UIView) -> Bool {
        guard let window = view.window, view.bounds.width > 0, view.bounds.height > 0 else { return false }
        var rect = view.convert(view.bounds, to: window)
        var current: UIView? = view
        while let node = current {
            if node.isHidden || node.alpha < 0.01 { return false }
            if node !== view, node.clipsToBounds {
                rect = rect.intersection(node.convert(node.bounds, to: window))
            }
            current = node.superview
        }
        rect = rect.intersection(window.bounds)
        return !rect.isNull && rect.width >= 1 && rect.height >= 1
    }
}

/// Короткое имя группы баннеров, как в документации мобильных SDK.
public typealias BannerGroupView = PersonalizationBannerGroupView

/// У встроенного баннера с автокаруселью содержимое может перерасти рамку.
/// После уменьшения слайда вертикальный жест снова достаётся экрану магазина.
private final class PopupV3BannerScrollView: UIScrollView {
    override func layoutSubviews() {
        super.layoutSubviews()
        let overflow = contentSize.height > bounds.height + 0.5
        if isScrollEnabled != overflow { isScrollEnabled = overflow }
        if !overflow, contentOffset.y != 0 { contentOffset.y = 0 }
    }
}

/// Баннер в группе: рамка дизайна шириной группы и действия его элементов.
final class PopupV3BannerPage: UIView, PopupV3Container {

    let popup: PopupV3
    let frameView: PopupV3FrameView
    let actions: PopupV3SDKActions
    /// Колёса фортуны этой отрисовки баннера.
    let wheels: PopupV3WheelSession?
    weak var group: PersonalizationBannerGroupView?
    private let design: PopupV3Design
    private let screenSize: CGSize
    private var appliedWidth: CGFloat = -1
    private(set) var isClosed = false

    init(popup: PopupV3, design: PopupV3Design, runtime: [String: String], actions: PopupV3SDKActions, screenSize: CGSize,
         wheels: PopupV3WheelSession? = nil) {
        self.popup = popup
        self.design = design
        self.actions = actions
        self.screenSize = screenSize
        self.wheels = wheels
        let context = PopupV3RenderContext(
            runtime: runtime, texts: .current, screenSize: screenSize, background: design.frame.background, wheels: wheels, actions: actions
        )
        let autoHeight = design.elements.contains(where: PopupV3SlideSpec.usesAutoHeight)
        let scroll = autoHeight ? PopupV3BannerScrollView() : UIScrollView()
        scroll.isScrollEnabled = false
        frameView = PopupV3FrameView(design: design, context: context, scrollView: scroll)
        super.init(frame: .zero)
        actions.controller = self
        accessibilityIdentifier = "popupV3.\(popup.id)"
        frameView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(frameView)
        NSLayoutConstraint.activate([
            frameView.topAnchor.constraint(equalTo: topAnchor),
            frameView.leadingAnchor.constraint(equalTo: leadingAnchor),
            frameView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Размеры рамки под ширину группы.
    var geometry: PopupV3Geometry {
        PopupV3Geometry(layout: .inline, placement: .slot, style: design.frame, bounds: CGSize(width: bounds.width, height: screenSize.height), safe: .zero)
    }

    override func layoutSubviews() {
        if bounds.width != appliedWidth {
            appliedWidth = bounds.width
            frameView.apply(geometry)
        }
        super.layoutSubviews()
    }

    // MARK: - PopupV3Container

    var toastHost: UIView? { window }

    func close(sendingEvent: Bool) {
        guard !isClosed else { return }
        isClosed = true
        if sendingEvent { actions.event("close", channel: nil) }
        group?.remove(self)
    }

    /// Баннер — часть экрана: переход по ссылке его не убирает.
    func linkFollowed() {}

    /// И игра его не убирает: он остаётся в группе под игрой.
    func gameOpened() {}

    func relayout() {
        setNeedsLayout()
        group?.pageResized()
    }

    func reveal(_ view: UIView) {}
}
