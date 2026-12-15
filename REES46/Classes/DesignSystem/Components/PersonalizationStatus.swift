import UIKit

/// Статус: цветная точка и подпись.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Status (686:7073). Точка 12, 10 и 8 (LG/MD/SM),
/// зазор 4, подпись 16/24, 14/20 и 12/16 Text/Secondary. Без подписи (`showLabel`) остаётся
/// одна точка, VoiceOver читает подпись и тогда.
public final class PersonalizationStatus: UIView {

    public enum Size {
        case lg, md, sm

        var dot: CGFloat {
            switch self {
            case .lg: return 12
            case .md: return 10
            case .sm: return 8
            }
        }

        var textStyle: PersonalizationTextStyle {
            switch self {
            case .lg: return PersonalizationTypography.baseDefault
            case .md: return PersonalizationTypography.smDefault
            case .sm: return PersonalizationTypography.xsDefault
            }
        }
    }

    public enum Status {
        case success, danger, warning, info, disabled

        var color: UIColor {
            switch self {
            case .success: return PersonalizationColor.semanticSuccess
            case .danger: return PersonalizationColor.semanticDanger
            case .warning: return PersonalizationColor.semanticWarning
            case .info: return PersonalizationColor.semanticInfo
            case .disabled: return PersonalizationColor.neutralSubtle
            }
        }
    }

    public var text: String? {
        didSet { applyText() }
    }

    public var status: Status {
        didSet { dot.backgroundColor = status.color }
    }

    public var size: Size {
        didSet {
            applySize()
            applyText()
        }
    }

    /// Показывать ли подпись.
    public var showLabel: Bool {
        didSet { applyText() }
    }

    private let dot = UIView()
    private let label = UILabel()
    private var dotSize: [NSLayoutConstraint] = []

    public init(text: String? = nil, status: Status = .success, size: Size = .md, showLabel: Bool = true) {
        self.text = text
        self.status = status
        self.size = size
        self.showLabel = showLabel
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.status = .success
        self.size = .md
        self.showLabel = true
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        let stack = UIStackView(arrangedSubviews: [dot, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.sm  // 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        // Своя ширина — по содержимому; растянутый хостом статус держит его у начала.
        let hug = stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        hug.priority = .defaultLow
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            hug
        ])
        dot.backgroundColor = status.color
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        applySize()
        applyText()
    }

    private func applySize() {
        dot.layer.cornerRadius = size.dot / 2
        NSLayoutConstraint.deactivate(dotSize)
        dotSize = [
            dot.widthAnchor.constraint(equalToConstant: size.dot),
            dot.heightAnchor.constraint(equalToConstant: size.dot)
        ]
        NSLayoutConstraint.activate(dotSize)
    }

    private func applyText() {
        accessibilityLabel = text
        label.isHidden = !showLabel || (text ?? "").isEmpty
        label.attributedText = text.map { size.textStyle.attributed($0, color: PersonalizationColor.textSecondary) }
    }
}
