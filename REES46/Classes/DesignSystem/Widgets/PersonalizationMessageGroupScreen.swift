import UIKit

/// Лента группы сообщений: закреплённый заголовок с аватаром группы и сообщения по дням — подключаемый
/// экран кита, пара экрана групп `PersonalizationMessagesScreen`. Это история рассылок магазина, а не
/// чат: поля ввода нет.
///
/// Макет: страница PersonalAccount, фрейм «PersonalAccount / Messages» (688:7901). Собран из деталей
/// кита: `PersonalizationPageTitle` (вид Details), `PersonalizationMessageDate`,
/// `PersonalizationMessage`, `PersonalizationLoader` и `PersonalizationEmptyState`. Поля 16, дата →
/// сообщение 8, сообщение → сообщение 8, секция → следующая дата 16.
///
/// Лента: старые сверху, новые снизу; подряд идущие сообщения с одной `date` — одна секция под этой
/// датой. Открывается прокрученной к самому новому; сообщений мало — начинается сверху. Строки
/// переиспользуются (`UITableView`), высоты известны заранее, поэтому прокрутка не прыгает. Заголовок
/// закреплён под верхней безопасной зоной: лента открывается с конца, и «назад» иначе не было бы видно.
///
/// Данные — только от хоста: `group` (та, что пришла в списке) и страницы `loader(page)` с 1 — новые
/// первыми:
/// - первая страница — на каждый показ. Ничего не загружено — лоадер по центру, ошибка — состояние с
///   «Retry» и `onError`. Повторная заменяет свой отрезок ленты: новые встают вниз, известные обновляются,
///   пропавшие уходят, старше неё — загруженные раньше. Нет ни одного общего `id` или у известного другая
///   `date` (прошла полночь) — лента и страницы начинаются с неё заново. Сбой повторной ленту не прячет:
///   только `onError`. Был покупатель у самого низа — он там и остаётся и видит новое, иначе то, что он
///   видит, не двигается;
/// - страницы старше — у верхнего края ленты и пока всё помещается на экране, до `hasMore = false` или
///   пустой страницы; сверху — лоадер. Старые встают сверху, видимое остаётся на месте. Повторы по `id`
///   убираются; пять страниц подряд из одних повторов — тоже конец. Ошибка — «Retry» вместо лоадера и
///   `onError`; сама страница не повторяется.
/// Сообщений нет — `emptyText` по центру.
///
/// Другая группа (`group` с другим `id`) или другой инстанс (`attach(_:)` вместо прежнего) — экран
/// начинает заново, ответы прежней группы не берутся. Новый `loader` можно задать до или сразу после
/// новой `group`.
///
/// `onRead` — непрочитанные загруженных страниц, после того как они на экране; каждый `id` — один раз за
/// жизнь экрана (с другой группой — заново). `onMessageClick` — нажатие на облачко; без него, и у
/// сообщений с `clickable = false`, сообщение — обычный текст.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает. Инстанс SDK экрану нужен только для этого: `shopId` или единственный зарегистрированный,
/// резолвится при показе и только при непустом `screenName`; явный — через `attach(_:)`. Без инстанса
/// экран работает и ничего не сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
///
/// Лента прокручивается сама; в чужую вертикальную прокрутку экран вкладывают с заданной высотой.
public final class PersonalizationMessageGroupScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "message_group"

    public static let defaultEmptyText = "No messages here yet."
    public static let defaultErrorText = "Could not load the messages."
    public static let defaultRetryText = "Retry"

    /// Закреплённый заголовок: «назад» — только с `onBack`, аватар, название и описание — из `group`.
    public let title = PersonalizationPageTitle()

    /// Сообщений в группе нет: текст по центру.
    public let emptyState = PersonalizationEmptyState()

    /// Первая загрузка не удалась: текст и «Retry».
    public let errorState = PersonalizationEmptyState()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String? {
        didSet { reporter.shopId = shopId }
    }

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public var sdk: PersonalizationSDK? { reporter.sdk }

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationMessageGroupScreen.defaultScreenName {
        didSet {
            reporter.screenName = screenName
            reporter.screenNameChanged()
        }
    }

    // MARK: - Данные хоста

    /// Группа на экране; `nil` — пустой экран. Другой `id` — лента заново, тот же — только заголовок.
    public var group: PersonalizationInboxGroup? {
        didSet {
            applyGroup(previous: oldValue)
            if oldValue?.id != group?.id { restart() }
        }
    }

    /// Страница сообщений группы — загрузчик хоста: номер с 1, 1 — самые новые. Задан на показанном
    /// экране, где ещё ничего не загружено и загрузка не идёт, — загрузка сразу; иначе его возьмут
    /// следующая страница и следующий показ. Подписи дней — готовые строки: прошла полночь, пока лента
    /// открыта, — у страницы старше они уже новые, а у загруженных прежние до следующего показа.
    public var loader: ((Int) async throws -> PersonalizationInboxPage)? {
        didSet {
            if loader != nil, reporter.isShowing, messages == nil, !isLoading { load() }
        }
    }

    /// Загруженные сообщения, новые первыми; `nil` — ещё не загружены.
    public private(set) var messages: [PersonalizationInboxMessage]?

    /// Идёт ли загрузка первой страницы — первая или повторная.
    public private(set) var isLoading = false

    /// Идёт ли загрузка страницы старше.
    public private(set) var isLoadingMore = false

    /// Есть ли страницы старше загруженных.
    public private(set) var hasMore = false

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    /// Сообщений в группе нет.
    public var emptyText: String? = PersonalizationMessageGroupScreen.defaultEmptyText {
        didSet { emptyText = OrderScreenParts.text(emptyText, or: Self.defaultEmptyText); applyTexts() }
    }

    /// Текст ошибки первой загрузки.
    public var errorText: String? = PersonalizationMessageGroupScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText); applyTexts() }
    }

    /// Кнопка повтора — первой загрузки и страницы старше.
    public var retryText: String? = PersonalizationMessageGroupScreen.defaultRetryText {
        didSet { retryText = OrderScreenParts.text(retryText, or: Self.defaultRetryText); applyTexts() }
    }

    /// Загрузчик картинки аватара; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { applyGroup(previous: nil) }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Нажатие на сообщение; `nil` — сообщения не нажимаются.
    public var onMessageClick: ((PersonalizationInboxMessage) -> Void)? {
        didSet { if (oldValue == nil) != (onMessageClick == nil) { adjusting { table.reloadData() } } }
    }

    /// Показанные непрочитанные сообщения, новые первыми; каждое — один раз.
    public var onRead: (([PersonalizationInboxMessage]) -> Void)? {
        didSet { scheduleRead() }
    }

    /// Загрузка не удалась: первая — на экране состояние ошибки, остальные — лента остаётся.
    public var onError: ((Error) -> Void)?

    // MARK: - Внутреннее; тесты подставляют своё

    lazy var reporter = AuthScreenReporter(view: self, logName: "Message group screen", screenName: Self.defaultScreenName, shopId: nil)

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void {
        get { reporter.reportScreen }
        set { reporter.reportScreen = newValue }
    }

    var shows: KitScreenShows { reporter.shows }

    enum Phase {
        /// Не загружали.
        case idle
        /// Первая загрузка или повтор после ошибки: ленты нет.
        case loading
        case content
        case error
    }

    private(set) var phase: Phase = .idle

    let table = UITableView(frame: .zero, style: .plain)
    let spinner = PersonalizationLoader()
    let loaderRow = UIView()
    /// Лоадер, ошибка или «нет сообщений» — во всю высоту под заголовком.
    let stateArea = UIStackView()
    private(set) var rows: [InboxFeed.Row] = []

    /// Страница старше не загрузилась: вместо лоадера «Retry».
    private(set) var pageFailed = false

    private let heights = InboxRowHeights()
    /// Покупатель у самого низа ленты: там он и остаётся.
    private var pinned = true
    /// Прокрутку двигает экран, а не покупатель.
    private var isAdjusting = false
    private var nextPage = 2
    /// Страницы подряд, где были одни повторы.
    private var repeatedPages = 0
    private var requestSeq = 0
    private var pageSeq = 0
    /// Уже переданы в `onRead`.
    private var reported: Set<String> = []
    private var readScheduled = false
    /// `_Concurrency.Task`: у модуля есть свой `Task` (загрузчик картинок сторис).
    private var loadTask: _Concurrency.Task<Void, Never>?
    private var pageTask: _Concurrency.Task<Void, Never>?

    /// Страниц подряд из одних повторов, после которых ленту считаем законченной: хост, который не
    /// смотрит на номер страницы, не загружает её без конца.
    static let repeatedPagesLimit = 5

    public init(shopId: String? = nil, group: PersonalizationInboxGroup? = nil) {
        self.shopId = shopId
        self.group = group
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
        pageTask?.cancel()
    }

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }

        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.allowsSelection = false
        table.insetsContentViewsToSafeArea = false
        table.alwaysBounceVertical = true
        // Высоты точные, без оценок: от них зависит, где стоит прокрутка.
        table.estimatedRowHeight = 0
        table.contentInset.bottom = padding
        table.register(InboxOlderCell.self, forCellReuseIdentifier: InboxOlderCell.reuseId)
        table.register(InboxDateCell.self, forCellReuseIdentifier: InboxDateCell.reuseId)
        table.register(InboxMessageCell.self, forCellReuseIdentifier: InboxMessageCell.reuseId)
        table.dataSource = self
        table.delegate = self

        spinner.translatesAutoresizingMaskIntoConstraints = false
        loaderRow.addSubview(spinner)
        errorState.onAction = { [weak self] in self?.load() }
        stateArea.axis = .vertical
        stateArea.alignment = .fill
        [loaderRow, errorState, emptyState].forEach(stateArea.addArrangedSubview)

        for view in [table, stateArea, title] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        // В низком экране состояние уступает, а не спорит с безопасной зоной.
        let stateBottom = stateArea.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor)
        stateBottom.priority = .defaultHigh
        // Заголовок не растягивается за счёт ленты.
        let titleHeight = title.heightAnchor.constraint(equalToConstant: PersonalizationPageTitle.height)
        titleHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            titleHeight,
            title.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
            table.topAnchor.constraint(equalTo: title.bottomAnchor),
            table.bottomAnchor.constraint(equalTo: bottomAnchor),
            table.leadingAnchor.constraint(equalTo: leadingAnchor),
            table.trailingAnchor.constraint(equalTo: trailingAnchor),
            stateArea.topAnchor.constraint(equalTo: title.bottomAnchor),
            stateBottom,
            stateArea.leadingAnchor.constraint(equalTo: leadingAnchor),
            stateArea.trailingAnchor.constraint(equalTo: trailingAnchor),
            spinner.centerXAnchor.constraint(equalTo: loaderRow.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: loaderRow.centerYAnchor)
        ])
        applyTexts()
        applyGroup(previous: nil)
        render()
    }

    private func applyTexts() {
        emptyState.message = emptyText
        errorState.message = errorText
        errorState.actionText = retryText
        if pageFailed { table.reloadData() }
    }

    /// Заголовок по группе.
    private func applyGroup(previous: PersonalizationInboxGroup?) {
        title.text = group?.title
        title.details = group?.details
        guard let group else {
            title.avatar = nil
            return
        }
        // У другой группы аватар новый: картинка прежней могла ещё грузиться.
        let kept = previous?.id == group.id ? title.avatar : nil
        let avatar = kept ?? PersonalizationAvatar(size: .sm)
        InboxParts.apply(group, previous: kept == nil ? nil : previous, to: avatar, imageLoader: imageLoader)
        // Название рядом: инициалы отдельным элементом VoiceOver не нужны.
        avatar.isAccessibilityElement = false
        if kept == nil { title.avatar = avatar }
    }

    /// Что на экране: лоадер, ошибка, «нет сообщений» или лента.
    private func render() {
        let waiting = group != nil && (phase == .loading || phase == .idle)
        let empty = phase == .content && (messages ?? []).isEmpty
        loaderRow.isHidden = !waiting
        if waiting { spinner.startAnimating() } else { spinner.stopAnimating() }
        errorState.isHidden = phase != .error
        emptyState.isHidden = !empty
        stateArea.isHidden = loaderRow.isHidden && errorState.isHidden && emptyState.isHidden
        table.isHidden = phase != .content || empty
    }

    // MARK: - Лента и прокрутка

    /// Строки по сообщениям; видимое остаётся на месте, а у самого низа лента там и остаётся.
    private func applyRows() {
        let older: InboxFeed.Row.Kind? = hasMore ? .older(failed: pageFailed) : nil
        let next = InboxFeed.rows(messages ?? [], older: older)
        guard next != rows else { return }
        let anchors = pinned ? [] : currentAnchors()
        adjusting {
            replaceRows(with: next)
            table.layoutIfNeeded()
            place(anchors)
        }
    }

    /// Меняются только строки между общим началом и общим концом: у остальных ячейки прежние, и фокус
    /// VoiceOver остаётся на своём сообщении, когда сверху встала страница старше.
    private func replaceRows(with next: [InboxFeed.Row]) {
        let old = rows
        let shorter = min(old.count, next.count)
        var head = 0
        while head < shorter, old[head] == next[head] { head += 1 }
        var tail = 0
        while tail < shorter - head, old[old.count - 1 - tail] == next[next.count - 1 - tail] { tail += 1 }
        guard head + tail > 0, table.window != nil, table.numberOfRows(inSection: 0) == old.count else {
            rows = next
            table.reloadData()
            return
        }
        let gone = (head..<(old.count - tail)).map { IndexPath(row: $0, section: 0) }
        let come = (head..<(next.count - tail)).map { IndexPath(row: $0, section: 0) }
        UIView.performWithoutAnimation {
            table.performBatchUpdates {
                rows = next
                table.deleteRows(at: gone, with: .none)
                table.insertRows(at: come, with: .none)
            }
        }
    }

    /// Сообщение на экране и где стоит его верх относительно верха ленты.
    private struct Anchor {
        let id: String
        let offset: CGFloat
    }

    /// Все видимые сообщения сверху вниз: первого может не быть в новой ленте.
    private func currentAnchors() -> [Anchor] {
        guard table.bounds.width > 0 else { return [] }
        let top = table.contentOffset.y
        return (table.indexPathsForVisibleRows ?? []).sorted().compactMap { path in
            guard rows.indices.contains(path.row), let id = rows[path.row].messageId else { return nil }
            let rect = table.rectForRow(at: path)
            return rect.maxY > top ? Anchor(id: id, offset: rect.minY + rows[path.row].top - top) : nil
        }
    }

    /// Прокрутка к месту: первое из `anchors`, что осталось в ленте, — где стояло; ни одного — самый низ.
    private func place(_ anchors: [Anchor]) {
        guard table.bounds.width > 0 else { return }
        var target = bottomOffset
        let kept = anchors.lazy.compactMap { [rows] anchor in
            rows.firstIndex { $0.messageId == anchor.id }.map { (index: $0, offset: anchor.offset) }
        }.first
        if let kept {
            let top = table.rectForRow(at: IndexPath(row: kept.index, section: 0)).minY + rows[kept.index].top
            target = min(max(top - kept.offset, topOffset), bottomOffset)
        } else {
            pinned = true
        }
        if abs(table.contentOffset.y - target) > 0.01 {
            table.contentOffset = CGPoint(x: table.contentOffset.x, y: target)
            table.layoutIfNeeded()
        }
    }

    private var topOffset: CGFloat { -table.adjustedContentInset.top }

    /// Самый низ; короткая лента стоит сверху.
    private var bottomOffset: CGFloat {
        max(topOffset, table.contentSize.height + table.adjustedContentInset.bottom - table.bounds.height)
    }

    /// Прокрутка экрана, а не покупателя: `pinned` она не меняет.
    private func adjusting(_ body: () -> Void) {
        let outer = isAdjusting
        isAdjusting = true
        body()
        isAdjusting = outer
    }

    public override func layoutSubviews() {
        let before = table.bounds.size
        let anchors = pinned ? [] : currentAnchors()
        adjusting {
            super.layoutSubviews()
            guard table.bounds.size != before else { return }
            if table.bounds.width != before.width { table.reloadData() }
            table.layoutIfNeeded()
            place(anchors)
        }
        loadOlderIfNeeded()
    }

    // MARK: - Загрузка

    /// Экран заново: другая группа или другой инстанс.
    private func restart() {
        loadTask?.cancel()
        loadTask = nil
        requestSeq += 1
        isLoading = false
        dropPages()
        messages = nil
        phase = .idle
        reported = []
        pinned = true
        applyRows()
        render()
        if reporter.isShowing { load() }
    }

    /// Страницы старше — заново со второй; идущая не нужна.
    private func dropPages() {
        pageTask?.cancel()
        pageTask = nil
        pageSeq += 1
        isLoadingMore = false
        pageFailed = false
        hasMore = false
        nextPage = 2
        repeatedPages = 0
    }

    /// Первая страница: без ленты — лоадер, с лентой — лента остаётся. Ответ прошлой загрузки,
    /// пришедший после начала новой, не нужен. Загрузчик берётся, когда загрузка началась, — уже новый,
    /// если хост задал его сразу после группы.
    private func load() {
        guard group != nil, loader != nil else { return }
        loadTask?.cancel()
        requestSeq += 1
        let seq = requestSeq
        isLoading = true
        if phase != .content { phase = .loading }
        render()
        loadTask = _Concurrency.Task { @MainActor [weak self] in
            guard let loader = self?.loader else {
                self?.withoutLoader(seq: seq)
                return
            }
            let result = await Self.page(1, from: loader)
            self?.loaded(result, seq: seq)
        }
    }

    private static func page(
        _ number: Int,
        from loader: (Int) async throws -> PersonalizationInboxPage
    ) async -> Result<PersonalizationInboxPage, Error> {
        do {
            return .success(try await loader(number))
        } catch {
            return .failure(error)
        }
    }

    /// Хост снял загрузчик раньше, чем загрузка началась.
    private func withoutLoader(seq: Int) {
        guard seq == requestSeq else { return }
        isLoading = false
        loadTask = nil
    }

    private func loaded(_ result: Result<PersonalizationInboxPage, Error>, seq: Int) {
        guard seq == requestSeq else { return }
        isLoading = false
        loadTask = nil
        switch result {
        case .success(let page):
            if let feed = messages, let merged = InboxFeed.merge(page.messages, into: feed) {
                messages = merged
            } else {
                dropPages()
                messages = InboxFeed.unique(page.messages)
                hasMore = page.hasMore && !page.messages.isEmpty
            }
            phase = .content
        case .failure(let error):
            let kept = phase == .content
            log("the host's loader failed (\(OrderScreenParts.logKind(of: error)))\(kept ? ", the messages stay" : "")")
            if !kept { phase = .error }
            onError?(error)
        }
        shownAnew()
    }

    /// После ответа: строки, состояние, дальше — страницы старше, если есть место, и прочитанное.
    private func shownAnew() {
        render()
        applyRows()
        loadOlderIfNeeded()
        scheduleRead()
    }

    /// Страница старше: покупатель у верхнего края или лента вся на экране. После ошибки — только «Retry».
    private func loadOlderIfNeeded() {
        guard phase == .content, hasMore, !isLoadingMore, !pageFailed, loader != nil, reporter.isShowing,
              table.bounds.height > 0, table.contentOffset.y - topOffset < table.bounds.height / 2 else { return }
        loadOlder()
    }

    private func loadOlder() {
        pageSeq += 1
        let seq = pageSeq
        let number = nextPage
        isLoadingMore = true
        pageTask = _Concurrency.Task { @MainActor [weak self] in
            guard let loader = self?.loader else {
                self?.olderLoaded(nil, seq: seq)
                return
            }
            let result = await Self.page(number, from: loader)
            self?.olderLoaded(result, seq: seq)
        }
    }

    private func olderLoaded(_ result: Result<PersonalizationInboxPage, Error>?, seq: Int) {
        guard seq == pageSeq else { return }
        isLoadingMore = false
        pageTask = nil
        switch result {
        case .success(let page):
            let feed = messages ?? []
            let older = InboxFeed.unique(page.messages, except: Set(feed.map(\.id)))
            messages = feed + older
            nextPage += 1
            repeatedPages = older.isEmpty ? repeatedPages + 1 : 0
            hasMore = page.hasMore && !page.messages.isEmpty && repeatedPages < Self.repeatedPagesLimit
        case .failure(let error):
            log("the host's loader failed on an older page (\(OrderScreenParts.logKind(of: error)))")
            pageFailed = true
            onError?(error)
        case nil:
            return
        }
        shownAnew()
    }

    private func retryOlder() {
        guard pageFailed, !isLoadingMore, loader != nil else { return }
        pageFailed = false
        applyRows()
        loadOlder()
    }

    private func log(_ message: String) {
        SdkLogger.area(.ui, .warning, "Message group screen: \(message)", shopId: sdk?.shopId ?? shopId)
    }

    // MARK: - Прочитанное

    /// Непрочитанные — хосту следующим ходом главного потока: они уже на экране.
    private func scheduleRead() {
        guard onRead != nil, !readScheduled else { return }
        readScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.readScheduled = false
            self?.reportRead()
        }
    }

    private func reportRead() {
        guard let onRead, reporter.isShowing, phase == .content else { return }
        let fresh = (messages ?? []).filter { $0.unread && !reported.contains($0.id) }
        guard !fresh.isEmpty else { return }
        reported.formUnion(fresh.map(\.id))
        onRead(fresh)
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана. На экране — сообщает код
    /// экрана; другой инстанс вместо прежнего — ещё и лента заново.
    public func attach(_ sdk: PersonalizationSDK) {
        let previous = reporter.sdk as AnyObject?
        reporter.attach(sdk)
        if let previous, previous !== (sdk as AnyObject) { restart() }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return reporter.left() }
        reporter.entered { [weak self] in
            self?.load()
            self?.scheduleRead()
        }
    }
}

// MARK: - Строки ленты

extension PersonalizationMessageGroupScreen: UITableViewDataSource, UITableViewDelegate {

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    public func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard rows.indices.contains(indexPath.row) else { return 0 }
        return heights.height(of: rows[indexPath.row], width: tableView.bounds.width)
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard rows.indices.contains(indexPath.row) else { return UITableViewCell() }
        let row = rows[indexPath.row]
        switch row.kind {
        case .older(let failed):
            let cell = tableView.dequeueReusableCell(withIdentifier: InboxOlderCell.reuseId, for: indexPath)
            (cell as? InboxOlderCell)?.show(retry: failed ? retryText : nil) { [weak self] in self?.retryOlder() }
            return cell
        case .date(let date):
            let cell = tableView.dequeueReusableCell(withIdentifier: InboxDateCell.reuseId, for: indexPath)
            (cell as? InboxDateCell)?.show(date, top: row.top)
            return cell
        case .message(let message):
            let cell = tableView.dequeueReusableCell(withIdentifier: InboxMessageCell.reuseId, for: indexPath)
            let tappable = onMessageClick != nil && message.clickable
            (cell as? InboxMessageCell)?.show(message, top: row.top, onTap: tappable ? { [weak self] in self?.onMessageClick?(message) } : nil)
            return cell
        }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !isAdjusting else { return }
        // Полоска внизу шириной 8 — ещё «у самого низа».
        pinned = table.contentOffset.y >= bottomOffset - PersonalizationSpacing.md
        loadOlderIfNeeded()
    }

    public func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView) {
        guard pinned, !isAdjusting else { return }
        adjusting { place([]) }
    }
}

/// Поля сообщения в строке ленты.
enum InboxRowLayout {
    /// Хвостик облачка выступает за поле 16: само облачко стоит ровно на нём.
    static let messageLeading = PersonalizationSpacing.paddingX - PersonalizationMessage.tailWidth
    static let side = PersonalizationSpacing.paddingX  // 16
    /// Лоадер и «Retry» страницы старше: одна высота, смена одного другим ленту не двигает.
    static let olderHeight: CGFloat = 40

    /// Ширина сообщения и даты: ширина ленты без полей. От неё считается наибольшая ширина облачка.
    static func contentWidth(_ width: CGFloat) -> CGFloat { max(0, width - 2 * side) }
}

/// Точные высоты строк при ширине ленты: измеряются на образце, одинаковые тексты — один раз.
final class InboxRowHeights {

    private struct Key: Hashable {
        let title: String?
        let text: String
        let time: String?
    }

    private var width: CGFloat = 0
    private var messages: [Key: CGFloat] = [:]
    private var dates: [String: CGFloat] = [:]
    private lazy var message = PersonalizationMessage()
    private lazy var date = PersonalizationMessageDate()

    func height(of row: InboxFeed.Row, width: CGFloat) -> CGFloat {
        if width != self.width {
            self.width = width
            messages.removeAll()
            dates.removeAll()
        }
        switch row.kind {
        case .older:
            return row.top + InboxRowLayout.olderHeight
        case .date(let text):
            if let known = dates[text] { return row.top + known }
            date.text = text
            let height = measured(date)
            dates[text] = height
            return row.top + height
        case .message(let shown):
            let key = Key(title: shown.title, text: shown.text, time: shown.time)
            if let known = messages[key] { return row.top + known }
            message.title = shown.title
            message.text = shown.text
            message.time = shown.time
            let height = measured(message)
            messages[key] = height
            return row.top + height
        }
    }

    private func measured(_ view: UIView) -> CGFloat {
        let content = InboxRowLayout.contentWidth(width)
        guard content > 0 else { return 0 }
        view.bounds = CGRect(x: 0, y: 0, width: content, height: view.bounds.height)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let size = view.systemLayoutSizeFitting(
            CGSize(width: content, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        )
        return size.height.rounded(.up)
    }
}

/// Строка ленты: содержимое под отступом `top`, без своего фона и выделения.
class InboxCell: UITableViewCell {

    private var top: NSLayoutConstraint?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear
    }

    required init?(coder: NSCoder) { nil }

    func pin(_ view: UIView, leading: CGFloat) {
        view.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(view)
        let top = view.topAnchor.constraint(equalTo: contentView.topAnchor)
        self.top = top
        NSLayoutConstraint.activate([
            top,
            view.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: leading),
            view.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -2 * InboxRowLayout.side)
        ])
    }

    func setTop(_ value: CGFloat) {
        if top?.constant != value { top?.constant = value }
    }
}

final class InboxMessageCell: InboxCell {

    static let reuseId = "InboxMessage"
    let message = PersonalizationMessage()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        pin(message, leading: InboxRowLayout.messageLeading)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ shown: PersonalizationInboxMessage, top: CGFloat, onTap: (() -> Void)?) {
        message.title = shown.title
        message.text = shown.text
        message.time = shown.time
        message.onTap = onTap
        setTop(top)
    }
}

final class InboxDateCell: InboxCell {

    static let reuseId = "InboxDate"
    let date = PersonalizationMessageDate()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        pin(date, leading: InboxRowLayout.side)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ text: String, top: CGFloat) {
        date.text = text
        setTop(top)
    }
}

/// Верх ленты: лоадер страницы старше или «Retry» после её ошибки.
final class InboxOlderCell: InboxCell {

    static let reuseId = "InboxOlder"
    let loader = PersonalizationLoader()
    let retry = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowRotateCw)
    private var onRetry: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        retry.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)
        for view in [loader, retry] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
            NSLayoutConstraint.activate([
                view.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
                view.centerYAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -InboxRowLayout.olderHeight / 2)
            ])
        }
    }

    required init?(coder: NSCoder) { nil }

    /// `retry` — подпись кнопки; `nil` — лоадер.
    func show(retry text: String?, onRetry: @escaping () -> Void) {
        self.onRetry = onRetry
        retry.text = text
        retry.isHidden = text == nil
        loader.isHidden = text != nil
        if text == nil { loader.startAnimating() } else { loader.stopAnimating() }
    }

    @objc private func retryTapped() {
        onRetry?()
    }
}
