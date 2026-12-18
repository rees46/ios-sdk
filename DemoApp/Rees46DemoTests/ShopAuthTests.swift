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
