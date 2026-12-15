import UIKit

/// Рейтинг товара, короткая форма.
///
/// Источник: Figma Mobile SDK UI Kit, секция Rating (88:209), фрейм Product Short (237:4711).
/// Вариант Reviews меняет только данные и цвет звезды: без отзывов она серая.
///
/// Внимание: типографика 16/20 — кегль со ступени base, интерлиньяж со ступени sm.
/// Ступень base — это 16/24, поэтому размеры заданы явно.
///
/// Звезда — Semantic/Warning Subtle, без отзывов — Semantic/Neutral Subtle.
public final class PersonalizationRating: UIView {

    private let stack = UIStackView()
    private let star = UIImageView()
    private let valueLabel = UILabel()
    private let reviewsLabel = UILabel()

    /// 16/20: у оценки полужирный, у числа отзывов обычный.
    private func textStyle(_ weight: UIFont.Weight) -> PersonalizationTextStyle {
        PersonalizationTextStyle(
            size: PersonalizationTypography.baseDefault.size,
            lineHeight: PersonalizationTypography.smDefault.lineHeight,
            tracking: PersonalizationTypography.baseDefault.tracking,
            weight: weight
        )
    }

    public init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.sm  // 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            // В макете у строки есть нижний отступ 4.
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -PersonalizationSpacing.sm),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            // Строка прижата к началу: если хост растянет компонент, числа не разъедутся.
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])

        star.image = PersonalizationIcons.starFill
        // Ассет чёрный, а тинт ставится в set(_:reviews:). Без этой строки
        // компонент до первого вызова показывал бы чёрную звезду.
        star.tintColor = PersonalizationColor.neutralSubtle
        star.contentMode = .scaleAspectFit
        star.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            star.widthAnchor.constraint(equalToConstant: 20),
            star.heightAnchor.constraint(equalToConstant: 20)
        ])

        let numbers = UIStackView(arrangedSubviews: [valueLabel, reviewsLabel])
        numbers.axis = .horizontal
        numbers.alignment = .firstBaseline
        numbers.spacing = PersonalizationSpacing.xs  // 2

        stack.addArrangedSubview(star)
        stack.addArrangedSubview(numbers)
    }

    /// - Parameter value: уже отформатированная оценка: в макете «4,7» с запятой.
    public func set(value: String, reviews: Int) {
        valueLabel.attributedText = textStyle(.semibold).attributed(value, color: PersonalizationColor.textSecondary)
        reviewsLabel.attributedText = textStyle(.regular).attributed("(\(reviews))", color: PersonalizationColor.textHint)

        star.tintColor = reviews > 0
            ? PersonalizationColor.semanticWarningSubtle
            : PersonalizationColor.neutralSubtle
    }
}
