import UIKit

/// Экран избранного: заголовок страницы, плитка товаров в две колонки с залитыми сердцами и пустое
/// состояние с кнопкой «к покупкам» — подключаемый экран кита, сосед экранов категории и выдачи.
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
/// `onError`, экрана ошибки нет. Без `blockCode` сервер не трогается.
///
/// Пока первый запрос идёт, а на устройстве пусто, — лоадер, а не пустое состояние. Сердце карточки
/// здесь всегда залито; нажатие убирает товар из избранного (`remove_wish`), карточка уходит.
/// Нажатие на товар источник перехода не ставит.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает.
///
/// Инстанс SDK: `shopId` или единственный зарегистрированный; резолвится при показе, явный — через
/// `attach(_:)`.
public final class PersonalizationFavoritesScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "favorites"

    /// Заголовок страницы; «назад» — только с `onBack`.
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

    /// Подпись кнопки на карточке («в корзину»); `nil` — без кнопки.
    public var productActionText: String? {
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

    /// Кнопка карточки (`productActionText`) — например, в корзину.
    public var onProductAction: ((PersonalizationProduct) -> Void)?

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
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)

        // Без своего заголовка: он стоит над лентой. Пустой и ошибочной выдачи у каталога нет —
        // пустое избранное рисует `emptyState`.
        catalog.layout = .grid
        catalog.showRating = true
        catalog.contentInset = UIEdgeInsets(top: padding, left: padding, bottom: padding, right: padding)
        catalog.imageLoader = { [weak self] imageView, product in self?.loadImage(imageView, url: product.imageUrl) }
        catalog.onProductTap = { [weak self] product in self?.onProductTap?(product) }
        catalog.onProductAction = { [weak self] product in self?.onProductAction?(product) }
        catalog.onFavoriteChange = { [weak self] product, favorite in
            // Сердца здесь залиты: нажатие убирает товар.
            self?.favorites?.set(product, favorite: favorite)
        }
        catalog.translatesAutoresizingMaskIntoConstraints = false
        addSubview(catalog)

        emptyState.onAction = { [weak self] in self?.onContinueShopping?() }
        emptyState.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyState)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor),
            title.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -padding),
            catalog.topAnchor.constraint(equalTo: title.bottomAnchor),
            catalog.bottomAnchor.constraint(equalTo: bottomAnchor),
            catalog.leadingAnchor.constraint(equalTo: leadingAnchor),
            catalog.trailingAnchor.constraint(equalTo: trailingAnchor),
            emptyState.topAnchor.constraint(equalTo: title.bottomAnchor),
            emptyState.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor)
        ])
        applyEmpty()
        render()
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId`. На экране — это новый показ.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        bind(PersonalizationFavorites.of(sdk))
        if window != nil { shown() }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            instanceHandle?.cancel()
            instanceHandle = nil
            return
        }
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
        sdk.recommend(blockId: code, extended: true) { [weak self] result in
            MainThread.run {
                guard let self, seq == self.requestSeq else { return }
                self.isLoading = false
                switch result {
                case .success(let response):
                    let products = response.recommended.map { $0.toCardProduct() }
                    if products.isEmpty {
                        SdkLogger.area(.ui, .debug, "favorites block \(code): the answer is empty, the list stays", shopId: sdk.shopId)
                    } else {
                        store.merge(products)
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
        let next = items.map { $0.product.with(actionText: productActionText) }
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
