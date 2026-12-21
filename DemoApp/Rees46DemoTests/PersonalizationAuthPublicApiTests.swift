import XCTest
import REES46

/// Sign-in by an SMS code as an app sees it. This file imports the SDK without `@testable`: it
/// compiles only while everything a host fills — its source of codes, the form and the one answer of
/// both calls, the checks of the phone, the texts and the note, the handlers, the instance, the
/// screens' codes and the code field — stays public. Nothing reaches a server.
final class PersonalizationAuthPublicApiTests: XCTestCase {

    /// A host's source: its own server would send and check the codes.
    private final class HostSource: PersonalizationAuthSource {

        func sendCode(phone: String, purpose: PersonalizationAuthPurpose) async -> PersonalizationAuthResult {
            switch purpose {
            case .login: return .ok
            case .registration: return phone.isEmpty ? .error("No phone, please") : .ok
            }
        }

        func checkCode(phone: String, code: String, purpose: PersonalizationAuthPurpose, form: PersonalizationRegistrationForm?) async -> PersonalizationAuthResult {
            if code == "000000" { return .wrongCode }
            if purpose == .registration, form?.email != nil { return .error("No e-mail, please") }
            return .ok
        }
    }

    func testTheModelsAndTheAnswers() async {
        var form = PersonalizationRegistrationForm(name: "Anna", phone: "+7 900 123-45-67")
        XCTAssertNil(form.email)
        XCTAssertFalse(form.newsletter)
        form.email = "anna@example.com"
        form.newsletter = true
        XCTAssertEqual(form, PersonalizationRegistrationForm(name: "Anna", phone: "+7 900 123-45-67", email: "anna@example.com", newsletter: true))
        XCTAssertNotEqual(PersonalizationAuthPurpose.login, .registration)

        let source: PersonalizationAuthSource = HostSource()
        let sent = await source.sendCode(phone: "", purpose: .registration)
        XCTAssertEqual(sent, .error("No phone, please"))
        let login = await source.sendCode(phone: "+7", purpose: .login)
        XCTAssertEqual(login, PersonalizationAuthResult.ok)
        let wrong = await source.checkCode(phone: "+7", code: "000000", purpose: .login, form: nil)
        XCTAssertEqual(wrong, .wrongCode)
        let registered = await source.checkCode(phone: "+7", code: "123456", purpose: .registration, form: form)
        XCTAssertEqual(registered, .error("No e-mail, please"))
        XCTAssertNotEqual(PersonalizationAuthResult.error(nil), .error("x"))
    }

    func testTheDefaultsAreTheSameOnEveryPlatform() {
        let login = PersonalizationLoginScreen()
        XCTAssertEqual(login.screenName, "login")
        XCTAssertEqual(PersonalizationLoginScreen.defaultScreenName, "login")
        XCTAssertEqual(
            [login.titleText, login.phoneLabelText, login.getCodeText, login.registerText, login.emptyPhoneText,
             login.confirmText, login.resendText, login.wrongCodeText, login.errorText],
            ["Log in", "Phone", "Get code", "Create an account", "Enter your phone number",
             "Confirm", "Send the code again", "Wrong code", "Something went wrong. Try again."]
        )
        XCTAssertNil(login.noteText)
        XCTAssertEqual(login.resendTimerText(30), "Resend code in 30 s")
        XCTAssertEqual(login.codeSentText("+7 900"), "We sent an SMS with a confirmation code to +7 900")
        XCTAssertEqual(login.step, .phone)
        XCTAssertNil(login.phone)
        XCTAssertFalse(login.isSending)
        XCTAssertFalse(login.isChecking)
        XCTAssertNil(login.source)
        XCTAssertNil(login.sdk)
        XCTAssertTrue(login.isScrollEnabled)
        XCTAssertEqual(login.codeField.length, 6)

        let registration = PersonalizationRegistrationScreen()
        XCTAssertEqual(registration.screenName, "registration")
        XCTAssertEqual(PersonalizationRegistrationScreen.defaultScreenName, "registration")
        XCTAssertEqual(
            [registration.titleText, registration.nameLabelText, registration.phoneLabelText, registration.emailLabelText,
             registration.consentText, registration.newsletterText, registration.signUpText, registration.emptyNameText,
             registration.emptyPhoneText, registration.invalidEmailText, registration.confirmText, registration.resendText,
             registration.wrongCodeText, registration.errorText, registration.successText, registration.continueText],
            ["Sign up", "Name", "Phone", "E-mail",
             "I agree to the processing of personal data", "I want to receive news and offers", "Sign up", "Enter your name",
             "Enter your phone number", "Enter a valid e-mail", "Confirm", "Send the code again",
             "Wrong code", "Something went wrong. Try again.", "You are registered", "Continue"]
        )
        XCTAssertNil(registration.noteText)
        XCTAssertEqual(registration.step, .form)
        XCTAssertNil(registration.form)
        XCTAssertFalse(registration.isSending)
        XCTAssertFalse(registration.isChecking)
        XCTAssertEqual(registration.consentCheckbox.checkState, .unchecked)
        XCTAssertEqual(registration.newsletterCheckbox.checkState, .unchecked)
    }

    func testAHostFillsEveryInputOfTheLogin() {
        let screen = PersonalizationLoginScreen(shopId: "auth-public")
        screen.shopId = "auth-public"
        screen.screenName = nil
        screen.source = HostSource()
        screen.validatePhone = { $0.count < 10 ? "Too short" : nil }
        screen.formatPhone = { "+\($0)" }
        screen.titleText = "Вход"
        screen.phoneLabelText = "Телефон"
        screen.noteText = "Подсказка"
        screen.getCodeText = "Получить код"
        screen.registerText = "Регистрация"
        screen.emptyPhoneText = "Введите телефон"
        screen.confirmText = "Подтвердить"
        screen.resendText = "Ещё раз"
        screen.wrongCodeText = "Неверный код"
        screen.errorText = "Ошибка"
        screen.resendTimerText = { "Через \($0) с" }
        screen.codeSentText = { "Код на \($0)" }
        screen.onBack = {}
        screen.onRegister = {}
        screen.onSignedIn = { _ in }
        screen.onError = { _ in }
        screen.isScrollEnabled = false
        screen.phoneField.placeholder = "+7 (900) 000-00-00"
        screen.codeField.accessibilityLabel = "Код"
        screen.title.showBack = true
        screen.fillCode("123456")
        XCTAssertFalse(screen.goBack(), "the phone is the first step")
        XCTAssertEqual(screen.titleText, "Вход")
    }

    func testAHostFillsEveryInputOfTheRegistration() {
        let screen = PersonalizationRegistrationScreen(shopId: "auth-public")
        screen.shopId = nil
        screen.screenName = "sign-up"
        screen.source = HostSource()
        screen.validatePhone = { _ in nil }
        screen.formatPhone = { $0 }
        screen.titleText = "Регистрация"
        screen.nameLabelText = "Имя"
        screen.phoneLabelText = "Телефон"
        screen.emailLabelText = "Почта"
        screen.noteText = nil
        screen.consentText = "Согласен"
        screen.newsletterText = "Новости"
        screen.signUpText = "Зарегистрироваться"
        screen.emptyNameText = "Введите имя"
        screen.emptyPhoneText = "Введите телефон"
        screen.invalidEmailText = "Неверная почта"
        screen.confirmText = "Подтвердить"
        screen.resendText = "Ещё раз"
        screen.wrongCodeText = "Неверный код"
        screen.errorText = "Ошибка"
        screen.successText = "Готово"
        screen.continueText = "Дальше"
        screen.resendTimerText = { "\($0)" }
        screen.codeSentText = { $0 }
        screen.onBack = {}
        screen.onRegistered = { form in _ = form.name }
        screen.onError = { _ in }
        screen.isScrollEnabled = true
        screen.nameField.placeholder = "Анна"
        screen.successState.message = "Добро пожаловать"
        screen.fillCode("123456")
        XCTAssertFalse(screen.goBack())
        XCTAssertEqual(screen.screenName, "sign-up")
    }

    func testTheCodeFieldAsAComponent() {
        let field = PersonalizationCodeField(length: 4)
        XCTAssertEqual(PersonalizationCodeField.defaultLength, 6)
        XCTAssertEqual(PersonalizationCodeField.defaultErrorText, "Wrong code")
        XCTAssertEqual(PersonalizationCodeField.defaultAccessibilityLabel, "Confirmation code")
        field.length = 5
        field.code = "12a345"
        XCTAssertEqual(field.code, "12345")
        XCTAssertTrue(field.isComplete)
        field.danger = true
        field.errorText = "Неверный код"
        field.onChange = { _ in }
        field.onComplete = { _ in }
        field.isEnabled = false
        field.clear()
        XCTAssertEqual(field.code, "")
        XCTAssertFalse(field.danger)
        XCTAssertFalse(field.isFirstResponder)
    }

    /// The kit's ready source on the loyalty program's codes, its text of a refused secret, and the SDK's
    /// root methods under it, as an app calls them. Nothing is called on a real instance: the fake sends
    /// nothing.
    func testTheReadySourceOfTheLoyaltyCodesAndTheRootMethods() {
        let sdk: PersonalizationSDK = FakeSDK(shopId: "public-api")
        let loyalty = PersonalizationLoyaltyAuthSource(sdk: sdk, shopSecret: "secret")
        XCTAssertEqual(PersonalizationLoyaltyAuthSource.defaultSecretNotAcceptedText, "The shop's secret was not accepted")
        XCTAssertEqual(loyalty.secretNotAcceptedText, PersonalizationLoyaltyAuthSource.defaultSecretNotAcceptedText)
        loyalty.secretNotAcceptedText = "Секрет магазина не принят"
        let screen = PersonalizationLoginScreen(shopId: "public-api")
        screen.source = loyalty
        screen.codeField.length = 4
        XCTAssertEqual(screen.codeField.length, 4)

        let send: (String, String, String, @escaping (Result<Void, SdkError>) -> Void) -> Void = sdk.sendLoyaltyCode(shopSecret:phone:event:completion:)
        let check: (String, String, String, String, @escaping (Result<Bool, SdkError>) -> Void) -> Void = sdk.checkLoyaltyCode(shopSecret:phone:event:code:completion:)
        XCTAssertNotNil(send)
        XCTAssertNotNil(check)
    }
}
