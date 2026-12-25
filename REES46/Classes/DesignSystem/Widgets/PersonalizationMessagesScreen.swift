import UIKit

/// Сообщения личного кабинета: заголовок страницы и карточки групп — «Orders», «Promotions» —
/// подключаемый экран кита, сосед экранов заказов, избранного и главной кабинета. Лента группы —
/// `PersonalizationMessageGroupScreen`. Это рассылки, которые магазин уже отправил покупателю, а не
/// чат: поля ввода нет.
///
/// Макет: страница PersonalAccount, фрейм «PersonalAccount / Messages» (651:8258). Собран из деталей
/// кита: `PersonalizationPageTitle`, `PersonalizationMessageGroup`, `PersonalizationState`,
/// `PersonalizationLoader` и `PersonalizationEmptyState` (ошибка с «Retry»). Заголовок — первая строка
/// прокрутки; под ним поля 16, между карточками 8. Порядок групп — как отдал хост.
///
/// Данные — только от хоста: история рассылок требует секрет магазина, а кит его не хранит и не шлёт.
/// Группы отдаёт `loader` хоста — на **каждый** показ:
/// - первая загрузка — лоадер по центру; ошибка — состояние ошибки с «Retry» и `onError`; пока
///   загрузчика нет, ничего не загружено — тоже лоадер;
/// - повторная — список остаётся на экране, пока она идёт; её сбой список не прячет: только `onError`.
/// Групп нет — состояние кита: иконка `message-center` и `emptyText`, без кнопки.
///
/// «Mark all as read» — кнопка-иконка `message-left-check` в заголовке: есть, когда задан `onReadAll` и
/// есть непрочитанные. Пока `onReadAll` идёт, она неактивна, второго вызова нет. Успех — бейджи сразу
/// ноль и новая загрузка; ошибка — тост `readAllErrorText` и `onError`, бейджи остаются. Ответ после
/// ухода с экрана не берётся: ни тоста, ни нулей — непрочитанные скажет загрузка следующего показа (а
/// если экран уже снова показан — ещё одна загрузка).
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает. Инстанс SDK экрану нужен только для этого: `shopId` или единственный зарегистрированный,
/// резолвится при показе и только при непустом `screenName`; явный — через `attach(_:)`. Без инстанса
/// экран работает и ничего не сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
public final class PersonalizationMessagesScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "messages"

    public static let defaultTitleText = "Messages"
    public static let defaultReadAllText = "Mark all as read"
    public static let defaultReadAllErrorText = "Could not mark the messages as read. Try again."
    public static let defaultEmptyText = "You have no messages yet."
    public static let defaultErrorText = "Could not load the messages."
    public static let defaultRetryText = "Retry"

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка прокрутки.
    public let title = PersonalizationPageTitle()

    /// Сообщений нет совсем: иконка `message-center` и текст.
    public let emptyState = PersonalizationState(icon: PersonalizationIcons.messageCenter)

    /// Первая загрузка не удалась: текст и «Retry».
    public let errorState = PersonalizationEmptyState()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String? {
        didSet { reporter.shopId = shopId }
    }

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public var sdk: PersonalizationSDK? { reporter.sdk }

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationMessagesScreen.defaultScreenName {
        didSet {
            reporter.screenName = screenName
            reporter.screenNameChanged()
        }
    }

    // MARK: - Данные хоста

    /// Группы сообщений — загрузчик хоста, на каждый показ. Задан на показанном экране, где ещё ничего
    /// не загружено и загрузка не идёт, — загрузка сразу; иначе новый загрузчик ждёт следующего показа,
    /// а список остаётся. `nil` — экран ничего не грузит: на нём лоадер, пока загрузчика нет.
    public var loader: (() async throws -> [PersonalizationInboxGroup])? {
        didSet {
            if loader != nil, reporter.isShowing, groups == nil, !isLoading { load() }
            render()
        }
    }

    /// Последний загруженный список; `nil` — ещё не загружен.
    public private(set) var groups: [PersonalizationInboxGroup]?

    /// Идёт ли загрузка — первая или повторная.
    public private(set) var isLoading = false

    /// Идёт ли «Mark all as read».
    public private(set) var isReadingAll = false

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var titleText: String? = PersonalizationMessagesScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    /// Подпись кнопки «прочитать всё» для VoiceOver.
    public var readAllText: String? = PersonalizationMessagesScreen.defaultReadAllText {
        didSet { readAllText = OrderScreenParts.text(readAllText, or: Self.defaultReadAllText); applyTexts() }
    }

    /// Тост, когда `onReadAll` не удался.
    public var readAllErrorText: String? = PersonalizationMessagesScreen.defaultReadAllErrorText {
        didSet { readAllErrorText = OrderScreenParts.text(readAllErrorText, or: Self.defaultReadAllErrorText) }
    }

    /// Сообщений нет совсем.
    public var emptyText: String? = PersonalizationMessagesScreen.defaultEmptyText {
        didSet { emptyText = OrderScreenParts.text(emptyText, or: Self.defaultEmptyText); applyTexts() }
    }

    /// Текст ошибки первой загрузки.
    public var errorText: String? = PersonalizationMessagesScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText); applyTexts() }
    }

    /// Кнопка повтора загрузки.
    public var retryText: String? = PersonalizationMessagesScreen.defaultRetryText {
        didSet { retryText = OrderScreenParts.text(retryText, or: Self.defaultRetryText); applyTexts() }
    }

    /// Как VoiceOver называет число непрочитанных группы; `nil` — «5 unread».
    public var unreadLabel: ((Int) -> String)? {
        didSet { cardsVersion += 1; render() }
    }

    /// Загрузчик картинок аватаров; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { cardsVersion += 1; render() }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Нажатие на карточку; `nil` — карточки не нажимаются.
    public var onGroupClick: ((PersonalizationInboxGroup) -> Void)? {
        didSet { if (oldValue == nil) != (onGroupClick == nil) { render() } }
    }

    /// Прочитать всё; `nil` — без кнопки.
    public var onReadAll: (() async throws -> Void)? {
        didSet { applyReadAll() }
    }

    /// Загрузка не удалась (первая — на экране состояние ошибки, повторная — список остаётся) или не
    /// удался `onReadAll`.
    public var onError: ((Error) -> Void)?

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота
    /// экрана идёт по содержимому, свою прокрутку и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool = true {
        didSet { applyScrolling(); render() }
    }

    // MARK: - Внутреннее; тесты подставляют своё

    lazy var reporter = AuthScreenReporter(view: self, logName: "Messages screen", screenName: Self.defaultScreenName, shopId: nil)

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void {
        get { reporter.reportScreen }
        set { reporter.reportScreen = newValue }
    }

    /// Тост экрана — у верхнего края.
    lazy var showToast: (String) -> Void = { [weak self] text in
        guard let self else { return }
        _ = PersonalizationToast.show(text, in: self.toastHost, position: .top)
    }

    var shows: KitScreenShows { reporter.shows }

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
    /// Содержимое прокрутки: заголовок и под ним карточки или одно из состояний.
    let page = UIView()
    let readAllButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.messageLeftCheck)
    private(set) var cards: [PersonalizationMessageGroup] = []
    let spinner = PersonalizationLoader()
    let loaderRow = UIView()
    /// Карточки групп; поля 16, шаг 8.
    let listBox = UIStackView()
    /// Лоадер, ошибка или «нет сообщений» — во всю оставшуюся высоту.
    let stateArea = UIStackView()
    let toastHost = UIView()
    private let titleRow = UIView()

    private var listBottom: NSLayoutConstraint?
    private var stateBottom: NSLayoutConstraint?
    /// Страница не ниже видимой высоты: состояния — по центру экрана.
    private var fillsHeight: NSLayoutConstraint?
    /// Высота по содержимому — только без своей прокрутки.
    private var fitsContent: NSLayoutConstraint?

    private var shownGroups: [PersonalizationInboxGroup] = []
    private var shownVersion = 0
    private var cardsVersion = 0
    private var requestSeq = 0
    /// Номер пребывания на экране: ответ `onReadAll`, начатого в прошлом, не берётся.
    private var stay = 0
    /// `_Concurrency.Task`: у модуля есть свой `Task` (загрузчик картинок сторис).
    private var loadTask: _Concurrency.Task<Void, Never>?

    public init(shopId: String? = nil) {
        self.shopId = shopId
        super.init(frame: .zero)
        reporter.shopId = shopId
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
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
        readAllButton.addTarget(self, action: #selector(readAllTapped), for: .touchUpInside)

        listBox.axis = .vertical
        listBox.alignment = .fill
        listBox.spacing = PersonalizationSpacing.md  // 8
        listBox.isLayoutMarginsRelativeArrangement = true
        listBox.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)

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
        toastHost.isUserInteractionEnabled = false
        for view in [scroll, toastHost] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }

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
            toastHost.topAnchor.constraint(equalTo: topAnchor),
            toastHost.bottomAnchor.constraint(equalTo: bottomAnchor),
            toastHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            toastHost.trailingAnchor.constraint(equalTo: trailingAnchor),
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
        readAllButton.accessibilityLabel = readAllText
        emptyState.message = emptyText
        errorState.message = errorText
        errorState.actionText = retryText
    }

    /// Кнопка «прочитать всё»: есть с обработчиком и непрочитанными, на время вызова неактивна.
    private func applyReadAll() {
        let unread = (groups ?? []).contains { $0.unreadCount > 0 }
        let shown = onReadAll != nil && unread
        if shown != !title.actions.isEmpty { title.actions = shown ? [readAllButton] : [] }
        readAllButton.isEnabled = !isReadingAll
    }

    /// Состояние на экран: лоадер, ошибка, «нет сообщений» или карточки.
    private func render() {
        let list = phase == .content ? (groups ?? []) : []
        // Ничего не загружено: лоадер, даже пока загрузчика нет, — не «нет сообщений».
        let waiting = phase == .loading || phase == .idle

        loaderRow.isHidden = !waiting
        if waiting { spinner.startAnimating() } else { spinner.stopAnimating() }
        errorState.isHidden = phase != .error
        emptyState.isHidden = !(phase == .content && list.isEmpty)
        stateArea.isHidden = !list.isEmpty
        listBox.isHidden = list.isEmpty
        renderCards(list)
        applyReadAll()

        listBottom?.isActive = false
        stateBottom?.isActive = false
        (list.isEmpty ? stateBottom : listBottom)?.isActive = true
        fillsHeight?.isActive = isScrollEnabled && list.isEmpty
    }

    /// Карточки по списку. Те же группы в том же порядке — те же карточки с новыми данными: картинки не
    /// грузятся заново, фокус VoiceOver остаётся.
    private func renderCards(_ list: [PersonalizationInboxGroup]) {
        let keeps = shownVersion == cardsVersion && shownGroups.map(\.id) == list.map(\.id)
        if !keeps {
            cards.forEach { $0.removeFromSuperview() }
            cards = list.map { _ in PersonalizationMessageGroup() }
            cards.forEach(listBox.addArrangedSubview)
        }
        for (index, group) in list.enumerated() {
            let card = cards[index]
            card.title = group.title
            card.details = group.details
            card.time = group.time
            card.unreadCount = max(0, group.unreadCount)
            if let unreadLabel { card.unreadLabel = unreadLabel }
            InboxParts.apply(group, previous: keeps ? shownGroups[index] : nil, to: card.avatar, imageLoader: imageLoader)
            card.onTap = onGroupClick == nil ? nil : { [weak self] in self?.onGroupClick?(group) }
        }
        shownGroups = list
        shownVersion = cardsVersion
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
            let result: Result<[PersonalizationInboxGroup], Error>
            do {
                result = .success(try await loader())
            } catch {
                result = .failure(error)
            }
            self?.loaded(result, seq: seq)
        }
    }

    private func loaded(_ result: Result<[PersonalizationInboxGroup], Error>, seq: Int) {
        guard seq == requestSeq else { return }
        isLoading = false
        loadTask = nil
        switch result {
        case .success(let list):
            groups = list
            phase = .content
        case .failure(let error):
            let kept = phase == .content
            log("the host's loader failed (\(OrderScreenParts.logKind(of: error)))\(kept ? ", the list stays" : "")")
            if !kept { phase = .error }
            onError?(error)
        }
        render()
    }

    private func log(_ message: String) {
        SdkLogger.area(.ui, .warning, "Messages screen: \(message)", shopId: sdk?.shopId ?? shopId)
    }

    // MARK: - «Mark all as read»

    @objc private func readAllTapped() {
        guard let onReadAll, !isReadingAll else { return }
        isReadingAll = true
        applyReadAll()
        let stay = self.stay
        _Concurrency.Task { @MainActor [weak self] in
            var failure: Error?
            do {
                try await onReadAll()
            } catch {
                failure = error
            }
            self?.readAllAnswered(failure, stay: stay)
        }
    }

    private func readAllAnswered(_ failure: Error?, stay: Int) {
        isReadingAll = false
        if let failure { log("the host's onReadAll failed (\(OrderScreenParts.logKind(of: failure)))") }
        guard stay == self.stay else {
            // Экран уходил: ответ не его. Показан снова — загрузка этого показа могла застать старое.
            applyReadAll()
            if failure == nil, reporter.isShowing { load() }
            return
        }
        if let failure {
            applyReadAll()
            showToast(readAllErrorText ?? Self.defaultReadAllErrorText)
            onError?(failure)
            return
        }
        groups = groups?.map { group in
            var read = group
            read.unreadCount = 0
            return read
        }
        render()
        load()
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана. На экране — сообщает код
    /// экрана, но не грузит заново.
    public func attach(_ sdk: PersonalizationSDK) {
        reporter.attach(sdk)
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            stay += 1
            reporter.left()
            return
        }
        reporter.entered { [weak self] in self?.load() }
    }
}
