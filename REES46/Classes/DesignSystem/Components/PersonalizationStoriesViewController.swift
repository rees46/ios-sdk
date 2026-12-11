import UIKit

/// Тексты сторис, которые хост может заменить; локализация — за хостом. Одни и те же
/// у виджета, просмотрщика и `PersonalizationStories.show`.
public struct PersonalizationStoriesTexts {
    /// Подпись над промокодом, если админка не задала свою.
    public var promoCaption: String?
    /// Тост после копирования промокода; `nil` — без тоста.
    public var promoCopiedText: String?
    /// Кнопка товарного слайда без своих кнопок.
    public var productButtonText: String
    /// Подписи переключателя товаров, если админка их не задала.
    public var showProductsText: String
    public var hideProductsText: String
    /// Кнопка повтора, когда медиа не загрузилось.
    public var retryText: String
    /// VoiceOver: крестик, включение и выключение звука.
    public var closeLabel: String?
    public var soundOnLabel: String?
    public var soundOffLabel: String?
    /// VoiceOver: «Поделиться» (API v3).
    public var shareLabel: String?
    /// Опросы на слайдах (API v3): ссылка «ответить заново», кнопка отправки без своей подписи
    /// (и кнопка комментария после оценки), ошибка отправки. Строки `labels` элемента из ленты
    /// важнее; пустые — английские тексты веба.
    public var pollReanswerText: String
    public var pollSubmitText: String
    public var pollErrorText: String
    /// Кнопки плеера API v3 (VoiceOver) и подпись папки «Сохраненные» в конце ленты; тексты веба
    /// по умолчанию — английские, локализация за хостом.
    public var likeLabel: String? = "Like"
    public var dislikeLabel: String? = "Dislike"
    public var saveLabel: String? = "Save"
    public var savedFolderTitle = "Saved"

    public init(
        promoCaption: String? = "Promo code",
        promoCopiedText: String? = "Copied",
        productButtonText: String = "More info",
        showProductsText: String = "Used products",
        hideProductsText: String = "Hide products",
        retryText: String = "Retry",
        closeLabel: String? = "Close",
        soundOnLabel: String? = "Sound on",
        soundOffLabel: String? = "Sound off"
    ) {
        self.init(
            promoCaption: promoCaption,
            promoCopiedText: promoCopiedText,
            productButtonText: productButtonText,
            showProductsText: showProductsText,
            hideProductsText: hideProductsText,
            retryText: retryText,
            closeLabel: closeLabel,
            soundOnLabel: soundOnLabel,
            soundOffLabel: soundOffLabel,
            shareLabel: "Share"
        )
    }

    /// То же с текстами «Поделиться» и опросов API v3.
    public init(
        promoCaption: String? = "Promo code",
        promoCopiedText: String? = "Copied",
        productButtonText: String = "More info",
        showProductsText: String = "Used products",
        hideProductsText: String = "Hide products",
        retryText: String = "Retry",
        closeLabel: String? = "Close",
        soundOnLabel: String? = "Sound on",
        soundOffLabel: String? = "Sound off",
        shareLabel: String? = "Share",
        pollReanswerText: String = "Answer again",
        pollSubmitText: String = "Send",
        pollErrorText: String = "Failed to send the answer. Please try again"
    ) {
        self.promoCaption = promoCaption
        self.promoCopiedText = promoCopiedText
        self.productButtonText = productButtonText
        self.showProductsText = showProductsText
        self.hideProductsText = hideProductsText
        self.retryText = retryText
        self.closeLabel = closeLabel
        self.soundOnLabel = soundOnLabel
        self.soundOffLabel = soundOffLabel
        self.shareLabel = shareLabel
        self.pollReanswerText = pollReanswerText
        self.pollSubmitText = pollSubmitText
        self.pollErrorText = pollErrorText
    }

    var slideTexts: PersonalizationStorySlideView.Texts {
        PersonalizationStorySlideView.Texts(
            productButton: productButtonText,
            promoCaption: promoCaption,
            promoCopied: promoCopiedText,
            showProducts: showProductsText,
            hideProducts: hideProductsText,
            retry: retryText,
            soundOn: soundOnLabel,
            soundOff: soundOffLabel
        )
    }
}

/// Полноэкранный просмотрщик сторис.
///
/// Источник: Figma Mobile SDK UI Kit, страница Stories (1:32), фреймы Card/Story 402x874.
/// Показывается модально во весь экран, статус-бар скрыт. Сторис листаются горизонтальным
/// свайпом, слайд — `PersonalizationStorySlideView` под шапкой `PersonalizationStoryNavigation`.
/// Решения — куда идти, когда стоять — принимает `PersonalizationStoriesViewerState`.
///
/// Поведение:
/// - слайд идёт `duration` секунд, видео — свою длину по позиции воспроизведения, GIF фона —
///   не меньше одного своего круга; отсчёт стартует, когда медиа готово (у GIF — первый кадр
///   на экране); не дождались за 10 с или не загрузилось — «Повторить»;
/// - нажатие в левой трети — назад, в правой — вперёд, в середине — ничего (в RTL края
///   наоборот); назад на первом слайде первой сторис — тот же слайд с начала, у ленты v3 —
///   закрыть, как веб (и свайп назад на первой сторис тоже); вперёд после последнего слайда
///   последней сторис — закрыть (у ленты v3 и свайп вперёд на последней сторис);
/// - пропущенные слайды ленты v3 (`PersonalizationStorySlide.isSkipped`) не показываются: их
///   сегмент прогресса остаётся, вперёд их проходят, назад через них шагают; сторис, где с её
///   слайда старта показывать нечего, проходится и досмотрена, как в вебе; пустым просмотрщик
///   не бывает (`prepareStart`);
/// - удержание и свайп — пауза; свайп вниз закрывает, у ленты v3 — длиннее 100 в направлении
///   `close_swipe` темы (вверх, вниз или любом), как веб; крестик тоже;
/// - видео-слайд ленты v3 с постером на медленной сети (`slow_network_video: poster`) — постером:
///   сеть медленная заранее (`PersonalizationStoryNetwork`) или ролик не получил данных за 3 с (тогда
///   и следующие видео этого открытия) либо не готов за 10 с при идущих данных (только этот слайд);
/// - открытый лист товаров ставит паузу и не даёт листать, нажатие мимо него его закрывает;
/// - пауза в фоне, при неактивной сцене и под чужим экраном, а также по `pause()` хоста;
///   в паузе ролик и GIF стоят на текущем кадре;
/// - медиа-слайды — в тёмной теме кита, остальные — в теме приложения;
/// - звук — на весь запуск: выключен при первом открытии, дальше как выбрал пользователь; у ленты
///   v3 — свой выбор, кнопкой сохранённый в разделе магазина.
///
/// Сеть, трекинг и ссылки — не его дело: наружу отданы колбэки. Данные SDK подключает
/// виджет `PersonalizationStories`; хост может показать просмотрщик и со своими данными.
public final class PersonalizationStoriesViewController: UIViewController {

    /// Сторис со слайдами: пустые отбрасываются при создании.
    public internal(set) var stories: [PersonalizationStory]

    /// Индекс сторис на экране.
    public var currentIndex: Int { state.story }

    /// Тексты кита.
    public var texts = PersonalizationStoriesTexts()

    /// Загрузчик картинок: аватары, фоны, товары. `nil` — встроенный с дисковым кэшем.
    public var imageLoader: ((UIImageView, String) -> Void)?

    /// С какого слайда открыть сторис. `nil` — с `startPosition`.
    public var startSlide: ((PersonalizationStory) -> Int)?

    // MARK: - События

    /// Слайд показан на остановившейся странице — событие `view` для трекинга: на каждый показ,
    /// и при возврате; у слайда v3 — и при повторе первого слайда с начала.
    public var onSlideView: ((PersonalizationStory, PersonalizationStorySlide) -> Void)?

    /// Нажата кнопка слайда.
    public var onButtonTap: ((PersonalizationStory, PersonalizationStorySlide, PersonalizationStorySlide.Button) -> Void)?

    /// Нажата шапка слайда (элемент `header`, API v3).
    public var onHeaderTap: ((PersonalizationStory, PersonalizationStorySlide, PersonalizationStorySlide.Header) -> Void)?

    /// Нажат товар: кнопка товарного слайда без своих кнопок, карточка карусели. Картинка
    /// товара не нажимается — касание по ней листает слайд.
    public var onProductTap: ((PersonalizationStory, PersonalizationStorySlide, PersonalizationStorySlide.Offer) -> Void)?

    /// Промокод скопирован — из блока цены или из текстового блока.
    public var onPromoCopied: ((PersonalizationStory, PersonalizationStorySlide, String) -> Void)?

    /// Нажата «Поделиться» — событие `share` для трекинга, сразу, до выбора в окне. Окно
    /// «Поделиться» просмотрщик показывает сам: у слайда со ссылкой API v3
    /// (`PersonalizationStory.shareUrl(of:)`) в шапке кнопка «Поделиться» — системное окно с
    /// одной ссылкой, слайд стоит, пока оно открыто.
    public var onShare: ((PersonalizationStory, PersonalizationStorySlide) -> Void)?

    /// Ссылка слайда прямо перед окном «Поделиться»: в окно уходит то, что вернёт, например
    /// ссылка со схемой приложения. `nil` — ссылка как есть. Кнопку и событие `share` не меняет.
    public var shareUrlTransform: ((String) -> String)?

    /// Транспорт опросов слайдов; `nil` — опросы не рисуются. Виджет `PersonalizationStories`
    /// ставит клиент API v3 своей ленты сам.
    ///
    /// Опрос слайда (`PersonalizationStorySlide.poll`) — карточкой: слайд стоит, пока карточку
    /// трогают, в её поле курсор или ответ отправляется; касание с карточки не листает и не
    /// закрывает, тап мимо при клавиатуре только прячет её.
    public var pollTransport: PersonalizationStoryPollTransport?

    /// Магазин ответов опросов этого запуска (общих у всех просмотрщиков); виджет ставит свой.
    public var pollShopId = ""

    /// Устройство, под которым ответ опроса сохраняется на устройстве (на момент показа слайда);
    /// пустое — не сохраняется. Виджет ставит `did` своего SDK.
    var pollDeviceId: () -> String = { "" }

    /// Хранилище магазина для сохранённых ответов опросов; `nil` — только память запуска.
    var pollDefaults: UserDefaults?

    /// Отправка ответов виджетов слайдов (`widget_answers` ленты v3); `nil` — виджеты не рисуются.
    /// Ставит сессия ленты v3.
    var widgetTransport: StoryWidgetTransport?
    /// Ответы виджетов до перезагрузки ленты: у виджета — общие с его лентой.
    var widgetAnswers = StoryWidgetAnswers()
    /// Сервер принял новый ответ на виджет (не прежний из `409`) — событие `widget_answer`.
    var onWidgetAnswer: ((PersonalizationStory, PersonalizationStorySlide, PersonalizationStoryWidget, PersonalizationStoryWidget.Reply) -> Void)?
    /// Отложенный переход после ответа виджета; подменяется в тестах.
    var schedule: StoriesVideoStartWatch.Schedule = StoriesVideoStartWatch.mainQueue
    /// Сколько раз слайд становился текущим: отложенный переход виджета не идёт, если со слайда ушли.
    private(set) var shownSlides = 0
    private var cancelGoto: (() -> Void)?

    /// Просмотрщик закрывается.
    public var onClose: (() -> Void)?

    /// Из сторис ушли вперёд: досмотрели последний слайд (`throughEnd`) — к следующей сторис или
    /// закрытию — или свайпнули к следующей. Лента v3 по нему считает сторис просмотренной.
    var onStoryLeftForward: ((PersonalizationStory, _ throughEnd: Bool) -> Void)?

    /// Досмотрен последний слайд сторис — таймером, тапом «вперёд» или концом ролика (`complete`
    /// API v3). Свайп на следующую сторис — не досмотр.
    var onStoryComplete: ((PersonalizationStory) -> Void)?

    /// Просмотрщик закрывается со слайдом на экране (`close` API v3): крестиком, свайпом, после
    /// последнего слайда, перед переходом по ссылке или убранный хостом.
    var onDismiss: ((PersonalizationStory, PersonalizationStorySlide) -> Void)?

    /// Кнопки плеера API v3 (`PersonalizationStoriesSettings.actions`) и их цвета; пусто — кнопок
    /// нет. Ставит сессия ленты v3.
    var actions: [PersonalizationStoryAction] = []
    var actionColor: UIColor?
    var actionActiveColor: UIColor?

    /// Каким вертикальным свайпом закрывается плеер ленты v3 (`close_swipe`); старая лента — только
    /// вниз, как раньше. Ставит сессия ленты v3.
    var closeSwipe: PersonalizationStoriesSettings.CloseSwipe = .any

    /// Видео-слайд на медленной сети (`slow_network_video`) — постером; `nil` — видео всегда (старая
    /// лента и данные хоста). Ставит сессия ленты v3.
    var slowNetworkVideo: PersonalizationStoriesSettings.SlowNetworkVideo?

    /// Ролик в этом открытии плеера так и не получил данных: следующие видео-слайды — сразу
    /// постером. Живёт, пока открыт плеер.
    private(set) var slowNetwork = false

    /// Нажата кнопка плеера: кампания уже с новым состоянием (`reaction`, `favorite`), слайд —
    /// на экране. Событие API v3 шлёт сессия.
    var onAction: ((PersonalizationStory, PersonalizationStorySlide, PersonalizationStoryAction) -> Void)?

    /// Доля показанного текущего слайда, 0…1, как у полосы прогресса (`view_time`). Новый слайд
    /// начинается с нуля сразу после `onSlideView`: в нём прежний слайд ещё со своей долей.
    private(set) var slideProgress: CGFloat = 0

    /// Выбор звука этого просмотрщика: общий на весь запуск (старая лента, данные хоста) или
    /// свой у ленты v3, сохранённый кнопкой в разделе магазина (`StoriesSession`).
    var muteChoice = PersonalizationStoryAudio.shared.processChoice

    /// Видео сейчас без звука: так выбрал пользователь (у старой ленты выбор общий на весь запуск,
    /// у ленты v3 — свой) или звук забрала система — выдернули наушники, прервал звонок.
    public var isMuted: Bool { muteChoice.isMuted || PersonalizationStoryAudio.shared.isSilenced }

    var state: PersonalizationStoriesViewerState
    let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: nil)
    var pages: [Int: PersonalizationStoryPageViewController] = [:]
    weak var activePage: PersonalizationStoryPageViewController?
    var isTransitioning = false
    /// С какой сторис начать, уже решено (`prepareStart`); `hasStart` — есть что показать.
    private(set) var isStartPrepared = false
    private(set) var hasStart = false
    var hasAppeared = false
    var isDismissed = false
    var closeCompletions: [() -> Void] = []
    var displayLink: CADisplayLink?
    var lastTimestamp: CFTimeInterval?
    var observers: [NSObjectProtocol] = []

    /// Сдвиг или скорость свайпа вниз, после которых просмотрщик закрывается.
    static let closeDistance: CGFloat = 120
    static let closeVelocity: CGFloat = 800

    public init(stories: [PersonalizationStory], startIndex: Int = 0) {
        // Кампании-ссылки плеер не показывает: листание, соседи и автозапуск их проходят.
        let playable = stories.filter { !$0.slides.isEmpty && !$0.isLink }
        // Запрошенная кампания не для плеера — первая показываемая после неё.
        let requested = stories.indices.contains(startIndex)
            ? stories[startIndex...].first { !$0.slides.isEmpty && !$0.isLink }?.id
            : nil
        self.stories = playable
        let start = playable.firstIndex { $0.id == requested } ?? 0
        self.state = PersonalizationStoriesViewerState(
            slideCounts: playable.map(\.slides.count),
            story: start,
            skipped: playable.map { story in Set(story.slides.indices.filter { story.slides[$0].isSkipped }) },
            closesFromStart: playable.contains { $0.slides.contains(where: \.isV3) }
        )
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalPresentationCapturesStatusBarAppearance = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        displayLink?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    public override var prefersStatusBarHidden: Bool { true }

    public override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone ? .portrait : .all
    }
}

// MARK: - Жизненный цикл и управление

extension PersonalizationStoriesViewController {

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        pager.dataSource = self
        pager.delegate = self
        addChild(pager)
        pager.view.frame = view.bounds
        pager.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pager.view)
        pager.didMove(toParent: self)
        if !isStartPrepared { hasStart = prepareStart() }
        if hasStart {
            pager.setViewControllers([page(at: state.story)], direction: .forward, animated: false)
        }

        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.delegate = self
        view.addGestureRecognizer(pan)
        // Горизонтальный свайп сторис ждёт, пока не станет ясно, что это не свайп вниз.
        pagerScrollView?.panGestureRecognizer.require(toFail: pan)
        // Свайп назад на первой сторис и вперёд на последней — закрыть (лента v3, `swipeEnded`).
        pagerScrollView?.panGestureRecognizer.addTarget(self, action: #selector(pagerPanned(_:)))
        observeSystem()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard hasStart else {
            close()
            return
        }
        if !hasAppeared {
            hasAppeared = true
            PersonalizationStoryAudio.shared.begin(choice: muteChoice)
            startClock()
            if let page = pager.viewControllers?.first as? PersonalizationStoryPageViewController {
                settle(on: page)
            }
        }
        setPaused(.hidden, false)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // Не закрытие — значит, просмотрщик накрыл другой экран.
        if !state.isClosing { setPaused(.hidden, true) }
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Хост убрал просмотрщик сам, а не через `close()`: звук всё равно возвращается.
        guard isBeingDismissed, state.close() else { return }
        wrapUp()
        isDismissed = true
        runCloseCompletions()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        applySafeInsets()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applySafeInsets()
    }

    /// Безопасная зона экрана — страницам явно: они лежат в прокрутке `UIPageViewController`,
    /// и своя безопасная зона до них не доходит. Пересчитывается при повороте и смене зоны.
    private func applySafeInsets() {
        let insets = view.safeAreaInsets
        pages.values.forEach { $0.safeInsets = insets }
    }

    var pagerScrollView: UIScrollView? {
        pager.view.subviews.compactMap { $0 as? UIScrollView }.first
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
    public var soundOnLabel: String? {
        get { texts.soundOnLabel }
        set { texts.soundOnLabel = newValue }
    }
    public var soundOffLabel: String? {
        get { texts.soundOffLabel }
        set { texts.soundOffLabel = newValue }
    }
    public var shareLabel: String? {
        get { texts.shareLabel }
        set { texts.shareLabel = newValue }
    }

    // MARK: - Управление хостом

    /// Закрывает просмотрщик; `completion` — после закрытия. Повторный вызов во время
    /// закрытия не теряет свой `completion`: все зовутся по порядку, когда экран ушёл.
    public func close(completion: (() -> Void)? = nil) {
        if let completion { closeCompletions.append(completion) }
        guard state.close() else {
            if isDismissed { runCloseCompletions() }
            return
        }
        wrapUp()
        guard presentingViewController != nil else {
            isDismissed = true
            runCloseCompletions()
            return
        }
        dismiss(animated: true) { [weak self] in
            self?.isDismissed = true
            self?.runCloseCompletions()
        }
    }

    /// Просмотр кончился: часы, видео и звук отпускаются, хост узнаёт о закрытии.
    private func wrapUp() {
        view.endEditing(true)
        stopClock()
        activePage?.slideView?.pause()
        if hasAppeared { PersonalizationStoryAudio.shared.end(choice: muteChoice) }
        if hasAppeared, let page = activePage, let slide = page.currentSlide { onDismiss?(page.story, slide) }
        onClose?()
    }

    private func runCloseCompletions() {
        let completions = closeCompletions
        closeCompletions = []
        completions.forEach { $0() }
    }

    /// Перейти к сторис по индексу. Сторис, где показывать нечего (одни пропущенные слайды ленты
    /// v3), проходится, как в вебе: она просмотрена, дальше — следующая; дальше нечего — закрыть.
    public func open(at index: Int) {
        guard stories.indices.contains(index), index != state.story, !state.isClosing else { return }
        guard let target = passStories(from: index) else { return close() }
        guard target != state.story else { return }
        move(to: target, forward: target > state.story)
    }

    /// Перейти к сторис по id.
    public func open(storyId: String) {
        guard let index = stories.firstIndex(where: { $0.id == storyId }) else { return }
        open(at: index)
    }

    /// Кампания `id` изменилась (реакция, избранное): у просмотрщика и его страниц — новая.
    func updateStory(_ id: String, _ change: (inout PersonalizationStory) -> Void) {
        guard let index = stories.firstIndex(where: { $0.id == id }) else { return }
        change(&stories[index])
        pages[index]?.story = stories[index]
    }

    /// Слайд кампании `id` на экране; кампания не на экране — `nil`.
    func currentSlide(ofStory id: String) -> PersonalizationStorySlide? {
        guard let page = activePage, page.story.id == id else { return nil }
        return page.currentSlide
    }

    /// Пауза от хоста: отсчёт и видео стоят до `resume()`.
    public func pause() {
        setPaused(.host, true)
    }

    public func resume() {
        setPaused(.host, false)
    }
}

// MARK: - Страницы и переходы

extension PersonalizationStoriesViewController {

    /// Слайд, с которого открывается сторис: по просмотренности, в пределах сторис; пропущенный
    /// слайд ленты v3 — следующий показываемый. Показывать нечего — запрошенный.
    func startSlideIndex(of story: PersonalizationStory) -> Int {
        let requested = requestedStart(of: story)
        guard let index = stories.firstIndex(where: { $0.id == story.id }) else { return requested }
        return state.shownSlide(story: index, from: requested) ?? requested
    }

    private func requestedStart(of story: PersonalizationStory) -> Int {
        let requested = startSlide?(story) ?? story.startPosition
        return min(max(requested, 0), story.slides.count - 1)
    }

    /// В сторис есть что показать с её слайда старта: после него не одни пропущенные слайды.
    func hasShownSlide(_ index: Int) -> Bool {
        stories.indices.contains(index) && state.shownSlide(story: index, from: requestedStart(of: stories[index])) != nil
    }

    /// Сторис для показа, идя вперёд с `index`: первая, где есть что показать. Пройденные — где
    /// после слайда старта одни пропущенные слайды — досмотрены (`onStoryLeftForward`), как в вебе
    /// (`next()` проходит их до конца). `nil` — до конца ленты показывать нечего.
    func passStories(from index: Int) -> Int? {
        var current = index
        while stories.indices.contains(current) {
            if hasShownSlide(current) { return current }
            onStoryLeftForward?(stories[current], true)
            current += 1
        }
        return nil
    }

    /// Сторис для показа, идя назад с `index`: сторис, где показывать нечего, — шагом назад.
    /// Только поиск, без отметок; `nil` — до начала ленты показывать нечего.
    func previousStory(from index: Int) -> Int? {
        stride(from: index, through: 0, by: -1).first { hasShownSlide($0) }
    }

    /// Шаг назад с `index`: сторис, где показывать нечего, пройдены и досмотрены, как и вперёд
    /// (`onStoryLeftForward`). `nil` — до начала ленты показывать нечего: просмотрщик закрывают.
    func stepBack(from index: Int) -> Int? {
        let target = previousStory(from: index)
        markPassed(from: (target ?? -1) + 1, to: index)
        return target
    }

    /// Сторис `from...to`, где показывать нечего, пройдены и досмотрены.
    private func markPassed(from lower: Int, to upper: Int) {
        guard lower <= upper else { return }
        for index in lower...upper where stories.indices.contains(index) && !hasShownSlide(index) {
            onStoryLeftForward?(stories[index], true)
        }
    }

    /// Свайп между сторис кончился там, где листать некуда, — у ленты v3 он закрывает
    /// просмотрщик, как в вебе. Назад на первой сторис, где есть что показать (`prev` при
    /// `i <= 0`): сторис перед ней, где показывать нечего, пройдены и досмотрены. Вперёд на
    /// последней (`next` у последней): она досмотрена (`onStoryLeftForward`, не до конца), сторис
    /// после неё, где показывать нечего, — тоже. Туда, где сторис есть, листает сам пейджер.
    /// `translation` — сдвиг пальца: назад — к началу ленты по направлению письма; свайп — не
    /// короче `swipeDistance` и больше по ширине, чем по высоте.
    func swipeEnded(translation: CGPoint) {
        guard state.closesFromStart, state.canSwipe, !isTransitioning, !isPollEditing,
              let page = activePage, page.storyIndex == state.story else { return }
        let rightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let back = rightToLeft ? -translation.x : translation.x
        guard abs(back) > Self.swipeDistance, abs(back) > abs(translation.y) else { return }
        if back > 0 {
            guard page.storyIndex == 0 || previousStory(from: page.storyIndex - 1) == nil else { return }
            markPassed(from: 0, to: page.storyIndex - 1)
        } else {
            guard nextStory(after: page.storyIndex) == nil else { return }
            onStoryLeftForward?(page.story, false)
            markPassed(from: page.storyIndex + 1, to: stories.count - 1)
        }
        close()
    }

    /// Свайп короче этого — не свайп, как `swipeLength` веба.
    static let swipeDistance: CGFloat = 100

    /// Закрывает ли вертикальный свайп просмотрщик. Лента v3 — как веб: вверх или вниз длиннее
    /// `swipeDistance` и больше по высоте, чем по ширине. Старая — как раньше: вниз длиннее
    /// `closeDistance` или быстрее `closeVelocity`.
    func closesOnVerticalSwipe(translation: CGPoint, velocity: CGPoint) -> Bool {
        if state.closesFromStart {
            return Self.closesBySwipe(closeSwipe, translation: translation)
        }
        return max(0, translation.y) > Self.closeDistance || velocity.y > Self.closeVelocity
    }

    /// Свайп закрытия ленты v3, как `closesBySwipe` веба: вертикальный (по высоте больше, чем по
    /// ширине), длиннее `swipeDistance` и в направлении `close_swipe` — вниз, вверх или любом.
    static func closesBySwipe(_ direction: PersonalizationStoriesSettings.CloseSwipe, translation: CGPoint) -> Bool {
        guard abs(translation.y) > swipeDistance, abs(translation.y) > abs(translation.x) else { return false }
        switch direction {
        case .any: return true
        case .down: return translation.y > 0
        case .up: return translation.y < 0
        }
    }

    /// Сдвиг страницы за пальцем при свайпе закрытия: только в сторону, которой плеер закрывается.
    func closeSwipeOffset(_ translation: CGFloat) -> CGFloat {
        guard state.closesFromStart else { return max(0, translation) }
        switch closeSwipe {
        case .any: return translation
        case .down: return max(0, translation)
        case .up: return min(0, translation)
        }
    }

    /// Начинается ли свайп закрытия: скорость заметно вертикальная и в сторону закрытия.
    func beginsCloseSwipe(velocity: CGPoint) -> Bool {
        let vertical: CGFloat
        if !state.closesFromStart {
            vertical = velocity.y
        } else {
            switch closeSwipe {
            case .any: vertical = abs(velocity.y)
            case .down: vertical = velocity.y
            case .up: vertical = -velocity.y
            }
        }
        return vertical > 0 && vertical > abs(velocity.x)
    }

    // MARK: Медленная сеть

    /// Видео-слайд можно показать постером: настройка разрешает и постер задан.
    func canUsePoster(_ slide: PersonalizationStorySlide) -> Bool {
        guard slowNetworkVideo == .poster, slide.preview != nil, case .video? = slide.media else { return false }
        return true
    }

    /// Видео-слайд — сразу постером: сеть медленная заранее или ролик в этом открытии не получил данных.
    func usesPoster(_ slide: PersonalizationStorySlide) -> Bool {
        canUsePoster(slide) && (slowNetwork || PersonalizationStoryNetwork.isKnownSlow())
    }

    /// Ролик страницы заменён постером: `noData` — сеть не тянет, следующие видео — постером; слайд
    /// на экране снова ждёт медиа — картинку постера.
    func posterShown(on page: PersonalizationStoryPageViewController, noData: Bool) {
        if noData { slowNetwork = true }
        guard page === activePage, !state.isClosing else { return }
        state.retry()
        sync()
    }

    /// Решить, с какой сторис начать показ, — до показа: сторис, где показывать нечего, проходятся
    /// вперёд и считаются досмотренными, как в вебе. `false` — показывать нечего: просмотрщик не
    /// показывают (пустого экрана нет). Зовётся один раз — хостом сессии перед `present` или
    /// самим просмотрщиком при загрузке.
    @discardableResult
    func prepareStart() -> Bool {
        guard !isStartPrepared else { return hasStart }
        isStartPrepared = true
        guard let target = passStories(from: state.story) else { return false }
        state.begin(story: target)
        hasStart = true
        return true
    }

    func page(at index: Int) -> PersonalizationStoryPageViewController {
        if let cached = pages[index] { return cached }
        let story = stories[index]
        let page = PersonalizationStoryPageViewController(story: story, storyIndex: index, startSlide: startSlideIndex(of: story), viewer: self)
        if isViewLoaded { page.safeInsets = view.safeAreaInsets }
        pages[index] = page
        return page
    }

    /// Страница остановилась на экране: её сторис становится текущей. Сторис, в которую
    /// вернулись, открывается по просмотренности заново.
    func settle(on page: PersonalizationStoryPageViewController) {
        guard page !== activePage, !state.isClosing else { return }
        activePage?.deactivate()
        let start = startSlideIndex(of: page.story)
        if page.slideIndex != start || page.slideView == nil { page.show(start) }
        activePage = page
        state.enter(story: page.storyIndex, slide: page.slideIndex, mediaReady: page.slideView?.isMediaReady ?? true)
        slideBecameCurrent()
        evictDistantPages()
    }

    func apply(_ command: PersonalizationStoriesViewerState.Command) {
        guard let page = activePage else { return }
        switch command {
        case .none:
            return
        case .showSlide(let index):
            page.show(index)
            state.enter(slide: index, mediaReady: page.slideView?.isMediaReady ?? true)
            slideBecameCurrent()
        case .showStory(let index, let forward):
            if forward {
                state.clearJumps(story: page.storyIndex)
                onStoryComplete?(page.story)
                onStoryLeftForward?(page.story, true)
                // Сторис, где показывать нечего, проходятся и досмотрены; дальше нечего — закрыть.
                guard let target = passStories(from: index) else { return close() }
                move(to: target, forward: true)
            } else {
                // Назад через сторис, где показывать нечего, — шагом, они досмотрены; до начала
                // нечего — закрыть.
                guard let target = stepBack(from: index) else { return close() }
                move(to: target, forward: false)
            }
        case .restartSlide:
            state.restart()
            page.slideView?.restart()
            page.navigation.progress.progress = 0
            // Слайд v3 показан снова — снова `view`: повторы склеивает сервер, как у веба.
            // Старая лента шлёт как раньше.
            if let slide = page.currentSlide, slide.isV3 { onSlideView?(page.story, slide) }
            slideProgress = 0
        case .close:
            // Досмотрен последний слайд последней сторис.
            state.clearJumps(story: page.storyIndex)
            onStoryComplete?(page.story)
            onStoryLeftForward?(page.story, true)
            close()
        case .closeFromStart:
            close()
        case .closeSheet:
            page.slideView?.collapseProducts()
        case .mediaFailed:
            page.slideView?.setRetryVisible(true)
        case .retryMedia:
            page.slideView?.setRetryVisible(false)
            page.slideView?.loadMedia()
        }
        sync()
    }

    func move(to index: Int, forward: Bool) {
        guard !isTransitioning, !state.isClosing, stories.indices.contains(index) else { return }
        isTransitioning = true
        state.setPaused(.drag, true)
        sync()
        let target = page(at: index)
        let direction: UIPageViewController.NavigationDirection = forward ? .forward : .reverse
        pager.setViewControllers([target], direction: direction, animated: true) { [weak self] _ in
            guard let self else { return }
            // После анимированной смены UIPageViewController помнит старых соседей и при
            // следующем свайпе может отдать не ту страницу — перевыставляется без анимации.
            DispatchQueue.main.async {
                self.pager.setViewControllers([target], direction: direction, animated: false)
                self.isTransitioning = false
                self.state.setPaused(.drag, false)
                self.settle(on: target)
                self.sync()
            }
        }
    }

    /// Слайд стал текущим: событие `view`, заранее — медиа следующего слайда.
    private func slideBecameCurrent() {
        guard let page = activePage, let slide = page.currentSlide else { return }
        shownSlides += 1
        cancelGoto?()
        cancelGoto = nil
        // Перепрыгнутые виджетом слайды — пустые полоски.
        page.navigation.progress.skipped = state.jumpedOver(story: page.storyIndex)
        page.slideView?.setRetryVisible(false)
        // Видео на медленной сети — постером; иначе наблюдаем за стартом ролика.
        if usesPoster(slide), page.slideView?.isPoster == false {
            page.slideView?.showPoster(noData: false)
        } else if canUsePoster(slide) {
            page.slideView?.watchVideoStart()
        }
        onSlideView?(page.story, slide)
        slideProgress = 0
        prefetch(after: page)
        sync()
    }

    /// Медиа следующего слайда — в кэш: картинка целиком, у ролика — начало.
    private func prefetch(after page: PersonalizationStoryPageViewController) {
        let next: PersonalizationStorySlide?
        if let index = state.shownSlide(story: page.storyIndex, from: page.slideIndex + 1) {
            next = page.story.slides[index]
        } else if let index = nextStory(after: page.storyIndex) {
            let story = stories[index]
            next = story.slides[startSlideIndex(of: story)]
        } else {
            next = nil
        }
        guard let next else { return }
        switch next.media {
        case .image(let url):
            if imageLoader == nil { PersonalizationStoryImages.shared.prefetch(url) }
        case .video(let url):
            // Постером — только картинка: ролик на медленной сети не грузится.
            if !usesPoster(next) { PersonalizationStoryVideos.shared.prefetchHead(url) }
            if imageLoader == nil { PersonalizationStoryImages.shared.prefetch(next.preview) }
        case .none:
            break
        }
    }

    /// Страницы дальше соседних отпускают плееры и уходят из памяти.
    private func evictDistantPages() {
        for (index, page) in pages where abs(index - state.story) > 1 {
            page.release()
            pages[index] = nil
        }
    }

    func setPaused(_ reason: PersonalizationStoriesViewerState.PauseReason, _ paused: Bool) {
        state.setPaused(reason, paused)
        sync()
    }

    /// Видео, свайпы и «Повторить» — по состоянию.
    func sync() {
        guard let slideView = activePage?.slideView else { return }
        if state.isRunning {
            slideView.play()
        } else {
            slideView.pause()
        }
        slideView.setRetryVisible(state.hasFailed)
        pagerScrollView?.isScrollEnabled = state.canSwipe && !isTransitioning && !isPollEditing
        if state.isRunning { lastTimestamp = nil }
    }
}

// MARK: - Часы и события страниц

extension PersonalizationStoriesViewController {

    /// Самый длинный шаг часов: после паузы кадров (фон, тяжёлая отрисовка) слайд не перескакивает.
    static let maxTick: CFTimeInterval = 0.25

    func startClock() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTimestamp = nil
    }

    func stopClock() {
        displayLink?.invalidate()
        displayLink = nil
    }

    fileprivate func tick(_ timestamp: CFTimeInterval) {
        let delta = lastTimestamp.map { min(timestamp - $0, Self.maxTick) } ?? 0
        lastTimestamp = timestamp
        guard let page = activePage, let slideView = page.slideView else { return }
        slideView.pollReadiness()
        // Ролик известной длины ведёт прогресс сам, остальное — по таймеру слайда
        // (у GIF — не короче его круга).
        let videoClock = slideView.isVideo && slideView.videoDuration != nil
        let duration = slideView.timerDuration
        let command = state.tick(delta, duration: videoClock ? nil : duration, isVideo: slideView.isVideo)
        page.navigation.progress.progress = videoClock
            ? (slideView.videoProgress ?? 0)
            : state.progress(duration: duration)
        slideProgress = page.navigation.progress.progress
        apply(command)
    }

    // MARK: События текущей страницы

    func handleTap(at x: CGFloat, width: CGFloat, from page: PersonalizationStoryPageViewController) {
        guard page === activePage else { return }
        // Открыта клавиатура опроса: тап мимо карточки только прячет её.
        if page.slideView?.pollViews.contains(where: { $0.dismissKeyboard() }) == true { return }
        let rightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        apply(state.tap(x: x, width: width, rightToLeft: rightToLeft))
    }

    func handleHold(_ holding: Bool) {
        setPaused(.hold, holding)
    }

    func mediaReady(on page: PersonalizationStoryPageViewController) {
        guard page === activePage else { return }
        state.mediaReady()
        sync()
    }

    func mediaFailed(on page: PersonalizationStoryPageViewController) {
        guard page === activePage else { return }
        state.mediaFailed()
        sync()
    }

    func retryTapped(on page: PersonalizationStoryPageViewController) {
        guard page === activePage, !state.isClosing else { return }
        state.retry()
        page.slideView?.setRetryVisible(false)
        page.slideView?.loadMedia()
        sync()
    }

    func videoEnded(on page: PersonalizationStoryPageViewController) {
        guard page === activePage else { return }
        apply(state.next())
    }

    /// Ролик остановила система, а не состояние: звук забран — ролик идёт дальше без него.
    func playbackStoppedBySystem(on page: PersonalizationStoryPageViewController) {
        guard page === activePage, !state.isClosing else { return }
        PersonalizationStoryAudio.shared.playbackStoppedBySystem()
    }

    func productsToggled(_ expanded: Bool, on page: PersonalizationStoryPageViewController) {
        guard page === activePage else { return }
        state.setSheetOpen(expanded)
        sync()
    }

    func buttonTapped(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ button: PersonalizationStorySlide.Button) {
        guard !state.isClosing else { return }
        onButtonTap?(story, slide, button)
    }

    func productTapped(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ offer: PersonalizationStorySlide.Offer) {
        guard !state.isClosing else { return }
        onProductTap?(story, slide, offer)
    }

    func headerTapped(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ header: PersonalizationStorySlide.Header) {
        guard !state.isClosing else { return }
        onHeaderTap?(story, slide, header)
    }

    func promoCopied(_ story: PersonalizationStory, _ slide: PersonalizationStorySlide, _ code: String) {
        guard !state.isClosing else { return }
        onPromoCopied?(story, slide, code)
    }

    /// Кнопка плеера: лайк и дизлайк — повторное нажатие снимает реакцию, другое — переключает;
    /// «Сохранить» — сохраняет или убирает. Состояние меняется сразу, на странице тоже; слайд не
    /// листается и не стоит.
    func actionTapped(_ action: PersonalizationStoryAction, on page: PersonalizationStoryPageViewController) {
        guard page === activePage, !state.isClosing, let slide = page.currentSlide else { return }
        let id = page.story.id
        updateStory(id) { story in
            switch action {
            case .like: story.reaction = PersonalizationStoryAction.nextReaction(story.reaction, .like)
            case .dislike: story.reaction = PersonalizationStoryAction.nextReaction(story.reaction, .dislike)
            case .save: story.favorite.toggle()
            }
        }
        guard let story = stories.first(where: { $0.id == id }) else { return }
        onAction?(story, slide, action)
    }

    /// «Поделиться»: слайд встаёт на свою паузу, `onShare` — сразу, потом системное окно
    /// с одной ссылкой; окно закрылось (поделились или нет) — пауза снимается.
    func shareTapped(on page: PersonalizationStoryPageViewController) {
        guard page === activePage, !state.isClosing, presentedViewController == nil,
              let slide = page.currentSlide, let url = page.story.shareUrl(of: slide) else { return }
        setPaused(.share, true)
        onShare?(page.story, slide)
        let sheet = UIActivityViewController(activityItems: [shareItem(for: url)], applicationActivities: nil)
        // На iPad окно — поповер, и без источника оно падает: источник — сама кнопка.
        if let popover = sheet.popoverPresentationController {
            let anchor = page.navigation.shareAnchor
            popover.sourceView = anchor
            popover.sourceRect = anchor.bounds
        }
        sheet.completionWithItemsHandler = { [weak self] _, _, _, _ in
            MainThread.run { self?.setPaused(.share, false) }
        }
        present(sheet, animated: true)
    }

    // MARK: Опрос

    /// Карточки опросов слайда — по одной на каждый опрос, как в вебе; без транспорта — ни одной.
    /// Ответ — по `StoryPollStore`: из свежей ленты, иначе этого запуска, иначе из ленты, иначе
    /// сохранённый на устройстве.
    func makePollViews(story: PersonalizationStory, slide: PersonalizationStorySlide) -> [PersonalizationStoryPollView] {
        guard let pollTransport else { return [] }
        let did = pollDeviceId()
        return slide.polls.map { poll in
            let controller = StoryPollController(
                poll: poll,
                storyId: story.id,
                slideId: slide.id,
                shopId: pollShopId,
                did: did,
                texts: StoryPollTexts(host: texts, labels: poll.labels),
                transport: pollTransport,
                defaults: pollDefaults
            )
            return PersonalizationStoryPollView(controller: controller)
        }
    }

    /// Карточку держат — слайд стоит на своей причине паузы, пока его держит хоть одна карточка
    /// слайда. Ход вернётся, когда причин не останется; при смене слайда причину снимает состояние.
    func pollHeld(_ hold: Bool, on page: PersonalizationStoryPageViewController) {
        guard page === activePage, !state.isClosing else { return }
        let others = page.slideView?.pollViews.contains { $0.controller.isAttached && $0.controller.hold } ?? false
        setPaused(.poll, hold || others)
    }

    /// Курсор в поле опроса: сторис не листаются, свайп вниз не закрывает.
    func pollEditingChanged(on page: PersonalizationStoryPageViewController) {
        guard page === activePage else { return }
        sync()
    }

    /// Палец на карточке при раскрытом листе товаров — лист сворачивается, как от тапа мимо.
    func pollPressed(on page: PersonalizationStoryPageViewController) {
        guard page === activePage, state.isSheetOpen else { return }
        state.setSheetOpen(false)
        apply(.closeSheet)
    }

    var isPollEditing: Bool {
        activePage?.slideView?.pollViews.contains(where: \.isEditing) ?? false
    }

    // MARK: Виджет

    /// Карточки виджетов слайда, которые SDK умеет рисовать (`StoryWidgetRenderers`), с индексом
    /// виджета в слайде; без транспорта — ни одной. Ответ — отправленный за ход ленты, иначе из ленты.
    func makeWidgetViews(story: PersonalizationStory, slide: PersonalizationStorySlide) -> [(index: Int, view: PersonalizationStoryWidgetView)] {
        guard let widgetTransport, slide.isFreeLayout else { return [] }
        return slide.widgets.enumerated().compactMap { index, widget in
            guard let renderer = StoryWidgetRenderers.renderer(for: widget) else { return nil }
            let labels = PersonalizationStoryPoll.Labels(
                reanswer: widget.labels["reanswer"],
                error: widget.labels["error"],
                submit: widget.labels["submit"]
            )
            let controller = StoryWidgetController(
                widget: widget,
                storyId: story.id,
                slideId: slide.id,
                texts: StoryPollTexts(host: texts, labels: labels),
                transport: widgetTransport,
                store: widgetAnswers
            )
            return (index, PersonalizationStoryWidgetView(controller: controller, renderer: renderer))
        }
    }

    /// Карточку виджета трогают или ответ уходит — слайд стоит, пока его держит хоть одна карточка.
    func widgetHeld(_ hold: Bool, on page: PersonalizationStoryPageViewController) {
        guard page === activePage, !state.isClosing else { return }
        let others = page.slideView?.widgetViews.contains { $0.controller.isAttached && $0.controller.hold } ?? false
        setPaused(.widget, hold || others)
    }

    /// Сервер принял ответ: баллы кампании, событие `widget_answer` (только новый ответ) и переход
    /// по `goto_slide_id` — через 0,4 с, а при показе долей через 1,5 с, если зритель ещё на слайде.
    func widgetAnswered(
        _ reply: PersonalizationStoryWidget.Reply,
        isNew: Bool,
        widget: PersonalizationStoryWidget,
        story: PersonalizationStory,
        slide: PersonalizationStorySlide,
        on page: PersonalizationStoryPageViewController
    ) {
        if let score = reply.widgetScore { updateStory(story.id) { $0.widgetScore = score } }
        // Кампания — с новой оценкой и с тем, что изменилось после показа слайда (лайк, избранное).
        let current = stories.first { $0.id == story.id } ?? story
        if isNew { onWidgetAnswer?(current, slide, widget, reply) }
        guard let target = widget.gotoSlide(after: reply), page === activePage, page.currentSlide?.id == slide.id,
              !state.isClosing else { return }
        let shown = shownSlides
        cancelGoto?()
        cancelGoto = schedule(widget.gotoDelay(after: reply)) { [weak self, weak page] in
            guard let self, let page, page === self.activePage, self.shownSlides == shown else { return }
            self.cancelGoto = nil
            self.goToSlide(target)
        }
    }

    /// Открыть слайд текущей кампании по id — переход варианта виджета: перепрыгнутые слайды в
    /// прогрессе остаются пустыми, «назад» возвращает на слайд, с которого перешли. `false` — такого
    /// слайда в кампании нет, он на экране, пропускается или плеер закрывается.
    @discardableResult
    public func goToSlide(_ slideId: String) -> Bool {
        guard let page = activePage, !isTransitioning, !state.isClosing, page.storyIndex == state.story,
              let index = page.story.slides.firstIndex(where: { $0.id == slideId }) else { return false }
        let command = state.jump(to: index)
        guard command != .none else { return false }
        apply(command)
        return true
    }

    /// Что уходит в окно «Поделиться»: ссылка после `shareUrlTransform`; не разобравшаяся
    /// как адрес — текстом.
    func shareItem(for url: URL) -> Any {
        guard let shareUrlTransform else { return url }
        let link = shareUrlTransform(url.absoluteString)
        return URL(string: link).map { $0 as Any } ?? link
    }

    // MARK: Система

    /// Пауза при уходе приложения в фон, неактивной сцене (центр управления, звонок,
    /// погасший экран) и снова ход при возвращении; звук меняется у всех страниц сразу.
    /// Звук, отобранный системой, ролик не останавливает: он идёт дальше без звука.
    func observeSystem() {
        let center = NotificationCenter.default
        let pause: (Notification) -> Void = { [weak self] _ in self?.setPaused(.background, true) }
        let resume: (Notification) -> Void = { [weak self] _ in self?.setPaused(.background, false) }
        observers += [
            // Свёрнутое приложение возвращается без клавиатуры опроса.
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.view.endEditing(true)
            },
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main, using: pause),
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main, using: pause),
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main, using: resume)
        ]
        let scenePause: (Notification) -> Void = { [weak self] note in
            guard let self, note.object as? UIScene === self.view.window?.windowScene else { return }
            self.setPaused(.background, true)
        }
        let sceneResume: (Notification) -> Void = { [weak self] note in
            guard let self, note.object as? UIScene === self.view.window?.windowScene else { return }
            self.setPaused(.background, false)
        }
        observers += [
            center.addObserver(forName: UIScene.willDeactivateNotification, object: nil, queue: .main, using: scenePause),
            center.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main, using: sceneResume)
        ]
        observers.append(center.addObserver(forName: PersonalizationStoryAudio.didChange, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            let muted = self.isMuted
            self.pages.values.forEach { $0.slideView?.setMuted(muted) }
            // Система могла остановить ролик сама (наушники, прерывание): плеер снова
            // делает то, что велит состояние, и прогресс не расходится с видео.
            self.sync()
        })
    }

    @objc func pagerPanned(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        swipeEnded(translation: gesture.translation(in: view))
    }

    /// Вертикальный свайп: страница идёт за пальцем (у старой ленты — только вниз), отпустили —
    /// закрыть или вернуть (`closesOnVerticalSwipe`).
    @objc func panned(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        let offset = closeSwipeOffset(translation.y)
        switch gesture.state {
        case .began:
            setPaused(.drag, true)
        case .changed:
            pager.view.transform = CGAffineTransform(translationX: 0, y: offset)
        case .ended, .cancelled, .failed:
            if gesture.state == .ended, closesOnVerticalSwipe(translation: translation, velocity: gesture.velocity(in: view)) {
                close()
            } else {
                UIView.animate(withDuration: 0.25) { self.pager.view.transform = .identity }
                setPaused(.drag, false)
            }
        default:
            break
        }
    }
}

extension PersonalizationStoriesViewController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    /// Соседи по свайпу — сторис, где есть что показать: остальные свайп проходит.
    public func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
        guard state.canSwipe, let page = viewController as? PersonalizationStoryPageViewController,
              page.storyIndex > 0, let index = previousStory(from: page.storyIndex - 1) else { return nil }
        return self.page(at: index)
    }

    public func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
        guard state.canSwipe, let page = viewController as? PersonalizationStoryPageViewController,
              let index = nextStory(after: page.storyIndex) else { return nil }
        return self.page(at: index)
    }

    /// Следующая сторис, где есть что показать, без отметок.
    func nextStory(after index: Int) -> Int? {
        guard index + 1 < stories.count else { return nil }
        return (index + 1..<stories.count).first { hasShownSlide($0) }
    }

    /// Свайп между сторис — пауза, как удержание; подсмотренная наполовину страница
    /// не считается показанной.
    public func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
        setPaused(.drag, true)
    }

    public func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        if completed, let page = pageViewController.viewControllers?.first as? PersonalizationStoryPageViewController {
            if let previous = previousViewControllers.first as? PersonalizationStoryPageViewController,
               previous.storyIndex < page.storyIndex, !state.isClosing {
                onStoryLeftForward?(previous.story, false)
                // Пройденные свайпом сторис, где показывать нечего, досмотрены, как в вебе.
                for index in previous.storyIndex + 1..<page.storyIndex { onStoryLeftForward?(stories[index], true) }
            } else if let previous = previousViewControllers.first as? PersonalizationStoryPageViewController,
                      previous.storyIndex > page.storyIndex + 1, !state.isClosing {
                // Назад — так же: пройденные сторис, где показывать нечего, досмотрены.
                markPassed(from: page.storyIndex + 1, to: previous.storyIndex - 1)
            }
            settle(on: page)
        }
        setPaused(.drag, false)
    }
}

extension PersonalizationStoriesViewController: UIGestureRecognizerDelegate {

    /// Свайп закрытия — заметно вертикальный (у старой ленты только вниз) и не при открытом листе
    /// товаров.
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, pan.view === view else { return true }
        guard state.canSwipe, !isPollEditing else { return false }
        // Лента v3 — в направлении `close_swipe`, как веб; старая — только вниз.
        return beginsCloseSwipe(velocity: pan.velocity(in: view))
    }

    /// Касание с карточки опроса и с кнопок плеера свайпом закрытия не становится.
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer.view === view else { return true }
        var current = touch.view
        while let candidate = current, candidate !== view {
            if candidate is PersonalizationStoryPollView || candidate is PersonalizationStoryWidgetView
                || candidate is PersonalizationStoryActionBar { return false }
            current = candidate.superview
        }
        return true
    }
}

/// Прокладка для `CADisplayLink`: он держит цель сильной ссылкой, а просмотрщик должен уходить сам.
private final class DisplayLinkProxy: NSObject {
    private weak var target: PersonalizationStoriesViewController?

    init(_ target: PersonalizationStoriesViewController) {
        self.target = target
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let target else {
            link.invalidate()
            return
        }
        target.tick(link.timestamp)
    }
}

// MARK: - Страница сторис

/// Одна сторис: шапка и текущий слайд. Решений не принимает — нажатия, удержание и события
/// слайда уходят просмотрщику, он и говорит, какой слайд показать.
final class PersonalizationStoryPageViewController: UIViewController, UIGestureRecognizerDelegate {

    var story: PersonalizationStory {
        didSet { actionBar?.update(story) }
    }
    let storyIndex: Int
    private(set) var slideIndex: Int
    let navigation = PersonalizationStoryNavigation()
    private(set) var slideView: PersonalizationStorySlideView?
    /// Кнопки плеера API v3; без включённых в теме — `nil`.
    private(set) var actionBar: PersonalizationStoryActionBar?

    /// Безопасная зона экрана от просмотрщика: шапка — на 16 ниже её верха, содержимое
    /// слайда — внутри неё. Фон слайда при этом от края до края.
    var safeInsets: UIEdgeInsets = .zero {
        didSet {
            guard oldValue != safeInsets else { return }
            applySafeInsets()
        }
    }

    private weak var viewer: PersonalizationStoriesViewController?
    private let content = UIView()
    private var navigationTop: NSLayoutConstraint?
    private var navigationLeading: NSLayoutConstraint?
    private var navigationTrailing: NSLayoutConstraint?
    private var actionsTrailing: NSLayoutConstraint?
    private var actionsBottom: NSLayoutConstraint?

    init(story: PersonalizationStory, storyIndex: Int, startSlide: Int, viewer: PersonalizationStoriesViewController) {
        self.story = story
        self.storyIndex = storyIndex
        self.slideIndex = startSlide
        self.viewer = viewer
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var currentSlide: PersonalizationStorySlide? {
        story.slides.indices.contains(slideIndex) ? story.slides[slideIndex] : nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        navigation.translatesAutoresizingMaskIntoConstraints = false
        navigation.closeLabel = viewer?.texts.closeLabel
        navigation.shareLabel = viewer?.texts.shareLabel
        navigation.progress.count = story.slides.count
        navigation.onClose = { [weak self] in self?.viewer?.close() }
        navigation.onShare = { [weak self] in
            guard let self else { return }
            self.viewer?.shareTapped(on: self)
        }
        content.addSubview(navigation)

        let top = navigation.topAnchor.constraint(equalTo: content.topAnchor)
        let leading = navigation.leadingAnchor.constraint(equalTo: content.leadingAnchor)
        let trailing = navigation.trailingAnchor.constraint(equalTo: content.trailingAnchor)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: view.topAnchor),
            content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            top, leading, trailing
        ])
        navigationTop = top
        navigationLeading = leading
        navigationTrailing = trailing
        buildActions()
        applySafeInsets()

        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.delegate = self
        view.addGestureRecognizer(tap)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.2
        hold.delegate = self
        view.addGestureRecognizer(hold)

        if slideView == nil { show(slideIndex) }
    }

    /// Шапка на 16 от краёв безопасной зоны, слайду — та же зона.
    private func applySafeInsets() {
        let side = PersonalizationSpacing.xl  // 16
        navigationTop?.constant = safeInsets.top + side
        navigationLeading?.constant = safeInsets.left + side
        navigationTrailing?.constant = -(safeInsets.right + side)
        actionsTrailing?.constant = -(safeInsets.right + PersonalizationStoryActionBar.trailingInset)
        actionsBottom?.constant = -(safeInsets.bottom + PersonalizationStoryActionBar.bottomInset)
        slideView?.safeInsets = safeInsets
    }

    /// Кнопки плеера над слайдом, у правого края: одни на все слайды кампании.
    private func buildActions() {
        guard let viewer, !viewer.actions.isEmpty else { return }
        let bar = PersonalizationStoryActionBar(
            actions: viewer.actions,
            color: viewer.actionColor,
            activeColor: viewer.actionActiveColor,
            texts: viewer.texts
        )
        bar.update(story)
        bar.onTap = { [weak self] action in
            guard let self else { return }
            self.viewer?.actionTapped(action, on: self)
        }
        bar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(bar)
        let trailing = bar.trailingAnchor.constraint(equalTo: content.trailingAnchor)
        let bottom = bar.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        NSLayoutConstraint.activate([trailing, bottom])
        actionsTrailing = trailing
        actionsBottom = bottom
        actionBar = bar
    }

    /// Страница ушла с экрана: слайд стоит, GIF — на первом кадре, лист товаров свёрнут.
    func deactivate() {
        slideView?.stopWatchingVideoStart()
        slideView?.pause()
        slideView?.rewindAnimation()
        slideView?.collapseProducts()
    }

    /// Страница уходит из памяти просмотрщика: плеер и загрузка ролика отпускаются.
    func release() {
        slideView?.stop()
    }
}

extension PersonalizationStoryPageViewController {

    /// Показывает слайд: прежний останавливается и уходит, новый — на паузе, пока
    /// просмотрщик не пустит его.
    func show(_ index: Int) {
        guard story.slides.indices.contains(index) else { return }
        slideIndex = index
        guard isViewLoaded else { return }
        slideView?.stop()
        slideView?.removeFromSuperview()

        let slide = story.slides[index]
        let next = PersonalizationStorySlideView(
            slide: slide,
            texts: viewer?.texts.slideTexts ?? PersonalizationStorySlideView.Texts(),
            isMuted: viewer?.isMuted ?? PersonalizationStoryAudio.shared.isPlaybackMuted,
            imageLoader: viewer?.imageLoader,
            poster: viewer?.usesPoster(slide) ?? false
        )
        next.onPoster = { [weak self] noData in
            guard let self else { return }
            self.viewer?.posterShown(on: self, noData: noData)
        }
        // Нажатия отдают кампанию на момент нажатия (`self.story`): лайк, избранное и оценка меняют её
        // после показа слайда, а копия в замыкании осталась бы прежней. Опросам и виджетам нужен id.
        let story = self.story
        next.onButton = { [weak self] button in
            guard let self else { return }
            self.viewer?.buttonTapped(self.story, slide, button)
        }
        next.onProduct = { [weak self] offer in
            guard let self else { return }
            self.viewer?.productTapped(self.story, slide, offer)
        }
        next.onHeader = { [weak self] header in
            guard let self else { return }
            self.viewer?.headerTapped(self.story, slide, header)
        }
        next.onPromoCopied = { [weak self] code in
            guard let self else { return }
            self.viewer?.promoCopied(self.story, slide, code)
        }
        next.onProductsToggle = { [weak self] expanded in
            guard let self else { return }
            self.viewer?.productsToggled(expanded, on: self)
        }
        next.onMuteToggle = { [weak self] muted in
            PersonalizationStoryAudio.shared.setMuted(muted, choice: self?.viewer?.muteChoice)
        }
        next.onSystemStop = { [weak self] in
            guard let self else { return }
            self.viewer?.playbackStoppedBySystem(on: self)
        }
        next.onVideoEnd = { [weak self] in
            guard let self else { return }
            self.viewer?.videoEnded(on: self)
        }
        next.onMediaReady = { [weak self] in
            guard let self else { return }
            self.viewer?.mediaReady(on: self)
        }
        next.onMediaFailed = { [weak self] in
            guard let self else { return }
            self.viewer?.mediaFailed(on: self)
        }
        next.onRetry = { [weak self] in
            guard let self else { return }
            self.viewer?.retryTapped(on: self)
        }
        next.safeInsets = safeInsets
        for card in viewer?.makePollViews(story: story, slide: slide) ?? [] {
            card.controller.onHold = { [weak self] hold in
                guard let self else { return }
                self.viewer?.pollHeld(hold, on: self)
            }
            card.onEditingChange = { [weak self] _ in
                guard let self else { return }
                self.viewer?.pollEditingChanged(on: self)
            }
            card.onPress = { [weak self] in
                guard let self else { return }
                self.viewer?.pollPressed(on: self)
            }
            next.attachPoll(card)
        }
        for (index, card) in viewer?.makeWidgetViews(story: story, slide: slide) ?? [] {
            card.controller.onHold = { [weak self] hold in
                guard let self else { return }
                self.viewer?.widgetHeld(hold, on: self)
            }
            let widget = card.controller.widget
            card.controller.onAnswer = { [weak self] reply, isNew in
                guard let self else { return }
                self.viewer?.widgetAnswered(reply, isNew: isNew, widget: widget, story: self.story, slide: slide, on: self)
            }
            card.onPress = { [weak self] in
                guard let self else { return }
                self.viewer?.pollPressed(on: self)
            }
            next.attachWidget(card, index: index)
        }

        next.translatesAutoresizingMaskIntoConstraints = false
        content.insertSubview(next, belowSubview: navigation)
        NSLayoutConstraint.activate([
            next.topAnchor.constraint(equalTo: content.topAnchor),
            next.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            next.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            next.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            next.contentGuide.topAnchor.constraint(equalTo: navigation.bottomAnchor, constant: PersonalizationSpacing.xl)
        ])
        // Тема слайда распространяется и на шапку: на медиа прогресс и крестик светлые.
        content.overrideUserInterfaceStyle = slide.interfaceStyle
        navigation.isShareVisible = story.shareUrl(of: slide) != nil
        navigation.progress.current = index
        navigation.progress.progress = 0
        slideView = next
    }

    // MARK: - Жесты

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        viewer?.handleTap(at: gesture.location(in: view).x, width: view.bounds.width, from: self)
    }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            viewer?.handleHold(true)
        case .ended, .cancelled, .failed:
            viewer?.handleHold(false)
        default:
            break
        }
    }

    /// Касания кнопок, карточек карусели и блока с промокодом — их, а не листания. Картинка
    /// товара, заголовок и цена без промокода касаний не забирают: по ним слайд листается.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var current = touch.view
        while let candidate = current, candidate !== view {
            if candidate is UIControl || candidate is UIScrollView { return false }
            // По раскрытому листу товаров нажатие не листает и не закрывает его.
            if let used = candidate as? PersonalizationStoryUsedProducts, used.isExpanded { return false }
            if let recognizers = candidate.gestureRecognizers, !recognizers.isEmpty { return false }
            current = candidate.superview
        }
        return true
    }
}
