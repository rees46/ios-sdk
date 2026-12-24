import UIKit

/// Мой отзыв: товар, звёзды с датой, рекомендация, разделы и фото.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Review/User review (708:11098). Колонка
/// с шагом 12: `PersonalizationReviewedProduct`; звёзды SM и у другого края дата и время 14/20
/// Text/Secondary через черту Text/Hint; рекомендация 16/24 полужирная; разделы — заголовок 16/24
/// полужирный и через 4 текст 16/24 Text/Secondary; фото `PersonalizationReviewPhotos` без правки.
/// Любой части может не быть.
///
/// Статус модерации (`statusText`, `status`) в макете не нарисован: `PersonalizationStatus` SM своей
/// строкой между звёздами с датой и рекомендацией, с тем же шагом 12. Без текста его нет.
public final class PersonalizationUserReview: UIView {

    /// Товар отзыва. Без бренда и названия не показывается.
    public let product = PersonalizationReviewedProduct()

    /// Оценка. `nil` — без звёзд.
    public var rating: Double? {
        didSet { applyRating() }
    }

    public var date: String? {
        didSet { applyRating() }
    }

    /// Время. Без него нет и черты.
    public var time: String? {
        didSet { applyRating() }
    }

    /// Статус отзыва строкой хоста («On moderation»). `nil` или пусто — без него.
    public var statusText: String? {
        didSet { applyStatus() }
    }

    /// Цвет точки статуса.
    public var status: PersonalizationStatus.Status = .info {
        didSet { applyStatus() }
    }

    public var recommendation: String? {
        get { body.recommendation }
        set { body.recommendation = newValue }
    }

    public var sections: [PersonalizationReviewSection] {
        get { body.sections }
        set { body.sections = newValue }
    }

    public var photos: [PersonalizationImageSource] {
        get { body.photos.photos }
        set {
            body.photos.photos = newValue
            body.applyPhotos()
        }
    }

    /// Загружает фото по адресу.
    public var imageLoader: ((UIImageView, String) -> Void)? {
        get { body.photos.imageLoader }
        set { body.photos.imageLoader = newValue }
    }

    /// Нажатие на фото: его номер.
    public var onPhotoTap: ((Int) -> Void)? {
        get { body.photos.onPhotoTap }
        set { body.photos.onPhotoTap = newValue }
    }

    /// Нажатие на товар.
    public var onProductTap: (() -> Void)? {
        get { product.onTap }
        set { product.onTap = newValue }
    }

    /// Как VoiceOver называет фото: номер с единицы и всего.
    public var photoLabel: (Int, Int) -> String {
        get { body.photos.photoLabel }
        set { body.photos.photoLabel = newValue }
    }

    private let stars = PersonalizationReviewStars(size: .sm)
    private let dateLabel = UILabel()
    private lazy var ratingRow = PersonalizationPairRow(
        stars, dateLabel, gap: PersonalizationSpacing.lg, lineGap: PersonalizationSpacing.sm, placement: .spaceBetween
    )
    private let statusRow = PersonalizationStatus(status: .info, size: .sm)
    private let body = PersonalizationReviewBody(gap: PersonalizationSpacing.lg)

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        dateLabel.numberOfLines = 0
        let column = UIStackView(arrangedSubviews: [product, ratingRow, statusRow, body])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.lg  // 12
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        product.onContentChange = { [weak self] in self?.applyProduct() }
        applyProduct()
        applyRating()
        applyStatus()
    }

    private func applyProduct() {
        product.isHidden = product.isEmpty
    }

    private func applyStatus() {
        statusRow.text = statusText
        statusRow.status = status
        statusRow.isHidden = (statusText ?? "").isEmpty
    }

    private func applyRating() {
        stars.rating = rating ?? 0
        stars.isHidden = rating == nil
        dateLabel.attributedText = Self.stamp(date: date, time: time)
        dateLabel.isHidden = (dateLabel.attributedText?.length ?? 0) == 0
        ratingRow.isHidden = stars.isHidden && dateLabel.isHidden
        ratingRow.update()
    }

    /// «Дата | время»: черта Text/Hint, по 4 от неё.
    private static func stamp(date: String?, time: String?) -> NSAttributedString {
        let style = PersonalizationTypography.smDefault
        let result = NSMutableAttributedString()
        if let date, !date.isEmpty {
            result.append(style.attributed(date, color: PersonalizationColor.textSecondary))
        }
        guard let time, !time.isEmpty else { return result }
        if result.length > 0 {
            // Зазор 4 — пробел этого кегля: строка остаётся одной и переносится целиком.
            result.append(style.attributed(" | ", color: PersonalizationColor.textHint))
        }
        result.append(style.attributed(time, color: PersonalizationColor.textSecondary))
        return result
    }
}
