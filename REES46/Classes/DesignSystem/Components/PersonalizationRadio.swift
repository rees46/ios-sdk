import UIKit

/// Радио, 20x20.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Radio (816:14165). В макете только размер MD.
/// Пустое — Background/Input с рамкой 1 Line/Input, выбранное — Button/Primary с точкой 8
/// Text/Light Primary; недоступное — Background/Input Disabled или Button/Primary Disabled
/// с точкой Text/Light Hint.
///
/// Нажатие только выбирает: снять выбор может лишь другое радио — за этим следит
/// `PersonalizationRadioGroup` или хост. Площадка касания не меньше 44x44.
public final class PersonalizationRadio: UIControl {

    public static let side: CGFloat = 20

    private static let dot: CGFloat = 8

    public var checked: Bool {
        didSet { applyState() }
    }

    public override var isEnabled: Bool {
        didSet { applyState() }
    }

    /// Выбрал пользователь.
    public var onChange: ((Bool) -> Void)?

    public init(checked: Bool = false) {
        self.checked = checked
        super.init(frame: CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
        setup()
    }

    required init?(coder: NSCoder) {
        self.checked = false
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        // Круг 20 не растягивается: в стеке рядом с лейблом тянуться должен лейбл.
        for axis in [NSLayoutConstraint.Axis.horizontal, .vertical] {
            setContentHuggingPriority(.required, for: axis)
            setContentCompressionResistancePriority(.required, for: axis)
        }
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        applyState()
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: Self.side, height: Self.side)
    }

    @objc private func tapped() {
        guard !checked else { return }
        checked = true
        onChange?(true)
        sendActions(for: .valueChanged)
    }

    private func applyState() {
        setNeedsDisplay()
        accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: checked, enabled: isEnabled)
    }

    public override func draw(_ rect: CGRect) {
        let side = min(bounds.width, bounds.height)
        let scale = side / Self.side
        let circle = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)

        fillColor.setFill()
        UIBezierPath(ovalIn: circle).fill()
        guard checked else {
            // Рамка внутрь, чтобы внешний размер остался ровно 20.
            let border = UIBezierPath(ovalIn: circle.insetBy(dx: 0.5 * scale, dy: 0.5 * scale))
            border.lineWidth = scale
            PersonalizationColor.lineInput.setStroke()
            border.stroke()
            return
        }
        let inset = (side - Self.dot * scale) / 2
        dotColor.setFill()
        UIBezierPath(ovalIn: circle.insetBy(dx: inset, dy: inset)).fill()
    }

    /// Заливка в текущем состоянии.
    var fillColor: UIColor {
        if checked { return isEnabled ? PersonalizationColor.buttonPrimary : PersonalizationColor.buttonPrimaryDisabled }
        return isEnabled ? PersonalizationColor.backgroundInput : PersonalizationColor.backgroundInputDisabled
    }

    /// Точка выбранного.
    var dotColor: UIColor { isEnabled ? PersonalizationColor.textLightPrimary : PersonalizationColor.textLightHint }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        PersonalizationTouchArea.contains(point, in: bounds)
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // Цвета динамические — при смене темы перерисовываем.
        setNeedsDisplay()
    }
}
