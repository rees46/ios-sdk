import UIKit

/// Сторис с данными SDK: лента блока `code` и полноэкранный просмотрщик по нажатию.
///
/// Паттерн Stories V2 из Figma (страница Stories, 1:32). Данные — запрос `stories/{code}`,
/// тот же, что у старых сторис; визуальный слой — `PersonalizationStoriesBar` (доступен
/// через `bar`) и `PersonalizationStoriesViewController`. Без ленты сторис блока показывает
/// `PersonalizationStories.show(...)`, в SwiftUI — `PersonalizationStoriesWidget`.
///
/// Инстанс SDK: `shopId` выбирает магазин при нескольких зарегистрированных; без него
/// берётся единственный. Резолвится при показе, явный — параметром `sdk` или `attach(_:)`.
///
/// Пока блок грузится, в ленте заглушки. Пустой блок, ошибка загрузки, пустой `code`
/// или неоднозначный магазин (несколько зарегистрировано, `shopId` не задан) — виджет
/// скрывается и схлопывается в ноль по высоте, ошибка уходит в `onError`. Загрузка,
/// не уложившаяся в 15 секунд, тоже считается ошибкой — вечных заглушек нет.
///
/// Просмотренные слайды хранятся по магазину в общем хранилище SDK — том же, что у старых
/// сторис. Начатая сторис открывается с первого непросмотренного слайда, досмотренная —
/// с начала; кольцо обложки подсвечивает просмотренные слайды по их номерам. Лента API v3 —
/// как в вебе: сторис открывается на `start_position` ленты, кольцо — по `viewed` ленты и
/// сторис, из которых за время жизни ленты ушли вперёд (`StoriesFeedProgress`).
///
/// Нажатия на кнопки, товары и промокоды получает `communicationDelegate` — тот же
/// `StoriesCommunicationProtocol`, что у старых сторис; ссылку SDK открывает, если делегат
/// не вернул `false` из `shouldOpenLinkBySdk(url:)`, а просмотрщик закрывается до этого.
public final class PersonalizationStories: UIView {

    /// Хост API v3 по умолчанию — для виджетов, `show` и `handleLink`, которым свой не задан.
    /// Без схемы, как `apiDomain` SDK, например `app.rees46.ru`. `nil` — старый API
    /// (`stories/{code}`, `track/stories`): ни кнопки «Поделиться», ни ссылок. Берётся при
    /// создании виджета и при вызове `show` / `handleLink`.
    ///
    /// С API v3 лента, кампания по ссылке и события идут на этот хост: у слайдов со ссылкой
    /// есть кнопка «Поделиться», ссылку открывает `handleLink(_:)`, работают правила блока
    /// (например, «Просмотрен слайд сторис») и опросы слайдов. Аналог `api_version: 3` веба:
    ///
    ///     PersonalizationStories.apiV3Domain = "app.rees46.ru" // или свой домен ЛК
    public static var apiV3Domain: String?

    /// Хост без пробелов; пустой — `nil`.
    static func v3Domain(_ domain: String?) -> String? {
        guard let domain = domain?.trimmingCharacters(in: .whitespacesAndNewlines), !domain.isEmpty else { return nil }
        return domain
    }

    /// Хост API v3 этого виджета: лента и события его просмотрщика. По умолчанию — глобальный
    /// `PersonalizationStories.apiV3Domain` на момент создания; `nil` — старый API, даже если
    /// глобальный задан. Смена перезагружает ленту.
    public var apiV3Domain: String? {
        didSet { if oldValue != apiV3Domain { reload() } }
    }

    /// Код блока сторис; смена перезагружает ленту.
    public var code: String {
        didSet { if oldValue != code { reload() } }
    }

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String?

    /// Инстанс SDK — явный или найденный по `shopId`.
    public private(set) var sdk: PersonalizationSDK?

    /// Лента: поля, шаг, заглушки.
    public let bar = PersonalizationStoriesBar()

    /// Нажатия на кнопки, товары и промокоды; решает, открывать ли ссылку SDK.
    public weak var communicationDelegate: StoriesCommunicationProtocol?

    /// Блок не загрузился, пустой `code` или неоднозначный магазин; виджет при этом скрыт.
    public var onError: ((SdkError) -> Void)?

    /// Блок загружен: сколько в нём сторис (0 — виджет скрыт).
    public var onLoaded: ((Int) -> Void)?

    /// Тексты кита; доходят до просмотрщика.
    public var texts = PersonalizationStoriesTexts()

    /// Загрузчик картинок: обложки, фоны, товары; `nil` — встроенный. Заданный после
    /// загрузки, перегружает уже показанные обложки.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { bar.imageLoader = barImageLoader }
    }

    /// Ссылка слайда прямо перед окном «Поделиться» — например, со схемой приложения вместо
    /// `https`. `nil` — как есть. Событие `share` не меняется.
    public var shareUrlTransform: ((String) -> String)?

    /// Транспорт опросов слайдов вместо клиента API v3 — для тестов и офлайн-демо; `nil` —
    /// ответы уходят в API v3 на `apiV3Domain`. Без `apiV3Domain` опросов нет.
    public var pollTransport: PersonalizationStoryPollTransport?

    /// Кто показывает просмотрщик; `nil` — ближайший контроллер по цепочке ответчиков.
    public weak var hostViewController: UIViewController?

    /// Сторис загруженного блока.
    public private(set) var stories: [PersonalizationStory] = []

    /// Настройки темы загруженной ленты API v3 (`settings`); у старого API и до загрузки — `nil`.
    public private(set) var settings: PersonalizationStoriesSettings?

    /// Сколько ждать блок, прежде чем сдаться.
    public static let loadTimeout: TimeInterval = 15

    private var instanceHandle: Cancellable?
    private var requestSeq = 0
    private var giveUp: DispatchWorkItem?
    private var isCollapsed = false
    private var collapsed: NSLayoutConstraint!
    private weak var viewer: PersonalizationStoriesViewController?
    /// API v3 загруженной ленты: события просмотрщика идут туда же.
    private var loadedV3Domain: String?
    /// Ход по загруженной ленте v3: с какого слайда открывать сторис и что просмотрено.
    private(set) var progress = StoriesFeedProgress()
    /// Кампании, просмотренные к прошлой перестановке ленты (`viewed_order: end`).
    private var viewedBefore: Set<String> = []
    /// Открыть сторис, когда блок загрузится.
    var pendingOpen: ((PersonalizationStories) -> Void)?

    /// - Parameters:
    ///   - code: код блока сторис.
    ///   - shopId: магазин; `nil` — единственный зарегистрированный.
    ///   - sdk: явный инстанс вместо резолва по `shopId`, то же, что `attach(_:)`.
    public convenience init(code: String, shopId: String? = nil, sdk: PersonalizationSDK? = nil) {
        self.init(code: code, shopId: shopId, sdk: sdk, apiV3Domain: Self.apiV3Domain)
    }

    /// То же на API v3.
    ///
    /// - Parameter apiV3Domain: хост API v3 виджета; по умолчанию — глобальный, `nil` — старый API.
    public init(
        code: String,
        shopId: String? = nil,
        sdk: PersonalizationSDK? = nil,
        apiV3Domain: String? = PersonalizationStories.apiV3Domain
    ) {
        self.code = code
        self.shopId = shopId
        self.apiV3Domain = apiV3Domain
        super.init(frame: .zero)
        setup()
        if let sdk { attach(sdk) }
    }

    required init?(coder: NSCoder) {
        self.code = ""
        self.apiV3Domain = Self.apiV3Domain
        super.init(coder: coder)
        setup()
    }

    deinit {
        giveUp?.cancel()
        instanceHandle?.cancel()
    }

    private func setup() {
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)
        // Схлопнутый виджет — ноль по высоте; низ ленты ему уступает.
        collapsed = heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: topAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor).withPriority(UILayoutPriority(999))
        ])
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)
        bar.imageLoader = barImageLoader
        bar.onItemTap = { [weak self] item, index in
            guard let self else { return }
            if item.id == Self.savedFolderId, index >= self.stories.count {
                self.openSavedFolder()
            } else {
                self.open(at: index)
            }
        }
        bar.isLoading = true
    }

    private var barImageLoader: (UIImageView, PersonalizationStoriesBar.Item) -> Void {
        { [weak self] imageView, item in
            PersonalizationStoryImages.load(into: imageView, url: item.imageUrl, loader: self?.imageLoader)
        }
    }

    /// Высота — лента, у схлопнутого — ноль: по ней виджет встаёт в стек и в SwiftUI.
    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: isCollapsed ? 0 : bar.intrinsicContentSize.height)
    }

    // MARK: - Тексты по одному

    public var promoCaption: String? {
        get { texts.promoCaption }
        set { texts.promoCaption = newValue }
    }
    public var promoCopiedText: String? {
        get { texts.promoCopiedText }
        set { texts.promoCopiedText = newValue }
    }
    public var productButtonText: String {
        get { texts.productButtonText }
        set { texts.productButtonText = newValue }
    }
    public var showProductsText: String {
        get { texts.showProductsText }
        set { texts.showProductsText = newValue }
    }
    public var hideProductsText: String {
        get { texts.hideProductsText }
        set { texts.hideProductsText = newValue }
    }
    public var retryText: String {
        get { texts.retryText }
        set { texts.retryText = newValue }
    }
    public var closeLabel: String? {
        get { texts.closeLabel }
        set { texts.closeLabel = newValue }
    }
    public var shareLabel: String? {
        get { texts.shareLabel }
        set { texts.shareLabel = newValue }
    }
    public var soundOnLabel: String? {
        get { texts.soundOnLabel }
        set { texts.soundOnLabel = newValue }
    }
    public var soundOffLabel: String? {
        get { texts.soundOffLabel }
        set { texts.soundOffLabel = newValue }
    }
}

// MARK: - Загрузка

extension PersonalizationStories {

    /// Явный инстанс вместо резолва по `shopId`.
    public func attach(_ sdk: PersonalizationSDK) {
        instanceHandle?.cancel()
        instanceHandle = nil
        self.sdk = sdk
        reload()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            instanceHandle?.cancel()
            instanceHandle = nil
            return
        }
        guard sdk == nil, instanceHandle == nil else { return }
        resolveSDK()
    }

    /// Инстанс по `shopId`: готовый — сразу, ещё не зарегистрированный — когда появится.
    /// Несколько магазинов без `shopId` — ошибка, а не чужой магазин.
    private func resolveSDK() {
        guard !code.isEmpty else { return fail(Self.missingCode) }
        do {
            attach(try Rees46.instance(for: shopId))
        } catch Rees46Error.ambiguousShop(let shops) {
            fail(.custom(error: "Stories: several shops are registered (\(shops.joined(separator: ", "))), pass shopId"))
        } catch {
            beginLoading()
            instanceHandle = Rees46.awaitInstance(for: shopId) { [weak self] resolved in
                MainThread.run { self?.attach(resolved) }
            }
        }
    }

    /// Загрузить блок заново.
    public func reload() {
        guard let sdk else { return }
        guard !code.isEmpty else { return fail(Self.missingCode) }
        beginLoading()
        let seq = requestSeq
        let code = self.code
        let v3Domain = Self.v3Domain(apiV3Domain)
        StoriesBlockLoader.loadFeed(sdk: sdk, code: code, v3Domain: v3Domain) { [weak self] result in
            guard let self, seq == self.requestSeq else { return }
            switch result {
            case .success(let feed):
                self.loadedV3Domain = v3Domain
                self.progress = StoriesFeedProgress()
                self.settings = feed.settings
                self.viewedBefore = []
                self.loaded(self.ordered(feed.stories, initial: true))
            case .failure(let error):
                self.fail(error)
            }
        }
    }

    /// Блок пришёл: лента, высота, `onLoaded` и отложенное открытие.
    func loaded(_ stories: [PersonalizationStory]) {
        giveUp?.cancel()
        self.stories = stories
        renderBar()
        bar.isLoading = false
        setCollapsed(stories.isEmpty)
        onLoaded?(stories.count)
        let open = pendingOpen
        pendingOpen = nil
        open?(self)
    }

    /// Лента v3 с `viewed_order: end`: просмотренные — в конец (`StoriesViewedOrder`), и
    /// запоминаются просмотренные к этой перестановке. При `keep` и у старого API — как есть.
    private func ordered(_ stories: [PersonalizationStory], initial: Bool) -> [PersonalizationStory] {
        guard loadedV3Domain != nil, settings?.viewedOrder == .end else { return stories }
        let progress = self.progress
        let result = StoriesViewedOrder.order(stories, isViewed: progress.isViewed, viewedBefore: initial ? nil : viewedBefore)
        viewedBefore = Set(result.filter(progress.isViewed).map(\.id))
        return result
    }

    /// Плеер закрылся: при `viewed_order: end` лента пересобирается — пока он открыт, порядок не
    /// меняется.
    func reorderFeed() {
        let result = ordered(stories, initial: false)
        guard result.map(\.id) != stories.map(\.id) else { return }
        stories = result
        renderBar()
    }

    static var missingCode: SdkError { .custom(error: "Stories: the block code is empty") }

    /// Заглушки в ленте и отсчёт до отказа: блок, не пришедший за 15 секунд, — ошибка.
    private func beginLoading() {
        requestSeq += 1
        let seq = requestSeq
        setCollapsed(false)
        bar.isLoading = true
        giveUp?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, seq == self.requestSeq, self.bar.isLoading else { return }
            self.fail(.custom(error: "Stories: the block did not load in \(Int(Self.loadTimeout)) s"))
        }
        giveUp = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.loadTimeout, execute: work)
    }

    /// Ошибка: виджет скрыт, поздний ответ игнорируется.
    private func fail(_ error: SdkError) {
        giveUp?.cancel()
        requestSeq += 1
        pendingOpen = nil
        stories = []
        settings = nil
        renderBar()
        bar.isLoading = false
        setCollapsed(true)
        onError?(error)
    }

    private func setCollapsed(_ value: Bool) {
        isCollapsed = value
        isHidden = value
        collapsed.isActive = value
        invalidateIntrinsicContentSize()
    }

    /// Обложки: у ленты v3 — по `viewed` ленты и сторис, из которых ушли вперёд, как в вебе, и
    /// папка «Сохраненные» в конце; у старой — по просмотренным слайдам на устройстве.
    func renderBar() {
        if loadedV3Domain != nil {
            var items = stories.map { progress.barItem($0) }
            if !stories.isEmpty, let settings, settings.showsSavedFolder {
                items.append(PersonalizationStoriesBar.Item(
                    id: Self.savedFolderId,
                    title: texts.savedFolderTitle,
                    state: .viewed,
                    icon: PersonalizationStoryActionBar.icon(.save, active: true, pointSize: 30),
                    iconColor: settings.actionActiveColor ?? PersonalizationStoryActionBar.defaultActiveColor
                ))
            }
            bar.items = items
            return
        }
        let state = StoriesSeenState(sdk: sdk)
        bar.items = stories.map { state.barItem($0) }
    }
}

// MARK: - Просмотрщик

extension PersonalizationStories {

    /// Открыть сторис по индексу в ленте. До загрузки блока — откроется, когда он придёт;
    /// при открытом просмотрщике — перелистнёт на неё.
    public func open(at index: Int) {
        guard !stories.isEmpty else {
            // Блок ещё грузится — откроется по приходу; не загрузился или пуст — нечего открывать.
            if bar.isLoading { pendingOpen = { $0.open(at: index) } }
            return
        }
        guard stories.indices.contains(index) else { return }
        // Кампания-ссылка: тап на превью ведёт по ссылке, плеер не открывается.
        if stories[index].isLink {
            guard viewer == nil else { return }
            return makeSession().followLink(stories[index])
        }
        if let viewer {
            // По id: у просмотрщика свои сторис (без пустых, у папки — сохранённые).
            viewer.open(storyId: stories[index].id)
            return
        }
        guard let host = hostViewController ?? personalizationNearestViewController else { return }
        present(stories, startIndex: index, from: host)
    }

    /// Просмотрщик на сторис ленты или папки «Сохраненные» поверх `host`.
    private func present(_ stories: [PersonalizationStory], startIndex: Int, from host: UIViewController) {
        let session = makeSession()
        let viewer = session.makeViewer(stories: stories, startIndex: startIndex)
        // Показывать нечего (одни пропущенные слайды до конца ленты): сторис просмотрены, как в
        // вебе, а пустой просмотрщик не показывается.
        guard viewer.prepareStart() else {
            renderBar()
            return reorderFeed()
        }
        viewer.onClose = { [weak self] in self?.reorderFeed() }
        self.viewer = viewer
        host.personalizationTopmost.present(viewer, animated: true)
    }

    private func makeSession() -> StoriesSession {
        let session = StoriesSession(sdk: sdk, code: code, v3Domain: loadedV3Domain)
        session.settings = settings
        session.delegate = communicationDelegate
        session.texts = texts
        session.imageLoader = imageLoader
        session.shareUrlTransform = shareUrlTransform
        session.pollTransport = pollTransport
        session.progress = progress
        session.onSeen = { [weak self] in self?.renderBar() }
        session.onStoryChange = { [weak self] story, action in self?.storyChanged(story, action) }
        return session
    }

    /// Кнопкой плеера изменилась кампания — в ленте та же кампания с тем же состоянием (и из
    /// папки «Сохраненные» тоже); «Сохранить» пересчитывает папку без перезапроса ленты.
    func storyChanged(_ story: PersonalizationStory, _ action: PersonalizationStoryAction) {
        if let index = stories.firstIndex(where: { $0.id == story.id }) {
            stories[index].reaction = story.reaction
            stories[index].favorite = story.favorite
        }
        if action == .save { changeSaved(story.favorite) }
    }

    /// Сохранённых стало на одну больше или меньше: папка появляется или пропадает.
    func changeSaved(_ saved: Bool) {
        guard var settings else { return }
        settings.savedCount = max(0, settings.savedCount + (saved ? 1 : -1))
        self.settings = settings
        renderBar()
    }

    /// Id превью папки «Сохраненные» в `bar.items` — последнее превью ленты v3.
    public static let savedFolderId = "r46_saved"

    /// Открыть папку «Сохраненные» (`GET …/saved`) в просмотрщике: последние сохранённые
    /// первыми. Реакции, сохранения и просмотры в папке переходят в кампании ленты. Папка пришла
    /// пустой — она убирается из ленты. Только у ленты v3 с кнопкой «Сохранить».
    func openSavedFolder() {
        guard let sdk, let v3Domain = loadedV3Domain, settings?.saveButton == true, viewer == nil else { return }
        let seq = requestSeq
        StoriesApiV3(domain: v3Domain).saved(sdk: sdk, code: code) { [weak self] result in
            guard let self, seq == self.requestSeq, self.viewer == nil else { return }
            switch result {
            case .success(let feed) where feed.stories.isEmpty:
                guard var settings = self.settings else { return }
                settings.savedCount = 0
                self.settings = settings
                self.renderBar()
            case .success(let feed):
                guard let host = self.hostViewController ?? self.personalizationNearestViewController else { return }
                self.present(feed.stories, startIndex: 0, from: host)
            case .failure(let error):
                SdkLogger.area(.storiesV3, .warning, "the saved stories did not load: \(error.logKind)", shopId: sdk.shopId)
            }
        }
    }

    /// Открыть сторис по id.
    public func open(storyId: String) {
        if stories.isEmpty, bar.isLoading {
            pendingOpen = { $0.open(storyId: storyId) }
            return
        }
        guard let index = stories.firstIndex(where: { $0.id == storyId }) else { return }
        open(at: index)
    }

    /// Реакция посетителя на кампанию `storyId`: `like`, `dislike` или `nil` — снять. Меняет
    /// `reaction` кампании в `stories` и в открытом просмотрщике и отправляет событие API v3
    /// (`like`, `dislike`, `unlike`; слушателям SDK — тоже) на слайд на экране, а без него — на
    /// `slideId` или слайд старта кампании. Кампании нет в ленте — ничего.
    public func setReaction(_ reaction: PersonalizationStory.Reaction?, storyId: String, slideId: String? = nil) {
        updateCampaign(storyId, slideId: slideId, { $0.reaction = reaction }) { session, story, slide in
            session.setReaction(reaction, story, slide)
        }
    }

    /// Кампания `storyId` в сохранённые посетителя (`true`, кнопка «Сохранить») или из них: как
    /// `setReaction`, событие — `favorite` или `unfavorite`; папка «Сохраненные» пересчитывается.
    public func setFavorite(_ favorite: Bool, storyId: String, slideId: String? = nil) {
        let was = stories.first { $0.id == storyId }?.favorite
        updateCampaign(storyId, slideId: slideId, { $0.favorite = favorite }) { session, story, slide in
            session.setFavorite(favorite, story, slide)
        }
        if let was, was != favorite { changeSaved(favorite) }
    }

    private func updateCampaign(
        _ storyId: String,
        slideId: String?,
        _ change: (inout PersonalizationStory) -> Void,
        send: (StoriesSession, PersonalizationStory, PersonalizationStorySlide) -> Void
    ) {
        guard let index = stories.firstIndex(where: { $0.id == storyId }) else { return }
        change(&stories[index])
        viewer?.updateStory(storyId, change)
        let story = stories[index]
        let start = story.slides.indices.contains(story.startPosition) ? story.slides[story.startPosition] : story.slides.first
        guard let slide = viewer?.currentSlide(ofStory: storyId)
            ?? slideId.flatMap({ id in story.slides.first { $0.id == id } })
            ?? start else { return }
        send(StoriesSession(sdk: sdk, code: code, v3Domain: loadedV3Domain), story, slide)
    }

    /// Пауза открытого просмотрщика: отсчёт и видео стоят до `resume()`. Без открытого
    /// просмотрщика `pause()` и `resume()` ничего не делают и на следующий показ не влияют.
    public func pause() {
        viewer?.pause()
    }

    public func resume() {
        viewer?.resume()
    }

    /// Сторис блока без ленты: загружает блок и показывает просмотрщик поверх `presenter`
    /// (без него — поверх верхнего экрана ключевого окна), начиная со `startStoryId`. Сцены на
    /// экране ещё нет (холодный старт по ссылке или пушу) — показ ждёт её активации в пределах
    /// `loadTimeout` от вызова. Вызов кончается ровно одним колбэком: `onError` — просмотрщик
    /// так и не показан, `onClose` — показанный просмотрщик закрылся.
    ///
    /// - Parameters:
    ///   - code: код блока сторис.
    ///   - sdk: явный инстанс; без него — по `shopId`, а без `shopId` — единственный.
    ///   - shopId: магазин, когда их несколько.
    ///   - startStoryId: с какой сторис начать; `nil` или неизвестный id — с первой.
    ///   - presenter: кто показывает просмотрщик.
    ///   - communicationDelegate: как у виджета; держится слабо.
    ///   - texts: тексты кита.
    ///   - imageLoader: загрузчик картинок; `nil` — встроенный.
    ///   - onError: блок не загрузился, пуст, нет инстанса или магазин неоднозначен; за
    ///     `loadTimeout` так и не нашлось, откуда показать.
    ///   - onClose: просмотрщик закрылся — крестиком, свайпом, после последнего слайда,
    ///     перед переходом по ссылке или убранный хостом; у ленты v3 и без показа, если в сторис
    ///     до конца ленты одни пропущенные слайды (веб их проходит и закрывается).
    public static func show(
        code: String,
        sdk: PersonalizationSDK? = nil,
        shopId: String? = nil,
        startStoryId: String? = nil,
        from presenter: UIViewController? = nil,
        communicationDelegate: StoriesCommunicationProtocol? = nil,
        texts: PersonalizationStoriesTexts = PersonalizationStoriesTexts(),
        imageLoader: ((UIImageView, String) -> Void)? = nil,
        onError: ((SdkError) -> Void)? = nil,
        onClose: (() -> Void)? = nil
    ) {
        show(
            code: code,
            sdk: sdk,
            shopId: shopId,
            apiV3Domain: Self.apiV3Domain,
            startStoryId: startStoryId,
            from: presenter,
            communicationDelegate: communicationDelegate,
            texts: texts,
            imageLoader: imageLoader,
            shareUrlTransform: nil,
            pollTransport: nil,
            onError: onError,
            onClose: onClose
        )
    }

    /// То же на API v3. Остальные параметры — как выше.
    ///
    /// - Parameters:
    ///   - apiV3Domain: хост API v3 для ленты и событий; по умолчанию — глобальный, `nil` — старый API.
    ///   - shareUrlTransform: ссылка слайда перед окном «Поделиться»; `nil` — как есть.
    ///   - pollTransport: транспорт опросов вместо клиента API v3; `nil` — API v3.
    public static func show(
        code: String,
        sdk: PersonalizationSDK? = nil,
        shopId: String? = nil,
        apiV3Domain: String? = PersonalizationStories.apiV3Domain,
        startStoryId: String? = nil,
        from presenter: UIViewController? = nil,
        communicationDelegate: StoriesCommunicationProtocol? = nil,
        texts: PersonalizationStoriesTexts = PersonalizationStoriesTexts(),
        imageLoader: ((UIImageView, String) -> Void)? = nil,
        shareUrlTransform: ((String) -> String)? = nil,
        pollTransport: PersonalizationStoryPollTransport? = nil,
        onError: ((SdkError) -> Void)? = nil,
        onClose: (() -> Void)? = nil
    ) {
        guard !code.isEmpty else { return MainThread.run { onError?(missingCode) } }
        let v3Domain = Self.v3Domain(apiV3Domain)
        // Показ ждёт сцену на экране в пределах того же таймаута, что и загрузка.
        let deadline = Date().addingTimeInterval(loadTimeout)
        load(
            sdk: sdk,
            shopId: shopId,
            what: "the block \(code)",
            request: { StoriesBlockLoader.loadFeed(sdk: $0, code: code, v3Domain: v3Domain, completion: $1) },
            onError: { onError?($0) }
        ) { resolved, feed in awaitPresenter(presenter, until: deadline) { host in
            let stories = feed.stories
            guard let host else {
                onError?(.custom(error: "Stories: nothing to present the viewer from"))
                return
            }
            let session = StoriesSession(sdk: resolved, code: code, v3Domain: v3Domain)
            session.settings = feed.settings
            session.delegate = communicationDelegate
            session.texts = texts
            session.imageLoader = imageLoader
            session.shareUrlTransform = shareUrlTransform
            session.pollTransport = pollTransport
            let start = startStoryId.flatMap { id in stories.firstIndex { $0.id == id } } ?? 0
            let viewer = session.makeViewer(stories: stories, startIndex: start)
            // Показывать нечего — показ кончился, не начавшись: пустой просмотрщик не показывается.
            guard viewer.prepareStart() else {
                onClose?()
                return
            }
            viewer.onClose = onClose
            host.personalizationTopmost.present(viewer, animated: true)
        } }
    }

    /// Ссылки «Поделиться», которые грузятся или открыты: повтор той же ссылки игнорируется.
    private static var openLinks: [StoriesShareLink] = []

    /// Ссылка «Поделиться» сторис: `https://<сайт>/<путь>?r46_stories=<код>&r46_story=<id>[&r46_slide=<id>]`,
    /// прочие параметры не мешают. Загружает кампанию из API v3 и показывает просмотрщик, как
    /// `show`: с первой сторис ответа и со слайда ссылки — он сам, если есть в ответе, иначе
    /// `start_position` сервера, в обход «первого непросмотренного»; следующие сторис — с первого
    /// непросмотренного, как в ленте. Открытый просмотрщик сторис на данных SDK — ленты, `show`
    /// или другой ссылки — закрывается перед показом. После показа уходит `shared_open`; в сторис
    /// ссылки, где показывать нечего (одни пропущенные слайды), — тоже, как в вебе, а дальше она
    /// проходится, как в ленте; до конца ответа показывать нечего — `onClose` без показа.
    ///
    /// Возвращает `true`, если это ссылка сторис и задан `apiV3Domain` (параметр, по умолчанию —
    /// глобальный), — дальше всё идёт асинхронно и кончается ровно одним колбэком, как у `show`:
    /// ошибка, 404, пустой ответ или таймаут — `onError`, без показа и событий. Иначе `false`,
    /// и ничего не происходит. Та же ссылка (код, кампания, слайд), пока грузится или открыта, —
    /// `true` без действий.
    ///
    /// Параметры — как у `show` на API v3.
    @discardableResult
    public static func handleLink(
        _ url: URL,
        sdk: PersonalizationSDK? = nil,
        shopId: String? = nil,
        apiV3Domain: String? = PersonalizationStories.apiV3Domain,
        from presenter: UIViewController? = nil,
        communicationDelegate: StoriesCommunicationProtocol? = nil,
        texts: PersonalizationStoriesTexts = PersonalizationStoriesTexts(),
        imageLoader: ((UIImageView, String) -> Void)? = nil,
        shareUrlTransform: ((String) -> String)? = nil,
        pollTransport: PersonalizationStoryPollTransport? = nil,
        onError: ((SdkError) -> Void)? = nil,
        onClose: (() -> Void)? = nil
    ) -> Bool {
        guard let link = StoriesShareLink(url: url), let v3Domain = Self.v3Domain(apiV3Domain) else { return false }
        guard !openLinks.contains(link) else { return true }
        openLinks.append(link)
        let release = { openLinks.removeAll { $0 == link } }
        let api = StoriesApiV3(domain: v3Domain)
        // Показ ждёт сцену на экране в пределах того же таймаута, что и загрузка.
        let deadline = Date().addingTimeInterval(loadTimeout)
        load(
            sdk: sdk,
            shopId: shopId,
            what: "the story \(link.storyId) of the block \(link.code)",
            request: { api.story(sdk: $0, link: link, completion: $1) },
            onError: { error in
                release()
                onError?(error)
            }
        ) { resolved, feed in awaitPresenter(presenter, until: deadline) { host in
            guard let host else {
                release()
                onError?(.custom(error: "Stories: nothing to present the viewer from"))
                return
            }
            let session = StoriesSession(sdk: resolved, code: link.code, v3Domain: v3Domain)
            session.settings = feed.settings
            session.delegate = communicationDelegate
            session.texts = texts
            session.imageLoader = imageLoader
            session.shareUrlTransform = shareUrlTransform
            session.pollTransport = pollTransport
            let other = StoriesSession.openViewer
            let viewer = session.makeViewer(stories: feed.stories, startIndex: 0, link: link)
            // Показывать нечего — показ кончился, не начавшись: пустой просмотрщик не показывается.
            guard viewer.prepareStart() else {
                // Как веб: ссылку открыли — `shared_open` уходит, хоть показывать и нечего.
                if let story = viewer.stories.first, !story.slides.isEmpty {
                    session.sharedOpened(story, story.slides[viewer.startSlideIndex(of: story)])
                }
                release()
                onClose?()
                return
            }
            viewer.onClose = {
                release()
                onClose?()
            }
            let present = {
                host.personalizationTopmost.present(viewer, animated: true) {
                    guard let story = viewer.stories.first, !story.slides.isEmpty else { return }
                    session.sharedOpened(story, story.slides[viewer.startSlideIndex(of: story)])
                }
            }
            if let other, other !== viewer, other.presentingViewController != nil {
                other.close(completion: present)
            } else {
                present()
            }
        } }
        return true
    }

    /// Корень окна на экране, когда показывать не от кого; подменяется в тестах.
    static var keyRoot: () -> UIViewController? = { UIViewController.personalizationKeyRoot }

    /// Кто покажет просмотрщик: `presenter`, иначе корень окна сцены на экране. Сцены на экране
    /// ещё нет (приложение запущено ссылкой или пушем и не вышло вперёд) — ждём её активации,
    /// но не дольше `deadline`; не дождались — `nil`. Ответ — на главной очереди.
    static func awaitPresenter(
        _ presenter: UIViewController?,
        until deadline: Date,
        _ completion: @escaping (UIViewController?) -> Void
    ) {
        if let host = presenter ?? keyRoot() { return completion(host) }
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else { return completion(nil) }
        let center = NotificationCenter.default
        var observers: [NSObjectProtocol] = []
        var finished = false
        let finish = { (host: UIViewController?) in
            guard !finished else { return }
            finished = true
            observers.forEach { center.removeObserver($0) }
            observers = []
            completion(host)
        }
        // Активация и приложения, и сцены.
        var names = [UIApplication.didBecomeActiveNotification]
        names += [UIScene.willEnterForegroundNotification, UIScene.didActivateNotification]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                if let host = keyRoot() { finish(host) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining) { finish(keyRoot()) }
    }

    /// Инстанс SDK и загрузка сторис с отказом через `loadTimeout`. Ровно один исход на главной
    /// очереди: `onLoaded` с непустыми сторис или `onError` — нет инстанса, ошибка, пусто, таймаут.
    private static func load(
        sdk: PersonalizationSDK?,
        shopId: String?,
        what: String,
        request: (PersonalizationSDK, @escaping (Result<StoriesFeed, SdkError>) -> Void) -> Void,
        onError: @escaping (SdkError) -> Void,
        onLoaded: @escaping (PersonalizationSDK, StoriesFeed) -> Void
    ) {
        let resolved: PersonalizationSDK
        do {
            resolved = try sdk ?? Rees46.instance(for: shopId)
        } catch {
            return MainThread.run { onError(.custom(error: "Stories: \(error)")) }
        }
        var finished = false
        let timeout = DispatchWorkItem {
            guard !finished else { return }
            finished = true
            onError(.custom(error: "Stories: \(what) did not load in \(Int(loadTimeout)) s"))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + loadTimeout, execute: timeout)
        request(resolved) { result in
            guard !finished else { return }
            finished = true
            timeout.cancel()
            switch result {
            case .failure(let error):
                onError(error)
            case .success(let feed) where feed.stories.isEmpty:
                onError(.custom(error: "Stories: \(what) has no stories"))
            case .success(let feed):
                onLoaded(resolved, feed)
            }
        }
    }
}
