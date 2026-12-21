import UIKit
import REES46

/// The demo's stand-in for the shop's server of SMS codes (`PersonalizationAuthSource`): nothing goes
/// out and no SMS is sent. A code is "sent" in half a second; any full code but `000000` signs in, and
/// `000000` is a wrong code. A real shop sends and checks the codes on its own server — the loyalty
/// one-time codes need the shop's secret, which an app with a backend keeps there. A demo built with the
/// local keys of its "shop backend" sends real codes instead: `ShopAuthCodes` gives the screens the kit's
/// `PersonalizationLoyaltyAuthSource`.
final class ShopAuthStub: PersonalizationAuthSource {

    static let wrongCode = "000000"

    /// The digits of the stub's codes: the code field's default.
    static let codeLength = PersonalizationCodeField.defaultLength

    /// The note the demo puts under the screens' steps (`noteText`), the same on the four platforms.
    static let note = "Demo: no SMS is sent. Any 6 digits sign you in; 000000 is a wrong code."

    private let delay: UInt64

    init(delay: TimeInterval = 0.5) {
        self.delay = UInt64(max(0, delay) * 1_000_000_000)
    }

    func sendCode(phone: String, purpose: PersonalizationAuthPurpose) async -> PersonalizationAuthResult {
        await pause()
        return .ok
    }

    func checkCode(phone: String, code: String, purpose: PersonalizationAuthPurpose, form: PersonalizationRegistrationForm?) async -> PersonalizationAuthResult {
        await pause()
        return code == Self.wrongCode ? .wrongCode : .ok
    }

    private func pause() async {
        guard delay > 0 else { return }
        try? await _Concurrency.Task.sleep(nanoseconds: delay)
    }
}

/// A phone as the demo shows and checks it: Russian numbers of 11 digits from 7 or 8, or of 10 digits,
/// as "+7 (912) 345-67-89"; any other as typed. A phone has 10 to 15 digits.
enum ShopPhone {

    static let invalidText = "Enter a valid phone number"

    static func format(_ phone: String) -> String {
        let digits = phone.filter(\.isASCII).filter(\.isNumber)
        let national: Substring
        if digits.count == 11, let first = digits.first, first == "7" || first == "8" {
            national = digits.dropFirst()
        } else if digits.count == 10 {
            national = Substring(digits)
        } else {
            return phone
        }
        let part = Array(national)
        return "+7 (\(String(part[0..<3]))) \(String(part[3..<6]))-\(String(part[6..<8]))-\(String(part[8..<10]))"
    }

    /// 10 to 15 digits is a phone; fewer or more — "Enter a valid phone number". An empty phone the
    /// kit's screens check themselves.
    static func validate(_ phone: String) -> String? {
        (10...15).contains(phone.filter(\.isASCII).filter(\.isNumber).count) ? nil : invalidText
    }
}

/// The customer the demo signed in, kept on the device: the phone, and after a registration the name
/// and the e-mail. The kit keeps nothing of a sign-in — keeping it is the app's.
struct ShopCustomer: Codable, Equatable {
    var phone: String
    var name: String?
    var email: String?
}

/// The demo's sign-in, kept in `UserDefaults` as a JSON string. "Log out" forgets it and nothing else:
/// the favorites, the cart and the orders stay, and the SDK's customer is not reset.
final class ShopSignIn {

    static let shared = ShopSignIn(defaults: .standard)

    /// Posted with the store as the object when the customer signs in or out.
    static let didChange = Notification.Name("ShopSignIn.didChange")

    static let key = "demo_shop_customer"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The signed-in customer; `nil` — signed out. A broken value is signed out.
    var customer: ShopCustomer? {
        guard let text = defaults.string(forKey: Self.key), let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ShopCustomer.self, from: data)
    }

    var isSignedIn: Bool { customer != nil }

    /// A sign-in by phone: the same customer keeps the name and the e-mail of the registration,
    /// another phone is a new customer.
    @discardableResult
    func signedIn(phone: String) -> ShopCustomer {
        var next = ShopCustomer(phone: phone)
        if let current = customer, current.phone == phone {
            next = current
        }
        save(next)
        return next
    }

    @discardableResult
    func registered(_ form: PersonalizationRegistrationForm) -> ShopCustomer {
        let next = ShopCustomer(phone: form.phone, name: form.name.isEmpty ? nil : form.name, email: form.email)
        save(next)
        return next
    }

    func signOut() {
        defaults.removeObject(forKey: Self.key)
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private func save(_ customer: ShopCustomer) {
        guard let data = try? JSONEncoder().encode(customer), let text = String(data: data, encoding: .utf8) else { return }
        defaults.set(text, forKey: Self.key)
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }
}

/// The account's main screen for the customer.
enum ShopAccountState {

    /// The profile card: the name and the phone under it; without a name — the phone in the name's
    /// place and nothing under it. The kit takes the avatar's initials only from words with letters, so
    /// a phone gives an empty avatar.
    static func profile(of customer: ShopCustomer?) -> PersonalizationAccountProfile? {
        guard let customer else { return nil }
        let phone = ShopPhone.format(customer.phone)
        guard let name = customer.name, !name.isEmpty else {
            return PersonalizationAccountProfile(name: phone)
        }
        return PersonalizationAccountProfile(name: name, details: phone)
    }

    /// Signed in — the card and "Log out"; signed out — neither: the demo shows "Log in" over the screen.
    static func apply(_ customer: ShopCustomer?, to screen: PersonalizationAccountScreen, onLogout: @escaping () -> Void) {
        screen.profile = profile(of: customer)
        screen.onLogout = customer == nil ? nil : onLogout
    }
}

/// The SDK learns the signed-in customer the way the loyalty app tells it: the profile with what the
/// customer has — the phone, and after a registration the name and the e-mail. The demo runs the old
/// core, where this is `setProfileData`; a failure is only logged.
enum ShopProfileSync {

    static func send(_ customer: ShopCustomer, to sdk: PersonalizationSDK, log: @escaping (String) -> Void = { print($0) }) {
        sdk.setProfileData(
            userEmail: customer.email,
            userPhone: customer.phone,
            firstName: customer.name
        ) { result in
            if case .failure(let error) = result {
                log("[demo shop] the profile was not saved: \(error)")
            }
        }
    }
}

// MARK: - The back swipe on screens with steps

/// A screen with steps of its own: the kit's login and registration. `shopHasStepBack` is a question
/// only — asking it does nothing; `shopStepBack()` takes the step.
protocol ShopSwipeBack: AnyObject {
    /// Whether the screen has a step back now.
    var shopHasStepBack: Bool { get }
    func shopStepBack()
}

/// The login steps back from the code to the phone.
extension PersonalizationLoginScreen: ShopSwipeBack {
    var shopHasStepBack: Bool { step == .code }
    func shopStepBack() { goBack() }
}

/// The registration steps back from the code to the form; on the success the step back is Continue: the
/// customer is registered, and going back must not lose them.
extension PersonalizationRegistrationScreen: ShopSwipeBack {
    var shopHasStepBack: Bool { step != .form }
    func shopStepBack() { goBack() }
}

/// A screen of the shop's stack over a screen with steps.
protocol ShopSteppedScreen: AnyObject {
    var shopSteps: ShopSwipeBack { get }
}

/// The back swipes of the shop's stack, which draws no bar.
enum ShopBackSwipe {

    /// Whether the stack's own back swipe — from the edge, and from iOS 26 across the content — may begin:
    /// there is a screen to go back to, no transition is under way, and the top screen has no step back of
    /// its own (that one goes back by its own swipe, `ShopEdgeSwipeBack`). Only an answer: UIKit asks it of
    /// gestures that never become a swipe back as well.
    static func systemSwipeMayBegin(in stack: UINavigationController) -> Bool {
        guard stack.viewControllers.count > 1, stack.transitionCoordinator == nil else { return false }
        return (stack.topViewController as? ShopSteppedScreen)?.shopSteps.shopHasStepBack != true
    }
}

/// The swipe from the left edge of a screen with steps: a step back once the swipe is recognized — the
/// finger went right from the edge and was lifted — not when it begins. While the screen has no step back
/// the swipe takes no touch, and the stack's own swipe closes the screen. A pan that takes only the touches
/// from the edge, not a screen-edge recognizer: under the stack's own edge swipe that one never begins. A
/// drag from the edge that goes up or down is the content's. The screen keeps this object.
final class ShopEdgeSwipeBack: NSObject, UIGestureRecognizerDelegate {

    /// How far from the left edge the swipe may start.
    static let edgeWidth: CGFloat = 24

    let recognizer = UIPanGestureRecognizer()
    private weak var screen: ShopSwipeBack?

    init(screen: ShopSwipeBack, on view: UIView) {
        self.screen = screen
        super.init()
        recognizer.maximumNumberOfTouches = 1
        recognizer.addTarget(self, action: #selector(swiped(_:)))
        recognizer.delegate = self
        view.addGestureRecognizer(recognizer)
    }

    /// Whether a touch at this point of the screen's view starts at the left edge.
    static func startsAtTheEdge(_ point: CGPoint) -> Bool {
        point.x <= edgeWidth
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        screen?.shopHasStepBack == true && Self.startsAtTheEdge(touch.location(in: gestureRecognizer.view))
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard screen?.shopHasStepBack == true, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let going = pan.velocity(in: pan.view)
        return going.x > abs(going.y)
    }

    /// The drags of the content wait while a touch from the edge may still become the swipe.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard other is UIPanGestureRecognizer, let view = gestureRecognizer.view, let otherView = other.view else { return false }
        return otherView !== view && otherView.isDescendant(of: view)
    }

    @objc func swiped(_ recognizer: UIGestureRecognizer) {
        guard recognizer.state == .ended, let screen, screen.shopHasStepBack else { return }
        if let pan = recognizer as? UIPanGestureRecognizer, pan.translation(in: pan.view).x <= 0 { return }
        screen.shopStepBack()
    }
}
