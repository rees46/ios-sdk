import UIKit

/// Новый отзыв — подключаемый экран кита, сосед `PersonalizationReviewsScreen`: форма отзыва на один из
/// товаров, которые ждут отзыва, и переход между ними.
///
/// Макет: страница PersonalAccount, фреймы «PersonalAccount / Reviews / New review» (727:9727, 730:12754).
/// Собран из деталей кита. Прокручивается целиком, кнопки — в прокрутке; поля и шаг 16: заголовок
/// страницы, товар `PersonalizationReviewedProduct` 120, звёзды MD 24, «Would you recommend…» — поле
/// Select MD с `PersonalizationDropdown`, три многострочных поля MD («Advantages», «Disadvantages»,
/// «Comment»), блок фото — подпись, в 4 подсказка 14/20 Text/Hint, в 8 плитки
/// `PersonalizationReviewPhotos`, — в 32 «Send review» MD primary, в 16 Previous и Next пополам с зазором
/// 12: у первого товара — только Next, у последнего — только Previous, у единственного — ряда нет.
///
/// Товары — `items` хоста; показан `startItemId`, без него — первый. Введённое хранится по `id` товара,
/// пока экран жив: переход к соседнему его не теряет. Новый список оставляет показанный товар, если он в
/// нём есть, иначе показывает ближайший; введённое для исчезнувших выбрасывается. Во время отправки
/// список ждёт её ответа. Отправленные `id` экран помнит: список, который хост изменил, но ещё не
/// перечитал, их в форму не вернёт.
///
/// Отправка — `submit` хоста: `reviews/create` требует секрет магазина, а кит его не хранит и не шлёт.
/// Обязательна только оценка: без неё кнопка неактивна. Пока идёт отправка, кнопка в загрузке, форма и
/// Previous / Next выключены.
/// - `ok` — тост `sentText`, `onSubmitted`, товар уходит, на экране следующий по порядку, а если его нет —
///   предыдущий, прокрутка к началу. Товаров не осталось — `finishedText` со звездой и `onFinished`.
/// - `error` и исключение — тост с сообщением хоста или `errorText`, введённое остаётся.
///
/// Ответ, пришедший, когда экран не показан, отправленный товар из формы убирает молча: без тоста и
/// `onSubmitted`; `onFinished` ждёт показа. До ответа форма выключена и после возврата на экран.
///
/// Другой инстанс через `attach(_:)` и другой `shopId` — другой покупатель: форма начинается заново с
/// последним списком `items` хоста, введённого и отправленного прежде нет, а ответ прежней отправки или
/// выбора фото ничего не меняет и не показывает.
///
/// Фото: блока нет, пока хост не задал `onAddPhotos` — выбор снимков и доступ к ним за хостом, кит
/// разрешений не просит. Пока выбор идёт, «Send review» неактивна: отзыв не уйдёт без них. Плитка
/// открывает `PersonalizationReviewPhotoViewer` с удалением.
///
/// Список рекомендации и просмотр фото закрываются с уходом экрана из окна, сменой товара и началом
/// отправки.
///
/// Клавиатура не закрывает активное поле и кнопку отправки, если они помещаются вместе; закрывается
/// прокруткой и касанием мимо полей.
///
/// Попапы v3 и показ — как у `PersonalizationReviewsScreen`: код экрана на каждый показ, `nil` — не
/// сообщать; инстанс — `shopId`, единственный зарегистрированный или явный через `attach(_:)`.
public final class PersonalizationNewReviewScreen: UIView, UIGestureRecognizerDelegate {

    /// Код экрана по умолчанию для попапов v3.
    public static let defaultScreenName = "new_review"

    public static let defaultTitleText = "New review"
    public static let defaultRecommendText = "Would you recommend this product?"
    public static let defaultRecommendYesText = "I recommend this product"
    public static let defaultRecommendNoText = "I do not recommend this product"
    public static let defaultAdvantagesLabelText = "Advantages"
    public static let defaultDisadvantagesLabelText = "Disadvantages"
    public static let defaultCommentLabelText = "Comment"
    public static let defaultPhotosTitleText = "Product photos"
    public static let defaultSendText = "Send review"
    public static let defaultPreviousText = "Previous"
    public static let defaultNextText = "Next"
    public static let defaultSentText = "Thank you! Your review has been sent."
    public static let defaultErrorText = "Could not send the review. Try again."
    public static let defaultFinishedText = "You have reviewed everything."
    public static let defaultRatingLabel = "Rating"

    // MARK: - Детали экрана

    /// Заголовок страницы; «назад» — только с `onBack`. Первая строка прокрутки.
    public var title: PersonalizationPageTitle { body.title }

    /// Оценка.
    public let stars = PersonalizationReviewStars(size: .md)

    /// «Would you recommend this product?».
    public let recommendField = PersonalizationInputField(size: .md, type: .select)

    public let advantagesField = PersonalizationInputField(size: .md, type: .input)
    public let disadvantagesField = PersonalizationInputField(size: .md, type: .input)
    public let commentField = PersonalizationInputField(size: .md, type: .input)

    /// Товаров не осталось: иконка `star` и текст.
    public let finishedState = PersonalizationState(icon: PersonalizationIcons.star)

    /// Магазин; `nil` — единственный зарегистрированный. Менять до показа: другой начинает форму заново.
    public var shopId: String? {
        didSet {
            reporter.shopId = shopId
            if shopId != oldValue { restart() }
        }
    }

    /// Инстанс SDK — явный или найденный по `shopId`; нужен только для кода экрана.
    public var sdk: PersonalizationSDK? { reporter.sdk }

    /// Код экрана для попапов v3, сообщается на каждый показ; `nil` — не сообщать.
    public var screenName: String? = PersonalizationNewReviewScreen.defaultScreenName {
        didSet {
            reporter.screenName = screenName
            reporter.screenNameChanged()
        }
    }

    // MARK: - Данные хоста

    /// Товары, которые ждут отзыва; повторы `id` и уже отправленные убираются. Список, заданный во время отправки, — на
    /// экране после её ответа, без отправленного товара.
    public var items: [PersonalizationReviewItem] {
        get { pendingItems ?? shownItems }
        set {
            let list = ReviewScreenParts.unique(newValue, by: \.id)
            givenItems = list
            if isSubmitting { pendingItems = notSent(list) } else { apply(list) }
        }
    }

    /// С какого товара начать; `nil` и товар не из списка — с первого. После первого показа экран товар
    /// по нему не меняет.
    public var startItemId: String? {
        didSet {
            guard !wasShown, !isSubmitting, let startItemId, shownItems.contains(where: { $0.id == startItemId }) else { return }
            show(itemId: startItemId)
        }
    }

    /// Отправить отзыв — сервер хоста. `nil` — кнопка неактивна.
    public var submit: ((PersonalizationReviewItem, PersonalizationReviewForm) async throws -> PersonalizationReviewSubmitResult)? {
        didSet { render() }
    }

    /// Выбор фото: сколько ещё можно добавить → выбранные; пустой список — покупатель передумал, лишние
    /// отбрасываются, исключение — как пустой список. Пока выбор идёт, второй раз не зовётся, а отправка
    /// неактивна. `nil` — без блока фото, в форме их нет.
    public var onAddPhotos: ((Int) async throws -> [PersonalizationImageSource])? {
        didSet {
            if onAddPhotos == nil { dropPicking() }
            if (oldValue == nil) != (onAddPhotos == nil) { renderPhotos() }
        }
    }

    /// Сколько фото можно приложить.
    public var maxPhotos: Int = 5 {
        didSet { applyTexts(); renderPhotos() }
    }

    /// Товар на экране; `nil` — товаров не осталось.
    public var currentItem: PersonalizationReviewItem? {
        shownItems.first { $0.id == currentId }
    }

    /// Идёт ли отправка.
    public private(set) var isSubmitting = false

    // MARK: - Тексты; локализация за хостом. nil и пустая строка — текст по умолчанию

    public var titleText: String? = PersonalizationNewReviewScreen.defaultTitleText {
        didSet { titleText = OrderScreenParts.text(titleText, or: Self.defaultTitleText); applyTexts() }
    }

    /// Подсказка поля рекомендации.
    public var recommendText: String? = PersonalizationNewReviewScreen.defaultRecommendText {
        didSet { recommendText = OrderScreenParts.text(recommendText, or: Self.defaultRecommendText); applyTexts() }
    }

    public var recommendYesText: String? = PersonalizationNewReviewScreen.defaultRecommendYesText {
        didSet { recommendYesText = OrderScreenParts.text(recommendYesText, or: Self.defaultRecommendYesText); applyTexts(); render() }
    }

    public var recommendNoText: String? = PersonalizationNewReviewScreen.defaultRecommendNoText {
        didSet { recommendNoText = OrderScreenParts.text(recommendNoText, or: Self.defaultRecommendNoText); applyTexts(); render() }
    }

    public var advantagesLabelText: String? = PersonalizationNewReviewScreen.defaultAdvantagesLabelText {
        didSet { advantagesLabelText = OrderScreenParts.text(advantagesLabelText, or: Self.defaultAdvantagesLabelText); applyTexts() }
    }

    public var disadvantagesLabelText: String? = PersonalizationNewReviewScreen.defaultDisadvantagesLabelText {
        didSet { disadvantagesLabelText = OrderScreenParts.text(disadvantagesLabelText, or: Self.defaultDisadvantagesLabelText); applyTexts() }
    }

    public var commentLabelText: String? = PersonalizationNewReviewScreen.defaultCommentLabelText {
        didSet { commentLabelText = OrderScreenParts.text(commentLabelText, or: Self.defaultCommentLabelText); applyTexts() }
    }

    /// Подпись блока фото.
    public var photosTitleText: String? = PersonalizationNewReviewScreen.defaultPhotosTitleText {
        didSet { photosTitleText = OrderScreenParts.text(photosTitleText, or: Self.defaultPhotosTitleText); applyTexts() }
    }

    /// Подсказка блока фото по `maxPhotos`; `nil` — «Up to 5 photos».
    public var photosHintText: ((Int) -> String)? {
        didSet { applyTexts() }
    }

    public var sendText: String? = PersonalizationNewReviewScreen.defaultSendText {
        didSet { sendText = OrderScreenParts.text(sendText, or: Self.defaultSendText); applyTexts() }
    }

    public var previousText: String? = PersonalizationNewReviewScreen.defaultPreviousText {
        didSet { previousText = OrderScreenParts.text(previousText, or: Self.defaultPreviousText); applyTexts() }
    }

    public var nextText: String? = PersonalizationNewReviewScreen.defaultNextText {
        didSet { nextText = OrderScreenParts.text(nextText, or: Self.defaultNextText); applyTexts() }
    }

    /// Тост после отправки.
    public var sentText: String? = PersonalizationNewReviewScreen.defaultSentText {
        didSet { sentText = OrderScreenParts.text(sentText, or: Self.defaultSentText) }
    }

    /// Тост, когда отправить не вышло, а хост сообщения не дал.
    public var errorText: String? = PersonalizationNewReviewScreen.defaultErrorText {
        didSet { errorText = OrderScreenParts.text(errorText, or: Self.defaultErrorText) }
    }

    /// Товаров не осталось.
    public var finishedText: String? = PersonalizationNewReviewScreen.defaultFinishedText {
        didSet { finishedText = OrderScreenParts.text(finishedText, or: Self.defaultFinishedText); applyTexts() }
    }

    // MARK: - Подписи для VoiceOver

    /// Как VoiceOver называет звёзды.
    public var ratingLabel: String? = PersonalizationNewReviewScreen.defaultRatingLabel {
        didSet { ratingLabel = OrderScreenParts.text(ratingLabel, or: Self.defaultRatingLabel); applyTexts() }
    }

    /// Как VoiceOver называет фото: номер с единицы и всего; `nil` — «Photo 1 of 3».
    public var photoLabel: ((Int, Int) -> String)? {
        didSet { photos.photoLabel = photoLabel ?? Self.defaultPhotoLabel }
    }

    public var addPhotoLabel: String? = "Add photo" {
        didSet { photos.addLabel = addPhotoLabel }
    }

    public var removePhotoLabel: String? = "Remove photo" {
        didSet { photos.removeLabel = removePhotoLabel }
    }

    /// Загрузчик картинок товаров и фото адресом; `nil` — встроенный.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        didSet {
            shownProduct = nil
            applyPhotoLoader()
            render()
        }
    }

    // MARK: - Колбэки

    /// Стрелка «назад» в заголовке; `nil` — без стрелки.
    public var onBack: (() -> Void)? {
        didSet { title.showBack = onBack != nil }
    }

    /// Отзыв отправлен; один раз на отзыв.
    public var onSubmitted: ((PersonalizationReviewItem, PersonalizationReviewForm) -> Void)?

    /// Отправлен отзыв на последний товар: хост закрывает экран. Список, пустой с самого начала, — не
    /// повод.
    public var onFinished: (() -> Void)?

    // MARK: - Вид

    /// Прокручивается ли экран сам. `false` — для вложения в чужую вертикальную прокрутку: высота
    /// экрана идёт по содержимому, прокрутку, безопасную зону и клавиатуру обслуживает внешняя.
    public var isScrollEnabled: Bool {
        get { body.isScrollEnabled }
        set { body.isScrollEnabled = newValue }
    }

    // MARK: - Внутреннее; тесты подставляют своё

    /// Что покупатель ввёл для товара.
    struct Draft: Equatable {
        var rating = 0
        var recommended: Bool?
        var advantages = ""
        var disadvantages = ""
        var comment = ""
        var photos: [PersonalizationImageSource] = []
    }

    static let yesId = "yes"
    static let noId = "no"
    private static let defaultPhotoLabel: (Int, Int) -> String = { "Photo \($0) of \($1)" }
    /// От формы до кнопки отправки.
    private static let sendGap = PersonalizationSpacing.xl4  // 32

    lazy var reporter = AuthScreenReporter(view: self, logName: "New review screen", screenName: Self.defaultScreenName, shopId: nil)

    /// Сообщить попапам v3 об открытом экране.
    var reportScreen: (PersonalizationSDK, String) -> Void {
        get { reporter.reportScreen }
        set { reporter.reportScreen = newValue }
    }

    /// Тост экрана — у верхнего края: внизу клавиатура.
    lazy var showToast: (String) -> Void = { [weak self] text in self?.body.showToast(text) }

    /// Просмотр фото поверх экрана.
    lazy var presentViewer: (PersonalizationReviewPhotoViewer) -> Void = { [weak self] viewer in
        guard let self else { return }
        ReviewScreenParts.present(viewer, from: self)
    }

    var shows: KitScreenShows { reporter.shows }

    let body = AuthScreenBody()
    let form = UIStackView()
    let productBox = UIStackView()
    let dropdown = PersonalizationDropdown()
    /// Подпись, подсказка и плитки.
    let photosBlock = UIStackView()
    let photosLabel = UILabel()
    let photosHint = UILabel()
    let photos = PersonalizationReviewPhotos()
    let send = AuthSubmitButton(size: .md)
    let previousButton = PersonalizationButton(size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowLeft)
    let nextButton = PersonalizationButton(size: .md, view: .secondary, iconEnd: PersonalizationIcons.arrowRight)
    let navigation = UIStackView()
    /// Введённое по `id` товара.
    private(set) var drafts: [String: Draft] = [:]

    private var shownItems: [PersonalizationReviewItem] = []
    private var pendingItems: [PersonalizationReviewItem]?
    /// Последний список хоста, с отправленными: с него форма начинается заново.
    private var givenItems: [PersonalizationReviewItem] = []
    private var currentId: String?
    private var shownProduct: PersonalizationReviewItem?
    private var wasShown = false
    private(set) var isPickingPhotos = false
    /// Номер выбора фото: ответ прежнего покупателя не нужен.
    private var pickSeq = 0
    private weak var viewer: PersonalizationReviewPhotoViewer?
    /// Отзыв отправлен и мог быть последним: `onFinished` — когда экран показан.
    private var finishDue = false
    /// Отзывы на них отправлены: до другого покупателя в форму не возвращаются.
    private var sentIds: Set<String> = []
    /// Номер отправки: ответ прежнего покупателя не нужен.
    private var submitSeq = 0
    private var scrollObservation: NSKeyValueObservation?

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

    // MARK: - Раскладка

    private func setup() {
        backgroundColor = PersonalizationColor.backgroundGeneric
        let padding = PersonalizationSpacing.xl  // 16
        title.showBack = false
        title.onBack = { [weak self] in self?.onBack?() }

        productBox.axis = .vertical
        // Звёзды своей ширины: нажатие правее ряда — не оценка.
        let starsRow = UIView()
        stars.translatesAutoresizingMaskIntoConstraints = false
        starsRow.addSubview(stars)
        NSLayoutConstraint.activate([
            stars.topAnchor.constraint(equalTo: starsRow.topAnchor),
            stars.bottomAnchor.constraint(equalTo: starsRow.bottomAnchor),
            stars.leadingAnchor.constraint(equalTo: starsRow.leadingAnchor),
            stars.trailingAnchor.constraint(lessThanOrEqualTo: starsRow.trailingAnchor)
        ])

        recommendField.onSelectTap = { [weak self] in self?.openRecommendations() }
        dropdown.onSelected = { [weak self] id in self?.edit { $0.recommended = id == Self.yesId } }
        for (field, part) in textFields {
            field.multiline = true
            field.onTextChange = { [weak self, weak field] text in self?.typed(text, in: field, part: part) }
        }
        setupPhotos()

        send.button.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        previousButton.addTarget(self, action: #selector(previousTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        navigation.axis = .horizontal
        navigation.distribution = .fillEqually
        navigation.spacing = PersonalizationSpacing.lg  // 12
        [previousButton, nextButton].forEach(navigation.addArrangedSubview)

        form.axis = .vertical
        form.alignment = .fill
        form.spacing = padding
        form.isLayoutMarginsRelativeArrangement = true
        form.directionalLayoutMargins = NSDirectionalEdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding)
        [productBox, starsRow, recommendField, advantagesField, disadvantagesField, commentField, photosBlock, send, navigation]
            .forEach(form.addArrangedSubview)
        form.setCustomSpacing(Self.sendGap, after: photosBlock)

        body.setSteps([form, finishedState])
        body.focusViews = { [weak self] in
            guard let self, let field = self.textFields.first(where: { $0.field.textView.isFirstResponder })?.field else { return [] }
            return [field, self.send]
        }
        body.translatesAutoresizingMaskIntoConstraints = false
        addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: topAnchor),
            body.bottomAnchor.constraint(equalTo: bottomAnchor),
            body.leadingAnchor.constraint(equalTo: leadingAnchor),
            body.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        // Клавиатура уходит — форма под открытым списком сдвигается, список за ней.
        scrollObservation = body.scroll.observe(\.contentOffset) { [weak self] _, _ in
            self?.dropdown.superview?.setNeedsLayout()
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedOutside))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        body.addGestureRecognizer(tap)

        applyTexts()
        applyPhotoLoader()
        showStep()
        render()
        renderPhotos()
    }

    private func setupPhotos() {
        photosLabel.numberOfLines = 0
        photosHint.numberOfLines = 0
        photos.onRemove = { [weak self] index in self?.removePhoto(at: index) }
        photos.onPhotoTap = { [weak self] index in self?.openPhotos(at: index) }
        photos.onAdd = { [weak self] in self?.addPhotos() }
        photosBlock.axis = .vertical
        photosBlock.alignment = .fill
        photosBlock.spacing = PersonalizationSpacing.sm  // 4
        [photosLabel, photosHint, photos].forEach(photosBlock.addArrangedSubview)
        photosBlock.setCustomSpacing(PersonalizationSpacing.md, after: photosHint)  // 8
    }

    private func applyTexts() {
        title.text = titleText
        recommendField.placeholder = recommendText
        dropdown.items = [
            PersonalizationDropdown.Item(id: Self.yesId, text: recommendYesText ?? Self.defaultRecommendYesText),
            PersonalizationDropdown.Item(id: Self.noId, text: recommendNoText ?? Self.defaultRecommendNoText)
        ]
        advantagesField.label = advantagesLabelText
        disadvantagesField.label = disadvantagesLabelText
        commentField.label = commentLabelText
        let labelStyle = PersonalizationTextStyle(size: 16, lineHeight: 20, tracking: 0, weight: .medium)
        photosLabel.attributedText = labelStyle.attributed(photosTitleText ?? Self.defaultPhotosTitleText, color: PersonalizationColor.textSecondary)
        photosHint.attributedText = PersonalizationTypography.smDefault.attributed(
            photosHintText?(maxPhotos) ?? Self.photosHint(maxPhotos), color: PersonalizationColor.textHint
        )
        send.text = sendText
        previousButton.text = previousText
        nextButton.text = nextText
        finishedState.message = finishedText
        stars.accessibilityLabel = ratingLabel
    }

    private static func photosHint(_ count: Int) -> String {
        count == 1 ? "Up to 1 photo" : "Up to \(count) photos"
    }

    private func applyPhotoLoader() {
        photos.imageLoader = photoLoader
    }

    private var photoLoader: (UIImageView, String) -> Void {
        let hostLoader = imageLoader
        return { imageView, url in OrderScreenParts.loadImage(imageView, url: url, with: hostLoader) }
    }

    /// Форма или «всё оценено», с начала прокрутки.
    private func showStep() {
        if currentItem == nil {
            body.show(finishedState, fills: true)
        } else {
            body.show(form)
        }
    }

    /// Состояние на экран: товар, введённое для него и кнопки.
    private func render() {
        guard let item = currentItem else { return }
        renderProduct(item)
        let draft = self.draft
        stars.onChange = isSubmitting ? nil : { [weak self] value in self?.edit { $0.rating = value } }
        if stars.filledStars != draft.rating { stars.rating = Double(draft.rating) }
        recommendField.text = draft.recommended.map { $0 ? recommendYesText : recommendNoText } ?? nil
        dropdown.selectedId = draft.recommended.map { $0 ? Self.yesId : Self.noId }
        recommendField.isEnabled = !isSubmitting
        for (field, part) in textFields {
            if (field.text ?? "") != draft[keyPath: part] { field.text = draft[keyPath: part] }
            field.isEnabled = !isSubmitting
        }
        send.isLoading = isSubmitting
        send.isActive = submit != nil && draft.rating > 0 && !isPickingPhotos

        let index = shownItems.firstIndex { $0.id == item.id } ?? 0
        previousButton.isHidden = index == 0
        nextButton.isHidden = index == shownItems.count - 1
        navigation.isHidden = shownItems.count < 2
        previousButton.isEnabled = !isSubmitting
        nextButton.isEnabled = !isSubmitting
        photos.isUserInteractionEnabled = !isSubmitting
    }

    private func renderProduct(_ item: PersonalizationReviewItem) {
        guard shownProduct != item else { return }
        shownProduct = item
        productBox.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let product = PersonalizationReviewedProduct(brand: item.brand, name: item.name)
        ReviewScreenParts.loadImage(item.imageUrl, into: product, with: imageLoader)
        productBox.addArrangedSubview(product)
    }

    /// Плитки — отдельно от прочего: их картинки грузятся заново только с новым списком фото.
    private func renderPhotos() {
        photosBlock.isHidden = onAddPhotos == nil
        // Скрытый блок своего отступа до кнопки не держит.
        form.setCustomSpacing(onAddPhotos == nil ? Self.sendGap : PersonalizationSpacing.xl, after: commentField)
        if photos.maxPhotos != maxPhotos { photos.maxPhotos = maxPhotos }
        photos.photos = draft.photos
    }

    // MARK: - Введённое

    var textFields: [(field: PersonalizationInputField, part: WritableKeyPath<Draft, String>)] {
        [(advantagesField, \.advantages), (disadvantagesField, \.disadvantages), (commentField, \.comment)]
    }

    /// Введённое для показанного товара.
    var draft: Draft {
        currentId.flatMap { drafts[$0] } ?? Draft()
    }

    private func edit(_ change: (inout Draft) -> Void) {
        guard !isSubmitting, let id = currentItem?.id else { return render() }
        var draft = drafts[id] ?? Draft()
        change(&draft)
        drafts[id] = draft
        render()
    }

    private func typed(_ text: String, in field: PersonalizationInputField?, part: WritableKeyPath<Draft, String>) {
        // Во время отправки поля выключены; что всё же пришло (автоисправление при уходе с поля) — назад.
        edit { $0[keyPath: part] = text }
        if field?.textView.isFirstResponder == true { body.revealFocus(animated: false) }
    }

    /// Отзыв, который уйдёт в `submit`.
    var enteredForm: PersonalizationReviewForm {
        let draft = self.draft
        return PersonalizationReviewForm(
            rating: draft.rating,
            recommended: draft.recommended,
            advantages: AuthScreenParts.trimmed(draft.advantages),
            disadvantages: AuthScreenParts.trimmed(draft.disadvantages),
            comment: AuthScreenParts.trimmed(draft.comment),
            photos: onAddPhotos == nil ? [] : draft.photos
        )
    }

    private func openRecommendations() {
        guard !isSubmitting, currentItem != nil else { return }
        endEditing(true)
        dropdown.show(under: recommendField)
    }

    // MARK: - Фото

    private func addPhotos() {
        let left = maxPhotos - draft.photos.count
        guard let onAddPhotos, let id = currentId, !isPickingPhotos, !isSubmitting, left > 0 else { return }
        endEditing(true)
        isPickingPhotos = true
        pickSeq += 1
        let seq = pickSeq
        render()
        _Concurrency.Task { @MainActor [weak self] in
            var picked: [PersonalizationImageSource] = []
            do {
                picked = try await onAddPhotos(left)
            } catch {
                self?.log("the host's photo picker failed (\(OrderScreenParts.logKind(of: error)))")
            }
            self?.photosPicked(picked, for: id, seq: seq)
        }
    }

    /// Фото — тому товару, для которого их выбирали, даже если на экране уже другой.
    private func photosPicked(_ picked: [PersonalizationImageSource], for id: String, seq: Int) {
        guard seq == pickSeq else { return }
        isPickingPhotos = false
        render()
        guard !picked.isEmpty, shownItems.contains(where: { $0.id == id }) else { return }
        var draft = drafts[id] ?? Draft()
        draft.photos += picked.prefix(max(0, maxPhotos - draft.photos.count))
        drafts[id] = draft
        if id == currentId { renderPhotos() }
    }

    /// Выбранное больше не нужно: ответ хоста, что ещё в пути, отбрасывается.
    private func dropPicking() {
        guard isPickingPhotos else { return }
        pickSeq += 1
        isPickingPhotos = false
        render()
    }

    private func removePhoto(at index: Int) {
        guard !isSubmitting, let id = currentId, var draft = drafts[id], draft.photos.indices.contains(index) else { return }
        draft.photos.remove(at: index)
        drafts[id] = draft
        renderPhotos()
    }

    private func openPhotos(at index: Int) {
        guard !isSubmitting, draft.photos.indices.contains(index) else { return }
        endEditing(true)
        let id = currentId
        let viewer = PersonalizationReviewPhotoViewer(photos: draft.photos, selectedIndex: index)
        viewer.imageLoader = photoLoader
        viewer.pageLabel = photoLabel ?? Self.defaultPhotoLabel
        viewer.removeLabel = removePhotoLabel
        viewer.onRemove = { [weak self, weak viewer] index in
            // Хост сменил товар под открытым просмотром: чужие фото не трогать.
            guard let self, id == self.currentId else { return }
            self.removePhoto(at: index)
            viewer?.photos = self.draft.photos
        }
        self.viewer = viewer
        presentViewer(viewer)
    }

    /// Список рекомендации и просмотр фото — только над своим товаром на показанном экране.
    private func closeOverlays() {
        dropdown.dismiss()
        ReviewScreenParts.dismiss(viewer)
        viewer = nil
    }

    // MARK: - Товары

    /// Новый список: показанный товар остаётся, если он в нём есть. Иначе ближайший: следующий по
    /// прежнему порядку, затем предыдущий, а если из прежних никого — на том же месте.
    private func apply(_ given: [PersonalizationReviewItem]) {
        let list = notSent(given)
        let old = shownItems
        let ids = Set(list.map(\.id))
        shownItems = list
        drafts = drafts.filter { ids.contains($0.key) }
        if let currentId, ids.contains(currentId) { return render() }
        var next: String?
        if let currentId, let index = old.firstIndex(where: { $0.id == currentId }) {
            next = old[(index + 1)...].first { ids.contains($0.id) }?.id
                ?? old[..<index].last { ids.contains($0.id) }?.id
                ?? (list.isEmpty ? nil : list[min(index, list.count - 1)].id)
        } else {
            next = startItemId.flatMap { ids.contains($0) ? $0 : nil } ?? list.first?.id
        }
        show(itemId: next)
    }

    private func notSent(_ list: [PersonalizationReviewItem]) -> [PersonalizationReviewItem] {
        list.filter { !sentIds.contains($0.id) }
    }

    /// Товар на экран, с начала прокрутки.
    private func show(itemId: String?) {
        guard itemId != currentId else { return }
        closeOverlays()
        endEditing(true)
        currentId = itemId
        render()
        renderPhotos()
        showStep()
        // VoiceOver — к новому товару: он в другом конце формы.
        if reporter.isShowing {
            UIAccessibility.post(notification: .layoutChanged, argument: itemId == nil ? finishedState : productBox.arrangedSubviews.first)
        }
    }

    private func step(_ offset: Int) {
        guard !isSubmitting, let index = shownItems.firstIndex(where: { $0.id == currentId }),
              shownItems.indices.contains(index + offset) else { return }
        show(itemId: shownItems[index + offset].id)
    }

    @objc private func previousTapped() {
        step(-1)
    }

    @objc private func nextTapped() {
        step(1)
    }

    // MARK: - Отправка

    @objc private func sendTapped() {
        send(currentItem)
    }

    private func send(_ item: PersonalizationReviewItem?) {
        guard !isSubmitting, !isPickingPhotos, let submit, let item, draft.rating > 0 else { return }
        let form = enteredForm
        // Сначала выключить: что клавиатура впишет, уходя с поля, — не берётся.
        isSubmitting = true
        closeOverlays()
        endEditing(true)
        render()
        submitSeq += 1
        let seq = submitSeq
        _Concurrency.Task { @MainActor [weak self] in
            let result: Result<PersonalizationReviewSubmitResult, Error>
            do {
                result = .success(try await submit(item, form))
            } catch {
                result = .failure(error)
            }
            self?.submitted(result, item: item, form: form, seq: seq)
        }
    }

    private func submitted(
        _ result: Result<PersonalizationReviewSubmitResult, Error>,
        item: PersonalizationReviewItem,
        form: PersonalizationReviewForm,
        seq: Int
    ) {
        // Отправка прежнего покупателя: новой форме её ответ ни о чём.
        guard seq == submitSeq else { return }
        var isSent = false
        var message: String?
        switch result {
        case .success(.ok):
            isSent = true
        case .success(.error(let text)):
            message = text
        case .failure(let error):
            log("the host's submit failed (\(OrderScreenParts.logKind(of: error)))")
        }
        isSubmitting = false
        if isSent {
            finishDue = true
            sentIds.insert(item.id)
        }
        // Список, что ждал ответа отправки, — на экран, без отправленного товара.
        let list = items
        pendingItems = nil
        apply(list)
        renderPhotos()
        guard reporter.isShowing else { return }
        if isSent {
            showToast(sentText ?? Self.defaultSentText)
            onSubmitted?(item, form)
        } else if currentId == item.id {
            // Товар исчез из списка хоста — ошибка о нём покупателю уже ни о чём не скажет.
            showToast(OrderScreenParts.text(message, or: errorText ?? Self.defaultErrorText))
        }
        finishIfDone()
    }

    /// `onFinished`: отправлен последний отзыв и экран показан.
    private func finishIfDone() {
        guard finishDue, !isSubmitting, reporter.isShowing else { return }
        finishDue = false
        if shownItems.isEmpty { onFinished?() }
    }

    private func log(_ message: String) {
        SdkLogger.area(.ui, .warning, "New review screen: \(message)", shopId: sdk?.shopId ?? shopId)
    }

    // MARK: - Клавиатура

    @objc private func tappedOutside() {
        endEditing(true)
    }

    /// Касание поля клавиатуру не закрывает.
    public func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        isOutsideFields(touch.view)
    }

    func isOutsideFields(_ view: UIView?) -> Bool {
        guard let view else { return true }
        return !textFields.contains { view.isDescendant(of: $0.field) }
    }

    // MARK: - Инстанс и показ

    /// Явный инстанс вместо резолва по `shopId` — только для кода экрана. Другой инстанс вместо прежнего —
    /// другой покупатель: форма начинается заново.
    public func attach(_ sdk: PersonalizationSDK) {
        if let current = reporter.sdk, (current as AnyObject) !== (sdk as AnyObject) { restart() }
        reporter.attach(sdk)
    }

    /// Форма другого покупателя: последний список хоста, ничего не введено и не отправлено.
    private func restart() {
        closeOverlays()
        endEditing(true)
        submitSeq += 1
        pickSeq += 1
        isSubmitting = false
        isPickingPhotos = false
        finishDue = false
        sentIds = []
        drafts = [:]
        pendingItems = nil
        currentId = nil
        apply(givenItems)
        renderPhotos()
        showStep()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            closeOverlays()
            return reporter.left()
        }
        reporter.entered { [weak self] in
            self?.wasShown = true
            // После кода экрана: хост по `onFinished` его закрывает.
            DispatchQueue.main.async { self?.finishIfDone() }
        }
    }
}
