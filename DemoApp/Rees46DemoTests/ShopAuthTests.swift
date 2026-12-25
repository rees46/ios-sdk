import XCTest
import REES46

/// The demo shop's sign-in (`ShopAuth.swift`, compiled into this target as well): the stub source
/// that sends nothing and takes any code but `000000`, the phone's format and check, the customer kept
/// on the device and forgotten on "Log out", an old record with one name, the account's card with its
/// pencil and "Log out" by the sign-in, the personal info from the record and its save, and the profile
/// the SDK learns. Fakes only: no server.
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
        XCTAssertEqual(store.customer, ShopCustomer(phone: "+7 900 123-45-67", firstName: "Anna", email: "anna@example.com"), "the registration's name is the first name")
        store.signedIn(phone: "+7 900 123-45-67")
        XCTAssertEqual(store.customer?.name, "Anna", "the same customer")
        XCTAssertEqual(store.customer?.email, "anna@example.com")
        store.signedIn(phone: "+7 900 000-00-00")
        XCTAssertEqual(store.customer, ShopCustomer(phone: "+7 900 000-00-00"), "another phone is another customer")
    }

    func testAnOldRecordWithOneNameIsReadAsTheFirstName() throws {
        defaults.set(#"{"phone":"+7 900 123-45-67","name":"Anna","email":"anna@example.com"}"#, forKey: ShopSignIn.key)
        XCTAssertEqual(store.customer, ShopCustomer(phone: "+7 900 123-45-67", firstName: "Anna", email: "anna@example.com"))
        XCTAssertNil(store.customer?.lastName)

        store.updated(PersonalizationProfileForm(firstName: "Anna", lastName: "Lee", phone: "+7 900 123-45-67", email: "anna@example.com"))
        let text = try XCTUnwrap(defaults.string(forKey: ShopSignIn.key))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: String])
        XCTAssertEqual(saved, ["phone": "+7 900 123-45-67", "firstName": "Anna", "lastName": "Lee", "email": "anna@example.com"], "the names apart from now on")
        XCTAssertEqual(ShopSignIn(defaults: defaults).customer?.name, "Anna Lee")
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

        ShopAccountState.apply(ShopCustomer(phone: "79001234567", firstName: "Anna"), to: screen) { loggedOut += 1 }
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

        ShopAccountState.apply(ShopCustomer(phone: "79001234567", firstName: "", lastName: " "), to: screen) {}
        XCTAssertEqual(screen.profile?.name, "+7 (900) 123-45-67", "an empty name is none")
    }

    func testTheCardShowsTheFirstAndTheLastNameAndItsPencilOpensThePersonalInfo() throws {
        let screen = PersonalizationAccountScreen()
        var edits = 0
        ShopAccountState.apply(ShopCustomer(phone: "79001234567", firstName: "Anna", lastName: "Lee"), to: screen, onEdit: { edits += 1 }) {}
        XCTAssertEqual(screen.profile?.name, "Anna Lee")
        XCTAssertEqual(screen.profileCard.avatar.initials, "AL")
        try XCTUnwrap(screen.profile?.onEdit)()
        XCTAssertEqual(edits, 1)
        ShopAccountState.apply(ShopCustomer(phone: "79001234567", lastName: "Lee"), to: screen, onEdit: {}) {}
        XCTAssertEqual(screen.profile?.name, "Lee", "a last name alone")

        ShopAccountState.apply(nil, to: screen, onEdit: { edits += 1 }) {}
        XCTAssertNil(screen.profile, "signed out: no card, no way to the personal info")
    }

    // MARK: - The personal info

    func testThePersonalInfoStartsFromTheRecordWithThePhoneVerified() {
        let screen = PersonalizationProfileEditScreen()
        ShopProfileState.apply(ShopCustomer(phone: "79001234567", firstName: "Anna", lastName: "Lee", email: "anna@example.com"), to: screen)
        XCTAssertEqual(screen.profile, PersonalizationProfileForm(firstName: "Anna", lastName: "Lee", phone: "79001234567", email: "anna@example.com"))
        XCTAssertTrue(screen.phoneVerified, "the sign-in took its code")
        XCTAssertFalse(screen.emailVerified, "the demo cannot confirm an e-mail")
        XCTAssertNil(screen.onConfirmEmail)

        defaults.set(#"{"phone":"79001234567","name":"Anna"}"#, forKey: ShopSignIn.key)
        XCTAssertNotNil(store.customer)
        ShopProfileState.apply(store.customer ?? ShopCustomer(phone: ""), to: screen)
        XCTAssertEqual(screen.profile, PersonalizationProfileForm(firstName: "Anna", phone: "79001234567"), "an old record's name is the first name")
    }

    /// The SDK's answers to the profile the test holds: the save waits for them.
    private final class HeldSdk {
        private(set) var sent: [ShopCustomer] = []
        private var answers: [(Bool) -> Void] = []
        var isWaiting: Bool { !answers.isEmpty }
        func send(_ customer: ShopCustomer, _ answer: @escaping (Bool) -> Void) {
            sent.append(customer)
            answers.append(answer)
        }
        func answer(_ ok: Bool) {
            answers.forEach { $0(ok) }
            answers = []
        }
    }

    /// Gives the main actor away until `condition` holds, for at most two seconds.
    @MainActor
    private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<200 where !condition() {
            try? await _Concurrency.Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "the save does not wait for the SDK", file: file, line: line)
    }

    @MainActor
    func testASaveWaitsForTheSdkThenKeepsTheRecord() async {
        store.signedIn(phone: "79001234567")
        var changes = 0
        let observer = NotificationCenter.default.addObserver(forName: ShopSignIn.didChange, object: store, queue: nil) { _ in changes += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        let sdk = HeldSdk()
        let saver = ShopProfileSaver(store: store, owner: "79001234567", sendProfile: sdk.send)
        let form = PersonalizationProfileForm(firstName: "Anna", lastName: "Lee", phone: "+7 900 111-22-33", email: "anna@example.com")
        let customer = ShopCustomer(phone: "+7 900 111-22-33", firstName: "Anna", lastName: "Lee", email: "anna@example.com", verifiedPhone: "79001234567")

        let saving = _Concurrency.Task { await saver.save(form: form) }
        await waitUntil { sdk.isWaiting }
        XCTAssertEqual(sdk.sent, [customer], "the SDK's profile with the saved")
        XCTAssertEqual(store.customer, ShopCustomer(phone: "79001234567"), "nothing written before the SDK's answer")
        XCTAssertEqual(changes, 0)
        sdk.answer(true)
        let result = await saving.value
        XCTAssertEqual(result, .ok)
        XCTAssertEqual(store.customer, customer)
        XCTAssertEqual(changes, 1, "the account's card follows the record")

        let emptied = _Concurrency.Task { await saver.save(form: PersonalizationProfileForm(firstName: "Anna")) }
        await waitUntil { sdk.isWaiting }
        sdk.answer(true)
        let emptiedResult = await emptied.value
        XCTAssertEqual(emptiedResult, .ok)
        XCTAssertEqual(store.customer, ShopCustomer(phone: "", firstName: "Anna", verifiedPhone: "79001234567"), "an empty value is none")
    }

    @MainActor
    func testAFailedOrSilentSdkIsAnErrorAndWritesNothing() async {
        store.signedIn(phone: "79001234567")
        let sdk = HeldSdk()
        let form = PersonalizationProfileForm(firstName: "Anna", phone: "79001234567")
        let failing = ShopProfileSaver(store: store, owner: "79001234567", sendProfile: sdk.send)
        let failed = _Concurrency.Task { await failing.save(form: form) }
        await waitUntil { sdk.isWaiting }
        sdk.answer(false)
        let failedResult = await failed.value
        XCTAssertEqual(failedResult, .error(nil), "the SDK did not take it")
        XCTAssertEqual(store.customer, ShopCustomer(phone: "79001234567"), "the record as it was")

        let silent = ShopProfileSaver(store: store, owner: "79001234567", timeout: 0.3) { _, _ in }
        let silentResult = await silent.save(form: form)
        XCTAssertEqual(silentResult, .error(nil), "no answer within the time")
        XCTAssertEqual(store.customer, ShopCustomer(phone: "79001234567"))

        let late = ShopProfileSaver(store: store, owner: "79001234567", timeout: 0.3, sendProfile: sdk.send)
        let lateResult = await late.save(form: form)
        XCTAssertEqual(lateResult, .error(nil))
        sdk.answer(true)
        try? await _Concurrency.Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(store.customer, ShopCustomer(phone: "79001234567"), "an answer after the time writes nothing")
    }

    @MainActor
    func testASaveAnsweredAfterASignOutOrAnotherCustomerWritesNothing() async {
        store.signedIn(phone: "79001234567")
        let sdk = HeldSdk()
        let saver = ShopProfileSaver(store: store, owner: "79001234567", sendProfile: sdk.send)
        let form = PersonalizationProfileForm(firstName: "Anna", phone: "79001234567")

        let signedOut = _Concurrency.Task { await saver.save(form: form) }
        await waitUntil { sdk.isWaiting }
        store.signOut()
        sdk.answer(true)
        let first = await signedOut.value
        XCTAssertEqual(first, .error(nil), "signed out during the save")
        XCTAssertNil(store.customer, "the old record is not written back")

        store.signedIn(phone: "79001234567")
        let another = _Concurrency.Task { await saver.save(form: form) }
        await waitUntil { sdk.isWaiting }
        store.signOut()
        store.signedIn(phone: "79007654321")
        sdk.answer(true)
        let second = await another.value
        XCTAssertEqual(second, .error(nil), "another customer during the save")
        XCTAssertEqual(store.customer, ShopCustomer(phone: "79007654321"), "the other customer's record stays theirs")

        store.signOut()
        let none = await saver.save(form: form)
        XCTAssertEqual(none, .error(nil), "signed out before the save: the SDK is not asked")
        XCTAssertEqual(sdk.sent.count, 2)

        store.signedIn(phone: "+7 (900) 123-45-67")
        let same = _Concurrency.Task { await saver.save(form: form) }
        await waitUntil { sdk.isWaiting }
        sdk.answer(true)
        let third = await same.value
        XCTAssertEqual(third, .ok, "the same customer, the phone in another look")
        XCTAssertEqual(store.customer?.firstName, "Anna")
    }

    @MainActor
    func testASaveGoesOnAfterTheScreenIsLeft() async {
        store.signedIn(phone: "79001234567")
        let sdk = HeldSdk()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        let screen = PersonalizationProfileEditScreen()
        screen.source = ShopProfileSaver(store: store, owner: "79001234567", sendProfile: sdk.send)
        screen.profile = PersonalizationProfileForm(phone: "79001234567")
        window.addSubview(screen)
        screen.firstNameField.editForTest("Anna")
        let save = KitTest.views(PersonalizationButton.self, in: screen).first { $0.text == "Save" }
        XCTAssertNotNil(save)
        save?.sendActions(for: .touchUpInside)
        await waitUntil { sdk.isWaiting }
        screen.removeFromSuperview()
        XCTAssertFalse(screen.isSaving, "the screen dropped its save")
        sdk.answer(true)
        await waitUntil { self.store.customer?.firstName == "Anna" }
        XCTAssertEqual(store.customer?.firstName, "Anna", "the record is written without the screen")
    }

    func testASignInOfTheConfirmedPhoneKeepsTheRecord() {
        defaults.set(#"{"phone":"+7 900 111-22-33","firstName":"Anna","verifiedPhone":"79001234567"}"#, forKey: ShopSignIn.key)
        let kept = store.signedIn(phone: "79001234567")
        XCTAssertEqual(kept.firstName, "Anna", "the same customer by the confirmed phone")
        XCTAssertEqual(kept.verifiedPhone, "79001234567")
    }

    @MainActor
    func testThePhoneIsVerifiedOnlyWhileItIsTheConfirmedOne() async {
        store.signedIn(phone: "79001234567")
        let saver = ShopProfileSaver(store: store, owner: "79001234567") { _, answer in answer(true) }
        let screen = PersonalizationProfileEditScreen()

        _ = await saver.save(form: PersonalizationProfileForm(firstName: "Anna", phone: "+7 900 111-22-33"))
        ShopProfileState.apply(store.customer ?? ShopCustomer(phone: ""), to: screen)
        XCTAssertFalse(screen.phoneVerified, "a changed phone is not confirmed on the next opening")
        XCTAssertEqual(store.customer?.confirmedPhone, "79001234567")

        _ = await saver.save(form: PersonalizationProfileForm(firstName: "Anna", phone: "+7 (900) 123-45-67"))
        ShopProfileState.apply(store.customer ?? ShopCustomer(phone: ""), to: screen)
        XCTAssertTrue(screen.phoneVerified, "changed back to the confirmed one, in another look")
        XCTAssertNil(store.customer?.verifiedPhone)

        defaults.set(#"{"phone":"79001234567","firstName":"Anna"}"#, forKey: ShopSignIn.key)
        ShopProfileState.apply(store.customer ?? ShopCustomer(phone: ""), to: screen)
        XCTAssertTrue(screen.phoneVerified, "a record of before counts as confirmed")
    }

    func testAnOpenPersonalInfoFollowsOnlyItsCustomer() {
        let owner = ShopCustomer(phone: "79001234567", firstName: "Anna")
        XCTAssertEqual(ShopProfileState.follow(owner, owner: "79001234567"), owner)
        let newer = ShopCustomer(phone: "+7 900 111-22-33", firstName: "Anna", lastName: "Lee", verifiedPhone: "79001234567")
        XCTAssertEqual(ShopProfileState.follow(newer, owner: "79001234567"), newer, "the same customer's newer data replace the fields")
        XCTAssertNil(ShopProfileState.follow(nil, owner: "79001234567"), "signed out: the screen closes")
        XCTAssertNil(ShopProfileState.follow(ShopCustomer(phone: "79007654321"), owner: "79001234567"), "another customer: the screen closes")
    }

    // MARK: - The SDK's profile

    func testTheSdkLearnsWhatTheCustomerHas() {
        let sdk = FakeSDK(shopId: "shop-auth-tests")
        ShopProfileSync.send(ShopCustomer(phone: "+7 900 123-45-67"), to: sdk)
        ShopProfileSync.send(ShopCustomer(phone: "+7 900 123-45-67", firstName: "Anna", lastName: "Lee", email: "anna@example.com"), to: sdk)
        ShopProfileSync.send(ShopCustomer(phone: "", firstName: "Anna"), to: sdk)
        XCTAssertEqual(sdk.profileCalls.count, 3)
        XCTAssertEqual(sdk.profileCalls[0].phone, "+7 900 123-45-67")
        XCTAssertNil(sdk.profileCalls[0].email)
        XCTAssertNil(sdk.profileCalls[0].firstName)
        XCTAssertNil(sdk.profileCalls[0].lastName)
        XCTAssertEqual(sdk.profileCalls[1].email, "anna@example.com")
        XCTAssertEqual(sdk.profileCalls[1].firstName, "Anna")
        XCTAssertEqual(sdk.profileCalls[1].lastName, "Lee")
        XCTAssertNil(sdk.profileCalls[2].phone, "no phone is not an empty phone")
    }

    func testThePersonalInfoSendsAnEmptiedLastNameAndLeavesOutAnEmptiedEmailAndPhone() {
        let sdk = FakeSDK(shopId: "shop-auth-tests")
        ShopProfileSync.sendPersonalInfo(ShopCustomer(phone: "", firstName: "Anna"), to: sdk)
        XCTAssertEqual(sdk.profileCalls.count, 1)
        XCTAssertEqual(sdk.profileCalls[0].lastName, "", "an emptied last name goes as the empty string")
        XCTAssertEqual(sdk.profileCalls[0].firstName, "Anna")
        XCTAssertNil(sdk.profileCalls[0].email, "an emptied e-mail is left out")
        XCTAssertNil(sdk.profileCalls[0].phone, "an emptied phone is left out")
        ShopProfileSync.sendPersonalInfo(ShopCustomer(phone: "79001234567", firstName: "Anna", lastName: "Lee", email: "anna@example.com"), to: sdk)
        XCTAssertEqual(sdk.profileCalls[1].lastName, "Lee")
        XCTAssertEqual(sdk.profileCalls[1].email, "anna@example.com")
        XCTAssertEqual(sdk.profileCalls[1].phone, "79001234567")

        ShopProfileSync.send(ShopCustomer(phone: "79001234567"), to: sdk)
        XCTAssertNil(sdk.profileCalls[2].lastName, "the sign-in sends as before: no last name")
    }

    @MainActor
    func testAnEmptiedEmailAndPhoneStillSaveAndTheRecordDropsThem() async {
        store.signedIn(phone: "79001234567")
        let sdk = FakeSDK(shopId: "shop-auth-tests")
        sdk.profileResult = .success(())
        let saver = ShopProfileSaver(store: store, owner: "79001234567") { ShopProfileSync.sendPersonalInfo($0, to: sdk, answer: $1) }
        let result = await saver.save(form: PersonalizationProfileForm(firstName: "Anna"))
        XCTAssertEqual(result, .ok)
        XCTAssertNil(store.customer?.email)
        XCTAssertEqual(store.customer?.phone, "")
        XCTAssertNil(store.customer?.lastName)
        XCTAssertEqual(sdk.profileCalls.last?.lastName, "")
        XCTAssertNil(sdk.profileCalls.last?.email)
        XCTAssertNil(sdk.profileCalls.last?.phone)
    }

    func testAFailedProfileIsOnlyLogged() {
        let sdk = FakeSDK(shopId: "shop-auth-tests")
        sdk.profileResult = .failure(.networkOfflineError)
        var logged: [String] = []
        ShopProfileSync.send(ShopCustomer(phone: "+7"), to: sdk) { logged.append($0) }
        XCTAssertEqual(logged.count, 1)
        sdk.profileResult = .failure(.custom(error: "phone 79001234567 or anna@example.com is taken"))
        ShopProfileSync.send(ShopCustomer(phone: "+7"), to: sdk) { logged.append($0) }
        XCTAssertEqual(logged.last, "[demo shop] the profile was not saved: custom", "only the kind, not the server's text")
        logged.removeAll()
        sdk.profileResult = .failure(.networkOfflineError)
        ShopProfileSync.send(ShopCustomer(phone: "+7"), to: sdk) { logged.append($0) }
        XCTAssertEqual(logged.count, 1)
        sdk.profileResult = .success(())
        ShopProfileSync.send(ShopCustomer(phone: "+7"), to: sdk) { logged.append($0) }
        XCTAssertEqual(logged.count, 1)
    }
}
