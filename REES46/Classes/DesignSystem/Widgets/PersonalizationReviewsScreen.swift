import UIKit

/// Отзывы личного кабинета: сколько товаров ждут отзыва и оставленные отзывы — подключаемый экран кита,
/// сосед экранов заказов, сообщений и главной кабинета. Форма отзыва — `PersonalizationNewReviewScreen`.
///
/// Макет: страница PersonalAccount, фреймы «PersonalAccount / Reviews / My reviews» (708:10818) и «… /
/// No reviews» (651:8255). Собран из деталей кита: `PersonalizationPageTitle`, `PersonalizationMenuItem`,
/// `PersonalizationUserReview`, `PersonalizationCount`, `PersonalizationState`, `PersonalizationLoader` и
/// `PersonalizationEmptyState` (ошибка с «Retry»). Прокручивается целиком: заголовок, в 16 под ним
/// карточка 58 с рамкой Line/Generic — «Waiting for your reviews» с числом, — в 16 подзаголовок 20/32
/// полужирный, через 12 отзывы, между ними черта с шагом 12. Статуса модерации в макете нет: он — строка
/// `PersonalizationUserReview`.
///
/// Данные — только от хоста: отзывы покупателя (`reviews/client`) требуют секрет магазина, а кит его не
/// хранит и не шлёт. Страницы, с первой, отдаёт `loader` хоста:
/// - первая загрузка — лоадер по центру; ошибка — состояние ошибки с «Retry» и `onError`; пока
///   загрузчика нет, ничего не загружено — тоже лоадер;
/// - «Load more» — следующая страница; пока она идёт, кнопка неактивна, второго запроса нет. Повторы `id`
///   убираются, пустая страница — конец и с `hasMore`. Ошибка — тост `loadMoreErrorText` и `onError`,
///   список остаётся, кнопка снова активна;
/// - повторный показ — страница 1 заново, список на экране, пока она идёт; её сбой — только `onError`.
///   Отзывы в ней те же (по `id` и содержимому) — список и загруженные страницы остаются, меняются только
///   `waitingCount` и `total`. Другие — на экране новая страница 1, остальные отброшены, как и ответ
///   страницы, что ещё в пути.
///
/// Строка ждущих — с `onWaitingClick` и числом больше нуля. Отзывов нет: состояние кита с иконкой `star`,
/// `emptyText` и кнопкой `startShoppingText` — с `onStartShopping`; под строкой ждущих — без кнопки.
/// Счётчик «Showed 10 from 55» — когда страница дала `total`.
///
/// Фото отзыва открывает `PersonalizationReviewPhotoViewer` без удаления; экран под ним остаётся в окне,
/// закрытый просмотр — не новый показ. Ушёл экран из окна или отзыв из списка — просмотр закрывается.
/// Картинки — `imageLoader` хоста, без него встроенный загрузчик.
///
/// Попапы v3: на каждый показ экран сообщает `sdk.popups.screenOpened(screenName)`; `nil` — не
/// сообщает. Инстанс SDK экрану нужен только для этого: `shopId` или единственный зарегистрированный,
/// резолвится при показе и только при непустом `screenName`; явный — через `attach(_:)`. Без инстанса
/// экран работает и ничего не сообщает.
///
/// Показ — экран вошёл в окно; посреди перехода view controller'ов (push, pop, свайп «назад») — когда
/// переход завершился и не отменён: отменённый свайп «назад» показом экрана под верхним не считается.
public final class PersonalizationReviewsScreen: UIView {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "reviews"

    public static let defaultTitleText = "Reviews"
    public static let defaultWaitingText = "Waiting for your reviews"
    public static let defaultReviewsTitleText = "Your reviews"
    public static let defaultCountPrefix = "Showed"
    public static let defaultCountSeparator = "from"
    public static let defaultLoadMoreText = "Load more"
    public static let defaultLoadMoreErrorText = "Could not load more reviews. Try again."
    public static let defaultEmptyText = "You have not left any reviews yet."
    public static let defaultStartShoppingText = "Start shopping"
    public static let defaultErrorText = "Could not load the reviews."
    public static let defaultRetryText = "Retry"

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка прокрутки.
    public let title = PersonalizationPageTitle()

    /// Отзывов нет: иконка `star`, текст и кнопка «к покупкам».
    public let emptyState = PersonalizationState(icon: PersonalizationIcons.star)

    /// Первая загрузка не удалась: текст и «Retry».
    public let errorState = PersonalizationEmptyState()

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа.
    public var shopId: String? {
        didSet { reporter.shopId = shopId }
    }

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public var sdk: PersonalizationSDK? { reporter.sdk }

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationReviewsScreen.defaultScreenName {
        didSet {
            reporter.screenName = screenName
            reporter.screenNameChanged()
        }
    }

    // MARK: - Данные хоста

    /// Страница отзывов по номеру, с 1, — загрузчик хоста. Задан на показанном экране, где ещё ничего не
    /// загружено и загрузка не идёт, — загрузка сразу; иначе новый загрузчик ждёт следующего показа или
    /// «Load more», а список остаётся. `nil` — экран ничего не грузит: на нём лоадер, пока загрузчика нет.
    public var loader: ((Int) async throws -> PersonalizationReviewsPage)? {
        didSet {
            if loader != nil, reporter.isShowing, reviews == nil, !isLoading { load() }
            render()
        }
    }

    /// Загруженные отзывы всех страниц; `nil` — ещё не загружены.
    public private(set) var reviews: [PersonalizationReviewRecord]?

    /// Сколько отзывов всего, как сказала последняя страница; `nil` — без счётчика.
    public private(set) var total: Int?

    /// Сколько товаров ждут отзыва, как сказала страница 1.
    public private(set) var waitingCount = 0

    /// Есть ли следующая страница.
    public private(set) var hasMore = false

    /// Идёт ли загрузка страницы 1 — первая или повторная.
    public private(set) var isLoading = false

    /// Идёт ли загрузка следующей страницы.
    public private(set) var isLoadingMore = false

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var titleText: String? = PersonalizationReviewsScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    /// Строка ждущих отзыва.
    public var waitingText: String? = PersonalizationReviewsScreen.defaultWaitingText {
        didSet { waitingText = OrderScreenParts.text(waitingText, or: Self.defaultWaitingText); applyTexts() }
    }

    /// Подзаголовок над отзывами.
    public var reviewsTitleText: String? = PersonalizationReviewsScreen.defaultReviewsTitleText {
        didSet { reviewsTitleText = OrderScreenParts.text(reviewsTitleText, or: Self.defaultReviewsTitleText); applyTexts() }
    }

    /// Слово счётчика перед первым числом.
    public var countPrefix: String? = PersonalizationReviewsScreen.defaultCountPrefix {
        didSet { countPrefix = OrderScreenParts.text(countPrefix, or: Self.defaultCountPrefix); render() }
    }

    /// Слово счётчика между числами.
    public var countSeparator: String? = PersonalizationReviewsScreen.defaultCountSeparator {
        didSet { countSeparator = OrderScreenParts.text(countSeparator, or: Self.defaultCountSeparator); render() }
    }

    public var loadMoreText: String? = PersonalizationReviewsScreen.defaultLoadMoreText {
        didSet { loadMoreText = OrderScreenParts.text(loadMoreText, or: Self.defaultLoadMoreText); applyTexts() }
    }

    /// Тост, когда следующая страница не загрузилась.
    public var loadMoreErrorText: String? = PersonalizationReviewsScreen.defaultLoadMoreErrorText {
        didSet { loadMoreErrorText = OrderScreenParts.text(loadMoreErrorText, or: Self.defaultLoadMoreErrorText) }
    }

    /// Отзывов нет.
    public var emptyText: String? = PersonalizationReviewsScreen.defaultEmptyText {
        didSet { emptyText = OrderScreenParts.text(emptyText, or: Self.defaultEmptyText); applyTexts() }
    }

    /// Кнопка состояния «нет отзывов»; есть, только когда задан `onStartShopping` и никто не ждёт отзыва.
    public var startShoppingText: String? = PersonalizationReviewsScreen.defaultStartShoppingText {
        didSet { startShoppingText = OrderScreenParts.text(startShoppingText, or: Self.defaultStartShoppingText); render() }
    }

    /// Текст ошибки первой загрузки.
    public var errorText: String? = PersonalizationReviewsScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText); applyTexts() }
    }

    /// Кнопка повтора загрузки.
    public var retryText: String? = PersonalizationReviewsScreen.defaultRetryText {
        didSet { retryText = OrderScreenParts.text(retryText, or: Self.defaultRetryText); applyTexts() }
    }

    /// Как VoiceOver называет фото: номер с единицы и всего; `nil` — «Photo 1 of 3».
    public var photoLabel: ((Int, Int) -> String)? {
        didSet { viewsVersion += 1; render() }
    }

    /// Загрузчик картинок товаров и фото; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet { viewsVersion += 1; render() }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Строка ждущих отзыва; `nil` — без строки.
    public var onWaitingClick: (() -> Void)? {
        didSet { if (oldValue == nil) != (onWaitingClick == nil) { render() } }
    }

    /// Нажатие на товар отзыва; `nil` — товары не нажимаются.
    public var onProductClick: ((PersonalizationReviewRecord) -> Void)? {
        didSet { if (oldValue == nil) != (onProductClick == nil) { viewsVersion += 1; render() } }
    }

    /// Кнопка состояния «нет отзывов»; `nil` — без кнопки.
    public var onStartShopping: (() -> Void)? {
        didSet { render() }
    }

    /// Загрузка не удалась: первая — на экране состояние ошибки, повторная и следующей страницы — список
    /// остаётся.
    public var onError: ((Error) -> Void)?

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота
    /// экрана идёт по содержимому, свою прокрутку и безопасную зону обслуживает внешняя.
    public var isScrollEnabled: Bool = true {
        didSet { applyScrolling(); render() }
    }

    // MARK: - Внутреннее; тесты подставляют своё

    lazy var reporter = AuthScreenReporter(view: self, logName: "Reviews screen", screenName: Self.defaultScreenName, shopId: nil)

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

    /// Просмотр фото поверх экрана.
    lazy var presentViewer: (PersonalizationReviewPhotoViewer) -> Void = { [weak self] viewer in
        guard let self else { return }
        ReviewScreenParts.present(viewer, from: self)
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
    /// Содержимое прокрутки: заголовок, строка ждущих и отзывы или одно из состояний.
    let page = UIStackView()
    /// Карточка «Waiting for your reviews».
    let waitingCard = ReviewsWaitingCard()
    let waitingRow = UIView()
    /// Подзаголовок, отзывы и низ списка.
    let listBox = UIStackView()
    let listTitle = UILabel()
    private(set) var reviewViews: [PersonalizationUserReview] = []
    let count = PersonalizationCount()
    let loadMoreButton = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowRotateCw)
    let spinner = PersonalizationLoader()
    let loaderRow = UIView()
    /// Лоадер, ошибка или «нет отзывов» — во всю оставшуюся высоту.
    let stateArea = UIStackView()
    let toastHost = UIView()
    /// Отзывы и черты между ними.
    private let reviewsStack = UIStackView()

    /// Страница не ниже видимой высоты: состояния — по центру экрана.
    private var fillsHeight: NSLayoutConstraint?
    /// Высота по содержимому — только без своей прокрутки.
    private var fitsContent: NSLayoutConstraint?

    /// Отзывы, что пришли страницей 1: по ним видно, изменился ли список к новому показу.
    private var firstPage: [PersonalizationReviewRecord] = []
    private var nextPage = 2
    private weak var viewer: PersonalizationReviewPhotoViewer?
    /// Чьи фото в просмотре.
    private var viewedReview: String?
    private var shownReviews: [PersonalizationReviewRecord] = []
    private var shownVersion = 0
    private var viewsVersion = 0
    private var requestSeq = 0
    private var pageSeq = 0
    /// `_Concurrency.Task`: у модуля есть свой `Task` (загрузчик картинок сторис).
    private var loadTask: _Concurrency.Task<Void, Never>?
    private var pageTask: _Concurrency.Task<Void, Never>?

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
        pageTask?.cancel()
    }

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16

        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }
        let titleRow = UIView()
        title.translatesAutoresizingMaskIntoConstraints = false
        titleRow.addSubview(title)

        waitingCard.item.onPress = { [weak self] in self?.onWaitingClick?() }
        waitingCard.translatesAutoresizingMaskIntoConstraints = false
        waitingRow.addSubview(waitingCard)

        listTitle.numberOfLines = 0
        listTitle.accessibilityTraits = .header
        reviewsStack.axis = .vertical
        reviewsStack.alignment = .fill
        reviewsStack.spacing = PersonalizationSpacing.lg  // 12
        loadMoreButton.addTarget(self, action: #selector(loadMoreTapped), for: .touchUpInside)
        listBox.axis = .vertical
        listBox.alignment = .fill
        listBox.spacing = padding
        listBox.isLayoutMarginsRelativeArrangement = true
        listBox.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        [listTitle, reviewsStack, count, loadMoreButton].forEach(listBox.addArrangedSubview)
        listBox.setCustomSpacing(PersonalizationSpacing.lg, after: listTitle)  // 12
        // Поля 16 списка и 16 строк под ним, как у каталога.
        listBox.setCustomSpacing(2 * padding, after: reviewsStack)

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
        // Без растяжения — своя наименьшая высота у видимого состояния; растягивается только оно.
        let stateHug = stateArea.heightAnchor.constraint(equalToConstant: 0)
        stateHug.priority = UILayoutPriority(1)
        stateHug.isActive = true

        page.axis = .vertical
        page.alignment = .fill
        [titleRow, waitingRow, listBox, stateArea].forEach(page.addArrangedSubview)
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(page)
        toastHost.isUserInteractionEnabled = false
        for view in [scroll, toastHost] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }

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

            title.topAnchor.constraint(equalTo: titleRow.topAnchor),
            title.bottomAnchor.constraint(equalTo: titleRow.bottomAnchor),
            title.leadingAnchor.constraint(equalTo: titleRow.leadingAnchor, constant: padding),
            title.trailingAnchor.constraint(equalTo: titleRow.trailingAnchor, constant: -padding),
            waitingCard.topAnchor.constraint(equalTo: waitingRow.topAnchor, constant: padding),
            waitingCard.bottomAnchor.constraint(equalTo: waitingRow.bottomAnchor),
            waitingCard.leadingAnchor.constraint(equalTo: waitingRow.leadingAnchor, constant: padding),
            waitingCard.trailingAnchor.constraint(equalTo: waitingRow.trailingAnchor, constant: -padding)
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
        waitingCard.item.text = waitingText
        listTitle.attributedText = PersonalizationTypography.xlEmphasized.attributed(
            reviewsTitleText ?? Self.defaultReviewsTitleText, color: PersonalizationColor.textPrimary
        )
        loadMoreButton.text = loadMoreText
        emptyState.message = emptyText
        errorState.message = errorText
        errorState.actionText = retryText
    }

    /// Состояние на экран: лоадер, ошибка, «нет отзывов» или отзывы; строка ждущих — над ними.
    private func render() {
        let list = phase == .content ? (reviews ?? []) : []
        // Ничего не загружено: лоадер, даже пока загрузчика нет, — не «нет отзывов».
        let waiting = phase == .loading || phase == .idle
        let showsWaiting = phase == .content && waitingCount > 0 && onWaitingClick != nil

        waitingRow.isHidden = !showsWaiting
        waitingCard.item.badge = String(waitingCount)

        loaderRow.isHidden = !waiting
        if waiting { spinner.startAnimating() } else { spinner.stopAnimating() }
        errorState.isHidden = phase != .error
        emptyState.isHidden = !(phase == .content && list.isEmpty)
        emptyState.actionText = onStartShopping == nil || showsWaiting ? nil : startShoppingText
        stateArea.isHidden = !list.isEmpty

        listBox.isHidden = list.isEmpty
        renderReviews(list)
        count.isHidden = total == nil
        if let total {
            count.set(
                prefix: countPrefix ?? Self.defaultCountPrefix,
                shown: list.count,
                separator: countSeparator ?? Self.defaultCountSeparator,
                total: total
            )
        }
        loadMoreButton.isHidden = !hasMore
        loadMoreButton.isEnabled = !isLoadingMore
        fillsHeight?.isActive = isScrollEnabled && list.isEmpty
    }

    /// Отзывы списка. Общее начало прежнего и нового списков остаётся как есть: новая страница не грузит
    /// его картинки заново и не сбивает фокус VoiceOver.
    private func renderReviews(_ list: [PersonalizationReviewRecord]) {
        var same = 0
        if shownVersion == viewsVersion {
            while same < min(shownReviews.count, list.count), shownReviews[same] == list[same] { same += 1 }
        }
        // Отзыв и черта над ним — у всех, кроме первого.
        let kept = same == 0 ? 0 : 2 * same - 1
        reviewsStack.arrangedSubviews.dropFirst(kept).forEach { $0.removeFromSuperview() }
        reviewViews.removeSubrange(same...)
        for review in list.dropFirst(same) {
            if !reviewViews.isEmpty { reviewsStack.addArrangedSubview(ReviewsDivider()) }
            let view = makeReview(review)
            reviewsStack.addArrangedSubview(view)
            reviewViews.append(view)
        }
        shownReviews = list
        shownVersion = viewsVersion
    }

    private func makeReview(_ review: PersonalizationReviewRecord) -> PersonalizationUserReview {
        let view = PersonalizationUserReview()
        view.product.brand = review.brand
        view.product.name = review.name
        let hostLoader = imageLoader
        ReviewScreenParts.loadImage(review.imageUrl, into: view.product, with: hostLoader)
        view.rating = Double(review.rating)
        view.date = review.date
        view.time = review.time
        view.statusText = review.statusText
        view.status = review.status
        view.recommendation = review.recommendation
        view.sections = review.sections
        view.imageLoader = { imageView, url in OrderScreenParts.loadImage(imageView, url: url, with: hostLoader) }
        if let photoLabel { view.photoLabel = photoLabel }
        view.photos = review.photos
        view.onPhotoTap = { [weak self] index in self?.openPhotos(of: review, at: index) }
        if onProductClick != nil {
            view.onProductTap = { [weak self] in self?.onProductClick?(review) }
        }
        return view
    }

    private func openPhotos(of review: PersonalizationReviewRecord, at index: Int) {
        let viewer = PersonalizationReviewPhotoViewer(photos: review.photos, selectedIndex: index)
        let hostLoader = imageLoader
        viewer.imageLoader = { imageView, url in OrderScreenParts.loadImage(imageView, url: url, with: hostLoader) }
        if let photoLabel { viewer.pageLabel = photoLabel }
        self.viewer = viewer
        viewedReview = review.id
        presentViewer(viewer)
    }

    private func closeViewer() {
        ReviewScreenParts.dismiss(viewer)
        viewer = nil
        viewedReview = nil
    }

    // MARK: - Загрузка

    /// Страница 1 заново, как при повторном показе: у хоста изменились отзывы или число ждущих. Экран не
    /// показан — ничего: он загрузит сам при показе.
    public func reload() {
        if reporter.isShowing { load() }
    }

    /// Страница 1: без списка — лоадер, со списком — список остаётся. Ответ прошлой загрузки, пришедший
    /// после начала новой, не нужен.
    private func load() {
        guard let loader else { return }
        loadTask?.cancel()
        requestSeq += 1
        let seq = requestSeq
        isLoading = true
        if phase != .content { phase = .loading }
        render()
        loadTask = _Concurrency.Task { @MainActor [weak self] in
            let result = await Self.page(1, from: loader)
            self?.loaded(result, seq: seq)
        }
    }

    private static func page(
        _ number: Int,
        from loader: (Int) async throws -> PersonalizationReviewsPage
    ) async -> Result<PersonalizationReviewsPage, Error> {
        do {
            return .success(try await loader(number))
        } catch {
            return .failure(error)
        }
    }

    private func loaded(_ result: Result<PersonalizationReviewsPage, Error>, seq: Int) {
        guard seq == requestSeq else { return }
        isLoading = false
        loadTask = nil
        switch result {
        case .success(let page):
            let fresh = ReviewScreenParts.unique(page.reviews, by: \.id)
            if reviews == nil || fresh != firstPage { startAnew(with: fresh, hasMore: page.hasMore) }
            total = page.total
            waitingCount = max(0, page.waitingCount)
            phase = .content
        case .failure(let error):
            let kept = phase == .content
            log("the host's loader failed (\(OrderScreenParts.logKind(of: error)))\(kept ? ", the reviews stay" : "")")
            if !kept { phase = .error }
            onError?(error)
        }
        render()
    }

    /// Список с новой страницы 1. Ответ следующей страницы, что ещё в пути, — прежнего списка: не нужен.
    private func startAnew(with page: [PersonalizationReviewRecord], hasMore more: Bool) {
        pageTask?.cancel()
        pageTask = nil
        pageSeq += 1
        isLoadingMore = false
        firstPage = page
        reviews = page
        hasMore = more && !page.isEmpty
        nextPage = 2
        if let viewedReview, !page.contains(where: { $0.id == viewedReview }) { closeViewer() }
    }

    @objc private func loadMoreTapped() {
        guard let loader, phase == .content, hasMore, !isLoadingMore else { return }
        pageSeq += 1
        let seq = pageSeq
        let number = nextPage
        isLoadingMore = true
        render()
        pageTask = _Concurrency.Task { @MainActor [weak self] in
            let result = await Self.page(number, from: loader)
            self?.moreLoaded(result, seq: seq)
        }
    }

    private func moreLoaded(_ result: Result<PersonalizationReviewsPage, Error>, seq: Int) {
        guard seq == pageSeq else { return }
        isLoadingMore = false
        pageTask = nil
        switch result {
        case .success(let page):
            let list = reviews ?? []
            reviews = list + ReviewScreenParts.unique(page.reviews, by: \.id, except: Set(list.map(\.id)))
            hasMore = page.hasMore && !page.reviews.isEmpty
            if let known = page.total { total = known }
            nextPage += 1
            render()
        case .failure(let error):
            log("the host's loader failed on the next page (\(OrderScreenParts.logKind(of: error)))")
            render()
            // Ушедшему с экрана тост не нужен: кнопка на месте.
            if reporter.isShowing { showToast(loadMoreErrorText ?? Self.defaultLoadMoreErrorText) }
            onError?(error)
        }
    }

    private func log(_ message: String) {
        SdkLogger.area(.ui, .warning, "Reviews screen: \(message)", shopId: sdk?.shopId ?? shopId)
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
            closeViewer()
            return reporter.left()
        }
        reporter.entered { [weak self] in self?.load() }
    }
}

/// Карточка строки «Waiting for your reviews»: рамка Line/Generic, радиус Card, внутри
/// `PersonalizationMenuItem` в 16 от боков и 12 сверху и снизу. Нажимается вся.
final class ReviewsWaitingCard: UIView {

    /// Рамка занимает место внутри карточки: поля отсчитываются от неё.
    private static let border: CGFloat = 1

    let item = PersonalizationMenuItem()

    init() {
        super.init(frame: .zero)
        layer.cornerRadius = PersonalizationRadius.card  // 16
        layer.borderWidth = Self.border
        item.translatesAutoresizingMaskIntoConstraints = false
        addSubview(item)
        let side = PersonalizationSpacing.xl + Self.border    // 16
        let vertical = PersonalizationSpacing.lg + Self.border  // 12
        NSLayoutConstraint.activate([
            item.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            item.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vertical),
            item.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            item.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side)
        ])
        applyBorder()
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        super.hitTest(point, with: event) == nil ? nil : item
    }

    private func applyBorder() {
        layer.borderColor = PersonalizationColor.lineGeneric.resolvedColor(with: traitCollection).cgColor
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // cgColor не переключается на смену темы сам.
        applyBorder()
    }
}

/// Черта между отзывами: 1, Line/Generic.
final class ReviewsDivider: UIView {

    init() {
        super.init(frame: .zero)
        backgroundColor = PersonalizationColor.lineGeneric
        heightAnchor.constraint(equalToConstant: 1).isActive = true
    }

    required init?(coder: NSCoder) { nil }
}
