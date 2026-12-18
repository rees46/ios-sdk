import UIKit

/// Чекбокс с подписью.
///
/// Источник: Figma Mobile SDK UI Kit, фрейм Checkbox with Label (205:10151).
/// Зазор 8, подпись обычного начертания 16/20 (MD) или 14/20 (SM); в disabled подпись
/// уходит в Text/Hint. Длинная подпись переносится по строкам (согласие на обработку данных
/// в регистрации — пять строк), чекбокс стоит у первой: он 20, как и строка.
public final class PersonalizationCheckboxWithLabel: UIControl {

    public enum Size {
        case md, sm

        /// Подпись MD 16/20 — кегль Base, но интерлиньяж SM, как в макете.
        var textStyle: PersonalizationTextStyle {
            switch self {
            case .md: return PersonalizationTextStyle(size: 16, lineHeight: 20, tracking: 0, weight: .regular)
            case .sm: return PersonalizationTypography.smDefault
            }
        }
    }

    public var text: String? {
        didSet { applyText() }
    }

    public var size: Size = .md {
        didSet { applyText() }
    }

    public var checkState: PersonalizationCheckbox.State {
        get { checkbox.checkState }
        set {
            checkbox.checkState = newValue
            applyAccessibility()
            stateDidChange?()
        }
    }

    /// Галочка поменялась — касанием или кодом хоста (`.valueChanged` наружу шлёт только касание):
    /// экраны кита, у которых от галочки зависит кнопка, следят за ней сами.
    var stateDidChange: (() -> Void)?

    public override var isEnabled: Bool {
        didSet {
            checkbox.isEnabled = isEnabled
            applyText()
            applyAccessibility()
        }
    }

    private let checkbox = PersonalizationCheckbox()
    private let label = UILabel()

    public init(text: String? = nil, state: PersonalizationCheckbox.State = .unchecked, size: Size = .md) {
        super.init(frame: .zero)
        self.text = text
        self.size = size
        checkbox.checkState = state
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        label.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [checkbox, label])
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = PersonalizationSpacing.md  // 8
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        addTarget(self, action: #selector(toggle), for: .touchUpInside)
        isAccessibilityElement = true
        applyText()
        applyAccessibility()
    }

    @objc private func toggle() {
        guard isEnabled else { return }
        checkState = checkbox.checkState == .checked ? .unchecked : .checked
        sendActions(for: .valueChanged)
    }

    private func applyText() {
        accessibilityLabel = text
        label.attributedText = text.map {
            size.textStyle.attributed($0, color: isEnabled ? PersonalizationColor.textPrimary : PersonalizationColor.textHint)
        }
    }

    private func applyAccessibility() {
        accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: checkState == .checked, enabled: isEnabled)
    }
}
