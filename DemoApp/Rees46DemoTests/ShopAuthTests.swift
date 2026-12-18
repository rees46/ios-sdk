import XCTest
import REES46

/// The demo shop's sign-in (`ShopAuth.swift`, compiled into this target as well): the stub source
/// that sends nothing and takes any code but `000000`, the phone's format and check, the customer kept
/// on the device and forgotten on "Log out", the account's card and "Log out" by the sign-in, and the
/// profile the SDK learns. Fakes only: no server.
final class ShopAuthTests: XCTestCase {

    private let suite = "ShopAuthTests"
    private var defaults: UserDefaults!
    private var store: ShopSignIn!

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        store = ShopSignIn(defaults: defaults)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        store = nil
        defaults = nil
        super.tearDown()
    }

    // MARK: - The stub source

    func testTheStubSendsEveryCodeAndTakesAnyButTheWrongOne() async {
        let stub = ShopAuthStub(delay: 0)
        let sent = await stub.sendCode(phone: "+7 900 123-45-67", purpose: .login)
        XCTAssertEqual(sent, .ok)
        let registration = await stub.sendCode(phone: "+7", purpose: .registration)
        XCTAssertEqual(registration, .ok)
        let wrong = await stub.checkCode(phone: "+7", code: "000000", purpose: .login, form: nil)
        XCTAssertEqual(wrong, .wrongCode)
        let right = await stub.checkCode(phone: "+7", code: "123456", purpose: .login, form: nil)
        XCTAssertEqual(right, .ok)
        let registered = await stub.checkCode(phone: "+7", code: "123456", purpose: .registration, form: .init(name: "Anna", phone: "+7"))
        XCTAssertEqual(registered, .ok)
        XCTAssertEqual(ShopAuthStub.wrongCode, "000000")
        XCTAssertEqual(ShopAuthStub.note, "Demo: no SMS is sent. Any 6 digits sign you in; 000000 is a wrong code.", "the note of the four demos")
    }

    func testTheStubTakesItsTime() async {
        let stub = ShopAuthStub(delay: 0.2)
        let start = Date()
        _ = await stub.sendCode(phone: "+7", purpose: .login)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 0.15)
    }

    // MARK: - The phone

    func testAPhoneIsShownInTheRussianFormat() {
        XCTAssertEqual(ShopPhone.format("79001234567"), "+7 (900) 123-45-67")
        XCTAssertEqual(ShopPhone.format("8 900 123 45 67"), "+7 (900) 123-45-67")
        XCTAssertEqual(ShopPhone.format("+7 (900) 123-45-67"), "+7 (900) 123-45-67")
        XCTAssertEqual(ShopPhone.format("9001234567"), "+7 (900) 123-45-67")
        XCTAssertEqual(ShopPhone.format("+44 20 7946 0958"), "+44 20 7946 0958", "another number as typed")
        XCTAssertEqual(ShopPhone.format("12345"), "12345")
    }

    func testAPhoneHasTenToFifteenDigits() {
        XCTAssertEqual(ShopPhone.validate("+7 900 123"), "Enter a valid phone number")
        XCTAssertEqual(ShopPhone.validate("900123456"), "Enter a valid phone number", "9 digits")
        XCTAssertNil(ShopPhone.validate("9001234567"), "10 digits")
        XCTAssertNil(ShopPhone.validate("+7 900 123-45-67"))
        XCTAssertNil(ShopPhone.validate("+123 456 789 012 345"), "15 digits")
        XCTAssertEqual(ShopPhone.validate("1234567890123456"), "Enter a valid phone number", "16 digits")
        XCTAssertEqual(ShopPhone.validate("phone"), "Enter a valid phone number")
    }

    // MARK: - The customer on the device

    func testASignInIsKeptOnTheDeviceAndALogOutForgetsIt() {
        XCTAssertFalse(store.isSignedIn)
        var changes = 0
        let observer = NotificationCenter.default.addObserver(forName: ShopSignIn.didChange, object: store, queue: nil) { _ in changes += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }

        store.signedIn(phone: "+7 900 123-45-67")
        XCTAssertEqual(ShopSignIn(defaults: defaults).customer, ShopCustomer(phone: "+7 900 123-45-67"), "another launch reads it back")
        XCTAssertEqual(changes, 1)
        store.signOut()
        XCTAssertFalse(ShopSignIn(defaults: defaults).isSignedIn)
        XCTAssertNil(defaults.string(forKey: ShopSignIn.key))
        XCTAssertEqual(changes, 2)
    }

    func testARegistrationKeepsTheNameAndTheEmailForTheNextSignInOfThatPhone() {
        store.registered(PersonalizationRegistrationForm(name: "Anna", phone: "+7 900 123-45-67", email: "anna@example.com", newsletter: true))
        XCTAssertEqual(store.customer, ShopCustomer(phone: "+7 900 123-45-67", name: "Anna", email: "anna@example.com"))
        store.signedIn(phone: "+7 900 123-45-67")
        XCTAssertEqual(store.customer?.name, "Anna", "the same customer")
        XCTAssertEqual(store.customer?.email, "anna@example.com")
        store.signedIn(phone: "+7 900 000-00-00")
        XCTAssertEqual(store.customer, ShopCustomer(phone: "+7 900 000-00-00"), "another phone is another customer")
    }

    func testABrokenValueIsSignedOut() {
        defaults.set("{not json", forKey: ShopSignIn.key)
        XCTAssertNil(store.customer)
        XCTAssertFalse(store.isSignedIn)
    }

    // MARK: - The back swipe on the sign-in screens

    private final class FakeSteps: ShopSwipeBack {
        var shopHasStepBack = false
        private(set) var stepsBack = 0
        func shopStepBack() { stepsBack += 1 }
    }

    private final class SteppedScreen: UIViewController, ShopSteppedScreen {
        let steps = FakeSteps()
        var shopSteps: ShopSwipeBack { steps }
    }

    /// A swipe from the edge in the state the test sets, gone as far as the test says.
    private final class FakeEdgeSwipe: UIPanGestureRecognizer {
        var fakeState: UIGestureRecognizer.State = .possible
        var moved = CGPoint(x: 120, y: 0)
        override var state: UIGestureRecognizer.State {
            get { fakeState }
            set { fakeState = newValue }
        }
        override func translation(in view: UIView?) -> CGPoint { moved }
        override func velocity(in view: UIView?) -> CGPoint { moved }
    }

    func testTheStacksSwipesOnlyAnswerAndAreOffWhileTheScreenHasAStepBack() {
        let stepped = SteppedScreen()
        let stack = UINavigationController(rootViewController: UIViewController())
        XCTAssertFalse(ShopBackSwipe.systemSwipeMayBegin(in: stack), "nothing to go back to on the root")
        stack.setViewControllers([UIViewController(), UIViewController()], animated: false)
        XCTAssertTrue(ShopBackSwipe.systemSwipeMayBegin(in: stack))
        stack.setViewControllers([UIViewController(), stepped], animated: false)
        XCTAssertTrue(ShopBackSwipe.systemSwipeMayBegin(in: stack), "no step back: the stack's swipe closes the screen")
        stepped.steps.shopHasStepBack = true
        for _ in 0..<3 {
            XCTAssertFalse(ShopBackSwipe.systemSwipeMayBegin(in: stack), "a step back: the stack's swipes are off")
        }
        XCTAssertEqual(stepped.steps.stepsBack, 0, "asking takes no step: UIKit asks of gestures that never become a swipe back")
    }

    func testTheEdgeSwipeStepsBackOnceRecognizedNotWhenItBegins() {
        let steps = FakeSteps()
        let view = UIView()
        let swipe = ShopEdgeSwipeBack(screen: steps, on: view)
        XCTAssertTrue(view.gestureRecognizers?.contains(swipe.recognizer) == true)
        XCTAssertTrue(ShopEdgeSwipeBack.startsAtTheEdge(CGPoint(x: 0, y: 600)))
        XCTAssertTrue(ShopEdgeSwipeBack.startsAtTheEdge(CGPoint(x: ShopEdgeSwipeBack.edgeWidth, y: 600)))
        XCTAssertFalse(ShopEdgeSwipeBack.startsAtTheEdge(CGPoint(x: ShopEdgeSwipeBack.edgeWidth + 1, y: 600)), "the middle of the screen is the content's")

        let begins = FakeEdgeSwipe()
        XCTAssertFalse(swipe.gestureRecognizerShouldBegin(begins), "no step back: the swipe does not begin")
        steps.shopHasStepBack = true
        XCTAssertTrue(swipe.gestureRecognizerShouldBegin(begins), "to the right from the edge: the swipe begins")
        begins.moved = CGPoint(x: 10, y: 40)
        XCTAssertFalse(swipe.gestureRecognizerShouldBegin(begins), "a drag along the edge is the content's scroll")
        begins.moved = CGPoint(x: -10, y: 0)
        XCTAssertFalse(swipe.gestureRecognizerShouldBegin(begins))
        XCTAssertEqual(steps.stepsBack, 0, "asking takes no step")

        let fake = FakeEdgeSwipe()
        for state in [UIGestureRecognizer.State.began, .changed, .cancelled, .failed] {
            fake.fakeState = state
            swipe.swiped(fake)
        }
        XCTAssertEqual(steps.stepsBack, 0, "a swipe that begins, goes on or is given up takes no step")
        fake.fakeState = .ended
        fake.moved = CGPoint(x: -10, y: 40)
        swipe.swiped(fake)
        XCTAssertEqual(steps.stepsBack, 0, "a finger that came back to the edge takes no step")
        fake.moved = CGPoint(x: 120, y: 0)
        swipe.swiped(fake)
        XCTAssertEqual(steps.stepsBack, 1, "a recognized swipe is the step back")
        steps.shopHasStepBack = false
        swipe.swiped(fake)
        XCTAssertEqual(steps.stepsBack, 1, "no step back left — nothing")
    }

    func testTheContentsDragsWaitForTheEdgeSwipe() {
        let view = UIView()
        let swipe = ShopEdgeSwipeBack(screen: FakeSteps(), on: view)
        let scroll = UIScrollView()
        let field = UIView()
        view.addSubview(scroll)
        scroll.addSubview(field)
        let deepPan = UIPanGestureRecognizer()
        field.addGestureRecognizer(deepPan)
        let tap = UITapGestureRecognizer()
        field.addGestureRecognizer(tap)
        let ownPan = UIPanGestureRecognizer()
        view.addGestureRecognizer(ownPan)
        let outside = UIPanGestureRecognizer()
        UIView().addGestureRecognizer(outside)

        XCTAssertTrue(swipe.gestureRecognizer(swipe.recognizer, shouldBeRequiredToFailBy: scroll.panGestureRecognizer),
                      "the scroll waits for a touch from the edge to stop being the swipe")
        XCTAssertTrue(swipe.gestureRecognizer(swipe.recognizer, shouldBeRequiredToFailBy: deepPan))
        XCTAssertFalse(swipe.gestureRecognizer(swipe.recognizer, shouldBeRequiredToFailBy: tap), "a tap does not wait")
        XCTAssertFalse(swipe.gestureRecognizer(swipe.recognizer, shouldBeRequiredToFailBy: ownPan))
        XCTAssertFalse(swipe.gestureRecognizer(swipe.recognizer, shouldBeRequiredToFailBy: outside), "the stack's own swipes are the stack's")
    }

    func testTheKitsScreensHaveAStepBackOnTheCodeAndOnTheSuccess() throws {
        let login = PersonalizationLoginScreen()
        login.source = ShopAuthStub(delay: 0)
        XCTAssertFalse(login.shopHasStepBack, "the phone is the first step")
        login.phoneField.editForTest("+7 900 123-45-67")
        try XCTUnwrap(KitTest.visible(PersonalizationButton.self, in: login).first).sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { login.step == .code }))
        XCTAssertTrue(login.shopHasStepBack)
        XCTAssertEqual(login.step, .code, "asking takes no step")
        login.shopStepBack()
        XCTAssertEqual(login.step, .phone)

        let registration = PersonalizationRegistrationScreen()
        registration.source = ShopAuthStub(delay: 0)
        var registered = 0
        registration.onRegistered = { _ in registered += 1 }
        XCTAssertFalse(registration.shopHasStepBack, "the form is the first step")
        registration.nameField.editForTest("Anna")
        registration.phoneField.editForTest("+7 900 123-45-67")
        registration.consentCheckbox.checkState = .checked
        try XCTUnwrap(KitTest.visible(PersonalizationButton.self, in: registration).first).sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { registration.step == .code }))
        XCTAssertTrue(registration.shopHasStepBack)
        registration.codeField.code = "123456"
        XCTAssertTrue(spin(until: { registration.step == .success }))
        XCTAssertTrue(registration.shopHasStepBack, "the step back on the success is Continue")
        XCTAssertEqual(registered, 0, "asking takes no step")
        registration.shopStepBack()
        XCTAssertEqual(registered, 1)
    }

    // MARK: - The account

    func testTheAccountShowsTheCustomerAndLogOutOnlyWhenSignedIn() throws {
        let screen = PersonalizationAccountScreen()
        var loggedOut = 0
        ShopAccountState.apply(nil, to: screen) { loggedOut += 1 }
        XCTAssertNil(screen.profile)
        XCTAssertNil(screen.onLogout)

        ShopAccountState.apply(ShopCustomer(phone: "79001234567", name: "Anna", email: nil), to: screen) { loggedOut += 1 }
        XCTAssertEqual(screen.profile?.name, "Anna")
        XCTAssertEqual(screen.profile?.details, "+7 (900) 123-45-67")
        let logout = try XCTUnwrap(screen.onLogout)
        logout()
        XCTAssertEqual(loggedOut, 1)

        ShopAccountState.apply(ShopCustomer(phone: "79001234567"), to: screen) {}
        XCTAssertEqual(screen.profile?.name, "+7 (900) 123-45-67", "without a name — the phone in its place")
        XCTAssertNil(screen.profile?.details, "and no second line of the same phone")
        XCTAssertEqual(screen.profileCard.avatar.initials, "", "a phone has no initials")
        XCTAssertFalse(KitTest.texts(in: screen.profileCard).contains("Customer"))

        ShopAccountState.apply(ShopCustomer(phone: "79001234567", name: "", email: nil), to: screen) {}
        XCTAssertEqual(screen.profile?.name, "+7 (900) 123-45-67", "an empty name is none")
    }

    // MARK: - The SDK's profile

    func testTheSdkLearnsWhatTheCustomerHas() {
        let sdk = FakeSDK(shopId: "shop-auth-tests")
        ShopProfileSync.send(ShopCustomer(phone: "+7 900 123-45-67"), to: sdk)
        ShopProfileSync.send(ShopCustomer(phone: "+7 900 123-45-67", name: "Anna", email: "anna@example.com"), to: sdk)
        XCTAssertEqual(sdk.profileCalls.count, 2)
        XCTAssertEqual(sdk.profileCalls[0].phone, "+7 900 123-45-67")
        XCTAssertNil(sdk.profileCalls[0].email)
        XCTAssertNil(sdk.profileCalls[0].firstName)
        XCTAssertEqual(sdk.profileCalls[1].email, "anna@example.com")
        XCTAssertEqual(sdk.profileCalls[1].firstName, "Anna")
    }

    func testAFailedProfileIsOnlyLogged() {
        let sdk = FakeSDK(shopId: "shop-auth-tests")
        sdk.profileResult = .failure(.networkOfflineError)
        var logged: [String] = []
        ShopProfileSync.send(ShopCustomer(phone: "+7"), to: sdk) { logged.append($0) }
        XCTAssertEqual(logged.count, 1)
        sdk.profileResult = .success(())
        ShopProfileSync.send(ShopCustomer(phone: "+7"), to: sdk) { logged.append($0) }
        XCTAssertEqual(logged.count, 1)
    }
}
