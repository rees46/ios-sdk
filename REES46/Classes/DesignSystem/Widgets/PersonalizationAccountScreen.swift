import UIKit

/// Покупатель на главной кабинета (`PersonalizationAccountScreen.profile`): имя, строка под ним
/// (например, телефон) и правка. Пустое имя — карточки нет.
public struct PersonalizationAccountProfile {
    public var name: String
    /// Строка под именем; `nil` или пусто — без неё.
    public var details: String?
    /// Нажатие на карандаш; `nil` — без карандаша.
    public var onEdit: (() -> Void)?

    public init(name: String, details: String? = nil, onEdit: (() -> Void)? = nil) {
        self.name = name
        self.details = details
        self.onEdit = onEdit
    }
}

/// Карта лояльности на главной кабинета (`PersonalizationAccountScreen.loyalty`). Всё — данные хоста:
/// баланс уже отформатирован («50 550»; пусто — шапка без баланса и подписи), подписи по умолчанию
/// «bonuses» и «LEVEL» (карта печатает их капсом), уровень — поле под лентой (пусто — поля нет),
/// `code` — номер карты штрихкодом, штампы — на ленте. Картинки грузит хост загрузчиками, как у
/// `PersonalizationLoyaltyCard`: логотип, лента, эмблема.
public struct PersonalizationAccountLoyalty {
    public var balance: String
    /// `nil` или пусто — «bonuses».
    public var balanceLabel: String?
    /// `nil` или пусто — поля уровня нет.
    public var level: String?
    /// `nil` или пусто — «LEVEL».
    public var levelLabel: String?
    /// Номер карты для штрихкода; `nil` или пусто — без штрихкода.
    public var code: String?
    public var stamps: Int
    public var stampsTotal: Int
    public var logoLoader: ((UIImageView) -> Void)?
    public var stripeLoader: ((UIImageView) -> Void)?
    public var emblemLoader: ((UIImageView) -> Void)?

    public init(
        balance: String,
        balanceLabel: String? = nil,
        level: String? = nil,
        levelLabel: String? = nil,
        code: String? = nil,
        stamps: Int = 0,
        stampsTotal: Int = 0,
        logoLoader: ((UIImageView) -> Void)? = nil,
        stripeLoader: ((UIImageView) -> Void)? = nil,
        emblemLoader: ((UIImageView) -> Void)? = nil
    ) {
        self.balance = balance
        self.balanceLabel = balanceLabel
        self.level = level
        self.levelLabel = levelLabel
        self.code = code
        self.stamps = stamps
        self.stampsTotal = stampsTotal
        self.logoLoader = logoLoader
        self.stripeLoader = stripeLoader
        self.emblemLoader = emblemLoader
    }
}

/// Главная кабинета: карточка покупателя, карта лояльности и меню кабинета — подключаемый экран кита,
/// сосед экранов избранного и подписок.
///
/// Макет: страница PersonalAccount, фрейм «PersonalAccount / Main». Собран из деталей кита:
/// `PersonalizationProfileCard`, `PersonalizationLoyaltyCard` и строки меню `PersonalizationMenuItem`.
/// Заголовка страницы нет — экран стоит под шапкой хоста. Прокручивается всё содержимое; поля 16 со
/// всех сторон, между блоками и пунктами 24. Низ не уходит под нижнюю панель: прокрутка сама
/// отступает от безопасной зоны.
///
/// Данные — только от хоста: имя, телефон и бонусы покупателя API без секрета не отдаёт.
/// - `profile` — карточка (`PersonalizationAccountProfile`); `nil` или пустое имя — карточки нет.
///   Инициалы аватара — первые буквы двух первых слов имени, где есть буквы, заглавные
///   (`initials(of:)`); картинку хост может положить сам в `profileCard.avatar`. Карандаш — только с
///   `onEdit`.
/// - `loyalty` — карта (`PersonalizationAccountLoyalty`); `nil` — карты нет. Сама карта —
///   `loyaltyCard`: её цвета (`cardColor`, `contentColor`) хост настраивает там. Баланс, поле уровня,
///   штампы, штрихкод и загрузчики экран пишет в карту при каждой смене `loyalty`.
///
/// Меню по порядку макета: Orders, Favorites, Messages, Reviews, Subscriptions, Log out. У каждого
/// пункта свой обработчик (`onOrders`, `onFavorites`, `onMessages`, `onReviews`, `onSubscriptions`,
/// `onLogout`); пункт без обработчика не показывается. Бейджи — `ordersBadge`, `favoritesBadge`,
/// `messagesBadge`, `reviewsBadge`, `subscriptionsBadge`: число больше нуля; `nil` и 0 — без бейджа.
/// Навигацию кит не делает: экраны (например, избранного и подписок кита) открывает хост.
///
/// «Log out» — действие, а не переход: без стрелки, и он только зовёт `onLogout`. Кит сам ничего не
/// стирает — сбросить покупателя (например, `deleteUserCredentials()`) и уйти с экрана решает
/// приложение.
///
/// Ни профиля, ни карты, ни одного пункта — пустой экран.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает. Инстанс SDK экрану нужен только для этого: `shopId` или единственный зарегистрированный,
/// резолвится при показе и только при непустом `screenName`; явный — через `attach(_:)`. Без инстанса
/// экран работает и ничего не сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
public final class PersonalizationAccountScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "account"

    public static let defaultOrdersText = "Orders"
    public static let defaultFavoritesText = "Favorites"
    public static let defaultMessagesText = "Messages"
    public static let defaultReviewsText = "Reviews"
    public static let defaultSubscriptionsText = "Subscriptions"
    public static let defaultLogoutText = "Log out"
    /// Подписи карты по умолчанию; карта печатает их капсом.
    public static let defaultBalanceLabelText = "bonuses"
    public static let defaultLevelLabelText = "LEVEL"
    /// Подпись карандаша для VoiceOver по умолчанию.
    public static let defaultEditLabel = "Edit"

    /// Карточка покупателя из `profile`; картинку аватара хост может положить в `avatar`.
    public let profileCard = PersonalizationProfileCard()

    /// Карта лояльности из `loyalty` — для тонкой настройки хостом (цвета).
    public let loyaltyCard = PersonalizationLoyaltyCard()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String?

    /// Инстанс SDK — явный или найденный по `shopId`.
    public private(set) var sdk: PersonalizationSDK?

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationAccountScreen.defaultScreenName {
        didSet {
            if sdk == nil, window != nil, instanceHandle == nil { resolveSDK() }
        }
    }

    // MARK: - Данные хоста

    /// Карточка покупателя; `nil` или пустое имя — её нет.
    public var profile: PersonalizationAccountProfile? {
        didSet { renderProfile() }
    }

    /// Карта лояльности; `nil` — её нет.
    public var loyalty: PersonalizationAccountLoyalty? {
        didSet { renderLoyalty() }
    }

    // MARK: - Пункты меню: без обработчика пункта нет

    public var onOrders: (() -> Void)? {
        didSet { renderMenu() }
    }

    public var onFavorites: (() -> Void)? {
        didSet { renderMenu() }
    }

    public var onMessages: (() -> Void)? {
        didSet { renderMenu() }
    }

    public var onReviews: (() -> Void)? {
        didSet { renderMenu() }
    }

    public var onSubscriptions: (() -> Void)? {
        didSet { renderMenu() }
    }

    /// «Log out»: только этот вызов — кит ничего не стирает.
    public var onLogout: (() -> Void)? {
        didSet { renderMenu() }
    }

    // MARK: - Бейджи: число больше нуля; nil и 0 — без бейджа

    public var ordersBadge: Int? {
        didSet { renderMenu() }
    }

    public var favoritesBadge: Int? {
        didSet { renderMenu() }
    }

    public var messagesBadge: Int? {
        didSet { renderMenu() }
    }

    public var reviewsBadge: Int? {
        didSet { renderMenu() }
    }

    public var subscriptionsBadge: Int? {
        didSet { renderMenu() }
    }

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var ordersText: String? = PersonalizationAccountScreen.defaultOrdersText {
        didSet { ordersText = Self.text(ordersText, or: Self.defaultOrdersText); renderMenu() }
    }

    public var favoritesText: String? = PersonalizationAccountScreen.defaultFavoritesText {
        didSet { favoritesText = Self.text(favoritesText, or: Self.defaultFavoritesText); renderMenu() }
    }

    public var messagesText: String? = PersonalizationAccountScreen.defaultMessagesText {
        didSet { messagesText = Self.text(messagesText, or: Self.defaultMessagesText); renderMenu() }
    }

    public var reviewsText: String? = PersonalizationAccountScreen.defaultReviewsText {
        didSet { reviewsText = Self.text(reviewsText, or: Self.defaultReviewsText); renderMenu() }
    }

    public var subscriptionsText: String? = PersonalizationAccountScreen.defaultSubscriptionsText {
        didSet { subscriptionsText = Self.text(subscriptionsText, or: Self.defaultSubscriptionsText); renderMenu() }
    }

    public var logoutText: String? = PersonalizationAccountScreen.defaultLogoutText {
        didSet { logoutText = Self.text(logoutText, or: Self.defaultLogoutText); renderMenu() }
    }

    /// Подпись карандаша карточки для VoiceOver.
    public var editLabel: String? = PersonalizationAccountScreen.defaultEditLabel {
        didSet {
            editLabel = Self.text(editLabel, or: Self.defaultEditLabel)
            profileCard.editLabel = editLabel
        }
    }

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота
    /// экрана идёт по содержимому, свою прокрутку и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool = true {
        didSet { applyScrolling() }
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void = { sdk, name in sdk.popups.screenOpened(name) }

    /// Показы: вход в окно, посреди перехода — по его завершении.
    let shows = KitScreenShows()

    /// Строки меню по порядку макета.
    private(set) var menuItems: [AccountMenuItem: PersonalizationMenuItem] = [:]

    let scroll = UIScrollView()
    let content = UIStackView()
    /// Высота по содержимому — только без своей прокрутки.
    private var fitsContent: NSLayoutConstraint?

    private var instanceHandle: Cancellable?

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
    }

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        profileCard.editLabel = editLabel

        // Между видимыми блоками и пунктами — 24; скрытые стек пропускает вместе с их зазором.
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = PersonalizationSpacing.xl3  // 24
        content.addArrangedSubview(profileCard)
        content.addArrangedSubview(loyaltyCard)
        for item in AccountMenuItem.allCases {
            let view = PersonalizationMenuItem(icon: item.icon, showArrow: item.showsArrow)
            view.onPress = { [weak self] in self?.handler(of: item)?() }
            menuItems[item] = view
            content.addArrangedSubview(view)
        }

        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        // Без своей прокрутки рамка прокрутки равна содержимому: высоту экрана задаёт оно.
        fitsContent = scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: padding),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -padding),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -padding),
            // Прокрутка только вертикальная: содержимое во всю ширину экрана без полей.
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * padding)
        ])
        applyScrolling()
        renderProfile()
        renderLoyalty()
        renderMenu()
    }

    private func applyScrolling() {
        scroll.isScrollEnabled = isScrollEnabled
        scroll.alwaysBounceVertical = isScrollEnabled
        scroll.scrollsToTop = isScrollEnabled
        // Во вложенном экране безопасную зону обслуживает внешняя прокрутка: свои поля сделали бы
        // высоту экрана зависимой от его места на экране.
        scroll.contentInsetAdjustmentBehavior = isScrollEnabled ? .automatic : .never
        fitsContent?.isActive = !isScrollEnabled
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана. На экране — это новый показ.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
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

    /// Инстанс ищется только для кода экрана: без кода его не ищем. Готовый — сразу, ещё не
    /// зарегистрированный — когда появится. Несколько магазинов без `shopId` — строка в лог, экран
    /// работает и ничего не сообщает.
    private func resolveSDK() {
        guard reportedName != nil else { return }
        do {
            attach(try Rees46.instance(for: shopId))
        } catch Rees46Error.ambiguousShop(let shops) {
            SdkLogger.area(
                .ui, .warning,
                "Account screen: several shops are registered (\(shops.joined(separator: ", "))), pass shopId; the screen reports no screen code"
            )
        } catch {
            instanceHandle = Rees46.awaitInstance(for: shopId) { [weak self] resolved in
                MainThread.run { self?.attach(resolved) }
            }
        }
    }

    /// Экран показан с известным инстансом: код экрана попапам v3.
    private func shown() {
        guard let sdk, let name = reportedName else { return }
        reportScreen(sdk, name)
    }

    private var reportedName: String? {
        let name = (screenName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    // MARK: - Раскладка

    private func renderProfile() {
        let name = (profile?.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let profile, !name.isEmpty else {
            profileCard.onEdit = nil
            profileCard.isHidden = true
            return
        }
        profileCard.name = name
        profileCard.details = (profile.details ?? "").isEmpty ? nil : profile.details
        profileCard.avatar.initials = Self.initials(of: name)
        profileCard.onEdit = profile.onEdit
        profileCard.isHidden = false
    }

    private func renderLoyalty() {
        guard let loyalty else {
            loyaltyCard.isHidden = true
            return
        }
        let balance = loyalty.balance.isEmpty ? nil : loyalty.balance
        loyaltyCard.balanceValue = balance
        loyaltyCard.balanceLabel = balance == nil ? nil : Self.text(loyalty.balanceLabel, or: Self.defaultBalanceLabelText)
        if let level = loyalty.level, !level.isEmpty {
            loyaltyCard.fields = [.init(label: Self.text(loyalty.levelLabel, or: Self.defaultLevelLabelText), value: level)]
        } else {
            loyaltyCard.fields = []
        }
        loyaltyCard.stampsTotal = loyalty.stampsTotal
        loyaltyCard.stamps = loyalty.stamps
        loyaltyCard.code = (loyalty.code ?? "").isEmpty ? nil : loyalty.code
        loyaltyCard.logoLoader = loyalty.logoLoader
        loyaltyCard.stripeLoader = loyalty.stripeLoader
        loyaltyCard.emblemLoader = loyalty.emblemLoader
        loyaltyCard.isHidden = false
    }

    private func renderMenu() {
        for (item, view) in menuItems {
            view.text = text(of: item)
            view.badge = badge(of: item).flatMap { $0 > 0 ? String($0) : nil }
            view.isHidden = handler(of: item) == nil
        }
    }

    func handler(of item: AccountMenuItem) -> (() -> Void)? {
        switch item {
        case .orders: return onOrders
        case .favorites: return onFavorites
        case .messages: return onMessages
        case .reviews: return onReviews
        case .subscriptions: return onSubscriptions
        case .logout: return onLogout
        }
    }

    private func badge(of item: AccountMenuItem) -> Int? {
        switch item {
        case .orders: return ordersBadge
        case .favorites: return favoritesBadge
        case .messages: return messagesBadge
        case .reviews: return reviewsBadge
        case .subscriptions: return subscriptionsBadge
        case .logout: return nil
        }
    }

    private func text(of item: AccountMenuItem) -> String? {
        switch item {
        case .orders: return ordersText
        case .favorites: return favoritesText
        case .messages: return messagesText
        case .reviews: return reviewsText
        case .subscriptions: return subscriptionsText
        case .logout: return logoutText
        }
    }

    // MARK: - Помощники

    /// Инициалы аватара: первые буквы двух первых слов, в которых есть буквы, заглавные («User Name» →
    /// «UN», «oleg» → «O», «+7 Anna (Lee)» → «AL»). Слова без букв пропускаются: у покупателя, вошедшего
    /// по телефону, имя — телефон, и «+7 (999) 123-45-67» даёт пустой аватар, а не «+(». Буква — целый
    /// символ (графема), не половина суррогатной пары. Пусто — пустая строка.
    public static func initials(of name: String?) -> String {
        (name ?? "")
            .split(whereSeparator: { $0.isWhitespace })
            .compactMap { word in word.first(where: \.isLetter).map { String($0).uppercased() } }
            .prefix(2)
            .joined()
    }

    private static func text(_ value: String?, or fallback: String) -> String {
        guard let value, !value.isEmpty else { return fallback }
        return value
    }
}

/// Пункт меню главной кабинета: иконка кита и стрелка; «Log out» — действие, без стрелки.
enum AccountMenuItem: CaseIterable {
    case orders, favorites, messages, reviews, subscriptions, logout

    var icon: UIImage? {
        switch self {
        case .orders: return PersonalizationIcons.bags
        case .favorites: return PersonalizationIcons.heart
        case .messages: return PersonalizationIcons.messageCenter
        case .reviews: return PersonalizationIcons.star
        case .subscriptions: return PersonalizationIcons.envelope
        case .logout: return PersonalizationIcons.logOut
        }
    }

    var showsArrow: Bool {
        self != .logout
    }
}
