import UIKit
import REES46

/// Account (the layout's PersonalAccount / Main): the kit's `PersonalizationAccountScreen` under the
/// shop's header, opened by the header's account button. The menu has the account screens the kit
/// has — "Orders" opens the kit's orders screen, "Favorites" the kit's favorites screen,
/// "Subscriptions" the kit's subscriptions screen, and for a signed-in customer "Messages" and "Reviews" the
/// kit's messages and reviews screens, with the number of the unread and of the products that wait for a
/// review on them, asked on every show. No loyalty card.
/// It reports itself to popups v3 as `account` on its own.
///
/// Signed out, a "Log in" button stands over the menu instead of the profile card; it opens the kit's
/// login screen, and that one the registration. Signed in (`ShopSignIn`), the screen shows the card —
/// the first and the last name and the phone, or only the phone without a name — and "Log out", which
/// forgets the sign-in and nothing else: the favorites and the orders stay, and the SDK's customer is not
/// reset. The card's pencil opens the personal info (`ShopProfileEditViewController`).
///
/// The kit's screen has no title of its own, as in the layout; the demo puts the kit's page title with
/// "back" over it, as on the other account screens.
final class ShopAccountViewController: UIViewController {

    private let screen = PersonalizationAccountScreen(shopId: AppEnvironments.shopId)
    private let loginButton = PersonalizationButton(text: "Log in", size: .lg, view: .primary)
    private let loginRow = UIView()
    private let messagesBadge = ShopAccountBadge()
    private let reviewsBadge = ShopAccountBadge()
    private var observers: [NSObjectProtocol] = []

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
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
        observers.append(NotificationCenter.default.addObserver(forName: ShopSignIn.didChange, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            applySignIn()
            // Under another screen the badge waits for the next show; signed out, it goes at once.
            if viewIfLoaded?.window != nil || ShopSignIn.shared.customer == nil { askBadges() }
        })
        // A review sent from a form that is gone by then: the number on the screen changes at once.
        observers.append(NotificationCenter.default.addObserver(forName: ShopReviews.didChange, object: nil, queue: .main) { [weak self] _ in
            if self?.viewIfLoaded?.window != nil { self?.askReviewsBadge() }
        })
        applySignIn()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applySignIn()
        askBadges()
    }

    /// The card and "Log out" for a signed-in customer, "Log in" for none.
    private func applySignIn() {
        let customer = ShopSignIn.shared.customer
        loginRow.isHidden = customer != nil
        ShopAccountState.apply(
            customer,
            to: screen,
            onEdit: { [weak self] in self?.openShopProfile() },
            onMessages: { [weak self] in self?.openShopMessages() },
            onReviews: { [weak self] in self?.openShopReviews() },
            onLogout: { ShopSignIn.shared.signOut() }
        )
    }

    /// One question of each on every show: the requests are heavy for the server.
    private func askBadges() {
        let customer = ShopSignIn.shared.customer
        messagesBadge.refresh(for: customer, count: { try await ShopInbox.of($0).unreadCount() }, show: { [weak self] unread in
            self?.screen.messagesBadge = unread
        })
        askReviewsBadge()
    }

    private func askReviewsBadge() {
        reviewsBadge.refresh(for: ShopSignIn.shared.customer, count: { try await Shop.reviews(of: $0).waitingCount() }, show: { [weak self] waiting in
            self?.screen.reviewsBadge = waiting
        })
    }

    @objc private func loginTapped() {
        openShopLogin()
    }
}

/// Personal info (the layout's PersonalAccount / Profile edit): the kit's `PersonalizationProfileEditScreen`
/// under the shop's header, opened by the pencil of the account's card — only for a signed-in customer.
/// It starts from the customer's record on the device, the phone verified while it is the one the sign-in
/// confirmed by a code, the e-mail not (`ShopProfileState`); the phone is shown and checked as on the
/// login. "Save" keeps the record and tells the SDK the profile (`ShopProfileSaver`); the account's card
/// follows the record. It belongs to the customer it was opened for: signed out or another customer — it
/// closes; the same customer's newer record replaces the fields. No "Confirm e-mail": REES46 has no API
/// to confirm one. The screen reports itself to popups v3 as `profile` on its own.
final class ShopProfileEditViewController: UIViewController {

    private let screen = PersonalizationProfileEditScreen(shopId: AppEnvironments.shopId)
    private var observer: NSObjectProtocol?

    deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        screen.validatePhone = ShopPhone.validate
        screen.formatPhone = ShopPhone.format
        screen.phoneField.placeholder = "+7 (900) 000-00-00"
        // The screen belongs to the customer it was opened for: signed out or another customer — it
        // closes; the same customer's newer record replaces the fields.
        let owner = ShopSignIn.shared.customer?.confirmedPhone ?? ""
        if let customer = ShopProfileState.follow(ShopSignIn.shared.customer, owner: owner) {
            ShopProfileState.apply(customer, to: screen)
        }
        observer = NotificationCenter.default.addObserver(forName: ShopSignIn.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.follow(owner: owner)
        }
        screen.source = ShopProfileSaver(store: .shared, owner: owner) { ShopAuth.savedPersonalInfo($0, answer: $1) }
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        // Only that it failed; the text is on the screen.
        screen.onError = { _ in print("[demo shop] the personal info was not saved") }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if ShopSignIn.shared.customer == nil { shopLeaveStack() }
    }

    private func follow(owner: String) {
        guard let customer = ShopProfileState.follow(ShopSignIn.shared.customer, owner: owner) else { return shopLeaveStack() }
        ShopProfileState.apply(customer, to: screen)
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

    /// The personal info on the shop's stack.
    func openShopProfile() {
        navigationController?.pushViewController(ShopProfileEditViewController(), animated: true)
    }

    /// The subscriptions on the shop's stack.
    func openShopSubscriptions() {
        navigationController?.pushViewController(ShopSubscriptionsViewController(), animated: true)
    }
}
