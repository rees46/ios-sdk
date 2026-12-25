import UIKit

/// Состояние экрана: иконка, заголовок, сообщение и кнопка — «корзина пуста», «заказ оформлен».
///
/// Источник: Figma Mobile SDK UI Kit, компонент State (657:12298). Поля 16 по бокам и сверху,
/// 64 снизу, содержимое по центру. Между текстом и кнопкой 24, внутри текста 8. Иконка 80,
/// заголовок 24/36 полужирный Text/Primary, сообщение 18/28 Text/Secondary, кнопка primary MD.
///
/// Любой части может не быть. Пустая выдача с одной строкой текста — `PersonalizationEmptyState`.
public final class PersonalizationState: UIView {

    /// Цвет иконки: neutral — Neutral Subtle, success — Semantic/Success.
    public enum Theme {
        case neutral, success

        var iconColor: UIColor {
            switch self {
            case .neutral: return PersonalizationColor.neutralSubtle
            case .success: return PersonalizationColor.semanticSuccess
            }
        }
    }

    public var icon: UIImage? {
        didSet { applyContent() }
    }

    public var theme: Theme = .neutral {
        didSet { applyContent() }
    }

    /// Цвет иконки вместо цвета темы; `nil` — по теме. Для экранов кита: успех регистрации — Brand/Primary.
    var iconTint: UIColor? {
        didSet { applyContent() }
    }

    public var title: String? {
        didSet { applyContent() }
    }

    public var message: String? {
        didSet { applyContent() }
    }

    /// Подпись кнопки. `nil` или пустая — без кнопки.
    public var actionText: String? {
        didSet { applyContent() }
    }

    public var onAction: (() -> Void)?

    private static let iconSide: CGFloat = 80

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let texts = UIStackView()
    private let button = PersonalizationButton(size: .md, view: .primary)

    public init(icon: UIImage? = nil, title: String? = nil, message: String? = nil, actionText: String? = nil, theme: Theme = .neutral) {
        super.init(frame: .zero)
        self.icon = icon
        self.title = title
        self.message = message
        self.actionText = actionText
        self.theme = theme
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        iconView.contentMode = .scaleAspectFit
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        messageLabel.numberOfLines = 0
        button.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)

        texts.axis = .vertical
        texts.alignment = .center
        texts.spacing = PersonalizationSpacing.md  // 8
        [iconView, titleLabel, messageLabel].forEach(texts.addArrangedSubview)

        let content = UIStackView(arrangedSubviews: [texts, button])
        content.axis = .vertical
        content.alignment = .center
        content.spacing = PersonalizationSpacing.xl3  // 24
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        let top = PersonalizationSpacing.paddingY     // 16
        let bottom = PersonalizationSpacing.xl7       // 64
        let side = PersonalizationSpacing.paddingX    // 16
        // Растянутое хостом состояние держит содержимое посередине между полями.
        let area = UILayoutGuide()
        addLayoutGuide(area)
        let hug = content.topAnchor.constraint(equalTo: area.topAnchor)
        // Слабее всего внутри: растянутое состояние не растягивает подписи и кнопку.
        hug.priority = UILayoutPriority(1)
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: Self.iconSide),
            iconView.heightAnchor.constraint(equalToConstant: Self.iconSide),
            area.topAnchor.constraint(equalTo: topAnchor, constant: top),
            area.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -bottom),
            area.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            area.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side),
            content.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: area.trailingAnchor),
            content.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            content.topAnchor.constraint(greaterThanOrEqualTo: area.topAnchor),
            texts.widthAnchor.constraint(equalTo: content.widthAnchor),
            titleLabel.widthAnchor.constraint(equalTo: texts.widthAnchor),
            messageLabel.widthAnchor.constraint(equalTo: texts.widthAnchor),
            button.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor),
            hug
        ])
        applyContent()
    }

    @objc private func actionTapped() {
        onAction?()
    }

    private func applyContent() {
        iconView.image = icon?.withRenderingMode(.alwaysTemplate)
        iconView.tintColor = iconTint ?? theme.iconColor
        iconView.isHidden = icon == nil
        show(title, in: titleLabel, style: PersonalizationTypography.xl2Emphasized, color: PersonalizationColor.textPrimary)
        show(message, in: messageLabel, style: PersonalizationTypography.lgDefault, color: PersonalizationColor.textSecondary)
        texts.isHidden = iconView.isHidden && titleLabel.isHidden && messageLabel.isHidden
        button.text = actionText
        button.isHidden = (actionText ?? "").isEmpty
    }

    private func show(_ text: String?, in label: UILabel, style: PersonalizationTextStyle, color: UIColor) {
        label.isHidden = (text ?? "").isEmpty
        label.attributedText = text.map { style.attributed($0, color: color, alignment: .center) }
    }
}
