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

    /// The same number in any look: `+7 (900) 123-45-67`, `89001234567` and `79001234567` are one phone.
    static func same(_ one: String, _ other: String) -> Bool {
        key(one) == key(other)
    }

    private static func key(_ phone: String) -> String {
        format(phone).filter(\.isASCII).filter(\.isNumber)
    }
}

/// The customer the demo signed in, kept on the device: the phone, and after a registration or an edit of
/// the personal info the first and the last name and the e-mail. The kit keeps nothing of a sign-in —
/// keeping it is the app's.
///
/// A record of before the personal info had one `name`, the registration's: it is read as the first name.
///
/// `verifiedPhone` is the phone the sign-in confirmed by a code, kept once the personal info changed the
/// record's phone to another; `nil` — the record's phone is the confirmed one, as in every record of before.
/// It is also who the customer is (`confirmedPhone`): a personal info opened for one customer never saves
/// into another's record.
struct ShopCustomer: Codable, Equatable {
    var phone: String
    var firstName: String?
    var lastName: String?
    var email: String?
    var verifiedPhone: String?

    init(phone: String, firstName: String? = nil, lastName: String? = nil, email: String? = nil, verifiedPhone: String? = nil) {
        self.phone = phone
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.verifiedPhone = verifiedPhone
    }

    /// The phone the sign-in confirmed by a code.
    var confirmedPhone: String { verifiedPhone ?? phone }

    /// The record's phone is the confirmed one, in any look.
    var isPhoneVerified: Bool { !phone.isEmpty && ShopPhone.same(phone, confirmedPhone) }

    /// The same customer: the same confirmed phone.
    func isSameCustomer(as owner: String) -> Bool {
        ShopPhone.same(confirmedPhone, owner)
    }

    /// The name on the account's card: the first and the last name; neither — `nil`.
    var name: String? {
        let words = [firstName, lastName].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }

    private enum CodingKeys: String, CodingKey {
        case phone, firstName, lastName, email, verifiedPhone
        /// The one name of an old record.
        case name
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        phone = try values.decode(String.self, forKey: .phone)
        firstName = try values.decodeIfPresent(String.self, forKey: .firstName) ?? values.decodeIfPresent(String.self, forKey: .name)
        lastName = try values.decodeIfPresent(String.self, forKey: .lastName)
        email = try values.decodeIfPresent(String.self, forKey: .email)
        verifiedPhone = try values.decodeIfPresent(String.self, forKey: .verifiedPhone)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(phone, forKey: .phone)
        try values.encodeIfPresent(firstName, forKey: .firstName)
        try values.encodeIfPresent(lastName, forKey: .lastName)
        try values.encodeIfPresent(email, forKey: .email)
        try values.encodeIfPresent(verifiedPhone, forKey: .verifiedPhone)
    }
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
        if let current = customer, current.isSameCustomer(as: phone) {
            next = current
        }
        save(next)
        return next
    }

    /// The registration's one name is the first name.
    @discardableResult
    func registered(_ form: PersonalizationRegistrationForm) -> ShopCustomer {
        let next = ShopCustomer(phone: form.phone, firstName: form.name.isEmpty ? nil : form.name, email: form.email)
        save(next)
        return next
    }

    /// The personal info the customer saved; an empty value is none. The confirmed phone stays: a phone
    /// changed to another is not verified, changed back it is again. Signed out meanwhile — nothing is kept
    /// and `nil`.
    @discardableResult
    func updated(_ form: PersonalizationProfileForm) -> ShopCustomer? {
        guard let next = customer(with: form) else { return nil }
        save(next)
        return next
    }

    /// The record `updated` would keep for `form`, nothing written; signed out — `nil`.
    func customer(with form: PersonalizationProfileForm) -> ShopCustomer? {
        guard let current = customer else { return nil }
        let value: (String) -> String? = { $0.isEmpty ? nil : $0 }
        let confirmed = current.confirmedPhone
        return ShopCustomer(
            phone: form.phone,
            firstName: value(form.firstName),
            lastName: value(form.lastName),
            email: value(form.email),
            verifiedPhone: ShopPhone.same(form.phone, confirmed) ? nil : confirmed
        )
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

    /// The profile card: the first and the last name and the phone under it; without a name — the phone in
    /// the name's place and nothing under it. The kit takes the avatar's initials only from words with
    /// letters, so a phone gives an empty avatar. The pencil opens the personal info (`onEdit`).
    static func profile(of customer: ShopCustomer?, onEdit: (() -> Void)? = nil) -> PersonalizationAccountProfile? {
        guard let customer else { return nil }
        let phone = ShopPhone.format(customer.phone)
        guard let name = customer.name else {
            return PersonalizationAccountProfile(name: phone, onEdit: onEdit)
        }
        return PersonalizationAccountProfile(name: name, details: phone, onEdit: onEdit)
    }

    /// Signed in — the card with its pencil, "Messages", "Reviews" and "Log out"; signed out — none of them: the
    /// demo shows "Log in" over the screen, and there is no personal info to open and no one's messages or reviews.
    static func apply(
        _ customer: ShopCustomer?,
        to screen: PersonalizationAccountScreen,
        onEdit: (() -> Void)? = nil,
        onMessages: (() -> Void)? = nil,
        onReviews: (() -> Void)? = nil,
        onLogout: @escaping () -> Void
    ) {
        screen.profile = profile(of: customer, onEdit: onEdit)
        screen.onMessages = customer == nil ? nil : onMessages
        screen.onReviews = customer == nil ? nil : onReviews
        screen.onLogout = customer == nil ? nil : onLogout
    }
}

/// The personal info (`PersonalizationProfileEditScreen`) of the signed-in customer: their record, the
/// phone verified only while it is the one the sign-in confirmed by a code (the stub's or a real one) —
/// changed and saved it is not, changed back it is again — and the e-mail not: the demo
/// has no way to confirm an e-mail, so it gives no `onConfirmEmail` and the screen shows no button.
enum ShopProfileState {

    static func form(of customer: ShopCustomer) -> PersonalizationProfileForm {
        PersonalizationProfileForm(
            firstName: customer.firstName ?? "",
            lastName: customer.lastName ?? "",
            phone: customer.phone,
            email: customer.email ?? ""
        )
    }

    static func apply(_ customer: ShopCustomer, to screen: PersonalizationProfileEditScreen) {
        screen.profile = form(of: customer)
        screen.phoneVerified = customer.isPhoneVerified
        screen.emailVerified = false
    }

    /// What an open personal info does when the record changes: the same customer's newer data —
    /// them; signed out or another customer — `nil`, the screen closes.
    static func follow(_ customer: ShopCustomer?, owner: String) -> ShopCustomer? {
        guard let customer, customer.isSameCustomer(as: owner) else { return nil }
        return customer
    }
}

/// The demo's save of the personal info: the SDK's profile first (`sendProfile`, the screen passes
/// `ShopAuth.savedPersonalInfo`), and only after its answer the record on the device — the account's card
/// follows it. A failed profile, or no answer within `timeout` (30 s; the SDK may never come up), is an
/// error with the screen's own text and nothing is written. Signed out or another customer signed in
/// meanwhile: nothing is written either. The save goes on whether the screen is still open or not.
final class ShopProfileSaver: PersonalizationProfileSource {

    private let store: ShopSignIn
    private let owner: String
    private let timeout: TimeInterval
    private let sendProfile: (ShopCustomer, @escaping (Bool) -> Void) -> Void

    /// `owner` — the confirmed phone of the customer the screen was opened for. `sendProfile` tells the
    /// SDK the customer and answers whether it took it, on the main thread.
    init(
        store: ShopSignIn = .shared,
        owner: String,
        timeout: TimeInterval = 30,
        sendProfile: @escaping (ShopCustomer, @escaping (Bool) -> Void) -> Void
    ) {
        self.store = store
        self.owner = owner
        self.timeout = timeout
        self.sendProfile = sendProfile
    }

    func save(form: PersonalizationProfileForm) async -> PersonalizationProfileSaveResult {
        let next: ShopCustomer? = await MainActor.run { [store, owner] in
            store.customer?.isSameCustomer(as: owner) == true ? store.customer(with: form) : nil
        }
        guard let next else { return .error(nil) }
        let sent = await Self.answer(within: timeout) { [sendProfile] done in sendProfile(next, done) }
        guard sent else { return .error(nil) }
        return await MainActor.run { [store, owner] in
            // Signed out or another customer meanwhile: nothing of the first one goes into the record.
            guard store.customer?.isSameCustomer(as: owner) == true, store.updated(form) != nil else {
                return PersonalizationProfileSaveResult.error(nil)
            }
            return .ok
        }
    }

    /// The first of the answer and the timeout; a later one is not read.
    private static func answer(within timeout: TimeInterval, _ start: @escaping (@escaping (Bool) -> Void) -> Void) async -> Bool {
        await withCheckedContinuation { continuation in
            let once = Once(continuation)
            DispatchQueue.main.async {
                start { once.resume($0) }
                DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { once.resume(false) }
            }
        }
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Bool, Never>?

        init(_ continuation: CheckedContinuation<Bool, Never>) {
            self.continuation = continuation
        }

        func resume(_ value: Bool) {
            lock.lock()
            let waiting = continuation
            continuation = nil
            lock.unlock()
            waiting?.resume(returning: value)
        }
    }
}

/// The SDK learns the signed-in customer the way the loyalty app tells it: the profile with what the
/// customer has — the phone, and after a registration or an edit of the personal info the first and the
/// last name and the e-mail. The demo runs the old core, where this is `setProfileData`; a failure is
/// only logged.
enum ShopProfileSync {

    static func send(_ customer: ShopCustomer, to sdk: PersonalizationSDK, log: @escaping (String) -> Void = { print($0) }) {
        send(customer, lastName: customer.lastName, to: sdk, log: log)
    }

    /// The personal info's save: the last name always goes, an emptied one as "" — the server writes the
    /// empty string. An emptied e-mail or phone is left out: the server does not erase them without the
    /// shop's secret, and the new core refuses an empty one (`invalidArgument`), which would fail the whole
    /// call. The record on the device drops them. The sign-in and the registration send as `send`.
    /// `answer` — whether the SDK took it, on the main thread.
    static func sendPersonalInfo(
        _ customer: ShopCustomer,
        to sdk: PersonalizationSDK,
        log: @escaping (String) -> Void = { print($0) },
        answer: @escaping (Bool) -> Void = { _ in }
    ) {
        send(customer, lastName: customer.lastName ?? "", to: sdk, log: log, answer: answer)
    }

    private static func send(
        _ customer: ShopCustomer,
        lastName: String?,
        to sdk: PersonalizationSDK,
        log: @escaping (String) -> Void,
        answer: @escaping (Bool) -> Void = { _ in }
    ) {
        sdk.setProfileData(
            userEmail: customer.email,
            userPhone: customer.phone.isEmpty ? nil : customer.phone,
            firstName: customer.firstName,
            lastName: lastName
        ) { result in
            if case .failure(let error) = result {
                // Only the kind: a server's text may hold the phone or the e-mail.
                log("[demo shop] the profile was not saved: \(kind(of: error))")
            }
            let ok: Bool
            if case .success = result { ok = true } else { ok = false }
            if Thread.isMainThread { answer(ok) } else { DispatchQueue.main.async { answer(ok) } }
        }
    }

    /// The case of the error without its text.
    static func kind(of error: SdkError) -> String {
        if let label = Mirror(reflecting: error).children.first?.label { return label }
        return String(describing: error)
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
