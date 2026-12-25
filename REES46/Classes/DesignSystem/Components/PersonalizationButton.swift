import UIKit

/// Кнопка дизайн-системы.
///
/// Источник: Figma Mobile SDK UI Kit, секция Button (90:862), фрейм 90:869.
/// Матрица: 3 размера x 3 вида x 3 состояния x 4 конфигурации контента.
///
/// Состояние Focus из макета — это нажатие, оно приходит из `isHighlighted`.
/// Disabled — обычный `isEnabled` у `UIControl`.
public final class PersonalizationButton: UIControl {

    public enum Size {
        case lg, md, sm

        var textStyle: PersonalizationTextStyle {
            switch self {
            case .lg: return PersonalizationTypography.xlEmphasized
            case .md: return PersonalizationTypography.baseEmphasized
            // SM берёт кегль со ступени sm, а интерлиньяж со ступени base:
            // в макете 14/24, тогда как ступень sm — это 14/20.
            case .sm:
                return PersonalizationTextStyle(
                    size: PersonalizationTypography.smEmphasized.size,
                    lineHeight: PersonalizationTypography.baseEmphasized.lineHeight,
                    tracking: PersonalizationTypography.smEmphasized.tracking,
                    weight: PersonalizationTypography.smEmphasized.weight
                )
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .lg: return PersonalizationRadius.buttonLg  // 12
            case .md: return PersonalizationRadius.buttonMd  // 10
            case .sm: return PersonalizationRadius.buttonSm  // 8
            }
        }

        var paddingVertical: CGFloat {
            switch self {
            case .lg, .md: return PersonalizationSpacing.md  // 8
            case .sm: return PersonalizationSpacing.sm       // 4
            }
        }

        /// Отступ кнопки-иконки со всех сторон: квадраты 48, 40 и 32. У SM в макете отступ 4
        /// и наименьшая сторона 32 — иконка 20 стоит по центру.
        var paddingIconOnly: CGFloat {
            switch self {
            case .lg, .md: return PersonalizationSpacing.md  // 8
            case .sm: return 6
            }
        }

        /// Горизонтальный отступ со стороны без иконки.
        var paddingWide: CGFloat {
            switch self {
            case .lg: return PersonalizationSpacing.xl3 // 24
            case .md: return PersonalizationSpacing.xl  // 16
            case .sm: return PersonalizationSpacing.lg  // 12
            }
        }

        /// Горизонтальный отступ со стороны с иконкой.
        var paddingNarrow: CGFloat {
            switch self {
            case .lg: return PersonalizationSpacing.xl  // 16
            case .md: return PersonalizationSpacing.lg  // 12
            case .sm: return PersonalizationSpacing.md  // 8
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .lg: return 32
            case .md: return 24
            case .sm: return 20
            }
        }
    }

    public enum View {
        case primary, secondary, ghost
    }

    public var text: String? {
        didSet { applyContent() }
    }

    public var size: Size = .lg {
        didSet { applyContent() }
    }

    public var view: View = .primary {
        didSet { applyStyle() }
    }

    /// Кнопка стоит поверх тёмного (картинки-фона). В макете такие контролы берут
    /// инвертированную палитру: заливка Secondary белая 5%, подпись и иконка светлые.
    /// На `.primary` не влияет — она и так светлая по тексту.
    public var onDark: Bool = false {
        didSet { applyStyle() }
    }

    /// Скругление Rounded вместо радиуса размера: кнопка-иконка становится кругом.
    /// Так в макете устроен крестик Close (секция Button) — кнопка MD Secondary,
    /// у которой радиус переопределён на Rounded.
    public var rounded: Bool = false {
        didSet { applyContent() }
    }

    /// Своё скругление вместо радиуса размера (кнопка слайда сторис с `border_radius`); `nil` — по
    /// размеру. `rounded` важнее.
    public var customCornerRadius: CGFloat? {
        didSet { applyCornerRadius() }
    }

    /// Иконка перед текстом. Без текста кнопка становится кнопкой-иконкой.
    public var iconStart: UIImage? {
        didSet { applyContent() }
    }

    /// Иконка после текста.
    public var iconEnd: UIImage? {
        didSet { applyContent() }
    }

    /// Цвет иконок вместо цвета вида: крестик заголовка страницы в макете Text/Hint.
    /// Подпись и выключенную кнопку не перекрашивает.
    var iconColor: UIColor? {
        didSet { applyStyle() }
    }

    /// Заливка вместо цвета вида: красная кнопка удаления у просмотра фото.
    var fillColor: UIColor? {
        didSet { applyStyle() }
    }

    public override var isHighlighted: Bool {
        didSet { applyStyle() }
    }

    public override var isEnabled: Bool {
        didSet {
            applyStyle()
            if isEnabled { accessibilityTraits.remove(.notEnabled) } else { accessibilityTraits.insert(.notEnabled) }
        }
    }

    /// Подпись для VoiceOver: заданная хостом или текст кнопки.
    public override var accessibilityLabel: String? {
        get { super.accessibilityLabel ?? text }
        set { super.accessibilityLabel = newValue }
    }

    private let stack = UIStackView()
    private let label = UILabel()
    private let iconStartView = UIImageView()
    private let iconEndView = UIImageView()
    private var stackInsets: [NSLayoutConstraint] = []
    private var iconConstraints: [NSLayoutConstraint] = []

    public init(
        text: String? = nil,
        size: Size = .lg,
        view: View = .primary,
        iconStart: UIImage? = nil,
        iconEnd: UIImage? = nil
    ) {
        super.init(frame: .zero)
        self.text = text
        self.size = size
        self.view = view
        self.iconStart = iconStart
        self.iconEnd = iconEnd
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .button

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        iconStartView.contentMode = .scaleAspectFit
        iconEndView.contentMode = .scaleAspectFit
        label.textAlignment = .center
        // В тесном ряду (цена + бейдж + кнопка в списочной карточке) уступает подпись
        // кнопки — с многоточием, а не наезжая на соседей.
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(UILayoutPriority(rawValue: 749), for: .horizontal)
        // Подпись держит свою ширину сильнее, чем стек держится за левое поле (`hug`, 750): растянутая
        // кнопка не растягивает подпись, и иконка остаётся рядом с текстом посередине.
        label.setContentHuggingPriority(UILayoutPriority(rawValue: 751), for: .horizontal)

        stack.addArrangedSubview(iconStartView)
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(iconEndView)

        applyContent()
    }

    private func applyContent() {
        let hasText = !(text ?? "").isEmpty
        label.isHidden = !hasText
        iconStartView.isHidden = iconStart == nil
        iconEndView.isHidden = iconEnd == nil
        iconStartView.image = iconStart
        iconEndView.image = iconEnd

        applyCornerRadius()

        NSLayoutConstraint.deactivate(iconConstraints)
        iconConstraints = [
            iconStartView.widthAnchor.constraint(equalToConstant: size.iconSize),
            iconStartView.heightAnchor.constraint(equalToConstant: size.iconSize),
            iconEndView.widthAnchor.constraint(equalToConstant: size.iconSize),
            iconEndView.heightAnchor.constraint(equalToConstant: size.iconSize)
        ]
        NSLayoutConstraint.activate(iconConstraints)

        let leading: CGFloat
        let trailing: CGFloat
        let vertical: CGFloat
        if hasText {
            leading = iconStart == nil ? size.paddingWide : size.paddingNarrow
            trailing = iconEnd == nil ? size.paddingWide : size.paddingNarrow
            vertical = size.paddingVertical
        } else {
            // Кнопка-иконка — квадрат: отступ один со всех сторон.
            leading = size.paddingIconOnly
            trailing = size.paddingIconOnly
            vertical = size.paddingIconOnly
        }

        NSLayoutConstraint.deactivate(stackInsets)
        // Содержимое центрируется как группа: растянутая хостом кнопка держит иконку
        // рядом с текстом посередине, а не прижимает её к краю. Своя ширина кнопки —
        // по содержимому плюс поля: это ограничение с приоритетом ниже обязательного,
        // чтобы стек с .fill мог растянуть кнопку, а стек с .equalSpacing — нет.
        let hug = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: leading)
        hug.priority = .defaultHigh
        stackInsets = [
            stack.topAnchor.constraint(equalTo: topAnchor, constant: vertical),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vertical),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor, constant: (leading - trailing) / 2),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: leading),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -trailing),
            hug
        ]
        NSLayoutConstraint.activate(stackInsets)

        applyStyle()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if rounded { applyCornerRadius() }
    }

    /// Rounded — «pill» 999: слою он отдаётся не как есть, а половиной меньшей стороны,
    /// поэтому пересчитывается, когда размер уже известен.
    private func applyCornerRadius() {
        layer.cornerRadius = rounded
            ? min(PersonalizationRadius.rounded, min(bounds.width, bounds.height) / 2)
            : customCornerRadius ?? size.cornerRadius
    }

    private func applyStyle() {
        backgroundColor = backgroundColorForState()
        let foreground = foregroundColorForState()
        let iconTint = isEnabled ? iconColor ?? foreground : foreground
        iconStartView.tintColor = iconTint
        iconEndView.tintColor = iconTint

        guard let text, !text.isEmpty else {
            label.attributedText = nil
            return
        }
        var attributes = size.textStyle.attributes
        attributes[.foregroundColor] = foreground
        // Стиль абзаца из типографики перекрывает textAlignment лейбла, поэтому
        // центрирование задаётся в нём — иначе растянутая кнопка прижмёт текст к иконке.
        let paragraph = (size.textStyle.paragraphStyle.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        attributes[.paragraphStyle] = paragraph
        label.attributedText = NSAttributedString(string: text, attributes: attributes)
    }

    private func backgroundColorForState() -> UIColor {
        if let fillColor, isEnabled { return fillColor }
        if !isEnabled {
            switch view {
            case .primary: return PersonalizationColor.buttonPrimaryDisabled
            case .secondary: return PersonalizationColor.buttonSecondaryDisabled
            case .ghost: return PersonalizationColor.backgroundTransparent
            }
        }
        if isHighlighted {
            switch view {
            case .primary: return PersonalizationColor.buttonPrimaryFocus
            // Ghost в нажатии красится тем же, что и Secondary.
            case .secondary, .ghost: return PersonalizationColor.buttonSecondaryFocus
            }
        }
        switch view {
        // Кнопка привязана к Brand/Primary, а не к Button/Primary — так в макете.
        case .primary: return PersonalizationColor.brandPrimary
        case .secondary:
            return onDark ? PersonalizationColor.buttonSecondaryOnDark
                          : PersonalizationColor.buttonSecondary
        case .ghost: return PersonalizationColor.backgroundTransparent
        }
    }

    private func foregroundColorForState() -> UIColor {
        if view == .primary || onDark {
            return isEnabled ? PersonalizationColor.textLightPrimary
                             : PersonalizationColor.textLightHint
        }
        return isEnabled ? PersonalizationColor.textPrimary : PersonalizationColor.textHint
    }
}
