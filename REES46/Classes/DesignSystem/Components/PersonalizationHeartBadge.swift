import UIKit

/// Сердце «в избранном», 24x24.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Badge/Favorites (669:18405). Обычное — сердце
/// Background/Generic с внутренней рамкой 2 Line/Generic, отмеченное — сердце Semantic/Danger.
/// Звезда закреплённой сторис — другой компонент, `PersonalizationFavoritesBadge`.
///
/// Нажимается, только если задан `onChange`: без него касания проходят к карточке под сердцем.
/// Площадка касания не меньше 44x44. Подпись для VoiceOver хост отдаёт в `accessibilityLabel`.
public final class PersonalizationHeartBadge: UIControl {

    public static let side: CGFloat = 24

    private static let border: CGFloat = 2

    public var checked: Bool {
        didSet { applyState() }
    }

    /// Отметил или снял пользователь. `nil` — сердце только показывает состояние.
    public var onChange: ((Bool) -> Void)? {
        didSet { applyState() }
    }

    public override var isEnabled: Bool {
        didSet { applyState() }
    }

    public init(checked: Bool = false, onChange: ((Bool) -> Void)? = nil) {
        self.checked = checked
        self.onChange = onChange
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
        guard let onChange else { return }
        checked.toggle()
        onChange(checked)
        sendActions(for: .valueChanged)
    }

    private func applyState() {
        setNeedsDisplay()
        guard onChange != nil else {
            accessibilityTraits = checked ? [.image, .selected] : .image
            return
        }
        accessibilityTraits = PersonalizationAccessibility.choiceTraits(selected: checked, enabled: isEnabled)
    }

    /// Заливка сердца в текущем состоянии.
    var fillColor: UIColor { checked ? PersonalizationColor.semanticDanger : PersonalizationColor.backgroundGeneric }

    /// Рамка; у отмеченного её нет.
    var borderColor: UIColor? { checked ? nil : PersonalizationColor.lineGeneric }

    public override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        // Геометрия макета задана для 24x24; при другом размере всё масштабируется.
        let side = min(bounds.width, bounds.height)
        context.translateBy(x: bounds.midX - side / 2, y: bounds.midY - side / 2)
        context.scaleBy(x: side / Self.side, y: side / Self.side)

        let heart = Self.heart
        fillColor.setFill()
        heart.fill()
        guard let borderColor else { return }
        // Рамка внутри контура: видна половина штриха, остальное срезает обрезка.
        heart.addClip()
        heart.lineWidth = Self.border * 2
        borderColor.setStroke()
        heart.stroke()
    }

    /// Контур иконки heart-fill.
    private static var heart: UIBezierPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 12.0585, y: 4.15052))
        path.addCurve(to: CGPoint(x: 21.3266, y: 4.15052), controlPoint1: CGPoint(x: 14.6186, y: 1.61649), controlPoint2: CGPoint(x: 18.7665, y: 1.61649))
        path.addCurve(to: CGPoint(x: 21.3266, y: 13.3453), controlPoint1: CGPoint(x: 23.8907, y: 6.68876), controlPoint2: CGPoint(x: 23.8908, y: 10.8071))
        path.addLine(to: CGPoint(x: 13.4281, y: 21.1639))
        path.addCurve(to: CGPoint(x: 10.5717, y: 21.1639), controlPoint1: CGPoint(x: 12.6386, y: 21.9453), controlPoint2: CGPoint(x: 11.3612, y: 21.9453))
        path.addLine(to: CGPoint(x: 2.67324, y: 13.3453))
        path.addCurve(to: CGPoint(x: 2.67324, y: 4.15052), controlPoint1: CGPoint(x: 0.108907, y: 10.8071), controlPoint2: CGPoint(x: 0.108935, y: 6.68877))
        path.addCurve(to: CGPoint(x: 11.9406, y: 4.15052), controlPoint1: CGPoint(x: 5.23329, y: 1.61653), controlPoint2: CGPoint(x: 9.38048, y: 1.6166))
        path.addLine(to: CGPoint(x: 11.9992, y: 4.20838))
        path.close()
        return path
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onChange != nil && PersonalizationTouchArea.contains(point, in: bounds)
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        // Цвета динамические — при смене темы перерисовываем.
        setNeedsDisplay()
    }
}
