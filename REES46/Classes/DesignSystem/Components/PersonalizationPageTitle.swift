import UIKit

/// Заголовок страницы: «назад», заголовок, действия и «закрыть».
///
/// Источник: Figma Mobile SDK UI Kit, компоненты _Title/Page (679:21903) и _Title/Page/Details
/// (688:7858). Высота 40, шаг 4, кнопки — ghost MD 40x40 с иконками `angle-large-left`
/// Text/Primary и `cross-large` Text/Hint. Заголовок 20/32 полужирный Text/Primary.
///
/// С аватаром или описанием (`avatar`, `details`) — вариант Details: аватар SM, через 8 заголовок
/// 20/20 и под ним через 4 описание 14/16 Text/Hint.
///
/// Заголовок блока с произвольными краями — `PersonalizationTitle`, он крупнее (24/36).
public final class PersonalizationPageTitle: UIView {

    public static let height: CGFloat = 40

    public var text: String? {
        didSet { applyText() }
    }

    /// Описание под заголовком.
    public var details: String? {
        didSet { applyText() }
    }

    /// Аватар перед заголовком; размер ставится SM.
    public var avatar: PersonalizationAvatar? {
        didSet {
            oldValue?.removeFromSuperview()
            if let avatar {
                avatar.size = .sm
                body.insertArrangedSubview(avatar, at: 0)
            }
            applyText()
        }
    }

    /// Действия справа от заголовка — например, переключатель вида списка.
    public var actions: [UIView] = [] {
        didSet {
            oldValue.forEach { $0.removeFromSuperview() }
            actions.forEach(actionsStack.addArrangedSubview)
            actionsStack.isHidden = actions.isEmpty
        }
    }

    public var showBack: Bool = true {
        didSet { backButton.isHidden = !showBack }
    }

    public var showClose: Bool = false {
        didSet { closeButton.isHidden = !showClose }
    }

    public var onBack: (() -> Void)?
    public var onClose: (() -> Void)?

    /// Подписи кнопок для VoiceOver.
    public var backLabel: String? = "Back" {
        didSet { backButton.accessibilityLabel = backLabel }
    }

    public var closeLabel: String? = "Close" {
        didSet { closeButton.accessibilityLabel = closeLabel }
    }

    // Заголовок и описание Details: интерлиньяж меньше ступени, как в макете.
    private static let detailsTitleStyle = PersonalizationTextStyle(size: 20, lineHeight: 20, tracking: 0, weight: .semibold)
    private static let detailsStyle = PersonalizationTextStyle(
        size: 14, lineHeight: 16, tracking: PersonalizationTypography.smDefault.tracking, weight: .regular
    )

    private let backButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.angleLargeLeft)
    private let closeButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.crossLarge)
    private let body = UIStackView()
    private let titleLabel = UILabel()
    private let detailsLabel = UILabel()
    private let actionsStack = UIStackView()

    public init(text: String? = nil, details: String? = nil, showBack: Bool = true, showClose: Bool = false) {
        super.init(frame: .zero)
        self.text = text
        self.details = details
        self.showBack = showBack
        self.showClose = showClose
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backButton.accessibilityLabel = backLabel
        closeButton.accessibilityLabel = closeLabel
        closeButton.iconColor = PersonalizationColor.textHint
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        backButton.isHidden = !showBack
        closeButton.isHidden = !showClose
        titleLabel.accessibilityTraits = .header

        let texts = UIStackView(arrangedSubviews: [titleLabel, detailsLabel])
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = PersonalizationSpacing.sm  // 4
        body.addArrangedSubview(texts)
        body.axis = .horizontal
        body.alignment = .center
        body.spacing = PersonalizationSpacing.md  // 8
        actionsStack.axis = .horizontal
        actionsStack.alignment = .center
        actionsStack.spacing = PersonalizationSpacing.sm  // 4
        actionsStack.isHidden = true

        let stack = UIStackView(arrangedSubviews: [backButton, body, actionsStack, closeButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = PersonalizationSpacing.sm  // 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        // Свободную ширину забирает заголовок; тесно — он же и уступает, многоточием.
        for label in [titleLabel, detailsLabel] {
            label.setContentHuggingPriority(UILayoutPriority(249), for: .horizontal)
            label.setContentCompressionResistancePriority(UILayoutPriority(248), for: .horizontal)
        }
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: Self.height)
        ])
        applyText()
    }

    @objc private func backTapped() {
        onBack?()
    }

    @objc private func closeTapped() {
        onClose?()
    }

    private func applyText() {
        let hasDetails = !(details ?? "").isEmpty
        let style = hasDetails || avatar != nil ? Self.detailsTitleStyle : PersonalizationTypography.xlEmphasized
        titleLabel.attributedText = text.map {
            style.attributed($0, color: PersonalizationColor.textPrimary, lineBreak: .byTruncatingTail)
        }
        detailsLabel.attributedText = details.map {
            Self.detailsStyle.attributed($0, color: PersonalizationColor.textHint, lineBreak: .byTruncatingTail)
        }
        detailsLabel.isHidden = !hasDetails
    }
}
