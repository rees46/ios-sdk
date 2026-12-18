import UIKit

/// Заказы личного кабинета: заголовок страницы, вкладки «Current» / «Finished» и карточки заказов —
/// подключаемый экран кита, сосед экранов избранного, подписок и главной кабинета. Детали заказа —
/// `PersonalizationOrderScreen`.
///
/// Макет: страница PersonalAccount, фреймы «PersonalAccount / Orders / Current», «… / Finished» и
/// «… / No orders». Собран из деталей кита: `PersonalizationPageTitle`, `PersonalizationButtonGroup`
/// (secondary MD с подписями, во всю ширину), `PersonalizationOrderCard`, `PersonalizationState`,
/// `PersonalizationLoader` и `PersonalizationEmptyState` (ошибка с «Retry»). Заголовок — первая строка
/// прокрутки; под ним поля 16 и шаг 16.
///
/// Данные — только от хоста: история заказов (`orders/by_user`) требует секрет магазина, а кит его не
/// хранит и не шлёт. Заказы отдаёт `loader` хоста — на **каждый** показ (статусы меняются):
/// - первая загрузка — лоадер по центру; ошибка — состояние ошибки с «Retry» и `onError`; пока
///   загрузчика нет, ничего не загружено — тоже лоадер;
/// - повторная — список остаётся на экране, пока она идёт; её сбой список не прячет: только `onError`.
///   Повторной загрузка становится только после ответа загрузчика хоста.
/// Строки (статус словами, «Courier», цены) хост форматирует сам — кит их не переводит.
///
/// Вкладки раскладывают заказы по `finished`, порядок — как отдал хост. Вкладка по умолчанию — Current;
/// нет текущих, а завершённые есть — Finished. Выбранную пользователем вкладку экран помнит и при
/// следующих загрузках. Пустая вкладка (в другой заказы есть) — короткий текст по центру области
/// списка, LG/Default Text/Hint, без иконки и кнопки (`noCurrentText`, `noFinishedText`). Заказов нет
/// совсем — без вкладок, состояние кита: иконка
/// `bags`, `emptyText` и кнопка `startShoppingText` — только с `onStartShopping`.
///
/// Карточка: полоса статуса, `statusText`, `delivery`, лента товаров с бейджем количества
/// (`quantityText`) и ценой; кнопка `actionText` заказа — только с `onOrderAction`. Нажатия: карточка —
/// `onOrderClick`, товар — `onProductClick`; без обработчика не нажимаются. Картинки товаров —
/// `imageLoader` хоста, без него встроенный загрузчик.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает. Инстанс SDK экрану нужен только для этого: `shopId` или единственный зарегистрированный,
/// резолвится при показе и только при непустом `screenName`; явный — через `attach(_:)`. Без инстанса
/// экран работает и ничего не сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
public final class PersonalizationOrdersScreen: UIView {

    /// Вкладка списка.
    public enum Tab {
        case current, finished
    }

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "orders"

    public static let defaultTitleText = "Orders"
    public static let defaultCurrentText = "Current"
    public static let defaultFinishedText = "Finished"
    public static let defaultNoCurrentText = "No current orders"
    public static let defaultNoFinishedText = "No finished orders"
    public static let defaultEmptyText = "You haven't ordered anything yet."
    public static let defaultStartShoppingText = "Place an order"
    public static let defaultErrorText = "Could not load the orders."
    public static let defaultRetryText = "Retry"

    /// Бейдж количества по умолчанию: «1 pc», «2 pcs»; ноль и меньше — без бейджа.
    public static func defaultQuantityText(_ quantity: Int) -> String? {
        OrderScreenParts.quantityText(quantity)
    }

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка прокрутки.
    public let title = PersonalizationPageTitle()

    /// Заказов нет совсем: иконка `bags`, текст и кнопка «к покупкам».
    public let emptyState = PersonalizationState(icon: PersonalizationIcons.bags)

    /// Первая загрузка не удалась: текст и «Retry».
    public let errorState = PersonalizationEmptyState()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String?

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public private(set) var sdk: PersonalizationSDK?

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationOrdersScreen.defaultScreenName {
        didSet {
            if sdk == nil, window != nil, !shows.isPending, instanceHandle == nil { resolveSDK() }
        }
    }

    // MARK: - Данные хоста

    /// Заказы покупателя — загрузчик хоста, на каждый показ. Задан на показанном экране, где ещё ничего
    /// не загружено и загрузка не идёт, — загрузка сразу; иначе новый загрузчик ждёт следующего показа,
    /// а список остаётся. `nil` — экран ничего не грузит: на нём лоадер, пока загрузчика нет.
    public var loader: (() async throws -> [PersonalizationOrder])? {
        didSet {
            if loader != nil, window != nil, !shows.isPending, orders == nil, !isLoading { load() }
            render()
        }
    }

    /// Последний загруженный список; `nil` — ещё не загружен.
    public private(set) var orders: [PersonalizationOrder]?

    /// Открытая вкладка.
    public private(set) var selectedTab: Tab = .current

    /// Идёт ли загрузка — первая или повторная.
    public private(set) var isLoading = false

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var titleText: String? = PersonalizationOrdersScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    public var currentText: String? = PersonalizationOrdersScreen.defaultCurrentText {
        didSet { currentText = OrderScreenParts.text(currentText, or: Self.defaultCurrentText); applyTabs() }
    }

    public var finishedText: String? = PersonalizationOrdersScreen.defaultFinishedText {
        didSet { finishedText = OrderScreenParts.text(finishedText, or: Self.defaultFinishedText); applyTabs() }
    }

    /// Пустая вкладка Current.
    public var noCurrentText: String? = PersonalizationOrdersScreen.defaultNoCurrentText {
        didSet { noCurrentText = OrderScreenParts.text(noCurrentText, or: Self.defaultNoCurrentText); render() }
    }

    /// Пустая вкладка Finished.
    public var noFinishedText: String? = PersonalizationOrdersScreen.defaultNoFinishedText {
        didSet { noFinishedText = OrderScreenParts.text(noFinishedText, or: Self.defaultNoFinishedText); render() }
    }

    /// Заказов нет совсем.
    public var emptyText: String? = PersonalizationOrdersScreen.defaultEmptyText {
        didSet { emptyText = OrderScreenParts.text(emptyText, or: Self.defaultEmptyText); applyTexts() }
    }

    /// Кнопка состояния «нет заказов»; есть, только когда задан `onStartShopping`.
    public var startShoppingText: String? = PersonalizationOrdersScreen.defaultStartShoppingText {
        didSet { startShoppingText = OrderScreenParts.text(startShoppingText, or: Self.defaultStartShoppingText); applyTexts() }
    }

    /// Текст ошибки первой загрузки.
    public var errorText: String? = PersonalizationOrdersScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText); applyTexts() }
    }

    /// Кнопка повтора загрузки.
    public var retryText: String? = PersonalizationOrdersScreen.defaultRetryText {
        didSet { retryText = OrderScreenParts.text(retryText, or: Self.defaultRetryText); applyTexts() }
    }

    /// Бейдж количества товара; `nil` — без бейджа. По умолчанию «1 pc», «2 pcs».
    public var quantityText: (Int) -> String? = PersonalizationOrdersScreen.defaultQuantityText {
        didSet { cardsVersion += 1; render() }
    }

    /// Загрузчик картинок товаров; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { cardsVersion += 1; render() }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Нажатие на карточку; `nil` — карточки не нажимаются.
    public var onOrderClick: ((PersonalizationOrder) -> Void)? {
        didSet { if (oldValue == nil) != (onOrderClick == nil) { render() } }
    }

    /// Нажатие на товар карточки; `nil` — товары нажимаются вместе с карточкой.
    public var onProductClick: ((PersonalizationOrder, PersonalizationOrderItem) -> Void)? {
        didSet { if (oldValue == nil) != (onProductClick == nil) { render() } }
    }

    /// Кнопка карточки (`actionText` заказа, например «Rate products»); `nil` — карточки без кнопки.
    public var onOrderAction: ((PersonalizationOrder) -> Void)? {
        didSet { if (oldValue == nil) != (onOrderAction == nil) { render() } }
    }

    /// Кнопка состояния «нет заказов»; `nil` — без кнопки.
    public var onStartShopping: (() -> Void)? {
        didSet { applyTexts() }
    }

    /// Загрузка не удалась: первая — на экране состояние ошибки, повторная — список остаётся.
    public var onError: ((Error) -> Void)?

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота
    /// экрана идёт по содержимому, свою прокрутку и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool = true {
        didSet { applyScrolling(); render() }
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void = { sdk, name in sdk.popups.screenOpened(name) }

    /// Показы: вход в окно, посреди перехода — по его завершении.
    let shows = KitScreenShows()

    enum Phase {
        /// Не загружали.
        case idle
        /// Первая загрузка или повтор после ошибки: списка нет.
        case loading
        case content
        case error
    }

    private(set) var phase: Phase = .idle

    let scroll = UIScrollView()
    /// Содержимое прокрутки: заголовок и под ним список или одно из состояний.
    let page = UIView()
    let tabs = PersonalizationButtonGroup(size: .md, view: .secondary)
    /// Карточки открытой вкладки.
    private(set) var cards: [PersonalizationOrderCard] = []
    /// Пустая вкладка.
    let tabEmpty = OrdersTabEmpty()
    let spinner = PersonalizationLoader()
    let loaderRow = UIView()
    /// Вкладки, карточки и пустая вкладка; поля 16, шаг 16.
    let listBox = UIStackView()
    /// Лоадер, ошибка или «нет заказов» — во всю оставшуюся высоту.
    let stateArea = UIStackView()
    private let cardsStack = UIStackView()
    private let titleRow = UIView()

    private var listBottom: NSLayoutConstraint?
    private var stateBottom: NSLayoutConstraint?
    /// Страница не ниже видимой высоты: состояния — по центру экрана.
    private var fillsHeight: NSLayoutConstraint?
    /// Высота по содержимому — только без своей прокрутки.
    private var fitsContent: NSLayoutConstraint?

    /// Пользователь сам выбрал вкладку: загрузки её не меняют.
    private var tabChosen = false
    private var shownCards: CardsKey?
    private var cardsVersion = 0
    private var requestSeq = 0
    /// `_Concurrency.Task`: у модуля есть свой `Task` (загрузчик картинок сторис).
    private var loadTask: _Concurrency.Task<Void, Never>?
    private var instanceHandle: Cancellable?

    /// От чего зависят карточки на экране.
    private struct CardsKey: Equatable {
        let orders: [PersonalizationOrder]
        let tappable: Bool
        let productsTappable: Bool
        let withAction: Bool
        let version: Int
    }

    public init(shopId: String? = nil) {
        self.shopId = shopId
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        instanceHandle?.cancel()
        loadTask?.cancel()
    }

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }
        title.translatesAutoresizingMaskIntoConstraints = false
        titleRow.addSubview(title)

        tabs.fillsWidth = true
        tabs.onSelected = { [weak self] index in self?.tabTapped(index) }

        cardsStack.axis = .vertical
        cardsStack.alignment = .fill
        cardsStack.spacing = PersonalizationSpacing.xl  // 16

        listBox.axis = .vertical
        listBox.alignment = .fill
        listBox.spacing = PersonalizationSpacing.xl  // 16
        listBox.isLayoutMarginsRelativeArrangement = true
        listBox.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        [tabs, cardsStack, tabEmpty].forEach(listBox.addArrangedSubview)
        // Пустая вкладка без растяжения — своей наименьшей высоты; растянутая держит текст по центру.
        let tabEmptyHug = tabEmpty.heightAnchor.constraint(equalToConstant: 0)
        tabEmptyHug.priority = UILayoutPriority(1)
        tabEmptyHug.isActive = true

        // Лоадер по центру своей строки; без растяжения строка — 24 над и под ним.
        spinner.translatesAutoresizingMaskIntoConstraints = false
        loaderRow.addSubview(spinner)
        let loaderHug = spinner.topAnchor.constraint(equalTo: loaderRow.topAnchor, constant: PersonalizationSpacing.xl3)
        loaderHug.priority = UILayoutPriority(1)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: loaderRow.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: loaderRow.centerYAnchor),
            spinner.topAnchor.constraint(greaterThanOrEqualTo: loaderRow.topAnchor, constant: PersonalizationSpacing.xl3),
            loaderHug
        ])

        errorState.onAction = { [weak self] in self?.load() }
        emptyState.onAction = { [weak self] in self?.onStartShopping?() }

        stateArea.axis = .vertical
        stateArea.alignment = .fill
        [loaderRow, errorState, emptyState].forEach(stateArea.addArrangedSubview)
        // Без растяжения — своя наименьшая высота у видимого состояния.
        let stateHug = stateArea.heightAnchor.constraint(equalToConstant: 0)
        stateHug.priority = UILayoutPriority(1)
        stateHug.isActive = true

        for view in [titleRow, listBox, stateArea] {
            view.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(view)
        }
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(page)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        listBottom = listBox.bottomAnchor.constraint(equalTo: page.bottomAnchor)
        stateBottom = stateArea.bottomAnchor.constraint(equalTo: page.bottomAnchor)
        fillsHeight = page.heightAnchor.constraint(greaterThanOrEqualTo: scroll.safeAreaLayoutGuide.heightAnchor)
        // Без своей прокрутки рамка прокрутки равна содержимому: высоту экрана задаёт оно.
        fitsContent = scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            page.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            page.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            // Прокрутка только вертикальная: страница во всю ширину экрана.
            page.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),

            titleRow.topAnchor.constraint(equalTo: page.topAnchor),
            titleRow.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            titleRow.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            title.topAnchor.constraint(equalTo: titleRow.topAnchor),
            title.bottomAnchor.constraint(equalTo: titleRow.bottomAnchor),
            title.leadingAnchor.constraint(equalTo: titleRow.leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: titleRow.trailingAnchor, constant: -padding),

            listBox.topAnchor.constraint(equalTo: titleRow.bottomAnchor),
            listBox.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            listBox.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            stateArea.topAnchor.constraint(equalTo: titleRow.bottomAnchor),
            stateArea.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            stateArea.trailingAnchor.constraint(equalTo: page.trailingAnchor)
        ])
        applyTexts()
        applyTabs()
        applyScrolling()
        render()
    }

    private func applyScrolling() {
        scroll.isScrollEnabled = isScrollEnabled
        scroll.alwaysBounceVertical = isScrollEnabled
        scroll.scrollsToTop = isScrollEnabled
        // Во вложенном экране безопасную зону обслуживает внешняя прокрутка.
        scroll.contentInsetAdjustmentBehavior = isScrollEnabled ? .automatic : .never
        fitsContent?.isActive = !isScrollEnabled
    }

    private func applyTexts() {
        title.text = titleText
        emptyState.message = emptyText
        emptyState.actionText = onStartShopping == nil ? nil : startShoppingText
        errorState.message = errorText
        errorState.actionText = retryText
    }

    private func applyTabs() {
        tabs.items = [.init(text: currentText ?? Self.defaultCurrentText), .init(text: finishedText ?? Self.defaultFinishedText)]
        tabs.selectedIndex = selectedTab == .current ? 0 : 1
    }

    /// Состояние на экран: лоадер, ошибка, «нет заказов» или вкладки с карточками.
    private func render() {
        let list = phase == .content ? (orders ?? []) : []
        let hasList = !list.isEmpty
        // Ничего не загружено: лоадер, даже пока загрузчика нет, — не «заказов нет».
        let waiting = phase == .loading || phase == .idle

        loaderRow.isHidden = !waiting
        if waiting { spinner.startAnimating() } else { spinner.stopAnimating() }
        errorState.isHidden = phase != .error
        emptyState.isHidden = !(phase == .content && list.isEmpty)
        stateArea.isHidden = hasList || (loaderRow.isHidden && errorState.isHidden && emptyState.isHidden)
        listBox.isHidden = !hasList

        tabs.selectedIndex = selectedTab == .current ? 0 : 1
        let shown = list.filter { $0.finished == (selectedTab == .finished) }
        renderCards(shown)
        cardsStack.isHidden = shown.isEmpty
        tabEmpty.message = selectedTab == .current ? noCurrentText : noFinishedText
        tabEmpty.isHidden = !hasList || !shown.isEmpty

        listBottom?.isActive = false
        stateBottom?.isActive = false
        (hasList ? listBottom : stateBottom)?.isActive = true
        // Растягивается только то, что держит текст по центру: состояние или пустая вкладка.
        fillsHeight?.isActive = isScrollEnabled && (!hasList || shown.isEmpty)
    }

    /// Карточки открытой вкладки; тот же список с теми же обработчиками не перерисовывается —
    /// картинки не грузятся заново.
    private func renderCards(_ shown: [PersonalizationOrder]) {
        let key = CardsKey(
            orders: shown,
            tappable: onOrderClick != nil,
            productsTappable: onProductClick != nil,
            withAction: onOrderAction != nil,
            version: cardsVersion
        )
        guard key != shownCards else { return }
        shownCards = key
        cards.forEach { $0.removeFromSuperview() }
        cards = shown.map(makeCard)
        cards.forEach(cardsStack.addArrangedSubview)
    }

    private func makeCard(_ order: PersonalizationOrder) -> PersonalizationOrderCard {
        let card = PersonalizationOrderCard()
        card.status = order.status
        card.title = order.statusText
        card.delivery = order.delivery
        let hostLoader = imageLoader
        card.imageLoader = { imageView, url in OrderScreenParts.loadImage(imageView, url: url, with: hostLoader) }
        card.products = order.items.map {
            .init(image: OrderScreenParts.image(of: $0), quantityText: quantityText($0.quantity), price: $0.price)
        }
        if onOrderAction != nil {
            card.actionText = order.actionText
            card.onAction = { [weak self] in self?.onOrderAction?(order) }
        }
        if onOrderClick != nil {
            card.onTap = { [weak self] in self?.onOrderClick?(order) }
        }
        if onProductClick != nil {
            card.onProductTap = { [weak self] index in
                guard order.items.indices.contains(index) else { return }
                self?.onProductClick?(order, order.items[index])
            }
        }
        return card
    }

    private func tabTapped(_ index: Int) {
        tabChosen = true
        selectedTab = index == 1 ? .finished : .current
        render()
    }

    // MARK: - Загрузка

    /// Загрузчик хоста: без списка — лоадер, со списком — список остаётся. Ответ прошлой загрузки,
    /// пришедший после начала новой, не нужен.
    private func load() {
        guard let loader else { return }
        loadTask?.cancel()
        requestSeq += 1
        let seq = requestSeq
        isLoading = true
        if phase != .content { phase = .loading }
        render()
        loadTask = _Concurrency.Task { @MainActor [weak self] in
            let result: Result<[PersonalizationOrder], Error>
            do {
                result = .success(try await loader())
            } catch {
                result = .failure(error)
            }
            self?.loaded(result, seq: seq)
        }
    }

    private func loaded(_ result: Result<[PersonalizationOrder], Error>, seq: Int) {
        guard seq == requestSeq else { return }
        isLoading = false
        loadTask = nil
        switch result {
        case .success(let list):
            orders = list
            phase = .content
            if !tabChosen {
                let current = list.contains { !$0.finished }
                let finished = list.contains { $0.finished }
                selectedTab = !current && finished ? .finished : .current
            }
        case .failure(let error):
            let kept = phase == .content
            SdkLogger.area(
                .ui, .warning,
                "Orders screen: the host's loader failed (\(OrderScreenParts.logKind(of: error)))\(kept ? ", the list stays" : "")",
                shopId: sdk?.shopId ?? shopId
            )
            if !kept { phase = .error }
            onError?(error)
        }
        render()
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана. На экране — сообщает код
    /// экрана, но не грузит заново.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        // Показ, ждущий конца перехода, сам застанет инстанс.
        if window != nil, !shows.isPending { report() }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            shows.left()
            instanceHandle?.cancel()
            instanceHandle = nil
            return
        }
        shows.entered(self) { [weak self] in self?.shown() }
    }

    /// Показ: загрузка заново и код экрана — с инстансом сразу, без него — когда найдётся.
    private func shown() {
        load()
        if sdk != nil {
            report()
        } else if instanceHandle == nil {
            resolveSDK()
        }
    }

    /// Инстанс ищется только для кода экрана: без кода его не ищем. Готовый — сразу, ещё не
    /// зарегистрированный — когда появится. Несколько магазинов без `shopId` — строка в лог, экран
    /// работает и ничего не сообщает.
    private func resolveSDK() {
        guard OrderScreenParts.reported(screenName) != nil else { return }
        do {
            attach(try Rees46.instance(for: shopId))
        } catch Rees46Error.ambiguousShop(let shops) {
            SdkLogger.area(
                .ui, .warning,
                "Orders screen: several shops are registered (\(shops.joined(separator: ", "))), pass shopId; the screen reports no screen code"
            )
        } catch {
            instanceHandle = Rees46.awaitInstance(for: shopId) { [weak self] resolved in
                MainThread.run { self?.attach(resolved) }
            }
        }
    }

    private func report() {
        guard let sdk, let name = OrderScreenParts.reported(screenName) else { return }
        reportScreen(sdk, name)
    }
}

/// Пустая вкладка экрана заказов: короткий текст по центру области списка — LG/Default Text/Hint, без
/// иконки и кнопки. Не растянутая — поля 24 над текстом и под ним.
final class OrdersTabEmpty: UIView {

    let label = UILabel()

    var message: String? {
        didSet {
            label.attributedText = message.map {
                PersonalizationTypography.lgDefault.attributed($0, color: PersonalizationColor.textHint, alignment: .center)
            }
        }
    }

    init() {
        super.init(frame: .zero)
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        let padding = PersonalizationSpacing.xl3  // 24
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: padding),
            label.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -padding)
        ])
    }

    required init?(coder: NSCoder) { nil }
}
