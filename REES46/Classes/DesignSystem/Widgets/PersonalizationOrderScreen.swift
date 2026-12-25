import UIKit

/// Детали заказа: заголовок «Order #345», шапка статуса, лента товаров, итоги и закреплённая снизу
/// панель кнопок — подключаемый экран кита, пара экрана заказов `PersonalizationOrdersScreen`.
///
/// Макет: страница PersonalAccount, фреймы «PersonalAccount / Orders / Order details» — завершённый
/// (686:7267) и текущий (686:7568). Собран из деталей кита: `PersonalizationPageTitle`, шапка как у
/// карточки заказа без рамки (полоса 4 цвета статуса, `statusText` 20/28, `delivery` 16/20 Text/Hint),
/// `PersonalizationOrderProduct` (лента с шагом 4 уходит под правый край), `PersonalizationOrderTotalsView`
/// и кнопки secondary MD с иконкой. Заголовок — первая строка прокрутки; под ним поля 16 и шаг 16.
///
/// Данные — готовый `order` хоста (тот, что пришёл в списке), без загрузки. `nil` — пустой экран.
/// Заголовок — `titleFormat` («Order #%@») с `number` заказа, без номера — с `id`.
///
/// Кнопки поровну во всю ширину панели, поля 16, шаг 16: «Repeat» (`arrow-rotate-cw`) — `onRepeat`,
/// «Return» (`arrow-to-top-bar`) — `onReturn`, «Cancel» (`cross-large`) — `onCancel`. Кнопка есть, только
/// когда задан её обработчик: что можно сделать с заказом, решает хост. Нет ни одной — нет панели.
/// Содержимое прокручивается и не уходит ни под панель, ни под безопасную зону.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает. Инстанс SDK экрану нужен только для этого: `shopId` или единственный зарегистрированный,
/// резолвится при показе и только при непустом `screenName`; явный — через `attach(_:)`. Без инстанса
/// экран работает и ничего не сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
public final class PersonalizationOrderScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "order"

    /// Заголовок по умолчанию; `%@` (или `%s`) — номер заказа.
    public static let defaultTitleFormat = "Order #%@"
    public static let defaultRepeatText = "Repeat"
    public static let defaultReturnText = "Return"
    public static let defaultCancelText = "Cancel"

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка прокрутки.
    public let title = PersonalizationPageTitle()

    /// Итоги заказа (`order.totals`).
    public let totalsView = PersonalizationOrderTotalsView()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String?

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public private(set) var sdk: PersonalizationSDK?

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationOrderScreen.defaultScreenName {
        didSet {
            if sdk == nil, window != nil, !shows.isPending, instanceHandle == nil { resolveSDK() }
        }
    }

    /// Заказ на экране; `nil` — пустой экран.
    public var order: PersonalizationOrder? {
        didSet { render() }
    }

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    /// Формат заголовка: `%@` (или `%s`) заменяется номером заказа; без них — как есть.
    public var titleFormat: String? = PersonalizationOrderScreen.defaultTitleFormat {
        didSet { titleFormat = OrderScreenParts.text(titleFormat, or: Self.defaultTitleFormat); applyTitle() }
    }

    public var repeatText: String? = PersonalizationOrderScreen.defaultRepeatText {
        didSet { repeatText = OrderScreenParts.text(repeatText, or: Self.defaultRepeatText); applyButtons() }
    }

    public var returnText: String? = PersonalizationOrderScreen.defaultReturnText {
        didSet { returnText = OrderScreenParts.text(returnText, or: Self.defaultReturnText); applyButtons() }
    }

    public var cancelText: String? = PersonalizationOrderScreen.defaultCancelText {
        didSet { cancelText = OrderScreenParts.text(cancelText, or: Self.defaultCancelText); applyButtons() }
    }

    /// Бейдж количества товара; `nil` — без бейджа. По умолчанию «1 pc», «2 pcs».
    public var quantityText: (Int) -> String? = PersonalizationOrdersScreen.defaultQuantityText {
        didSet { renderProducts() }
    }

    /// Загрузчик картинок товаров; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { renderProducts() }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Нажатие на товар; `nil` — товары не нажимаются.
    public var onProductClick: ((PersonalizationOrder, PersonalizationOrderItem) -> Void)? {
        didSet { applyProductTaps() }
    }

    /// «Repeat»; `nil` — без кнопки.
    public var onRepeat: ((PersonalizationOrder) -> Void)? {
        didSet { applyButtons() }
    }

    /// «Return»; `nil` — без кнопки.
    public var onReturn: ((PersonalizationOrder) -> Void)? {
        didSet { applyButtons() }
    }

    /// «Cancel»; `nil` — без кнопки.
    public var onCancel: ((PersonalizationOrder) -> Void)? {
        didSet { applyButtons() }
    }

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота
    /// экрана идёт по содержимому и панели, свою прокрутку и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool = true {
        didSet { applyScrolling() }
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void = { sdk, name in sdk.popups.screenOpened(name) }

    /// Показы: вход в окно, посреди перехода — по его завершении.
    let shows = KitScreenShows()

    let scroll = UIScrollView()
    let heading = OrderStatusHeading()
    let ribbon = OrderProductsRibbon()
    /// Закреплённая снизу панель кнопок.
    let panel = UIView()
    let repeatButton = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowRotateCw)
    let returnButton = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowToTopBar)
    let cancelButton = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.crossLarge)
    /// Шапка, лента и итоги; поля 16 сверху и снизу, шаг 16.
    let body = UIStackView()

    private let page = UIStackView()
    private let buttons = UIStackView()
    private var scrollToPanel: NSLayoutConstraint?
    private var scrollToBottom: NSLayoutConstraint?
    private var buttonsToSafeArea: NSLayoutConstraint?
    private var buttonsToBottom: NSLayoutConstraint?
    /// Высота по содержимому — только без своей прокрутки.
    private var fitsContent: NSLayoutConstraint?
    private var instanceHandle: Cancellable?

    public init(shopId: String? = nil, order: PersonalizationOrder? = nil) {
        self.shopId = shopId
        self.order = order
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

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }

        // Шапка и итоги — с полями 16, лента — от края до края, поля 16 у её содержимого.
        body.axis = .vertical
        body.alignment = .fill
        body.spacing = PersonalizationSpacing.xl  // 16
        body.isLayoutMarginsRelativeArrangement = true
        body.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: 0, bottom: padding, trailing: 0)
        body.addArrangedSubview(Self.inset(heading))
        body.addArrangedSubview(ribbon)
        body.addArrangedSubview(Self.inset(totalsView))

        page.axis = .vertical
        page.alignment = .fill
        page.addArrangedSubview(Self.inset(title))
        page.addArrangedSubview(body)
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(page)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        for (button, action) in [(repeatButton, #selector(repeatTapped)), (returnButton, #selector(returnTapped)), (cancelButton, #selector(cancelTapped))] {
            button.addTarget(self, action: action, for: .touchUpInside)
            buttons.addArrangedSubview(button)
        }
        buttons.axis = .horizontal
        buttons.alignment = .fill
        buttons.distribution = .fillEqually
        buttons.spacing = PersonalizationSpacing.xl  // 16
        buttons.translatesAutoresizingMaskIntoConstraints = false
        panel.backgroundColor = PersonalizationColor.backgroundGeneric
        panel.addSubview(buttons)
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)

        scrollToPanel = scroll.bottomAnchor.constraint(equalTo: panel.topAnchor)
        scrollToBottom = scroll.bottomAnchor.constraint(equalTo: bottomAnchor)
        // Кнопки над безопасной зоной; заливка панели уходит под неё до края экрана.
        buttonsToSafeArea = buttons.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -padding)
        buttonsToBottom = buttons.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -padding)
        fitsContent = scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: scroll.contentLayoutGuide.heightAnchor)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            page.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            page.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            // Прокрутка только вертикальная: страница во всю ширину экрана.
            page.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),

            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
            buttons.topAnchor.constraint(equalTo: panel.topAnchor, constant: padding),
            buttons.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: padding),
            buttons.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -padding)
        ])
        applyScrolling()
        render()
    }

    private static func inset(_ view: UIView) -> UIView {
        let box = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(view)
        let padding = PersonalizationSpacing.xl  // 16
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: box.topAnchor),
            view.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: padding),
            view.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -padding)
        ])
        return box
    }

    private func applyScrolling() {
        scroll.isScrollEnabled = isScrollEnabled
        scroll.alwaysBounceVertical = isScrollEnabled
        scroll.scrollsToTop = isScrollEnabled
        // Во вложенном экране безопасную зону обслуживает внешняя прокрутка.
        scroll.contentInsetAdjustmentBehavior = isScrollEnabled ? .automatic : .never
        fitsContent?.isActive = !isScrollEnabled
        buttonsToSafeArea?.isActive = false
        buttonsToBottom?.isActive = false
        (isScrollEnabled ? buttonsToSafeArea : buttonsToBottom)?.isActive = true
    }

    /// Заказ на экран: заголовок, шапка, лента, итоги и кнопки.
    private func render() {
        applyTitle()
        heading.show(order)
        heading.superview?.isHidden = order == nil
        renderProducts()
        totalsView.totals = order?.totals
        totalsView.superview?.isHidden = order?.totals == nil
        body.isHidden = order == nil
        applyButtons()
    }

    private func applyTitle() {
        title.text = order.map { Self.title(of: $0, format: titleFormat) }
    }

    private func renderProducts() {
        let items = order?.items ?? []
        ribbon.show(items, quantityText: quantityText, imageLoader: imageLoader)
        ribbon.isHidden = items.isEmpty
        applyProductTaps()
    }

    private func applyProductTaps() {
        guard let order, onProductClick != nil else {
            ribbon.onTap = nil
            return
        }
        ribbon.onTap = { [weak self] index in
            guard order.items.indices.contains(index) else { return }
            self?.onProductClick?(order, order.items[index])
        }
    }

    private func applyButtons() {
        repeatButton.text = repeatText
        returnButton.text = returnText
        cancelButton.text = cancelText
        let shown = order != nil
        repeatButton.isHidden = !shown || onRepeat == nil
        returnButton.isHidden = !shown || onReturn == nil
        cancelButton.isHidden = !shown || onCancel == nil
        let hasButtons = !(repeatButton.isHidden && returnButton.isHidden && cancelButton.isHidden)
        panel.isHidden = !hasButtons
        scrollToPanel?.isActive = false
        scrollToBottom?.isActive = false
        (hasButtons ? scrollToPanel : scrollToBottom)?.isActive = true
    }

    @objc private func repeatTapped() {
        if let order { onRepeat?(order) }
    }

    @objc private func returnTapped() {
        if let order { onReturn?(order) }
    }

    @objc private func cancelTapped() {
        if let order { onCancel?(order) }
    }

    /// Заголовок деталей: `%@` или `%s` формата — номер заказа, без номера — `id`. Формат без них —
    /// как есть. Подстановка простая, без `String(format:)`: чужой формат не уронит приложение.
    public static func title(of order: PersonalizationOrder, format: String? = nil) -> String {
        let number = (order.number ?? "").isEmpty ? order.id : (order.number ?? order.id)
        let format = OrderScreenParts.text(format, or: defaultTitleFormat)
        for token in ["%@", "%s"] {
            if let range = format.range(of: token) {
                return format.replacingCharacters(in: range, with: number)
            }
        }
        return format
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана. На экране — это новый показ.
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

    /// Показ: код экрана — с инстансом сразу, без него — когда найдётся.
    private func shown() {
        if sdk != nil {
            report()
        } else if instanceHandle == nil {
            resolveSDK()
        }
    }

    /// Инстанс ищется только для кода экрана: без кода его не ищем. Несколько магазинов без `shopId` —
    /// строка в лог, экран работает и ничего не сообщает.
    private func resolveSDK() {
        guard OrderScreenParts.reported(screenName) != nil else { return }
        do {
            attach(try Rees46.instance(for: shopId))
        } catch Rees46Error.ambiguousShop(let shops) {
            SdkLogger.area(
                .ui, .warning,
                "Order screen: several shops are registered (\(shops.joined(separator: ", "))), pass shopId; the screen reports no screen code"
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
