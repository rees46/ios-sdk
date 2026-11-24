import UIKit

/// Площадка касания контрола: не меньше 44x44 вокруг его центра, сам рисунок при этом не растёт.
enum PersonalizationTouchArea {

    static let minimum: CGFloat = 44

    static func contains(_ point: CGPoint, in bounds: CGRect) -> Bool {
        bounds.insetBy(
            dx: min(0, (bounds.width - minimum) / 2),
            dy: min(0, (bounds.height - minimum) / 2)
        ).contains(point)
    }
}

/// Роль и состояние контролов для VoiceOver.
enum PersonalizationAccessibility {

    /// Чекбокс, радио, пункт списка: кнопка, выбранная или нет. Отдельной роли для них в UIKit нет.
    static func choiceTraits(selected: Bool, enabled: Bool = true) -> UIAccessibilityTraits {
        var traits: UIAccessibilityTraits = .button
        if selected { traits.insert(.selected) }
        if !enabled { traits.insert(.notEnabled) }
        return traits
    }

    /// Переключатель: с iOS 17 своя роль, до неё — выбранная кнопка.
    static func toggleTraits(on: Bool, enabled: Bool) -> UIAccessibilityTraits {
        if #available(iOS 17.0, *) {
            return enabled ? .toggleButton : [.toggleButton, .notEnabled]
        }
        return choiceTraits(selected: on, enabled: enabled)
    }

    /// Значение переключателя: «1» и «0» VoiceOver сам читает как «вкл.» и «выкл.».
    static func toggleValue(on: Bool) -> String? {
        if #available(iOS 17.0, *) { return on ? "1" : "0" }
        return nil
    }
}

extension PersonalizationTextStyle {

    /// Текст стиля с цветом. Выравнивание и обрезка живут в абзаце: он перекрывает
    /// `textAlignment` и `lineBreakMode` лейбла.
    func attributed(
        _ text: String,
        color: UIColor,
        alignment: NSTextAlignment = .natural,
        lineBreak: NSLineBreakMode = .byWordWrapping
    ) -> NSAttributedString {
        var result = attributes
        result[.foregroundColor] = color
        let paragraph = (paragraphStyle.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = lineBreak
        result[.paragraphStyle] = paragraph
        return NSAttributedString(string: text, attributes: result)
    }
}

/// Иконка-кнопка без подложки: рисунок заданного размера, площадка касания не меньше 44.
///
/// `UIButton` рисует шаблон его собственным размером, а у иконок кита он разный
/// (PDF 32, SVG 16–80), поэтому картинка лежит в `UIImageView` нужной стороны.
final class PersonalizationIconControl: UIControl {

    var icon: UIImage? {
        get { imageView.image }
        set { imageView.image = newValue }
    }

    var side: CGFloat {
        didSet {
            widthConstraint.constant = side
            heightConstraint.constant = side
        }
    }

    var onTap: (() -> Void)?

    override var isEnabled: Bool {
        didSet { accessibilityTraits = isEnabled ? .button : [.button, .notEnabled] }
    }

    override var isHighlighted: Bool {
        didSet { imageView.alpha = isHighlighted ? PersonalizationOpacity.disabled : 1 }
    }

    private let imageView = UIImageView()
    private lazy var widthConstraint = widthAnchor.constraint(equalToConstant: side)
    private lazy var heightConstraint = heightAnchor.constraint(equalToConstant: side)

    init(icon: UIImage?, side: CGFloat) {
        self.side = side
        super.init(frame: .zero)
        imageView.image = icon
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            widthConstraint,
            heightConstraint
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @objc private func tapped() {
        onTap?()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        PersonalizationTouchArea.contains(point, in: bounds)
    }
}
