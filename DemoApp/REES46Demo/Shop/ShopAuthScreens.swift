import UIKit
import REES46

/// Log in (the layout's PersonalAccount / Login): the kit's `PersonalizationLoginScreen` under the shop's
/// header, opened by the account's "Log in". The codes come from the demo's "shop backend"
/// (`ShopAuthCodes`): built with its local keys, the loyalty program's SMS codes of 4 digits; without
/// them, the stub (`ShopAuthStub`) — no SMS goes out, any code but 000000 signs in, and the note under the
/// steps says so. The screen reports itself to popups v3 as `login` on its own.
///
/// Signed in, the demo keeps the customer on the device, tells the SDK the profile and goes back to the
/// account. "Create an account" opens the registration. The swipe from the edge on the code step goes back
/// to the phone, as the arrow does (`ShopEdgeSwipeBack`); there the stack's own swipes are off.
final class ShopLoginViewController: UIViewController, ShopSteppedScreen {

    private let screen = PersonalizationLoginScreen(shopId: AppEnvironments.shopId)
    private var edgeSwipe: ShopEdgeSwipeBack?

    var shopSteps: ShopSwipeBack { screen }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        ShopAuthCodes.make().apply(to: screen)
        screen.validatePhone = ShopPhone.validate
        screen.formatPhone = ShopPhone.format
        screen.phoneField.placeholder = "+7 (900) 000-00-00"
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onRegister = { [weak self] in
            self?.navigationController?.pushViewController(ShopRegistrationViewController(), animated: true)
        }
        screen.onSignedIn = { [weak self] phone in
            ShopAuth.signedIn(ShopSignIn.shared.signedIn(phone: phone))
            self?.backToAccount()
        }
        // Only that it failed: the kind and the HTTP status are in the SDK's log; the text is on the screen.
        screen.onError = { _ in print("[demo shop] the code did not go") }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
        edgeSwipe = ShopEdgeSwipeBack(screen: screen, on: view)
    }
}

/// Sign up (the layout's PersonalAccount / Registration): the kit's `PersonalizationRegistrationScreen`
/// with the same source of codes, opened by "Create an account". "Continue" on its success keeps the
/// customer — the phone, the name, the e-mail — tells the SDK the profile and goes back to the account.
/// The screen reports itself to popups v3 as `registration` on its own. The swipe from the edge on the code
/// step goes back to the form; on the success it is "Continue": the customer is registered, and going back
/// must not lose them. On both the stack's own swipes are off.
final class ShopRegistrationViewController: UIViewController, ShopSteppedScreen {

    private let screen = PersonalizationRegistrationScreen(shopId: AppEnvironments.shopId)
    private var edgeSwipe: ShopEdgeSwipeBack?

    var shopSteps: ShopSwipeBack { screen }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric

        ShopAuthCodes.make().apply(to: screen)
        screen.validatePhone = ShopPhone.validate
        screen.formatPhone = ShopPhone.format
        screen.phoneField.placeholder = "+7 (900) 000-00-00"
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onRegistered = { [weak self] form in
            ShopAuth.signedIn(ShopSignIn.shared.registered(form))
            self?.backToAccount()
        }
        // Only that it failed: the kind and the HTTP status are in the SDK's log; the text is on the screen.
        screen.onError = { _ in print("[demo shop] the code did not go") }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
        edgeSwipe = ShopEdgeSwipeBack(screen: screen, on: view)
    }
}

/// What a sign-in does in the demo beyond the device: the SDK's profile.
enum ShopAuth {

    static func signedIn(_ customer: ShopCustomer) {
        Shop.withSDK { sdk in ShopProfileSync.send(customer, to: sdk) }
    }

    /// The SDK learns the personal info the customer saved (`ShopProfileSync.sendPersonalInfo`); `answer`
    /// — whether it took it.
    static func savedPersonalInfo(_ customer: ShopCustomer, answer: @escaping (Bool) -> Void) {
        Shop.withSDK { sdk in ShopProfileSync.sendPersonalInfo(customer, to: sdk, answer: answer) }
    }
}

extension UIViewController {

    /// Log in on the shop's stack.
    func openShopLogin() {
        navigationController?.pushViewController(ShopLoginViewController(), animated: true)
    }

    /// Back to the account under the sign-in screens; without one — one screen back.
    func backToAccount() {
        guard let stack = navigationController else { return }
        if let account = stack.viewControllers.last(where: { $0 is ShopAccountViewController }) {
            stack.popToViewController(account, animated: true)
        } else {
            stack.popViewController(animated: true)
        }
    }
}
