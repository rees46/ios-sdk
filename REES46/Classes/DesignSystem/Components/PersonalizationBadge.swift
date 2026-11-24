import UIKit

/// Бейдж дизайн-системы.
///
/// Источник: Figma Mobile SDK UI Kit, секция Badge (241:7434), компонент Badge (686:6803):
/// 3 размера x 6 видов.
///
/// Внимание: типографика бейджа не совпадает со ступенями `PersonalizationTypography` —
/// кегль берётся с одной ступени, интерлиньяж с другой (20/24, 16/20, 14/16).
/// Поэтому стиль собирается здесь явно, а не переиспользуется.
public final class PersonalizationBadge: UIView {

    public enum Size {
        case sm, md, lg

        var insets: UIEdgeInsets {
            switch self {
            case .lg: return UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
            case .md: return UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
            case .sm: return UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .lg: return PersonalizationRadius.buttonLg   // 12
            case .md: return PersonalizationRadius.buttonMd   // 10
            case .sm: return PersonalizationRadius.buttonSm   // 8
            }
        }

        var font: (size: CGFloat, lineHeight: CGFloat) {
            switch self {
            case .lg: return (20, 24)
            case .md: return (16, 20)
            case .sm: return (14, 16)
            }
        }
    }

    public var text: String? {
        didSet { applyText() }
    }

    /// Вид: warning — по умолчанию, danger — бейдж скидки на карточке товара (Card/Product, 126:2263), тот же SM в цвете Semantic/Danger.
    /// Текст светлый у всех, кроме secondary: у него Neutral Subtle и Text/Primary.
    public enum View {
        case warning, danger, primary, secondary, success, info

        var backgroundColor: UIColor {
            switch self {
            case .warning: return PersonalizationColor.semanticWarning
            case .danger: return PersonalizationColor.semanticDanger
            case .primary: return PersonalizationColor.brandPrimary
            case .secondary: return PersonalizationColor.neutralSubtle
            case .success: return PersonalizationColor.semanticSuccess
            case .info: return PersonalizationColor.semanticInfo
            }
        }

        var textColor: UIColor {
            self == .secondary ? PersonalizationColor.textPrimary : PersonalizationColor.textLightPrimary
        }
    }

    public var view: View = .warning {
        didSet { applyStyle() }
    }

    public var size: Size {
        didSet { applyStyle() }
    }

    private let label = UILabel()

    public init(text: String? = nil, size: Size = .lg, view: View = .warning) {
        self.view = view
        self.size = size
        super.init(frame: .zero)
        self.text = text
        setup()
    }

    required init?(coder: NSCoder) {
        self.size = .lg
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        clipsToBounds = true

        label.translatesAutoresizingMaskIntoConstraints = false
        label.numberOfLines = 1
        addSubview(label)

        applyStyle()
        applyText()
    }

    private var insetConstraints: [NSLayoutConstraint] = []

    private func applyStyle() {
        backgroundColor = view.backgroundColor
        layer.cornerRadius = size.cornerRadius

        NSLayoutConstraint.deactivate(insetConstraints)
        let i = size.insets
        insetConstraints = [
            label.topAnchor.constraint(equalTo: topAnchor, constant: i.top),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: i.left),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -i.right),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -i.bottom)
        ]
        NSLayoutConstraint.activate(insetConstraints)

        applyText()
    }

    private func applyText() {
        guard let text else {
            label.attributedText = nil
            return
        }
        let metrics = size.font
        let style = PersonalizationTextStyle(
            size: metrics.size,
            lineHeight: metrics.lineHeight,
            tracking: 0,
            weight: .semibold
        )
        var attributes = style.attributes
        attributes[.foregroundColor] = view.textColor
        label.attributedText = NSAttributedString(string: text, attributes: attributes)
    }
}
