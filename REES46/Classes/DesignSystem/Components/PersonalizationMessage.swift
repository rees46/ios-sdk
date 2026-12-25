import UIKit

/// Входящее сообщение: пузырь с хвостиком.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Card/Messages/Message (688:8276). Фон
/// Background/Card, радиусы 16/16/16/0 — нижний угол у хвостика прямой, тень Elevation 1, поля 12.
/// Заголовок 12/16 полужирный, текст 12/16 Text/Secondary, время 12/16 Text/Hint отдельной строкой
/// справа. Хвостик 9x9 у начала нижнего края выступает за пузырь на 8, и компонент держит
/// под него это место.
///
/// Пузырь шириной с текст, но не шире 85% компонента. С `onTap` он нажимается весь, и для VoiceOver
/// сообщение — кнопка.
public final class PersonalizationMessage: UIView {

    /// Заголовок. `nil` или пустой — без него.
    public var title: String? {
        didSet { applyTexts() }
    }

    public var text: String? {
        didSet { applyTexts() }
    }

    /// Время строкой хоста. `nil` или пустое — без него.
    public var time: String? {
        didSet { applyTexts() }
    }

    /// Нажатие на пузырь; `nil` — сообщение не нажимается.
    public var onTap: (() -> Void)? {
        didSet { applyTap() }
    }

    /// Доля ширины компонента, больше которой пузырь не бывает.
    private static let widthShare: CGFloat = 0.85
    /// Насколько хвостик выступает за пузырь.
    static let tailWidth: CGFloat = 8

    private let bubble = Bubble()
    private let titleLabel = UILabel()
    private let textLabel = UILabel()
    private let timeLabel = UILabel()
    private let inset = PersonalizationSpacing.lg  // 12
    private let tap = UITapGestureRecognizer()

    public init(title: String? = nil, text: String? = nil, time: String? = nil) {
        super.init(frame: .zero)
        self.title = title
        self.text = text
        self.time = time
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        for label in [titleLabel, textLabel, timeLabel] { label.numberOfLines = 0 }
        let column = UIStackView(arrangedSubviews: [titleLabel, textLabel, timeLabel])
        column.axis = .vertical
        column.alignment = .fill
        for view in [bubble, column] { view.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(bubble)
        bubble.addSubview(column)
        NSLayoutConstraint.activate([
            bubble.topAnchor.constraint(equalTo: topAnchor),
            bubble.bottomAnchor.constraint(equalTo: bottomAnchor),
            bubble.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.tailWidth),
            bubble.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            bubble.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: Self.widthShare),
            column.topAnchor.constraint(equalTo: bubble.topAnchor, constant: inset),
            column.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -inset),
            column.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: inset),
            column.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -inset)
        ])
        // Пузырь держится текста: растянутый на всю ширину компонент его не растягивает.
        let hug = bubble.widthAnchor.constraint(equalToConstant: 0)
        hug.priority = UILayoutPriority(1)
        hug.isActive = true
        isAccessibilityElement = true
        tap.addTarget(self, action: #selector(tapped))
        bubble.addGestureRecognizer(tap)
        applyTap()
        applyTexts()
    }

    private func applyTap() {
        tap.isEnabled = onTap != nil
        accessibilityTraits = onTap == nil ? .staticText : .button
    }

    @objc private func tapped() {
        onTap?()
    }

    /// Двойное касание VoiceOver — нажатие, где бы ни стоял пузырь в компоненте.
    public override func accessibilityActivate() -> Bool {
        guard let onTap else { return false }
        onTap()
        return true
    }

    public override func layoutSubviews() {
        // Тексты переносятся по ширине пузыря. Сами они берут свою прошлую ширину и после узкого
        // экрана остались бы узкими.
        let width = max(bounds.width * Self.widthShare - 2 * inset, 1)
        for label in [titleLabel, textLabel, timeLabel] where label.preferredMaxLayoutWidth != width {
            label.preferredMaxLayoutWidth = width
        }
        super.layoutSubviews()
    }

    private func applyTexts() {
        show(title, in: titleLabel, style: PersonalizationTypography.xsEmphasized, color: PersonalizationColor.textPrimary)
        show(text, in: textLabel, style: PersonalizationTypography.xsDefault, color: PersonalizationColor.textSecondary)
        show(time, in: timeLabel, style: PersonalizationTypography.xsDefault, color: PersonalizationColor.textHint, alignment: .right)
        accessibilityLabel = [title, text, time].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func show(_ text: String?, in label: UILabel, style: PersonalizationTextStyle, color: UIColor, alignment: NSTextAlignment = .natural) {
        label.isHidden = (text ?? "").isEmpty
        var alignment = alignment
        if alignment == .right, effectiveUserInterfaceLayoutDirection == .rightToLeft { alignment = .left }
        label.attributedText = text.map { style.attributed($0, color: color, alignment: alignment) }
    }

    /// Пузырь с хвостиком одним контуром: так у них общая тень.
    final class Bubble: UIView {

        private static let radius: CGFloat = 16
        private static let tail: CGFloat = 9

        private let shape = CAShapeLayer()
        /// Второй слой тени Elevation 1: первую несёт сам контур.
        private let secondShadow = CALayer()

        override init(frame: CGRect) {
            super.init(frame: frame)
            layer.addSublayer(secondShadow)
            layer.addSublayer(shape)
            applyColors()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            let path = Self.path(in: bounds, mirrored: effectiveUserInterfaceLayoutDirection == .rightToLeft).cgPath
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shape.frame = bounds
            shape.path = path
            shape.shadowPath = path
            secondShadow.frame = bounds
            secondShadow.shadowPath = path
            CATransaction.commit()
        }

        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            // cgColor не переключается на смену темы сам.
            applyColors()
        }

        private func applyColors() {
            shape.fillColor = PersonalizationColor.backgroundCard.resolvedColor(with: traitCollection).cgColor
            for (shadow, target) in zip(PersonalizationElevation.e1, [shape, secondShadow]) { shadow.apply(to: target) }
        }

        /// Контур: прямоугольник с тремя скруглёнными углами, у прямого — хвостик
        /// `M9 0 L9 9 L0 9 A8 8 0 0 0 8 1 L8 0 Z` со сдвигом на −8.
        static func path(in rect: CGRect, mirrored: Bool) -> UIBezierPath {
            let radius = min(Self.radius, rect.height / 2, rect.width / 2)
            let bottom = rect.maxY
            let path = UIBezierPath()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + radius))
            path.addArc(withCenter: CGPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius, startAngle: .pi, endAngle: 1.5 * .pi, clockwise: true)
            path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
            path.addArc(withCenter: CGPoint(x: rect.maxX - radius, y: rect.minY + radius), radius: radius, startAngle: -0.5 * .pi, endAngle: 0, clockwise: true)
            path.addLine(to: CGPoint(x: rect.maxX, y: bottom - radius))
            path.addArc(withCenter: CGPoint(x: rect.maxX - radius, y: bottom - radius), radius: radius, startAngle: 0, endAngle: 0.5 * .pi, clockwise: true)
            // Низ идёт до кончика хвостика, оттуда дугой радиуса 8 вверх к краю пузыря.
            path.addLine(to: CGPoint(x: rect.minX - 8, y: bottom))
            path.addArc(withCenter: CGPoint(x: rect.minX - 8, y: bottom - 8), radius: 8, startAngle: 0.5 * .pi, endAngle: 0, clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX, y: bottom - tail))
            path.close()
            if mirrored {
                path.apply(CGAffineTransform(translationX: rect.midX * 2, y: 0).scaledBy(x: -1, y: 1))
            }
            return path
        }
    }
}
