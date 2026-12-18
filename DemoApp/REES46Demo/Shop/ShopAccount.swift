import UIKit
import REES46

/// Account (the layout's PersonalAccount / Main): the kit's `PersonalizationAccountScreen` under the
/// shop's header, opened by the header's account button. The menu has the account screens the kit
/// has — "Orders" opens the kit's orders screen, "Favorites" the kit's favorites screen,
/// "Subscriptions" the kit's subscriptions screen. No messages or reviews yet, and no loyalty card.
/// It reports itself to popups v3 as `account` on its own.
///
/// Signed out, a "Log in" button stands over the menu instead of the profile card; it opens the kit's
/// login screen, and that one the registration. Signed in (`ShopSignIn`), the screen shows the card —
/// the name and the phone, or only the phone without a name — and "Log out", which forgets the sign-in
/// and nothing else: the favorites and the orders stay, and the SDK's customer is not reset.
///
/// The kit's screen has no title of its own, as in the layout; the demo puts the kit's page title with
/// "back" over it, as on the other account screens.
final class ShopAccountViewController: UIViewController {

    private let screen = PersonalizationAccountScreen(shopId: AppEnvironments.shopId)
    private let loginButton = PersonalizationButton(text: "Log in", size: .lg, view: .primary)
    private let loginRow = UIView()
    private var observer: NSObjectProtocol?

    deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)

        let title = PersonalizationPageTitle(text: "Account")
        title.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        let padding = PersonalizationSpacing.xl
        loginButton.addTarget(self, action: #selector(loginTapped), for: .touchUpInside)
        loginButton.translatesAutoresizingMaskIntoConstraints = false
        loginRow.addSubview(loginButton)
        // Over the menu as a block of the screen: 16 at the sides and above, 24 to the menu.
        NSLayoutConstraint.activate([
            loginButton.topAnchor.constraint(equalTo: loginRow.topAnchor, constant: padding),
            loginButton.bottomAnchor.constraint(equalTo: loginRow.bottomAnchor, constant: PersonalizationSpacing.md - padding),
            loginButton.leadingAnchor.constraint(equalTo: loginRow.leadingAnchor, constant: padding),
            loginButton.trailingAnchor.constraint(equalTo: loginRow.trailingAnchor, constant: -padding)
        ])
        let top = UIStackView(arrangedSubviews: [title.shopInset(horizontal: padding), loginRow])
        top.axis = .vertical
        top.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(top)
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: header.bottomAnchor),
            top.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            top.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)
        ])

        screen.onOrders = { [weak self] in self?.openShopOrders() }
        screen.onFavorites = { [weak self] in self?.openShopFavorites() }
        screen.onSubscriptions = { [weak self] in self?.openShopSubscriptions() }
        screen.shopPinScreen(to: view, under: top)
        observer = NotificationCenter.default.addObserver(forName: ShopSignIn.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.applySignIn()
        }
        applySignIn()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applySignIn()
    }

    /// The card and "Log out" for a signed-in customer, "Log in" for none.
    private func applySignIn() {
        let customer = ShopSignIn.shared.customer
        loginRow.isHidden = customer != nil
        ShopAccountState.apply(customer, to: screen) { ShopSignIn.shared.signOut() }
    }

    @objc private func loginTapped() {
        openShopLogin()
    }
}

/// Subscriptions: the kit's `PersonalizationSubscriptionsScreen` as the whole screen under the shop's
/// header. The widget reads and saves the device's subscriptions and reports itself to popups v3 as
/// `subscriptions` on its own; the host gives it the links and the contact of the layout and routes
/// back. The links open in the browser (the widget's default), the contact as a mail.
///
/// Email and SMS take effect only for a customer whose email or phone is in the profile; the demo sets
/// none, so on a fresh device those are off.
final class ShopSubscriptionsViewController: UIViewController {

    static let contact = "support@demostore.ru"

    private let screen = PersonalizationSubscriptionsScreen(shopId: AppEnvironments.shopId)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.links = ShopSubscriptionsViewController.links
        screen.contacts = Self.contact
        screen.onContactClick = { contact in
            guard let mail = URL(string: "mailto:\(contact)") else { return }
            UIApplication.shared.open(mail)
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }

    /// The layout's three links; the demo has no pages of its own for them.
    static var links: [PersonalizationSubscriptionLink] {
        guard let site = URL(string: "https://rees46.ru") else { return [] }
        return ["Mailing rules", "Privacy policy", "Advertising consent"].map {
            PersonalizationSubscriptionLink(title: $0, url: site)
        }
    }
}

extension UIViewController {

    /// The account on the shop's stack.
    func openShopAccount() {
        navigationController?.pushViewController(ShopAccountViewController(), animated: true)
    }

    /// The subscriptions on the shop's stack.
    func openShopSubscriptions() {
        navigationController?.pushViewController(ShopSubscriptionsViewController(), animated: true)
    }
}
