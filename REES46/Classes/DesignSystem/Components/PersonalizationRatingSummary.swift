import UIKit

/// Сводная оценка товара: крупное число, звёзды и сколько отзывов.
///
/// Источник: Figma Mobile SDK UI Kit, страница Product reviews (699:15086). Число 60/64 полужирное
/// Text/Primary строкой хоста, через 4 звёзды MD с округлением до целой, через 16 число отзывов
/// 16/24 Text/Secondary — его может не быть.
public final class PersonalizationRatingSummary: UIView {

    /// Уже отформатированная оценка — «4.9».
    public var value: String? {
        didSet { applyTexts() }
    }

    /// Та же оценка числом: сколько звёзд заполнить.
    public var rating: Double = 0 {
        didSet { stars.rating = rating }
    }

    /// Сколько отзывов, строкой хоста. `nil` или пустая — без неё.
    public var countText: String? {
        didSet { applyTexts() }
    }

    private let valueLabel = UILabel()
    private let stars = PersonalizationReviewStars(size: .md)
    private let countLabel = UILabel()

    public init(value: String? = nil, rating: Double = 0, countText: String? = nil) {
        super.init(frame: .zero)
        self.value = value
        self.rating = rating
        self.countText = countText
        stars.rating = rating
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        valueLabel.numberOfLines = 0
        countLabel.numberOfLines = 0
        // Звёзды читаются вместе с числом, отдельным элементом не нужны.
        stars.isAccessibilityElement = false
        let column = UIStackView(arrangedSubviews: [valueLabel, stars, countLabel])
        column.axis = .vertical
        column.alignment = .fill
        column.spacing = PersonalizationSpacing.sm  // 4
        column.setCustomSpacing(PersonalizationSpacing.xl, after: stars)  // 16
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        applyTexts()
    }

    private func applyTexts() {
        valueLabel.attributedText = value.map {
            PersonalizationTypography.xl6Emphasized.attributed($0, color: PersonalizationColor.textPrimary)
        }
        countLabel.attributedText = countText.map {
            PersonalizationTypography.baseDefault.attributed($0, color: PersonalizationColor.textSecondary)
        }
        countLabel.isHidden = (countText ?? "").isEmpty
        accessibilityLabel = [value, countText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
