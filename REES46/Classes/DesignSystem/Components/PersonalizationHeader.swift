import UIKit

/// Шапка магазина: меню, название, корзина со счётчиком и кабинет.
///
/// Источник: Figma Mobile SDK UI Kit, компонент Header (656:11761). Высота 48: ряд 40 и поле 8
/// снизу, поля по бокам 16. Кнопки — ghost MD 40x40: `spacing-md`, `shopping-cart` и `user-hexagon`,
/// между правыми 4. Название 18/28 полужирное Text/Secondary по центру шапки. Счётчик корзины —
/// бейдж primary SM в правом верхнем углу её кнопки, при нуле его нет.
public final class PersonalizationHeader: UIView {

    public static let height: CGFloat = 48

    public var text: String? {
        didSet { applyText() }
    }

    /// Сколько товаров в корзине. Ноль и меньше — без бейджа.
    public var cartCount: Int = 0 {
        didSet { applyCart() }
    }

    /// Показывать ли бейдж корзины.
    public var showCartCount: Bool = true {
        didSet { applyCart() }
    }

    public var showMenu: Bool = true {
        didSet { menuButton.isHidden = !showMenu }
    }

    public var showCart: Bool = true {
        didSet { applyCart() }
    }

    public var showAccount: Bool = true {
        didSet { accountButton.isHidden = !showAccount }
    }

    public var onMenu: (() -> Void)?
    public var onCart: (() -> Void)?
    public var onAccount: (() -> Void)?

    /// Подписи кнопок для VoiceOver.
    public var menuLabel: String? = "Menu" {
        didSet { menuButton.accessibilityLabel = menuLabel }
    }

    public var cartLabel: String? = "Cart" {
        didSet { cartButton.accessibilityLabel = cartLabel }
    }

    public var accountLabel: String? = "Account" {
        didSet { accountButton.accessibilityLabel = accountLabel }
    }

    private let label = UILabel()
    private let menuButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.spacingMd)
    private let cartButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.shoppingCart)
    private let accountButton = PersonalizationButton(size: .md, view: .ghost, iconStart: PersonalizationIcons.userHexagon)
    private let badge = PersonalizationBadge(size: .sm, view: .primary)

    public init(
        text: String? = nil,
        cartCount: Int = 0,
        showMenu: Bool = true,
        showCart: Bool = true,
        showAccount: Bool = true
    ) {
        super.init(frame: .zero)
        self.text = text
        self.cartCount = cartCount
        self.showMenu = showMenu
        self.showCart = showCart
        self.showAccount = showAccount
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        menuButton.accessibilityLabel = menuLabel
        cartButton.accessibilityLabel = cartLabel
        accountButton.accessibilityLabel = accountLabel
        menuButton.addTarget(self, action: #selector(menuTapped), for: .touchUpInside)
        cartButton.addTarget(self, action: #selector(cartTapped), for: .touchUpInside)
        accountButton.addTarget(self, action: #selector(accountTapped), for: .touchUpInside)
        menuButton.isHidden = !showMenu
        accountButton.isHidden = !showAccount

        label.accessibilityTraits = .header
        label.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)
        let right = UIStackView(arrangedSubviews: [cartButton, accountButton])
        right.axis = .horizontal
        right.spacing = PersonalizationSpacing.sm  // 4
        // Касание бейджа достаётся кнопке под ним.
        badge.isUserInteractionEnabled = false

        for view in [label, menuButton, right, badge] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let side = PersonalizationSpacing.paddingX  // 16
        // Название стоит по центру шапки и сдвигается, только когда упирается в кнопки.
        let centre = label.centerXAnchor.constraint(equalTo: centerXAnchor)
        centre.priority = .defaultHigh
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            menuButton.topAnchor.constraint(equalTo: topAnchor),
            menuButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            right.topAnchor.constraint(equalTo: topAnchor),
            right.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side),
            badge.topAnchor.constraint(equalTo: cartButton.topAnchor),
            badge.trailingAnchor.constraint(equalTo: cartButton.trailingAnchor),
            label.centerYAnchor.constraint(equalTo: menuButton.centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: menuButton.trailingAnchor, constant: PersonalizationSpacing.sm),
            label.trailingAnchor.constraint(lessThanOrEqualTo: right.leadingAnchor, constant: -PersonalizationSpacing.sm),
            centre
        ])
        applyText()
        applyCart()
    }

    @objc private func menuTapped() {
        onMenu?()
    }

    @objc private func cartTapped() {
        onCart?()
    }

    @objc private func accountTapped() {
        onAccount?()
    }

    private func applyText() {
        label.attributedText = text.map {
            PersonalizationTypography.lgEmphasized.attributed($0, color: PersonalizationColor.textSecondary, alignment: .center, lineBreak: .byTruncatingTail)
        }
    }

    private func applyCart() {
        cartButton.isHidden = !showCart
        let shown = showCart && showCartCount && cartCount > 0
        badge.isHidden = !shown
        badge.text = shown ? "\(cartCount)" : nil
        cartButton.accessibilityValue = shown ? "\(cartCount)" : nil
    }
}
