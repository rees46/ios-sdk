import XCTest
@testable import REES46

/// The registration screen over a scripted source of the host: "Sign up" only with the consent, the
/// form's errors under their fields and an edit that takes its own away, the host's check of the
/// phone, the form as the fourth parameter of `checkCode`, the success and "Continue" with the form,
/// back on the success as "Continue", the code's errors, back to the form that keeps what was typed,
/// the answers after leaving, no source, the host's note under the steps but the success, the texts,
/// a long consent that wraps, the keyboard that keeps the field and the button in sight and the
/// screen's code for popups v3. Nothing reaches a server: the answers come from the test.
/// Counts `.valueChanged` of a control.
final class ValueChangeCounter: NSObject {
    static let shared = ValueChangeCounter()
    var count = 0
    @objc func changed() { count += 1 }
}

final class PersonalizationRegistrationScreenTests: XCTestCase {

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var source: ScriptedAuthSource!
    private var clock: FakeAuthClock!
    private var screen: PersonalizationRegistrationScreen!
    private var reported: [String] = []
    private var toasts: [String] = []
    private var errors: [String?] = []
    private var registered: [PersonalizationRegistrationForm] = []

    private let anna = PersonalizationRegistrationForm(name: "Anna", phone: "+7 900 123-45-67", email: "anna@example.com", newsletter: true)

    override func setUp() {
        super.setUp()
        // Never shown unless a test shows it: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        sdk = FakeSDK(shopId: "registration-screen-tests")
        source = ScriptedAuthSource()
        clock = FakeAuthClock()
        reported = []
        toasts = []
        errors = []
        registered = []
        screen = PersonalizationRegistrationScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.onError = { [weak self] message in self?.errors.append(message) }
        screen.onRegistered = { [weak self] form in self?.registered.append(form) }
        screen.source = source
        clock.install(on: screen.codeStep)
    }

    override func tearDown() {
        source.finish()
        screen = nil
        source = nil
        clock = nil
        sdk = nil
        window.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func open() {
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func tapSignUp() {
        screen.signUp.button.sendActions(for: .touchUpInside)
    }

    private func tap(_ checkbox: PersonalizationCheckboxWithLabel) {
        checkbox.sendActions(for: .touchUpInside)
    }

    private func fill(name: String = "Anna", phone: String = "+7 900 123-45-67", email: String = "anna@example.com", newsletter: Bool = true) {
        screen.nameField.editForTest(name)
        screen.phoneField.editForTest(phone)
        screen.emailField.editForTest(email)
        if screen.consentCheckbox.checkState != .checked { tap(screen.consentCheckbox) }
        if (screen.newsletterCheckbox.checkState == .checked) != newsletter { tap(screen.newsletterCheckbox) }
    }

    private func settle() {
        spin(until: { false }, seconds: 0.15)
        window.layoutIfNeeded()
    }

    private func waitForSend(_ count: Int = 1, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(spin(until: { self.source.sends.count >= count && self.source.sendsWaiting > 0 }), "no code was sent", file: file, line: line)
    }

    private func waitForCheck(_ count: Int = 1, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(spin(until: { self.source.checks.count >= count && self.source.checksWaiting > 0 }), "no code was checked", file: file, line: line)
    }

    private func toCodeStep() {
        open()
        fill()
        tapSignUp()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }), "the code step did not open")
        window.layoutIfNeeded()
    }

    private func toSuccess() {
        toCodeStep()
        screen.codeField.typeForTest("123456")
        waitForCheck()
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .success }), "no success")
        window.layoutIfNeeded()
    }

    private func text(_ label: UILabel) -> String? {
        label.isHidden ? nil : label.attributedText?.string
    }

    // MARK: - The form

    func testSignUpIsOffWithoutTheConsent() {
        open()
        screen.nameField.editForTest("Anna")
        screen.phoneField.editForTest("+7 900 123-45-67")
        XCTAssertFalse(screen.signUp.button.isEnabled)
        tapSignUp()
        settle()
        XCTAssertTrue(source.sends.isEmpty)
        tap(screen.consentCheckbox)
        XCTAssertTrue(screen.signUp.button.isEnabled)
        tap(screen.consentCheckbox)
        XCTAssertFalse(screen.signUp.button.isEnabled)
        XCTAssertEqual(screen.consentCheckbox.text, "I agree to the processing of personal data")
        XCTAssertEqual(screen.newsletterCheckbox.text, "I want to receive news and offers")
    }

    func testSignUpFollowsAConsentTheHostSets() {
        open()
        var changes = 0
        screen.consentCheckbox.addTarget(ValueChangeCounter.shared, action: #selector(ValueChangeCounter.changed), for: .valueChanged)
        ValueChangeCounter.shared.count = 0
        // The host restores a draft of the form after the source is set.
        screen.consentCheckbox.checkState = .checked
        XCTAssertTrue(screen.signUp.button.isEnabled, "the consent the host checked turns Sign up on")
        screen.nameField.editForTest("Anna")
        screen.phoneField.editForTest("+7 900 123-45-67")
        tapSignUp()
        waitForSend()
        source.answerSend(.error(nil))
        XCTAssertTrue(spin(until: { !self.screen.isSending }))

        screen.consentCheckbox.checkState = .unchecked
        XCTAssertFalse(screen.signUp.button.isEnabled, "the consent the host took away turns Sign up off: no button that does nothing")
        tap(screen.consentCheckbox)
        XCTAssertTrue(screen.signUp.button.isEnabled, "one tap checks it again")
        changes = ValueChangeCounter.shared.count
        XCTAssertEqual(changes, 1, "a change by code sends no value change out, a tap does")
        screen.consentCheckbox.removeTarget(ValueChangeCounter.shared, action: nil, for: .valueChanged)
    }

    func testTheFormsErrorsAreUnderTheirFieldsAndAnEditTakesItsOwnAway() {
        open()
        tap(screen.consentCheckbox)
        tapSignUp()
        XCTAssertTrue(screen.nameField.danger)
        XCTAssertEqual(screen.nameField.message, "Enter your name")
        XCTAssertTrue(screen.phoneField.danger)
        XCTAssertEqual(screen.phoneField.message, "Enter your phone number")
        XCTAssertFalse(screen.emailField.danger, "the e-mail may be empty")

        screen.emailField.editForTest("anna@")
        tapSignUp()
        XCTAssertTrue(screen.emailField.danger)
        XCTAssertEqual(screen.emailField.message, "Enter a valid e-mail")

        screen.nameField.editForTest("Anna")
        XCTAssertFalse(screen.nameField.danger)
        XCTAssertNil(screen.nameField.message)
        XCTAssertTrue(screen.phoneField.danger, "an edit takes only its own field's error away")
        XCTAssertTrue(screen.emailField.danger)
        settle()
        XCTAssertTrue(source.sends.isEmpty)
        XCTAssertEqual(screen.step, .form)

        screen.nameField.editForTest("   ")
        screen.phoneField.editForTest("+7 900 123-45-67")
        screen.emailField.editForTest("anna@example")
        tapSignUp()
        XCTAssertEqual(screen.nameField.message, "Enter your name", "spaces are no name")
        XCTAssertEqual(screen.emailField.message, "Enter a valid e-mail")
        XCTAssertFalse(screen.phoneField.danger)
    }

    func testNextGoesFromNameToPhoneToEmailAndDoneOnlyHidesTheKeyboard() {
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        open()
        fill()
        XCTAssertEqual(screen.nameField.textField.returnKeyType, .next)
        XCTAssertEqual(screen.phoneField.textField.returnKeyType, .next)
        XCTAssertEqual(screen.emailField.textField.returnKeyType, .done)
        XCTAssertTrue(screen.nameField.textField.becomeFirstResponder())
        screen.nameField.textField.sendActions(for: .editingDidEndOnExit)
        XCTAssertTrue(screen.phoneField.textField.isFirstResponder, "Next of the name goes to the phone")
        screen.phoneField.textField.sendActions(for: .editingDidEndOnExit)
        XCTAssertTrue(screen.emailField.textField.isFirstResponder, "Next of the phone goes to the e-mail")
        screen.emailField.textField.sendActions(for: .editingDidEndOnExit)
        XCTAssertFalse(screen.emailField.textField.isFirstResponder, "Done of the e-mail hides the keyboard")
        settle()
        XCTAssertTrue(source.sends.isEmpty, "Done sends nothing: the consent is below")
    }

    func testTheHostChecksAPhone() {
        screen.validatePhone = { $0.count < 10 ? "Enter a valid phone number" : nil }
        open()
        fill(phone: "12345")
        tapSignUp()
        XCTAssertEqual(screen.phoneField.message, "Enter a valid phone number")
        screen.phoneField.editForTest("+7 900 123-45-67")
        XCTAssertNil(screen.phoneField.message)
        tapSignUp()
        waitForSend()
    }

    func testSignUpSendsTheCodeAndTheCheckGetsTheForm() {
        open()
        fill(name: " Anna ", phone: " +7 900 123-45-67 ", email: " anna@example.com ")
        tapSignUp()
        XCTAssertTrue(screen.isSending)
        XCTAssertTrue(screen.signUp.isLoading)
        XCTAssertFalse(screen.signUp.button.isEnabled)
        for field in [screen.nameField, screen.phoneField, screen.emailField] {
            XCTAssertFalse(field.isEnabled)
        }
        XCTAssertFalse(screen.consentCheckbox.isEnabled)
        XCTAssertFalse(screen.newsletterCheckbox.isEnabled)
        tapSignUp()
        waitForSend()
        settle()
        XCTAssertEqual(source.sends, [.init(phone: "+7 900 123-45-67", purpose: .registration)], "one send, the phone trimmed")

        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        XCTAssertEqual(screen.form, anna)
        XCTAssertTrue(screen.formStep.isHidden)
        XCTAssertFalse(screen.codeStep.isHidden)
        XCTAssertEqual(text(screen.codeStep.messageLabel), "We sent an SMS with a confirmation code to +7 900 123-45-67")
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 30 s")

        screen.codeField.typeForTest("123456")
        waitForCheck()
        XCTAssertEqual(source.checks, [.init(phone: "+7 900 123-45-67", code: "123456", purpose: .registration, form: anna)], "the form, trimmed, is the fourth")
    }

    func testAnEmptyEmailIsNoneAndTheNewsletterIsTheCheckbox() {
        open()
        fill(email: "", newsletter: false)
        tapSignUp()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        screen.codeField.typeForTest("123456")
        waitForCheck()
        XCTAssertEqual(source.checks.first?.form, .init(name: "Anna", phone: "+7 900 123-45-67", email: nil, newsletter: false))
    }

    func testTheCodeStepShowsThePhoneAsTheHostFormatsIt() {
        screen.formatPhone = { _ in "+7 (900) 123-45-67" }
        toCodeStep()
        XCTAssertEqual(text(screen.codeStep.messageLabel), "We sent an SMS with a confirmation code to +7 (900) 123-45-67")
    }

    func testASendErrorIsAToastAndTheFormStays() {
        open()
        fill()
        tapSignUp()
        waitForSend()
        source.answerSend(.error("The phone is taken"))
        XCTAssertTrue(spin(until: { !self.screen.isSending }))
        XCTAssertEqual(screen.step, .form)
        XCTAssertEqual(toasts, ["The phone is taken"])
        XCTAssertEqual(errors, ["The phone is taken"])
        XCTAssertNil(screen.form)
        XCTAssertTrue(screen.nameField.isEnabled)
        XCTAssertTrue(screen.signUp.button.isEnabled)

        tapSignUp()
        waitForSend(2)
        source.answerSend(.wrongCode)
        XCTAssertTrue(spin(until: { self.toasts.count == 2 }))
        XCTAssertEqual(toasts.last, "Something went wrong. Try again.", "a send answered with a wrong code is an error")
        XCTAssertEqual(errors.last, .some(nil))
        XCTAssertEqual(screen.step, .form)
    }

    // MARK: - The code and the success

    func testACorrectCodeShowsTheSuccessAndContinueGivesTheForm() throws {
        screen.onBack = {}
        toSuccess()
        XCTAssertTrue(screen.codeStep.isHidden)
        XCTAssertFalse(screen.successState.isHidden)
        XCTAssertFalse(screen.title.showBack, "no way back from the success")
        XCTAssertEqual(screen.successState.title, "You are registered")
        XCTAssertEqual(screen.successState.actionText, "Continue")
        XCTAssertEqual(screen.successState.icon, PersonalizationIcons.checkRosette)
        let icon = try XCTUnwrap(KitTest.visible(UIImageView.self, in: screen.successState).first)
        XCTAssertEqual(KitTest.frame(icon, in: screen).size, CGSize(width: 80, height: 80))
        assertColor(icon.tintColor, PersonalizationColor.semanticSuccess, "the success's rosette is Success")
        XCTAssertTrue(registered.isEmpty, "the host hears of it on Continue")

        let button = try XCTUnwrap(KitTest.visible(PersonalizationButton.self, in: screen.successState).first)
        XCTAssertEqual(button.text, "Continue")
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(registered, [anna])
        XCTAssertTrue(toasts.isEmpty)
    }

    func testBackOnTheSuccessIsContinue() {
        toSuccess()
        XCTAssertTrue(screen.goBack(), "the back is taken")
        XCTAssertEqual(registered, [anna], "a registered customer is not lost by going back")
        XCTAssertEqual(screen.step, .success)

        screen.onRegistered = nil
        XCTAssertFalse(screen.goBack(), "nobody to give the form to: the back is the host's")
        XCTAssertEqual(registered, [anna])
    }

    /// A code of 4 digits, as the loyalty program's: the host sets `codeField.length`; the check goes at
    /// the fourth digit with the form, Confirm is on at four, `fillCode` takes four.
    func testACodeOfFourDigitsIsCheckedAtItsFourthDigitAndByFillCode() {
        var completions: [String] = []
        screen.codeField.length = 4
        screen.codeField.onComplete = { completions.append($0) }
        toCodeStep()
        screen.codeField.typeForTest("987")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled, "three digits of four")
        settle()
        XCTAssertTrue(source.checks.isEmpty)
        screen.codeField.typeForTest("6")
        waitForCheck()
        XCTAssertEqual(source.checks, [.init(phone: "+7 900 123-45-67", code: "9876", purpose: .registration, form: anna)])
        XCTAssertEqual(completions, ["9876"])
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))
        XCTAssertTrue(screen.codeField.danger)
        XCTAssertTrue(screen.codeStep.confirm.button.isEnabled, "Confirm is on at four digits")

        screen.fillCode("4321 is your code")
        waitForCheck(2)
        XCTAssertEqual(source.checks.map(\.code), ["9876", "4321"])
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .success }))
    }

    func testACodeTheHostPutsInIsInput() {
        var completions: [String] = []
        screen.codeField.onComplete = { completions.append($0) }
        toCodeStep()
        screen.fillCode("123456")
        waitForCheck()
        XCTAssertEqual(source.checks, [.init(phone: "+7 900 123-45-67", code: "123456", purpose: .registration, form: anna)])
        XCTAssertEqual(completions, ["123456"], "the field's callbacks are the host's")
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .success }))
        screen.fillCode("654321")
        screen.codeField.code = "654321"
        settle()
        XCTAssertEqual(source.checks.count, 1)
    }

    func testTheCodeFieldTakesTheFocusOnlyOnAShownScreen() {
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        fill()
        tapSignUp()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        XCTAssertFalse(screen.codeField.isFirstResponder, "no keyboard over what covers the screen")

        transition.finish()
        XCTAssertTrue(screen.codeField.isFirstResponder, "the focus comes with the show")
    }

    func testContinueAndTheBackAfterItGiveTheFormOnce() throws {
        toSuccess()
        let button = try XCTUnwrap(KitTest.visible(PersonalizationButton.self, in: screen.successState).first)
        button.sendActions(for: .touchUpInside)
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(registered, [anna], "a double Continue is one registration")
        XCTAssertTrue(screen.goBack(), "the back after Continue is taken and does nothing")
        XCTAssertEqual(registered, [anna])
        XCTAssertEqual(screen.step, .success)
    }

    func testTheCodeStepStaysStoppedUnderTheSuccess() {
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        toCodeStep()
        clock.advance(30)
        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        waitForSend(2)
        // The first SMS comes after all, and the autofill puts its code in.
        screen.codeField.typeForTest("123456")
        settle()
        XCTAssertTrue(source.checks.isEmpty, "no check under a resend")
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.clock.started == 2 }))

        screen.codeField.typeForTest("123456")
        waitForCheck()
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .success }))
        XCTAssertNil(clock.tick, "the countdown of the hidden code step stands")
        XCTAssertFalse(screen.codeField.isFirstResponder, "no keyboard over the success")
        XCTAssertFalse(screen.codeStep.resendLink.isEnabled)
        screen.removeFromSuperview()
        window.addSubview(screen)
        settle()
        XCTAssertNil(clock.tick, "a show of the success does not start the code's countdown")
        XCTAssertFalse(screen.codeField.isFirstResponder)
        XCTAssertEqual(screen.step, .success)
        XCTAssertEqual(source.checks.count, 1)
    }

    func testTheVoiceOverBackIsTheStepBackAndContinueOnTheSuccess() {
        toCodeStep()
        XCTAssertTrue(screen.accessibilityPerformEscape())
        XCTAssertEqual(screen.step, .form, "back to the form, not out of the screen")
        XCTAssertFalse(screen.accessibilityPerformEscape(), "the form is the first step: the host decides")

        tapSignUp()
        waitForSend(2)
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        screen.codeField.typeForTest("123456")
        waitForCheck()
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .success }))
        XCTAssertTrue(screen.accessibilityPerformEscape())
        XCTAssertEqual(registered, [anna], "the escape on the success is Continue: the customer is not lost")
        XCTAssertTrue(screen.accessibilityPerformEscape())
        XCTAssertEqual(registered, [anna], "once")
    }

    func testBackOnTheFormIsTheHosts() {
        open()
        fill()
        XCTAssertFalse(screen.goBack())
        XCTAssertTrue(registered.isEmpty)
    }

    func testTheSuccessStandsInTheMiddleOfTheScreen() {
        toSuccess()
        let state = KitTest.frame(screen.successState, in: screen)
        let title = KitTest.frame(screen.title, in: screen)
        XCTAssertGreaterThanOrEqual(state.minY, title.maxY - 0.5)
        XCTAssertEqual(state.maxY, 844 - screen.body.safeAreaInsets.bottom, accuracy: 0.5, "the success fills the rest of the screen above the safe area")    }

    func testAWrongCodeIsTheFieldsErrorAndACheckErrorAToast() {
        toCodeStep()
        screen.codeField.typeForTest("000000")
        waitForCheck()
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { self.screen.codeField.danger }))
        XCTAssertEqual(screen.step, .code)
        XCTAssertTrue(toasts.isEmpty)

        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        waitForCheck(2)
        source.answerCheck(.error(nil))
        XCTAssertTrue(spin(until: { !self.toasts.isEmpty }))
        XCTAssertEqual(toasts, ["Something went wrong. Try again."])
        XCTAssertEqual(errors, [nil])
        XCTAssertEqual(screen.codeField.code, "")
        XCTAssertTrue(registered.isEmpty)
    }

    func testBackFromTheCodeGoesToTheFormThatKeepsWhatWasTyped() {
        toCodeStep()
        XCTAssertTrue(screen.title.showBack)
        screen.title.onBack?()
        XCTAssertEqual(screen.step, .form)
        XCTAssertFalse(screen.formStep.isHidden)
        XCTAssertTrue(screen.codeStep.isHidden)
        XCTAssertEqual(screen.nameField.text, "Anna")
        XCTAssertEqual(screen.phoneField.text, "+7 900 123-45-67")
        XCTAssertEqual(screen.emailField.text, "anna@example.com")
        XCTAssertEqual(screen.consentCheckbox.checkState, .checked)
        XCTAssertEqual(screen.newsletterCheckbox.checkState, .checked)
        XCTAssertFalse(screen.title.showBack, "no arrow on the form without a handler")
        XCTAssertFalse(screen.goBack())
        var closed = 0
        screen.onBack = { closed += 1 }
        screen.title.onBack?()
        XCTAssertEqual(closed, 1)

        screen.emailField.editForTest("")
        tapSignUp()
        waitForSend(2)
        XCTAssertEqual(source.sends.last?.purpose, .registration)
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        screen.codeField.typeForTest("123456")
        waitForCheck()
        XCTAssertEqual(source.checks.last?.form, .init(name: "Anna", phone: "+7 900 123-45-67", email: nil, newsletter: true), "the form as it is now")
    }

    func testAnAnswerAfterLeavingTheScreenIsDropped() {
        open()
        fill()
        tapSignUp()
        waitForSend()
        screen.removeFromSuperview()
        XCTAssertFalse(screen.isSending)
        source.answerSend(.ok)
        settle()
        XCTAssertEqual(screen.step, .form)
        XCTAssertNil(screen.form)

        window.addSubview(screen)
        tapSignUp()
        waitForSend(2)
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        screen.codeField.typeForTest("123456")
        waitForCheck()
        screen.removeFromSuperview()
        source.answerCheck(.ok)
        settle()
        XCTAssertEqual(screen.step, .code)
    }

    // MARK: - No source

    func testWithoutASourceSignUpIsOff() {
        screen.source = nil
        open()
        fill()
        XCTAssertFalse(screen.signUp.button.isEnabled)
        tapSignUp()
        settle()
        XCTAssertFalse(screen.isSending)
        XCTAssertFalse(screen.nameField.danger, "no check without a source")
        screen.source = source
        XCTAssertTrue(screen.signUp.button.isEnabled)
    }

    // MARK: - Texts and layout

    func testTheDefaultTexts() {
        open()
        XCTAssertEqual(PersonalizationRegistrationScreen.defaultTitleText, "Sign up")
        XCTAssertEqual(screen.title.text, "Sign up")
        XCTAssertEqual(screen.nameField.label, "Name")
        XCTAssertEqual(screen.phoneField.label, "Phone")
        XCTAssertEqual(screen.emailField.label, "E-mail")
        XCTAssertEqual(screen.signUp.button.text, "Sign up")
        XCTAssertEqual(PersonalizationRegistrationScreen.defaultSuccessText, "You are registered")
        XCTAssertEqual(PersonalizationRegistrationScreen.defaultContinueText, "Continue")
    }

    func testTheTextsAreTheHosts() {
        screen.titleText = "Регистрация"
        screen.nameLabelText = "Имя"
        screen.emailLabelText = "Почта"
        screen.consentText = "Согласен на обработку данных"
        screen.newsletterText = "Хочу новости"
        screen.signUpText = "Зарегистрироваться"
        screen.emptyNameText = "Введите имя"
        screen.invalidEmailText = "Неверная почта"
        screen.successText = "Готово"
        screen.continueText = "Дальше"
        open()
        XCTAssertEqual(screen.title.text, "Регистрация")
        XCTAssertEqual(screen.nameField.label, "Имя")
        XCTAssertEqual(screen.emailField.label, "Почта")
        XCTAssertEqual(screen.consentCheckbox.text, "Согласен на обработку данных")
        XCTAssertEqual(screen.newsletterCheckbox.text, "Хочу новости")
        XCTAssertEqual(screen.signUp.button.text, "Зарегистрироваться")
        XCTAssertEqual(screen.successState.title, "Готово")
        XCTAssertEqual(screen.successState.actionText, "Дальше")
        tap(screen.consentCheckbox)
        screen.emailField.editForTest("x")
        tapSignUp()
        XCTAssertEqual(screen.nameField.message, "Введите имя")
        XCTAssertEqual(screen.emailField.message, "Неверная почта")
        screen.titleText = ""
        XCTAssertEqual(screen.title.text, "Sign up")
    }

    func testTheHostsNoteStandsUnderTheFormAndTheCodeButNotTheSuccess() {
        screen.noteText = "Demo: no SMS is sent."
        open()
        XCTAssertFalse(screen.body.noteRow.isHidden)
        XCTAssertEqual(KitTest.frame(screen.body.noteLabel, in: screen).minY - KitTest.frame(screen.signUp, in: screen).maxY, 16, accuracy: 0.5)
        assertText(screen.body.noteLabel, 14, 20, .regular, PersonalizationColor.textHint)
        fill()
        tapSignUp()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        window.layoutIfNeeded()
        XCTAssertFalse(screen.body.noteRow.isHidden)
        XCTAssertEqual(KitTest.frame(screen.body.noteLabel, in: screen).minY - KitTest.frame(screen.codeStep.timerLabel, in: screen).maxY, 16, accuracy: 0.5)
        screen.codeField.typeForTest("123456")
        waitForCheck()
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .success }))
        window.layoutIfNeeded()
        XCTAssertTrue(screen.body.noteRow.isHidden, "no note on the success")
        XCTAssertEqual(KitTest.frame(screen.successState, in: screen).maxY, 844 - screen.body.safeAreaInsets.bottom, accuracy: 0.5, "the success still fills the rest")
    }

    func testTheFormIsTheDesigns() {
        open()
        let name = KitTest.frame(screen.nameField, in: screen)
        let phone = KitTest.frame(screen.phoneField, in: screen)
        let email = KitTest.frame(screen.emailField, in: screen)
        let consent = KitTest.frame(screen.consentCheckbox, in: screen)
        let newsletter = KitTest.frame(screen.newsletterCheckbox, in: screen)
        let button = KitTest.frame(screen.signUp, in: screen)
        XCTAssertEqual(name.minX, 16, accuracy: 0.5)
        XCTAssertEqual(name.width, 358, accuracy: 0.5)
        XCTAssertEqual(phone.minY - name.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(email.minY - phone.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(consent.minY - email.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(newsletter.minY - consent.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(button.minY - newsletter.maxY, 32, accuracy: 0.5)
        XCTAssertEqual(button.height, 48, accuracy: 0.5)
        XCTAssertEqual(screen.emailField.textField.keyboardType, .emailAddress)
        XCTAssertEqual(screen.phoneField.textField.keyboardType, .phonePad)
    }

    func testALongConsentWrapsWithTheBoxAtTheFirstLine() throws {
        screen.consentText = "I agree to the processing of my personal data under the privacy policy of the shop and its partners"
        open()
        let consent = KitTest.frame(screen.consentCheckbox, in: screen)
        XCTAssertGreaterThan(consent.height, 40, "the label takes more than one line")
        let box = try XCTUnwrap(KitTest.views(PersonalizationCheckbox.self, in: screen.consentCheckbox).first)
        XCTAssertEqual(KitTest.frame(box, in: screen.consentCheckbox).minY, 0, accuracy: 0.5)
        XCTAssertLessThanOrEqual(consent.maxX, 390 - 16 + 0.5)
    }

    func testTheBoxStandsAtTheMiddleOfTheFirstLineInALargerFont() throws {
        let theme = PersonalizationTheme.current
        defer { PersonalizationTheme.current = theme }
        // A host's font 1.3 times larger: the kit keeps the layout's line of 20, the box is 20 as well.
        PersonalizationTheme.current.font = { size, weight in .systemFont(ofSize: size * 1.3, weight: weight) }
        let short = "I agree"
        let long = "I agree to the processing of my personal data under the privacy policy of the shop and its partners"
        for text in [short, long] {
            let checkbox = PersonalizationCheckboxWithLabel(text: text)
            _ = KitTest.fit(checkbox, width: 358)
            let box = KitTest.frame(try XCTUnwrap(KitTest.views(PersonalizationCheckbox.self, in: checkbox).first), in: checkbox)
            let label = KitTest.frame(try XCTUnwrap(KitTest.views(UILabel.self, in: checkbox).first), in: checkbox)
            XCTAssertEqual(box.height, 20, accuracy: 0.5)
            XCTAssertEqual(box.midY, label.minY + 10, accuracy: 0.5, "the box at the middle of the first line: \(text)")
            if text == short { XCTAssertEqual(label.height, 20, accuracy: 0.5, "one line looks as it did") }
            if text == long { XCTAssertGreaterThan(label.height, 40) }
        }
    }

    // MARK: - The keyboard

    func testTheKeyboardKeepsTheFieldAndSignUpInSight() {
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        screen.attach(sdk)
        root.view.addSubview(screen)
        window.layoutIfNeeded()

        let safeTop = screen.body.safeAreaInsets.top
        let name = { KitTest.frame(self.screen.nameField, in: self.window) }
        let button = { KitTest.frame(self.screen.signUp, in: self.window) }
        // A keyboard that leaves room for the name and the button with 16 around, but over the button.
        let room = button().maxY - name().minY + 2 * 16 + 8
        let keyboardTop = safeTop + room
        XCTAssertGreaterThan(button().maxY + 16, keyboardTop, "the keyboard would cover the button")
        let height = 844 - keyboardTop
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
            userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: CGRect(x: 0, y: keyboardTop, width: 390, height: height))]
        )
        XCTAssertEqual(screen.body.scroll.contentInset.bottom, height - screen.body.safeAreaInsets.bottom, accuracy: 0.5)
        XCTAssertTrue(
            spin(until: { button().maxY <= keyboardTop - 16 + 0.5 && name().minY >= safeTop + 16 - 0.5 }, seconds: 2),
            "the name at \(name().minY), the button down to \(button().maxY), the keyboard from \(keyboardTop)"
        )
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        XCTAssertEqual(screen.body.scroll.contentInset.bottom, 0)
    }

    // MARK: - Popups v3

    func testTheScreenNameIsRegistrationOnEveryShow() {
        XCTAssertEqual(PersonalizationRegistrationScreen.defaultScreenName, "registration")
        open()
        XCTAssertEqual(reported, ["registration"])
        screen.removeFromSuperview()
        screen.screenName = "sign-up"
        window.addSubview(screen)
        XCTAssertEqual(reported, ["registration", "sign-up"])
        screen.removeFromSuperview()
        screen.screenName = nil
        window.addSubview(screen)
        XCTAssertEqual(reported, ["registration", "sign-up"])
    }
}
