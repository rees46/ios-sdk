import UIKit

/// Экран избранного: заголовок страницы, плитка товаров в две колонки с залитыми сердцами и пустое
/// состояние с кнопкой «к покупкам» — подключаемый экран кита, сосед экранов категории и выдачи.
/// Как у них, заголовок — первая строка ленты и прокручивается вместе с плиткой; пустое избранное
/// ленты не показывает, и заголовок стоит над пустым состоянием.
///
/// Макет: страница PersonalAccount, фреймы «PersonalAccount / Favorites» и «PersonalAccount /
/// Favorites / No favorites». Собран из деталей кита: `PersonalizationPageTitle`,
/// `PersonalizationCatalog` (плитка, карточки с сердцем, лоадер) и `PersonalizationState`.
///
/// Источник правды — избранное на устройстве (`PersonalizationFavorites.of(sdk)`): экран рисует его
/// сразу при показе и подписан на него, так что сердце, нажатое в другом месте (в корзине),
/// сразу видно здесь. С `blockCode` — кодом блока рекомендаций с алгоритмом «Избранное» —
/// на каждый показ уходит один запрос рекомендаций (`recommend`, как у блока рекомендаций кита),
/// и ответ сливается с устройством: он только дополняет список, но не урезает его (правила — у
/// `PersonalizationFavorites`). Ошибка или пустой ответ список не трогают: строка в лог и
/// `onError`, экрана ошибки нет. Ответ на запрос, ушедший до `deleteUserCredentials()`, — про
/// удалённого покупателя и не сливается. Без `blockCode` сервер не трогается.
///
/// Пока первый запрос идёт, а на устройстве пусто, — лоадер, а не пустое состояние. Сердце карточки
/// здесь всегда залито; нажатие убирает товар из избранного (`remove_wish`), карточка уходит.
/// Нажатие на товар источник перехода не ставит.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
///
/// Инстанс SDK: `shopId` или единственный зарегистрированный; резолвится при показе, явный — через
/// `attach(_:)`.
public final class PersonalizationFavoritesScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "favorites"

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка ленты, а у пустого
    /// избранного — над пустым состоянием.
    public let title = PersonalizationPageTitle()

    /// Плитка товаров с лоадером.
    public let catalog = PersonalizationCatalog()

    /// Пустое состояние: иконка-сердце, текст и кнопка «к покупкам».
    public let emptyState = PersonalizationState(icon: PersonalizationIcons.heart)

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String?

    /// Инстанс SDK — явный или найденный по `shopId`.
    public private(set) var sdk: PersonalizationSDK?

    /// Код блока рекомендаций с алгоритмом «Избранное»; `nil` или пусто — только устройство.
    /// Действует со следующего показа.
    public var blockCode: String?

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationFavoritesScreen.defaultScreenName

    // MARK: - Тексты; локализация за хостом

    public var titleText: String? = "Favorites" {
        didSet { title.text = titleText }
    }

    public var emptyText: String? = "You have not added any products to favorites yet." {
        didSet { applyEmpty() }
    }

    /// Подпись кнопки пустого состояния; кнопка есть, только когда задан `onContinueShopping`.
    public var continueShoppingText: String? = "Continue shopping" {
        didSet { applyEmpty() }
    }

    /// Подпись кнопки на карточке («в корзину»). Кнопка есть, только когда заданы и подпись, и
    /// `onProductAction`; `nil` — без кнопки.
    public var productActionText: String? = "Add to cart" {
        didSet { render() }
    }

    // MARK: - Вид

    /// Рейтинг на карточках — если он есть в снимке товара.
    public var showRating: Bool {
        get { catalog.showRating }
        set { catalog.showRating = newValue }
    }

    public var imageAspect: PersonalizationProductImage.Aspect {
        get { catalog.imageAspect }
        set { catalog.imageAspect = newValue }
    }

    /// Загрузчик картинок; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)?

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    public var onProductTap: ((PersonalizationProduct) -> Void)?

    /// Кнопка карточки (`productActionText`) — например, в корзину; `nil` — карточки без кнопки.
    public var onProductAction: ((PersonalizationProduct) -> Void)? {
        didSet { if (oldValue == nil) != (onProductAction == nil) { render() } }
    }

    /// Кнопка пустого состояния; `nil` — без кнопки.
    public var onContinueShopping: (() -> Void)? {
        didSet { applyEmpty() }
    }

    /// Запрос блока не удался; список остаётся как был.
    public var onError: ((SdkError) -> Void)?

    /// Показанные товары по порядку избранного.
    public private(set) var products: [PersonalizationProduct] = []

    /// Избранное магазина; есть, когда известен инстанс.
    public private(set) var favorites: PersonalizationFavorites?

    /// Идёт ли запрос блока.
    public private(set) var isLoading = false

    /// Сообщить попапам v3 об открытом экране; тесты подставляют свой.
    var reportScreen: (PersonalizationSDK, String) -> Void = { sdk, name in sdk.popups.screenOpened(name) }

    /// Показы: вход в окно, посреди перехода — по его завершении.
    let shows = KitScreenShows()

    /// Страница пустого избранного: заголовок и под ним пустое состояние.
    private let emptyPage = UIView()

    private var instanceHandle: Cancellable?
    private var observation: Cancellable?
    private var requestSeq = 0

    public init(shopId: String? = nil, blockCode: String? = nil) {
        self.shopId = shopId
        self.blockCode = blockCode
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        instanceHandle?.cancel()
        observation?.cancel()
    }

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        title.text = titleText
        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }

        // Как у экранов категории и выдачи: лента во весь экран, поля 16 по бокам и снизу, заголовок
        // — её первая строка. Пустой и ошибочной выдачи у каталога нет — пустое избранное рисует
        // `emptyState`.
        catalog.layout = .grid
        catalog.showRating = true
        catalog.contentInset = UIEdgeInsets(top: 0, left: padding, bottom: padding, right: padding)
        catalog.imageLoader = { [weak self] imageView, product in self?.loadImage(imageView, url: product.imageUrl) }
        catalog.onProductTap = { [weak self] product in self?.onProductTap?(product) }
        catalog.onProductAction = { [weak self] product in self?.onProductAction?(product) }
        catalog.onFavoriteChange = { [weak self] product, favorite in
            // Сердца здесь залиты: нажатие убирает товар.
            self?.favorites?.set(product, favorite: favorite)
        }
        catalog.translatesAutoresizingMaskIntoConstraints = false
        addSubview(catalog)

        emptyPage.isHidden = true
        emptyPage.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyPage)
        emptyState.onAction = { [weak self] in self?.onContinueShopping?() }
        emptyState.translatesAutoresizingMaskIntoConstraints = false
        emptyPage.addSubview(emptyState)
        // Пока заголовок в ленте, пустое состояние держится за верх страницы; над ним заголовок
        // встаёт своим ограничением, обязательным.
        let emptyTop = emptyState.topAnchor.constraint(equalTo: emptyPage.topAnchor)
        emptyTop.priority = .defaultLow

        NSLayoutConstraint.activate([
            catalog.topAnchor.constraint(equalTo: topAnchor),
            catalog.bottomAnchor.constraint(equalTo: bottomAnchor),
            catalog.leadingAnchor.constraint(equalTo: leadingAnchor),
            catalog.trailingAnchor.constraint(equalTo: trailingAnchor),
            emptyPage.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor),
            emptyPage.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            emptyPage.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            emptyPage.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            emptyTop,
            emptyState.bottomAnchor.constraint(equalTo: emptyPage.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: emptyPage.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: emptyPage.trailingAnchor)
        ])
        placeTitle(inFeed: true)
        applyEmpty()
        render()
    }

    /// Заголовок — в ленту (первой строкой, прокручивается с плиткой) или над пустым состоянием.
    private func placeTitle(inFeed: Bool) {
        if inFeed {
            guard catalog.header !== title else { return }
            title.removeFromSuperview()
            catalog.header = title
        } else {
            guard title.superview !== emptyPage else { return }
            catalog.header = nil
            title.removeFromSuperview()
            title.translatesAutoresizingMaskIntoConstraints = false
            emptyPage.addSubview(title)
            let padding = PersonalizationSpacing.xl
            NSLayoutConstraint.activate([
                title.topAnchor.constraint(equalTo: emptyPage.topAnchor),
                title.leadingAnchor.constraint(equalTo: emptyPage.leadingAnchor, constant: padding),
                title.trailingAnchor.constraint(equalTo: emptyPage.trailingAnchor, constant: -padding),
                emptyState.topAnchor.constraint(equalTo: title.bottomAnchor)
            ])
        }
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId`. На экране — это новый показ.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        bind(PersonalizationFavorites.of(sdk))
        // Показ, ждущий конца перехода, сам застанет инстанс.
        if window != nil, !shows.isPending { shown() }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            shows.left()
            instanceHandle?.cancel()
            instanceHandle = nil
            return
        }
        shows.entered(self) { [weak self] in self?.enteredWindow() }
    }

    /// Показ: с инстансом — сразу, без него — когда найдётся.
    private func enteredWindow() {
        if sdk != nil {
            shown()
        } else if instanceHandle == nil {
            resolveSDK()
        }
    }

    /// Инстанс по `shopId`: готовый — сразу, ещё не зарегистрированный — когда появится.
    /// Несколько магазинов без `shopId` — ошибка, а не чужой магазин.
    private func resolveSDK() {
        do {
            attach(try Rees46.instance(for: shopId))
        } catch Rees46Error.ambiguousShop(let shops) {
            let message = "Favorites screen: several shops are registered (\(shops.joined(separator: ", "))), pass shopId"
            SdkLogger.area(.ui, .warning, message)
            onError?(.custom(error: message))
        } catch {
            instanceHandle = Rees46.awaitInstance(for: shopId) { [weak self] resolved in
                MainThread.run { self?.attach(resolved) }
            }
        }
    }

    private func bind(_ store: PersonalizationFavorites) {
        guard store !== favorites else { return }
        observation?.cancel()
        favorites = store
        observation = store.observe { [weak self] _ in self?.render() }
        render()
    }

    /// Экран показан с известным инстансом: код экрана попапам и запрос блока.
    private func shown() {
        guard let sdk else { return }
        if let name = screenName, !name.isEmpty { reportScreen(sdk, name) }
        requestBlock(sdk)
        render()
    }

    private func requestBlock(_ sdk: PersonalizationSDK) {
        requestSeq += 1
        let seq = requestSeq
        let code = (blockCode ?? "").trimmingCharacters(in: .whitespaces)
        guard !code.isEmpty, let store = favorites else {
            isLoading = false
            return
        }
        isLoading = true
        // Стёрли покупателя, пока запрос шёл, — ответ про удалённого и не сливается.
        let generation = store.generation
        sdk.recommend(blockId: code, extended: true) { [weak self] result in
            MainThread.run {
                guard let self, seq == self.requestSeq else { return }
                self.isLoading = false
                switch result {
                case .success(let response):
                    let products = response.recommended.map { $0.toCardProduct() }
                    if products.isEmpty {
                        SdkLogger.area(.ui, .debug, "favorites block \(code): the answer is empty, the list stays", shopId: sdk.shopId)
                    } else if !store.merge(products, unlessWipedSince: generation) {
                        SdkLogger.area(.ui, .debug, "favorites block \(code): the customer was deleted meanwhile, the answer is dropped", shopId: sdk.shopId)
                    }
                case .failure(let error):
                    SdkLogger.area(.ui, .warning, "favorites block \(code) failed: \(error.logKind), the list stays", shopId: sdk.shopId)
                    self.onError?(error)
                }
                self.render()
            }
        }
    }

    // MARK: - Раскладка

    /// Список избранного на экран: товары с залитыми сердцами, лоадер — пока идёт запрос и на
    /// устройстве пусто, пустое состояние — когда пусто и ждать нечего.
    private func render() {
        let items = favorites?.items ?? []
        // Кнопка без обработчика никуда не ведёт: её нет.
        let actionText = onProductAction == nil ? nil : productActionText
        let next = items.map { $0.product.with(actionText: actionText) }
        // Тот же список не перерисовывается: картинки карточек не грузятся заново.
        if !Self.sameCards(next, products) {
            products = next
            catalog.products = next
        }
        catalog.favoriteIds = Set(items.map(\.id))
        let empty = items.isEmpty
        let loads = empty && isLoading
        if catalog.isLoading != loads { catalog.isLoading = loads }
        let showsEmpty = favorites != nil && empty && !isLoading
        placeTitle(inFeed: !showsEmpty)
        emptyPage.isHidden = !showsEmpty
        emptyState.isHidden = !showsEmpty
        catalog.isHidden = showsEmpty
    }

    private static func sameCards(_ lhs: [PersonalizationProduct], _ rhs: [PersonalizationProduct]) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy {
            $0.actionText == $1.actionText && PersonalizationFavorites.sameSnapshot($0, $1)
        }
    }

    private func applyEmpty() {
        emptyState.message = emptyText
        emptyState.actionText = onContinueShopping == nil ? nil : continueShoppingText
    }

    private func loadImage(_ imageView: UIImageView, url: String?) {
        if let loader = imageLoader, let url {
            loader(imageView, url)
        } else {
            SearchImages.shared.load(imageView, url: url)
        }
    }
}
