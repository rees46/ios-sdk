import UIKit
import REES46

/// Log in (the layout's PersonalAccount / Login): the kit's `PersonalizationLoginScreen` under the shop's
/// header, opened by the account's "Log in". The codes come from the demo's stub (`ShopAuthStub`): no
/// SMS goes out, any code but 000000 signs in — the note under the steps says so. The screen reports
/// itself to popups v3 as `login` on its own.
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

        screen.source = ShopAuthStub()
        screen.validatePhone = ShopPhone.validate
        screen.formatPhone = ShopPhone.format
        screen.noteText = ShopAuthStub.note
        screen.phoneField.placeholder = "+7 (900) 000-00-00"
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onRegister = { [weak self] in
            self?.navigationController?.pushViewController(ShopRegistrationViewController(), animated: true)
        }
        screen.onSignedIn = { [weak self] phone in
            ShopAuth.signedIn(ShopSignIn.shared.signedIn(phone: phone))
            self?.backToAccount()
        }
        screen.onError = { message in print("[demo shop] the code did not go: \(message ?? "no message")") }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
        edgeSwipe = ShopEdgeSwipeBack(screen: screen, on: view)
    }
}

/// Sign up (the layout's PersonalAccount / Registration): the kit's `PersonalizationRegistrationScreen`
/// with the same stub of codes, opened by "Create an account". "Continue" on its success keeps the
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

        screen.source = ShopAuthStub()
        screen.validatePhone = ShopPhone.validate
        screen.formatPhone = ShopPhone.format
        screen.noteText = ShopAuthStub.note
        screen.phoneField.placeholder = "+7 (900) 000-00-00"
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onRegistered = { [weak self] form in
            ShopAuth.signedIn(ShopSignIn.shared.registered(form))
            self?.backToAccount()
        }
        screen.onError = { message in print("[demo shop] the code did not go: \(message ?? "no message")") }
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
