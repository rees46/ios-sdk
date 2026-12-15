import UIKit

/// Рейтинг товара, полная форма: пять звёзд, оценка и число отзывов.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Rating/Product/Full (732:17880).
/// Звёзды — `PersonalizationReviewStars` MD, через 8 от них оценка 20/24 полужирная Text/Secondary
/// и число отзывов 18/20 Text/Hint, через 2 по базовой линии. Без отзывов звёзды пустые.
public final class PersonalizationRatingFull: UIView {

    private let stars = PersonalizationReviewStars(size: .md)
    private let valueLabel = UILabel()
    private let reviewsLabel = UILabel()

    // Кегли с одной ступени, интерлиньяж с другой — как в макете.
    private static let valueStyle = PersonalizationTextStyle(size: 20, lineHeight: 24, tracking: 0, weight: .semibold)
    private static let reviewsStyle = PersonalizationTextStyle(size: 18, lineHeight: 20, tracking: 0, weight: .regular)

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        let numbers = UIStackView(arrangedSubviews: [valueLabel, reviewsLabel])
        numbers.axis = .horizontal
        numbers.alignment = .firstBaseline
        numbers.spacing = PersonalizationSpacing.xs  // 2

        let stack = UIStackView(arrangedSubviews: [stars, numbers])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        stars.setContentHuggingPriority(.required, for: .horizontal)
        let hug = stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        hug.priority = .defaultLow
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            // Строка прижата к началу: если хост растянет компонент, числа не разъедутся.
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            hug
        ])
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }

    /// - Parameters:
    ///   - value: уже отформатированная оценка: в макете «4,7» с запятой.
    ///   - rating: та же оценка числом — сколько звёзд заполнить, с округлением до целой.
    ///   - reviews: число отзывов; без них звёзды пустые.
    public func set(value: String, rating: Double, reviews: Int) {
        stars.rating = reviews > 0 ? rating : 0
        valueLabel.attributedText = Self.valueStyle.attributed(value, color: PersonalizationColor.textSecondary)
        reviewsLabel.attributedText = Self.reviewsStyle.attributed("(\(reviews))", color: PersonalizationColor.textHint)
        accessibilityLabel = "\(value) (\(reviews))"
    }
}
