import UIKit

/// Переключатель.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Toggle (730:12974). MD 56x32 с ручкой 24,
/// SM 42x24 с ручкой 16, поле вокруг ручки 4. Включён — Brand/Primary и светлая ручка,
/// выключен — Neutral Subtle и ручка Text/Hint. Недоступный — весь контрол с прозрачностью 0.55.
///
/// Площадка касания не меньше 44x44. Подпись рядом ставит хост; её же он отдаёт
/// в `accessibilityLabel`.
public final class PersonalizationToggle: UIControl {

    public enum Size {
        case md, sm

        var bounds: CGSize {
            switch self {
            case .md: return CGSize(width: 56, height: 32)
            case .sm: return CGSize(width: 42, height: 24)
            }
        }

        var knob: CGFloat {
            switch self {
            case .md: return 24
            case .sm: return 16
            }
        }
    }

    public var checked: Bool {
        didSet { if checked != oldValue { applyState() } }
    }

    public var size: Size {
        didSet { applySize() }
    }

    /// Переключил пользователь. Заданное в `checked` снаружи сюда не приходит.
    public var onChange: ((Bool) -> Void)?

    public override var isEnabled: Bool {
        didSet { applyState() }
    }

    private static let animationDuration: TimeInterval = 0.2

    private let knob = UIView()
    private var knobSize: [NSLayoutConstraint] = []
    private lazy var offPosition = knob.leadingAnchor.constraint(equalTo: leadingAnchor, constant: PersonalizationSpacing.sm)
    private lazy var onPosition = knob.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -PersonalizationSpacing.sm)

    public init(checked: Bool = false, size: Size = .md) {
        self.checked = checked
        self.size = size
        super.init(frame: CGRect(origin: .zero, size: size.bounds))
        setup()
    }

    required init?(coder: NSCoder) {
        self.checked = false
        self.size = .md
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        knob.isUserInteractionEnabled = false
        knob.translatesAutoresizingMaskIntoConstraints = false
        addSubview(knob)
        knob.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true

        // Переключатель не растягивается: в строке рядом с подписью тянуться должна подпись.
        for axis in [NSLayoutConstraint.Axis.horizontal, .vertical] {
            setContentHuggingPriority(.required, for: axis)
            setContentCompressionResistancePriority(.required, for: axis)
        }
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applySize()
        applyState()
    }

    /// Ставит положение, при `animated` ручка едет.
    public func setChecked(_ checked: Bool, animated: Bool) {
        guard animated, window != nil else {
            self.checked = checked
            return
        }
        layoutIfNeeded()
        UIView.animate(withDuration: Self.animationDuration, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
            self.checked = checked
            self.layoutIfNeeded()
        }
    }

    @objc private func tapped() {
        setChecked(!checked, animated: true)
        onChange?(checked)
        sendActions(for: .valueChanged)
    }

    private func applySize() {
        layer.cornerRadius = size.bounds.height / 2
        knob.layer.cornerRadius = size.knob / 2
        NSLayoutConstraint.deactivate(knobSize)
        knobSize = [
            knob.widthAnchor.constraint(equalToConstant: size.knob),
            knob.heightAnchor.constraint(equalToConstant: size.knob)
        ]
        NSLayoutConstraint.activate(knobSize)
        invalidateIntrinsicContentSize()
    }

    private func applyState() {
        // Сначала снять прежнее: оба положения разом ручку растянули бы.
        (checked ? offPosition : onPosition).isActive = false
        (checked ? onPosition : offPosition).isActive = true
        backgroundColor = checked ? PersonalizationColor.brandPrimary : PersonalizationColor.neutralSubtle
        knob.backgroundColor = checked ? PersonalizationColor.textLightPrimary : PersonalizationColor.textHint
        alpha = isEnabled ? 1 : PersonalizationOpacity.disabled
        accessibilityTraits = PersonalizationAccessibility.toggleTraits(on: checked, enabled: isEnabled)
        accessibilityValue = PersonalizationAccessibility.toggleValue(on: checked)
    }

    public override var intrinsicContentSize: CGSize { size.bounds }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        PersonalizationTouchArea.contains(point, in: bounds)
    }
}
