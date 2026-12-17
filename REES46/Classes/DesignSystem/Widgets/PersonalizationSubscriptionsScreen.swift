import UIKit

/// Экран подписок личного кабинета: какие сообщения покупатель получает — сервисные, рекламные и
/// прочие — по каналам, «отписаться от всех», ссылки на правила и контакты; изменения уходят кнопкой
/// «Save changes». Подключаемый экран кита, сосед экрана избранного.
///
/// Макет: страница PersonalAccount, фреймы «PersonalAccount / Subscriptions» и «PersonalAccount /
/// Subscriptions / Alert». Собран из деталей кита: `PersonalizationPageTitle`, `PersonalizationFieldLabel`
/// и `PersonalizationFieldMessage` (заголовок и описание секции), `PersonalizationToggle`,
/// `PersonalizationLink` (ссылки с иконкой `arrow-out-up-right` и «отписаться от всех»),
/// `PersonalizationButton`, `PersonalizationAlertBar` (предупреждение), `PersonalizationToast`,
/// `PersonalizationLoader` и `PersonalizationEmptyState` (ошибка с повтором). Заголовок — первая
/// строка прокрутки, кнопка сохранения — последняя.
///
/// Данные — API подписок без секрета и без входа, по устройству (`subscriptions/check`): на первом
/// показе, на показе после ошибки и на показе после смены покупателя (`deleteUserCredentials()`:
/// устройство уже не то, для которого загружено; несохранённые изменения теряются) — загрузчик,
/// ошибка — состояние ошибки с «Retry» и `onError`. Устройство,
/// которого сервер ещё не знает (новый покупатель: `400` «Client not found»), ни на что не подписано —
/// это не ошибка: всё выключено, «Save changes» работает как обычно. Переключатели
/// меняют только экран; «Save changes» активна, когда есть отличия от загруженного, и шлёт
/// `subscriptions/manage` только с изменёнными флагами. Успех — показанное становится загруженным и
/// тост `savedText`; ошибка — изменения остаются, `onError` и тост `saveErrorText`. Пока запрос
/// идёт, кнопка в загрузке и второго запроса не шлёт. Ушли с экрана, не сохранив, — изменения
/// теряются.
///
/// Переключатели и флаги API:
/// - Service · Email / SMS / Push notifications — `email_transactional`, `sms_transactional`,
///   `mobile_push_transactional` (в приложении вместо веб-пушей — мобильные);
/// - Promo · Receive mailings — `email_bulk`, `sms_bulk`, `mobile_push_bulk`;
/// - Promo · Messengers — `telegram_bulk`, `whatsapp_bulk`, `max_bulk`;
/// - Other · Triggered messages — `*_chain` email, sms, mobile push, telegram, whatsapp и max (брошенная
///   корзина и напоминания о бонусах по отдельности API не различает).
///
/// Составной переключатель включён, если включён хоть один его флаг; нажатие ставит все его флаги в
/// одно значение. «Unsubscribe from all mailings» — действие (ссылка кита), а не переключатель: выключает на экране
/// рекламные и прочие строки (и все `*_bulk` и `*_chain` всех каналов, веб-пуши и wallet тоже),
/// сервисные не трогает; сохраняется той же кнопкой.
///
/// Предупреждение: пользователь выключил последний включённый сервисный канал (свои сервисные строки
/// хоста считаются) — у нижнего края экрана `alert` «Keep at least one channel…» с крестиком;
/// прокрутка, пока он виден, кончается над ним. Только предупреждение: ничего не блокирует и не
/// откатывает; уходит по крестику или когда сервисный канал снова включён.
///
/// Тосты «Saved» и ошибки сохранения — у верхнего края экрана: внизу они закрыли бы «Save changes»
/// и предупреждение.
///
/// Канал без контакта: сервер отвечает `false` и когда контакта нет, и когда покупатель отписан, —
/// экран их не различает. Email и SMS работают, только если приложение заранее записало контакт в
/// профиль (`profile.set`, `setProfileData`); экран ничего не блокирует.
///
/// Каналов звонков в API нет: их, если нужны, хост добавляет своими строками (`customRows`) — они
/// стоят в своей секции после строк кита, их изменения уходят в `onSaveCustom` вместе с запросом
/// подписок и с этого момента считаются сохранёнными: сбой запроса подписок их хосту второй раз не
/// отдаёт.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
///
/// Инстанс SDK: `shopId` или единственный зарегистрированный; резолвится при показе, явный — через
/// `attach(_:)`. На старом ядре экран шлёт те же запросы, что неймспейс `subscriptions` нового.
public final class PersonalizationSubscriptionsScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "subscriptions"

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка прокрутки.
    public let title = PersonalizationPageTitle()

    /// Кнопка «Save changes» — последняя строка прокрутки.
    public let saveButton = PersonalizationButton(size: .lg, view: .primary)

    /// Предупреждение о последнем сервисном канале: у нижнего края экрана, прокрутка — над ним.
    public let alert = PersonalizationAlertBar()

    /// Ошибка загрузки: текст и «Retry».
    public let errorState = PersonalizationEmptyState()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String?

    /// Инстанс SDK — явный или найденный по `shopId`.
    public private(set) var sdk: PersonalizationSDK?

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationSubscriptionsScreen.defaultScreenName

    // MARK: - Тексты; локализация за хостом

    public var titleText: String? = "Subscriptions" {
        didSet { applyTexts() }
    }

    /// Подзаголовок над секциями; `nil` — без него.
    public var subtitleText: String? = "Choose which messages to receive:" {
        didSet { applyTexts() }
    }

    public var serviceTitleText: String? = "Service notifications" {
        didSet { applyTexts() }
    }

    public var serviceDescriptionText: String? = "About orders, delivery, payment and returns." {
        didSet { applyTexts() }
    }

    public var emailText: String? = "Email" {
        didSet { applyTexts() }
    }

    public var smsText: String? = "SMS" {
        didSet { applyTexts() }
    }

    public var pushText: String? = "Push notifications" {
        didSet { applyTexts() }
    }

    public var promoTitleText: String? = "Promotional mailings" {
        didSet { applyTexts() }
    }

    public var promoDescriptionText: String? = "Sales, discounts, new arrivals. Turning them off does not affect orders and bonuses" {
        didSet { applyTexts() }
    }

    public var mailingsText: String? = "Receive mailings" {
        didSet { applyTexts() }
    }

    public var messengersText: String? = "Messengers (WhatsApp/Telegram)" {
        didSet { applyTexts() }
    }

    public var otherTitleText: String? = "Other messages" {
        didSet { applyTexts() }
    }

    public var triggeredText: String? = "Triggered messages" {
        didSet { applyTexts() }
    }

    public var triggeredDescriptionText: String? = "Abandoned cart, bonus reminders" {
        didSet { applyTexts() }
    }

    public var unsubscribeTitleText: String? = "Unsubscribe" {
        didSet { applyTexts() }
    }

    public var unsubscribeAllText: String? = "Unsubscribe from all mailings" {
        didSet { applyTexts() }
    }

    public var contactsTitleText: String? = "Contacts:" {
        didSet { applyTexts() }
    }

    public var saveText: String? = "Save changes" {
        didSet { render() }
    }

    public var alertText: String? = "Keep at least one channel, or we will not be able to tell you about your delivery" {
        didSet { alert.text = alertText }
    }

    /// Тост после сохранения.
    public var savedText: String? = "Saved"

    /// Тост, когда сохранить не удалось.
    public var saveErrorText: String? = "Could not save the changes. Try again."

    /// Текст ошибки загрузки.
    public var errorText: String? = "Something went wrong. Check your connection and try again." {
        didSet { errorState.message = errorText }
    }

    /// Кнопка повтора загрузки.
    public var retryText: String? = "Retry" {
        didSet { errorState.actionText = retryText }
    }

    // MARK: - Входы

    /// Ссылки под переключателями с иконкой внешней ссылки; пусто — блока нет.
    public var links: [PersonalizationSubscriptionLink] = [] {
        didSet { applyLinks() }
    }

    /// Контакты (например, адрес поддержки) под заголовком `contactsTitleText`; `nil` или пусто —
    /// блока нет.
    public var contacts: String? {
        didSet { applyContacts() }
    }

    /// Свои строки хоста — в своей секции после строк кита. Новый список заменяет значения строк на
    /// экране, несохранённые изменения строк хоста теряются. Повторный `id` — только первая строка.
    public var customRows: [PersonalizationSubscriptionRow] = [] {
        didSet { applyCustomRows() }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки. Несохранённые изменения теряются.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Загрузка или сохранение не удались.
    public var onError: ((SdkError) -> Void)?

    /// Нажатая ссылка; `nil` — ссылку открывает система.
    public var onLinkClick: ((URL) -> Void)?

    /// Нажатые контакты; `nil` — они не нажимаются.
    public var onContactClick: ((String) -> Void)? {
        didSet { applyContacts() }
    }

    /// Изменённые строки хоста (`id` → новое значение) — вместе с запросом подписок по «Save
    /// changes». Сохраняет их хост; для экрана они с этого момента сохранены, как бы ни кончился
    /// запрос подписок.
    public var onSaveCustom: (([String: Bool]) -> Void)?

    // MARK: - Состояние

    /// Идёт ли загрузка подписок (или ещё ждём инстанс).
    public var isLoading: Bool {
        phase == .idle || phase == .loading
    }

    /// Идёт ли сохранение.
    public private(set) var isSaving = false

    /// Есть ли на экране отличия от загруженного.
    public var hasChanges: Bool {
        !flagChanges.isEmpty || !customChanges.isEmpty
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void = { sdk, name in sdk.popups.screenOpened(name) }

    /// Показы: вход в окно, посреди перехода — по его завершении.
    let shows = KitScreenShows()

    /// Источник подписок инстанса.
    var makeSource: (PersonalizationSDK) -> SubscriptionsSource = SubscriptionsSource.of

    /// Тост у верхнего края экрана: не закрывает ни «Save changes», ни предупреждение внизу.
    lazy var showToast: (String) -> Void = { [weak self] text in
        guard let self else { return }
        _ = PersonalizationToast.show(text, in: self.toastHost, position: Self.toastPosition)
    }

    /// Край, у которого стоят тосты экрана.
    static let toastPosition: PersonalizationToast.Position = .top

    /// Открыть ссылку без `onLinkClick`.
    var openURL: (URL) -> Void = { UIApplication.shared.open($0) }

    enum Phase {
        /// Ждём инстанс или первого показа.
        case idle
        case loading
        case content
        case error
    }

    private(set) var phase: Phase = .idle

    /// Устройство, для которого шла последняя загрузка: покупатель сменился — загружено чужое.
    private(set) var loadedDeviceId: String?

    /// Флаги, как их последний раз знал сервер, и как они на экране.
    private(set) var loaded: [SubscriptionFlag: Bool] = [:]
    private(set) var flags: [SubscriptionFlag: Bool] = [:]

    /// Значения строк хоста: заданные или сохранённые и на экране.
    private var customSaved: [String: Bool] = [:]
    private(set) var customValues: [String: Bool] = [:]

    /// Строки на экране.
    private(set) var toggleRows: [SubscriptionToggle: SubscriptionToggleRow] = [:]
    private(set) var customRowViews: [String: SubscriptionToggleRow] = [:]
    /// Строки хоста без повторов `id`.
    private var shownCustomRows: [PersonalizationSubscriptionRow] = []
    private(set) var linkRows: [SubscriptionLinkRow] = []
    let unsubscribeLink = PersonalizationLink()
    let contactsControl = SubscriptionContactControl()

    private var source: SubscriptionsSource?
    private var instanceHandle: Cancellable?
    private var requestSeq = 0

    private let scroll = UIScrollView()
    private let page = UIStackView()
    private let loaderRow = UIView()
    private let loader = PersonalizationLoader()
    private let form = UIStackView()
    private let subtitleLabel = UILabel()
    private let serviceHeader = SubscriptionSectionHeader()
    private let promoHeader = SubscriptionSectionHeader()
    private let otherHeader = SubscriptionSectionHeader()
    private let unsubscribeHeader = SubscriptionSectionHeader()
    private let contactsHeader = SubscriptionSectionHeader()
    private let serviceRows = UIStackView()
    private let promoRows = UIStackView()
    private let otherRows = UIStackView()
    private let unsubscribeSection = UIStackView()
    private let linksSection = UIStackView()
    private let contactsSection = UIStackView()
    private let saveRow = UIView()
    private let saveLoader = PersonalizationLoader()
    /// Под тосты: область прокрутки, касаний не берёт.
    private let toastHost = UIView()
    private var scrollToAlert: NSLayoutConstraint?
    private var scrollToBottom: NSLayoutConstraint?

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

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }

        // Загрузчик — под заголовком, как у плитки избранного.
        loader.translatesAutoresizingMaskIntoConstraints = false
        loaderRow.addSubview(loader)
        NSLayoutConstraint.activate([
            loader.centerXAnchor.constraint(equalTo: loaderRow.centerXAnchor),
            loader.topAnchor.constraint(equalTo: loaderRow.topAnchor, constant: PersonalizationSpacing.xl3),
            loader.bottomAnchor.constraint(equalTo: loaderRow.bottomAnchor, constant: -PersonalizationSpacing.xl3)
        ])
        loader.startAnimating()

        errorState.message = errorText
        errorState.actionText = retryText
        errorState.onAction = { [weak self] in self?.load() }

        setupForm()

        page.axis = .vertical
        page.spacing = PersonalizationSpacing.md  // 8
        [title, loaderRow, errorState, form].forEach(page.addArrangedSubview)
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(page)
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        toastHost.isUserInteractionEnabled = false
        toastHost.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toastHost)

        alert.text = alertText
        alert.isHidden = true
        alert.onClose = { [weak self] in self?.hideAlert() }
        alert.translatesAutoresizingMaskIntoConstraints = false
        addSubview(alert)

        let toAlert = scroll.bottomAnchor.constraint(equalTo: alert.topAnchor)
        let toBottom = scroll.bottomAnchor.constraint(equalTo: bottomAnchor)
        scrollToAlert = toAlert
        scrollToBottom = toBottom
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            toBottom,
            page.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            page.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -padding),
            page.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: padding),
            page.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -padding),
            // Прокрутка только вертикальная: страница во всю ширину экрана без полей.
            page.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * padding),

            toastHost.topAnchor.constraint(equalTo: scroll.topAnchor),
            toastHost.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            toastHost.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            toastHost.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),

            alert.leadingAnchor.constraint(equalTo: leadingAnchor),
            alert.trailingAnchor.constraint(equalTo: trailingAnchor),
            alert.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        applyTexts()
        applyLinks()
        applyContacts()
        render()
    }

    private func setupForm() {
        form.axis = .vertical
        form.spacing = PersonalizationSpacing.xl3  // 24
        form.alignment = .fill

        for stack in [serviceRows, promoRows, otherRows, unsubscribeSection, linksSection, contactsSection] {
            stack.axis = .vertical
            stack.alignment = .fill
        }
        linksSection.spacing = PersonalizationSpacing.sm  // 4
        // Под заголовком секции поле 8 у самого Label.
        unsubscribeSection.alignment = .leading

        for toggle in SubscriptionToggle.allCases {
            let row = SubscriptionToggleRow()
            row.onChange = { [weak self] on in self?.toggled(toggle, on: on) }
            toggleRows[toggle] = row
            rows(of: toggle.section).addArrangedSubview(row)
        }

        unsubscribeLink.addTarget(self, action: #selector(unsubscribeAllTapped), for: .touchUpInside)
        // Ссылка кита — одна строка текста; поле касания — как у строк ссылок ниже.
        unsubscribeLink.heightAnchor.constraint(greaterThanOrEqualToConstant: SubscriptionLinkRow.minHeight).isActive = true
        unsubscribeLink.isAccessibilityElement = true
        unsubscribeLink.accessibilityTraits = .button
        unsubscribeSection.addArrangedSubview(unsubscribeHeader)
        unsubscribeSection.addArrangedSubview(unsubscribeLink)
        unsubscribeHeader.widthAnchor.constraint(equalTo: unsubscribeSection.widthAnchor).isActive = true

        contactsControl.onTap = { [weak self] in
            guard let self, let contacts = self.contacts else { return }
            self.onContactClick?(contacts)
        }
        contactsSection.addArrangedSubview(contactsHeader)
        contactsSection.addArrangedSubview(contactsControl)

        subtitleLabel.numberOfLines = 0
        form.addArrangedSubview(subtitleLabel)
        form.addArrangedSubview(section(serviceHeader, serviceRows))
        form.addArrangedSubview(section(promoHeader, promoRows))
        form.addArrangedSubview(section(otherHeader, otherRows))
        form.addArrangedSubview(unsubscribeSection)
        form.addArrangedSubview(linksSection)
        form.addArrangedSubview(contactsSection)

        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        saveLoader.isHidden = true
        saveLoader.isUserInteractionEnabled = false
        saveLoader.translatesAutoresizingMaskIntoConstraints = false
        saveRow.addSubview(saveButton)
        saveRow.addSubview(saveLoader)
        NSLayoutConstraint.activate([
            saveButton.topAnchor.constraint(equalTo: saveRow.topAnchor),
            saveButton.bottomAnchor.constraint(equalTo: saveRow.bottomAnchor),
            saveButton.leadingAnchor.constraint(equalTo: saveRow.leadingAnchor),
            saveButton.trailingAnchor.constraint(equalTo: saveRow.trailingAnchor),
            // Без подписи, пока идёт сохранение, кнопка держит свою высоту LG.
            saveButton.heightAnchor.constraint(equalToConstant: PersonalizationSpacing.xl5),  // 48
            saveLoader.centerXAnchor.constraint(equalTo: saveButton.centerXAnchor),
            saveLoader.centerYAnchor.constraint(equalTo: saveButton.centerYAnchor)
        ])
        form.addArrangedSubview(saveRow)
    }

    private func section(_ header: SubscriptionSectionHeader, _ rows: UIStackView) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [header, rows])
        stack.axis = .vertical
        stack.alignment = .fill
        return stack
    }

    private func rows(of section: PersonalizationSubscriptionSection) -> UIStackView {
        switch section {
        case .service: return serviceRows
        case .promo: return promoRows
        case .other: return otherRows
        }
    }

    private func applyTexts() {
        title.text = titleText
        subtitleLabel.attributedText = subtitleText.map {
            PersonalizationTypography.lgDefault.attributed($0, color: PersonalizationColor.textPrimary)
        }
        subtitleLabel.isHidden = (subtitleText ?? "").isEmpty
        serviceHeader.set(title: serviceTitleText, description: serviceDescriptionText)
        promoHeader.set(title: promoTitleText, description: promoDescriptionText)
        otherHeader.set(title: otherTitleText, description: nil)
        unsubscribeHeader.set(title: unsubscribeTitleText, description: nil)
        contactsHeader.set(title: contactsTitleText, description: nil)
        let texts: [SubscriptionToggle: (String?, String?)] = [
            .email: (emailText, nil),
            .sms: (smsText, nil),
            .push: (pushText, nil),
            .mailings: (mailingsText, nil),
            .messengers: (messengersText, nil),
            .triggered: (triggeredText, triggeredDescriptionText)
        ]
        for (toggle, text) in texts {
            toggleRows[toggle]?.set(title: text.0, caption: text.1)
        }
        unsubscribeLink.text = unsubscribeAllText
        unsubscribeLink.accessibilityLabel = unsubscribeAllText
        unsubscribeSection.isHidden = (unsubscribeAllText ?? "").isEmpty
    }

    private func applyLinks() {
        linkRows.forEach { $0.removeFromSuperview() }
        linkRows = links.map { link in
            let row = SubscriptionLinkRow(text: link.title)
            row.onTap = { [weak self] in self?.open(link.url) }
            return row
        }
        linkRows.forEach(linksSection.addArrangedSubview)
        linksSection.isHidden = linkRows.isEmpty
    }

    private func applyContacts() {
        contactsControl.set(text: contacts, tappable: onContactClick != nil)
        contactsSection.isHidden = (contacts ?? "").isEmpty
    }

    private func applyCustomRows() {
        customRowViews.values.forEach { $0.removeFromSuperview() }
        customRowViews = [:]
        var values: [String: Bool] = [:]
        shownCustomRows = []
        for row in customRows where values[row.id] == nil {
            values[row.id] = row.value
            shownCustomRows.append(row)
            let view = SubscriptionToggleRow()
            view.set(title: row.title, caption: row.description)
            let id = row.id
            let section = row.section
            view.onChange = { [weak self] on in self?.customToggled(id, section: section, on: on) }
            customRowViews[id] = view
            rows(of: row.section).addArrangedSubview(view)
        }
        customSaved = values
        customValues = values
        render()
    }

    /// Состояние на экран: загрузчик, ошибка или форма; переключатели по флагам, кнопка сохранения
    /// по отличиям.
    private func render(animated: Bool = false) {
        loaderRow.isHidden = phase != .idle && phase != .loading
        errorState.isHidden = phase != .error
        form.isHidden = phase != .content
        if phase != .content { hideAlert() }

        for (toggle, row) in toggleRows {
            row.setOn(toggle.isOn(in: flags), animated: animated)
        }
        for (id, row) in customRowViews {
            row.setOn(customValues[id] ?? false, animated: animated)
        }
        saveButton.isEnabled = hasChanges && !isSaving
        saveButton.text = isSaving ? nil : saveText
        saveButton.accessibilityLabel = saveText
        saveLoader.isHidden = !isSaving
        if isSaving { saveLoader.startAnimating() } else { saveLoader.stopAnimating() }
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId`. На экране — это новый показ и новая загрузка.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        source = nil
        // Ответы прошлого инстанса больше не нужны.
        requestSeq += 1
        phase = .idle
        isSaving = false
        render()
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
            let message = "Subscriptions screen: several shops are registered (\(shops.joined(separator: ", "))), pass shopId"
            SdkLogger.area(.ui, .warning, message)
            onError?(.custom(error: message))
        } catch {
            instanceHandle = Rees46.awaitInstance(for: shopId) { [weak self] resolved in
                MainThread.run { self?.attach(resolved) }
            }
        }
    }

    /// Экран показан с известным инстансом: код экрана попапам и загрузка, если подписок ещё нет или
    /// они чужие. Подписки того же покупателя при новом показе не перечитываются: изменения на
    /// экране остаются.
    private func shown() {
        guard let sdk else { return }
        if let name = screenName, !name.isEmpty { reportScreen(sdk, name) }
        if phase == .idle || phase == .error || customerChanged(sdk) { load() }
    }

    /// Устройство уже не то, для которого загружено, или его нет (`deleteUserCredentials()`, новый
    /// `/init` ещё не ответил): на экране подписки удалённого покупателя.
    private func customerChanged(_ sdk: PersonalizationSDK) -> Bool {
        let current = sdk.deviceId
        return current.isEmpty || current != loadedDeviceId
    }

    /// `subscriptions/check`: загрузчик, затем форма или ошибка.
    private func load() {
        guard let sdk else { return }
        let source = self.source ?? makeSource(sdk)
        self.source = source
        requestSeq += 1
        let seq = requestSeq
        loadedDeviceId = sdk.deviceId
        phase = .loading
        isSaving = false
        hideAlert()
        render()
        source.check { [weak self] result in
            MainThread.run {
                guard let self, seq == self.requestSeq else { return }
                switch result {
                case .success(let flags):
                    // Без устройства запрос ждал `/init`: ушёл с тем, что тот принёс.
                    if self.loadedDeviceId?.isEmpty ?? true { self.loadedDeviceId = sdk.deviceId }
                    self.loaded = flags
                    self.flags = flags
                    self.customValues = self.customSaved
                    self.phase = .content
                case .failure(let error):
                    SdkLogger.area(.ui, .warning, "subscriptions check failed: \(error.logKind)", shopId: sdk.shopId)
                    self.phase = .error
                    self.onError?(error)
                }
                self.render()
            }
        }
    }

    // MARK: - Изменения

    /// Флаги, которые на экране не такие, как загружены.
    var flagChanges: [SubscriptionFlag: Bool] {
        flags.filter { loaded[$0.key] != $0.value }
    }

    /// Строки хоста, которые на экране не такие, как заданы или сохранены.
    var customChanges: [String: Bool] {
        customValues.filter { customSaved[$0.key] != $0.value }
    }

    private func toggled(_ toggle: SubscriptionToggle, on: Bool) {
        guard phase == .content else { return }
        for flag in toggle.flags {
            flags[flag] = on
        }
        serviceChanged(toggle.section, on: on)
        render(animated: true)
    }

    private func customToggled(_ id: String, section: PersonalizationSubscriptionSection, on: Bool) {
        guard phase == .content else { return }
        customValues[id] = on
        serviceChanged(section, on: on)
        render(animated: true)
    }

    /// Сервисный канал выключен, и включённых не осталось, — предупреждение; включён — оно уходит.
    private func serviceChanged(_ section: PersonalizationSubscriptionSection, on: Bool) {
        guard section == .service else { return }
        if on {
            hideAlert()
        } else if !anyServiceChannelOn {
            showAlert()
        }
    }

    /// Включён ли хоть один сервисный канал: кита или хоста.
    var anyServiceChannelOn: Bool {
        let kit = SubscriptionToggle.allCases.contains { $0.section == .service && $0.isOn(in: flags) }
        let host = shownCustomRows.contains { $0.section == .service && customValues[$0.id] == true }
        return kit || host
    }

    /// Выключает на экране все рекламные и прочие подписки: `*_bulk` и `*_chain` всех каналов и
    /// рекламные и прочие строки хоста. Сохраняет «Save changes».
    @objc private func unsubscribeAllTapped() {
        guard phase == .content else { return }
        for flag in SubscriptionFlag.allCases where !flag.isService {
            flags[flag] = false
        }
        for row in shownCustomRows where row.section != .service {
            customValues[row.id] = false
        }
        render(animated: true)
    }

    @objc private func saveTapped() {
        save()
    }

    /// «Save changes»: `manage` только с изменёнными флагами и `onSaveCustom` с изменёнными строками
    /// хоста. Пока запрос идёт, второго не будет.
    func save() {
        guard phase == .content, !isSaving, let source else { return }
        let changes = flagChanges
        let custom = customChanges
        guard !changes.isEmpty || !custom.isEmpty else { return }
        isSaving = true
        render()
        if !custom.isEmpty {
            // Строки хоста с этого момента у хоста — сохранены, как бы ни кончился `manage`: его сбой
            // не отдаст их хосту второй раз. До вызова: хост может тут же задать новые `customRows`.
            customSaved.merge(custom) { _, new in new }
            onSaveCustom?(custom)
        }
        guard !changes.isEmpty else {
            return saved(changes)
        }
        let seq = requestSeq
        let shop = sdk?.shopId
        source.manage(changes) { [weak self] result in
            MainThread.run {
                guard let self, seq == self.requestSeq, self.isSaving else { return }
                switch result {
                case .success:
                    self.saved(changes)
                case .failure(let error):
                    SdkLogger.area(.ui, .warning, "subscriptions save failed: \(error.logKind), the changes stay", shopId: shop)
                    self.isSaving = false
                    self.render()
                    self.onError?(error)
                    if let text = self.saveErrorText, !text.isEmpty { self.showToast(text) }
                }
            }
        }
    }

    /// Сохранённое — теперь загруженное; то, что поменяли, пока запрос шёл, остаётся изменением.
    private func saved(_ changes: [SubscriptionFlag: Bool]) {
        loaded.merge(changes) { _, new in new }
        isSaving = false
        render()
        if let text = savedText, !text.isEmpty { showToast(text) }
    }

    // MARK: - Предупреждение и ссылки

    private func showAlert() {
        guard !(alertText ?? "").isEmpty else { return }
        setAlertShown(true)
        UIAccessibility.post(notification: .announcement, argument: alertText)
    }

    private func hideAlert() {
        setAlertShown(false)
    }

    /// Предупреждение у нижнего края; прокрутка — над ним, пока оно видно.
    private func setAlertShown(_ shown: Bool) {
        alert.isHidden = !shown
        scrollToAlert?.isActive = false
        scrollToBottom?.isActive = false
        (shown ? scrollToAlert : scrollToBottom)?.isActive = true
    }

    private func open(_ url: URL) {
        if let onLinkClick {
            onLinkClick(url)
        } else {
            openURL(url)
        }
    }
}

// MARK: - Детали экрана

/// Заголовок секции — компонент Label кита (Medium 18/24) и под ним описание — Message (14/16).
final class SubscriptionSectionHeader: UIView {

    private let label = PersonalizationFieldLabel(size: .lg)
    private let message = PersonalizationFieldMessage(size: .sm)

    init() {
        super.init(frame: .zero)
        let stack = UIStackView(arrangedSubviews: [label, message])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func set(title: String?, description: String?) {
        label.text = title
        message.text = description
        message.isHidden = (description ?? "").isEmpty
        isHidden = (title ?? "").isEmpty && message.isHidden
    }
}

/// Строка с переключателем: заголовок 16/24, необязательная подпись 14/20 Text/Hint, справа Toggle MD.
/// Нажатие в любом месте строки переключает его; для VoiceOver строка — один переключатель.
final class SubscriptionToggleRow: UIControl {

    private static let minHeight: CGFloat = 48

    let toggle = PersonalizationToggle(size: .md)
    private let titleLabel = UILabel()
    private let captionLabel = UILabel()

    /// Переключил пользователь.
    var onChange: ((Bool) -> Void)?

    var isOn: Bool {
        toggle.checked
    }

    init() {
        super.init(frame: .zero)
        titleLabel.numberOfLines = 0
        captionLabel.numberOfLines = 0
        let texts = UIStackView(arrangedSubviews: [titleLabel, captionLabel])
        texts.axis = .vertical
        texts.alignment = .fill
        texts.isUserInteractionEnabled = false
        // Свободную ширину забирают тексты, переключатель своего размера.
        texts.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        texts.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [texts, toggle])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.xl  // 16
        // Касание в любом месте строки, и на переключателе тоже, достаётся строке: иначе его берёт
        // стек и строка не нажимается.
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Self.minHeight),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: PersonalizationSpacing.md),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PersonalizationSpacing.md),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        toggle.isAccessibilityElement = false
        toggle.onChange = { [weak self] on in self?.changed(on) }
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyAccessibility()
    }

    required init?(coder: NSCoder) { nil }

    func set(title: String?, caption: String?) {
        titleLabel.attributedText = title.map {
            PersonalizationTypography.baseDefault.attributed($0, color: PersonalizationColor.textPrimary)
        }
        captionLabel.attributedText = caption.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textHint)
        }
        captionLabel.isHidden = (caption ?? "").isEmpty
        accessibilityLabel = [title, caption].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Положение снаружи; `onChange` не зовётся.
    func setOn(_ on: Bool, animated: Bool) {
        guard toggle.checked != on else { return }
        toggle.setChecked(on, animated: animated)
        applyAccessibility()
    }

    /// Нажатие строки — как нажатие переключателя.
    @objc private func tapped() {
        toggle.setChecked(!toggle.checked, animated: true)
        changed(toggle.checked)
    }

    override func accessibilityActivate() -> Bool {
        tapped()
        return true
    }

    private func changed(_ on: Bool) {
        applyAccessibility()
        onChange?(on)
        sendActions(for: .valueChanged)
    }

    private func applyAccessibility() {
        accessibilityTraits = PersonalizationAccessibility.toggleTraits(on: toggle.checked, enabled: isEnabled)
        accessibilityValue = PersonalizationAccessibility.toggleValue(on: toggle.checked)
    }
}

/// Ссылка с иконкой `arrow-out-up-right`: `PersonalizationLink` и иконка 20 тем же цветом Text/Link.
final class SubscriptionLinkRow: UIControl {

    private static let iconSide: CGFloat = 20
    static let minHeight: CGFloat = 40

    let link: PersonalizationLink
    private let icon = UIImageView(image: PersonalizationIcons.arrowOutUpRight)

    var onTap: (() -> Void)?

    init(text: String) {
        link = PersonalizationLink(text: text)
        super.init(frame: .zero)
        link.isUserInteractionEnabled = false
        icon.tintColor = PersonalizationColor.textLink
        icon.contentMode = .scaleAspectFit
        let stack = UIStackView(arrangedSubviews: [link, icon])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.sm  // 4
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Self.minHeight),
            icon.widthAnchor.constraint(equalToConstant: Self.iconSide),
            icon.heightAnchor.constraint(equalToConstant: Self.iconSide),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .link
        accessibilityLabel = text
    }

    required init?(coder: NSCoder) { nil }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }

    @objc private func tapped() {
        onTap?()
    }
}

/// Контакты: текст 16/24; с обработчиком — цветом ссылки и нажимается.
final class SubscriptionContactControl: UIControl {

    private let label = UILabel()

    var onTap: (() -> Void)?

    init() {
        super.init(frame: .zero)
        label.numberOfLines = 0
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { nil }

    var text: String? {
        label.attributedText?.string
    }

    func set(text: String?, tappable: Bool) {
        label.attributedText = text.map {
            PersonalizationTypography.baseEmphasized.attributed(
                $0, color: tappable ? PersonalizationColor.textLink : PersonalizationColor.textPrimary
            )
        }
        isUserInteractionEnabled = tappable
        accessibilityLabel = text
        accessibilityTraits = tappable ? .link : .staticText
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }

    @objc private func tapped() {
        onTap?()
    }
}
