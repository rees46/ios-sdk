import UIKit

/// Отзыв о товаре: автор с датой, звёзды, рекомендация, разделы и фото.
///
/// Источник: Figma Mobile SDK UI Kit, страница Product reviews (699:15086). Поля и шаг 16. Автор —
/// аватар SM и через 8 имя 18/28 полужирное с датой 14/20 Text/Hint на одной базовой линии через 8;
/// не влезшая дата уходит на следующую строку. Дальше звёзды SM, рекомендация, разделы и фото —
/// как у `PersonalizationUserReview`. Любой части может не быть.
public final class PersonalizationProductReview: UIView {

    /// Аватар автора: инициалы, картинка и фон задаются на нём.
    public let avatar = PersonalizationAvatar(size: .sm)

    public var author: String? {
        didSet { applyAuthor() }
    }

    /// Дата строкой хоста.
    public var date: String? {
        didSet { applyAuthor() }
    }

    /// Оценка. `nil` — без звёзд.
    public var rating: Double? {
        didSet { applyRating() }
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

    /// Как VoiceOver называет фото: номер с единицы и всего.
    public var photoLabel: (Int, Int) -> String {
        get { body.photos.photoLabel }
        set { body.photos.photoLabel = newValue }
    }

    private let authorLabel = UILabel()
    private let dateLabel = UILabel()
    private lazy var names = PersonalizationPairRow(
        authorLabel, dateLabel, gap: PersonalizationSpacing.md, lineGap: 0, alignment: .firstBaseline
    )
    private let stars = PersonalizationReviewStars(size: .sm)
    private let body = PersonalizationReviewBody(gap: PersonalizationSpacing.xl)

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        authorLabel.numberOfLines = 0
        dateLabel.numberOfLines = 0
        let heading = UIStackView(arrangedSubviews: [avatar, names])
        heading.axis = .horizontal
        heading.alignment = .center
        heading.spacing = PersonalizationSpacing.md  // 8

        let column = UIStackView(arrangedSubviews: [heading, stars, body])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.xl  // 16
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        let inset = PersonalizationSpacing.paddingX  // 16
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset)
        ])
        applyAuthor()
        applyRating()
    }

    private func applyAuthor() {
        authorLabel.attributedText = author.map {
            PersonalizationTypography.lgEmphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        authorLabel.isHidden = (author ?? "").isEmpty
        dateLabel.attributedText = date.map {
            PersonalizationTypography.smDefault.attributed($0, color: PersonalizationColor.textHint)
        }
        dateLabel.isHidden = (date ?? "").isEmpty
        names.update()
    }

    private func applyRating() {
        stars.rating = rating ?? 0
        stars.isHidden = rating == nil
    }
}
