import UIKit

/// Строка меню экрана: иконка, подпись, бейдж и стрелка.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Navigation/Menuitem (679:23922). Высота 32,
/// шаг 16; иконка 32 Text/Hint, подпись 18/28 Text/Primary, бейдж primary MD, стрелка
/// `angle-right` 32 Text/Hint. Иконки, бейджа и стрелки может не быть.
public final class PersonalizationMenuItem: UIControl {

    public static let height: CGFloat = 32

    private static let iconSide: CGFloat = 32

    public var text: String? {
        didSet { applyContent() }
    }

    /// Иконка в начале строки. `nil` — без неё.
    public var icon: UIImage? {
        didSet { applyContent() }
    }

    /// Текст бейджа. `nil` или пустой — без него.
    public var badge: String? {
        didSet { applyContent() }
    }

    /// Стрелка в конце строки.
    public var showArrow: Bool = true {
        didSet { applyContent() }
    }

    public var onPress: (() -> Void)?

    public override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? PersonalizationOpacity.disabled : 1 }
    }

    private let iconView = UIImageView()
    private let label = UILabel()
    private let badgeView = PersonalizationBadge(size: .md, view: .primary)
    private let arrow = UIImageView(image: PersonalizationIcons.angleRight)

    public init(text: String? = nil, icon: UIImage? = nil, badge: String? = nil, showArrow: Bool = true, onPress: (() -> Void)? = nil) {
        super.init(frame: .zero)
        self.text = text
        self.icon = icon
        self.badge = badge
        self.showArrow = showArrow
        self.onPress = onPress
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        let stack = UIStackView(arrangedSubviews: [iconView, label, badgeView, arrow])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.paddingX  // 16
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        for image in [iconView, arrow] {
            image.contentMode = .scaleAspectFit
            image.tintColor = PersonalizationColor.textHint
            NSLayoutConstraint.activate([
                image.widthAnchor.constraint(equalToConstant: Self.iconSide),
                image.heightAnchor.constraint(equalToConstant: Self.iconSide)
            ])
        }
        // Свободную ширину забирает подпись; тесно — она же и уступает, многоточием.
        label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
        label.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Self.height),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
        applyContent()
    }

    @objc private func tapped() {
        onPress?()
    }

    private func applyContent() {
        iconView.image = icon?.withRenderingMode(.alwaysTemplate)
        iconView.isHidden = icon == nil
        label.attributedText = text.map {
            PersonalizationTypography.lgDefault.attributed($0, color: PersonalizationColor.textPrimary, lineBreak: .byTruncatingTail)
        }
        badgeView.text = badge
        badgeView.isHidden = (badge ?? "").isEmpty
        arrow.isHidden = !showArrow
        accessibilityLabel = text
        accessibilityValue = badge
    }
}
