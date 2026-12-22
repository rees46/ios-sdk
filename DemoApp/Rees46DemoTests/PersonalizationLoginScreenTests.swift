import XCTest
@testable import REES46

/// A host's source of codes the test drives: every call waits for the test's answer; the calls are
/// recorded on the main thread and answered from it. Nothing reaches a server.
final class ScriptedAuthSource: PersonalizationAuthSource, @unchecked Sendable {

    struct Send: Equatable {
        let phone: String
        let purpose: PersonalizationAuthPurpose
    }

    struct Check: Equatable {
        let phone: String
        let code: String
        let purpose: PersonalizationAuthPurpose
        /// The registration's form; `nil` for a login.
        var form: PersonalizationRegistrationForm?
    }

    private(set) var sends: [Send] = []
    private(set) var checks: [Check] = []
    private var waitingSends: [CheckedContinuation<PersonalizationAuthResult, Never>] = []
    private var waitingChecks: [CheckedContinuation<PersonalizationAuthResult, Never>] = []

    var sendsWaiting: Int { waitingSends.count }
    var checksWaiting: Int { waitingChecks.count }

    func sendCode(phone: String, purpose: PersonalizationAuthPurpose) async -> PersonalizationAuthResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                self.sends.append(Send(phone: phone, purpose: purpose))
                self.waitingSends.append(continuation)
            }
        }
    }

    func checkCode(phone: String, code: String, purpose: PersonalizationAuthPurpose, form: PersonalizationRegistrationForm?) async -> PersonalizationAuthResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                self.checks.append(Check(phone: phone, code: code, purpose: purpose, form: form))
                self.waitingChecks.append(continuation)
            }
        }
    }

    func answerSend(_ result: PersonalizationAuthResult, file: StaticString = #filePath, line: UInt = #line) {
        guard !waitingSends.isEmpty else { return XCTFail("no send waits", file: file, line: line) }
        waitingSends.removeFirst().resume(returning: result)
    }

    func answerCheck(_ result: PersonalizationAuthResult, file: StaticString = #filePath, line: UInt = #line) {
        guard !waitingChecks.isEmpty else { return XCTFail("no check waits", file: file, line: line) }
        waitingChecks.removeFirst().resume(returning: result)
    }

    /// The calls left waiting end: no task hangs after the test.
    func finish() {
        waitingSends.forEach { $0.resume(returning: .error(nil)) }
        waitingChecks.forEach { $0.resume(returning: .error(nil)) }
        waitingSends = []
        waitingChecks = []
    }
}

/// The code step's clock the test turns: its own time, and the tick it calls itself.
final class FakeAuthClock {

    var now = Date(timeIntervalSince1970: 1_800_000_000)
    /// The tick of the running countdown; `nil` — none runs.
    private(set) var tick: (() -> Void)?
    /// How many countdowns were started.
    private(set) var started = 0

    func install(on step: AuthCodeStep) {
        step.clock.now = { [weak self] in self?.now ?? Date() }
        step.clock.everySecond = { [weak self] tick in
            guard let self else { return {} }
            self.started += 1
            let id = self.started
            self.tick = tick
            return { [weak self] in
                if self?.started == id { self?.tick = nil }
            }
        }
    }

    /// Time goes on, and the countdown ticks if it runs.
    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        tick?()
    }
}

/// Typing into the kit's code field as the keyboard does.
extension PersonalizationCodeField {

    func typeForTest(_ text: String) {
        let end = code.utf16.count
        _ = input.delegate?.textField?(input, shouldChangeCharactersIn: NSRange(location: end, length: 0), replacementString: text)
    }
}

/// Typing into the kit's input field as the keyboard does: the text and `.editingChanged`.
extension PersonalizationInputField {

    func editForTest(_ text: String) {
        textField.text = text
        textField.sendActions(for: .editingChanged)
    }
}

/// The login screen over a scripted source of the host: the phone's checks, the host's note under the
/// steps, "Get code" with the trimmed phone and its loading, a send answered with a wrong code, the
/// code step's text, the check of a full code and its three answers, "Confirm", the countdown and the
/// resend, the answers that come after leaving the screen or the step, the back arrow and `goBack()`,
/// no source, the host's texts, the layout, the keyboard and the screen's code for popups v3. Nothing
/// reaches a server: the answers come from the test.
final class PersonalizationLoginScreenTests: XCTestCase {

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var source: ScriptedAuthSource!
    private var clock: FakeAuthClock!
    private var screen: PersonalizationLoginScreen!
    private var reported: [String] = []
    private var toasts: [String] = []
    private var errors: [String?] = []
    private var signedIn: [String] = []

    override func setUp() {
        super.setUp()
        // Never shown: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        sdk = FakeSDK(shopId: "login-screen-tests")
        source = ScriptedAuthSource()
        clock = FakeAuthClock()
        reported = []
        toasts = []
        errors = []
        signedIn = []
        screen = PersonalizationLoginScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.onError = { [weak self] message in self?.errors.append(message) }
        screen.onSignedIn = { [weak self] phone in self?.signedIn.append(phone) }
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

    private func tapGetCode() {
        screen.getCode.button.sendActions(for: .touchUpInside)
    }

    /// The main loop runs a little: a call that went out is recorded by now.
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

    /// The phone sent and the code step shown.
    private func toCodeStep(phone: String = "+7 900 123-45-67") {
        open()
        screen.phoneField.editForTest(phone)
        tapGetCode()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }), "the code step did not open")
        window.layoutIfNeeded()
    }

    private func text(_ label: UILabel) -> String? {
        label.isHidden ? nil : label.attributedText?.string
    }

    // MARK: - The phone

    func testAnEmptyPhoneIsTheFieldsErrorAndNothingGoesOut() {
        open()
        tapGetCode()
        XCTAssertTrue(screen.phoneField.danger)
        XCTAssertEqual(screen.phoneField.message, "Enter your phone number")
        screen.phoneField.editForTest("   ")
        XCTAssertFalse(screen.phoneField.danger, "an edit takes the error away")
        XCTAssertNil(screen.phoneField.message)
        tapGetCode()
        XCTAssertEqual(screen.phoneField.message, "Enter your phone number", "spaces are no phone")
        settle()
        XCTAssertTrue(source.sends.isEmpty)
        XCTAssertEqual(screen.step, .phone)
        XCTAssertFalse(screen.isSending)
    }

    func testTheHostChecksAPhone() {
        var asked: [String] = []
        screen.validatePhone = { phone in
            asked.append(phone)
            return phone.count < 5 ? "Enter the full phone number" : ""
        }
        open()
        screen.phoneField.editForTest(" 123 ")
        tapGetCode()
        XCTAssertEqual(asked, ["123"], "the host gets the phone trimmed")
        XCTAssertTrue(screen.phoneField.danger)
        XCTAssertEqual(screen.phoneField.message, "Enter the full phone number")
        settle()
        XCTAssertTrue(source.sends.isEmpty)

        screen.phoneField.editForTest("12345")
        tapGetCode()
        XCTAssertFalse(screen.phoneField.danger, "an empty answer is no error")
        waitForSend()
        XCTAssertEqual(source.sends, [.init(phone: "12345", purpose: .login)])
    }

    func testTheHostsNoteStandsUnderThePhoneAndTheCodeSteps() throws {
        screen.onRegister = {}
        open()
        XCTAssertNil(screen.noteText)
        XCTAssertTrue(screen.body.noteRow.isHidden, "no note by default")
        screen.noteText = "Demo: no SMS is sent."
        window.layoutIfNeeded()
        XCTAssertFalse(screen.body.noteRow.isHidden)
        XCTAssertNil(screen.phoneField.message, "the note is no message of the field")
        let link = KitTest.frame(screen.registerLink, in: screen)
        var note = KitTest.frame(screen.body.noteLabel, in: screen)
        XCTAssertEqual(note.minY - link.maxY, 16, accuracy: 0.5, "16 under the step")
        XCTAssertEqual(note.minX, 16, accuracy: 0.5)
        XCTAssertEqual(note.width, 358, accuracy: 0.5)
        XCTAssertEqual(screen.body.noteLabel.attributedText?.string, "Demo: no SMS is sent.")
        assertText(screen.body.noteLabel, 14, 20, .regular, PersonalizationColor.textHint)
        let style = try XCTUnwrap(screen.body.noteLabel.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        XCTAssertEqual(style.alignment, .center)
        tapGetCode()
        XCTAssertEqual(screen.phoneField.message, "Enter your phone number")
        XCTAssertFalse(screen.body.noteRow.isHidden, "an error of the field leaves the note")

        screen.phoneField.editForTest("+7 900 123-45-67")
        tapGetCode()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        window.layoutIfNeeded()
        let timer = KitTest.frame(screen.codeStep.timerLabel, in: screen)
        note = KitTest.frame(screen.body.noteLabel, in: screen)
        XCTAssertFalse(screen.body.noteRow.isHidden, "the code step has it too")
        XCTAssertEqual(note.minY - timer.maxY, 16, accuracy: 0.5)

        screen.noteText = ""
        XCTAssertTrue(screen.body.noteRow.isHidden, "an empty note is none")
    }

    func testDoneOfThePhoneOnlyHidesTheKeyboard() {
        showInAKeyWindow()
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        XCTAssertEqual(screen.phoneField.textField.returnKeyType, .done)
        XCTAssertTrue(screen.phoneField.textField.becomeFirstResponder())
        screen.phoneField.textField.sendActions(for: .editingDidEndOnExit)
        XCTAssertFalse(screen.phoneField.textField.isFirstResponder)
        settle()
        XCTAssertTrue(source.sends.isEmpty, "Done sends no code")
    }

    func testCreateAnAccountOnlyWithAHandler() {
        open()
        XCTAssertTrue(screen.registerRow.isHidden)
        var opened = 0
        screen.onRegister = { opened += 1 }
        XCTAssertFalse(screen.registerRow.isHidden)
        XCTAssertEqual(screen.registerLink.text, "Create an account")
        screen.registerLink.sendActions(for: .touchUpInside)
        XCTAssertEqual(opened, 1)
        screen.onRegister = nil
        XCTAssertTrue(screen.registerRow.isHidden)
    }

    func testGetCodeSendsTheTrimmedPhoneForALoginAndWaits() {
        open()
        screen.phoneField.editForTest("  +7 900 123-45-67 \n")
        tapGetCode()
        XCTAssertTrue(screen.isSending)
        XCTAssertTrue(screen.getCode.isLoading)
        XCTAssertFalse(screen.getCode.button.isEnabled)
        XCTAssertFalse(screen.getCode.loader.isHidden)
        XCTAssertNil(screen.getCode.button.text, "no text while it loads")
        XCTAssertFalse(screen.phoneField.isEnabled)
        tapGetCode()
        waitForSend()
        settle()
        XCTAssertEqual(source.sends, [.init(phone: "+7 900 123-45-67", purpose: .login)], "one send at a time")
        XCTAssertEqual(screen.step, .phone)

        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        XCTAssertFalse(screen.isSending)
        XCTAssertEqual(screen.phone, "+7 900 123-45-67")
        XCTAssertTrue(screen.phoneStep.isHidden)
        XCTAssertFalse(screen.codeStep.isHidden)
        XCTAssertEqual(text(screen.codeStep.messageLabel), "We sent an SMS with a confirmation code to +7 900 123-45-67")
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 30 s")
        XCTAssertTrue(screen.codeStep.resendLink.isHidden)
        XCTAssertEqual(screen.codeField.code, "")
        XCTAssertTrue(screen.title.showBack, "the code step goes back to the phone")
    }

    func testTheCodeStepShowsThePhoneAsTheHostFormatsIt() {
        screen.formatPhone = { "+7 (\($0.suffix(10).prefix(3))) …" }
        toCodeStep(phone: "79001234567")
        XCTAssertEqual(text(screen.codeStep.messageLabel), "We sent an SMS with a confirmation code to +7 (900) …")
        XCTAssertEqual(screen.phone, "79001234567", "the source gets the phone as typed")
    }

    func testASendAnsweredWithAWrongCodeIsAnError() {
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        tapGetCode()
        waitForSend()
        source.answerSend(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isSending }))
        XCTAssertEqual(screen.step, .phone)
        XCTAssertEqual(toasts, ["Something went wrong. Try again."])
        XCTAssertEqual(errors, [nil])
        XCTAssertFalse(screen.phoneField.danger, "no error of the field")
    }

    func testASendErrorIsAToastAndTheHostsCallback() {
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        tapGetCode()
        waitForSend()
        source.answerSend(.error("No SMS today"))
        XCTAssertTrue(spin(until: { !self.screen.isSending }))
        XCTAssertEqual(screen.step, .phone)
        XCTAssertEqual(toasts, ["No SMS today"])
        XCTAssertEqual(errors, ["No SMS today"])
        XCTAssertTrue(screen.getCode.button.isEnabled, "it can be sent again")

        tapGetCode()
        waitForSend(2)
        source.answerSend(.error(nil))
        XCTAssertTrue(spin(until: { self.toasts.count == 2 }))
        XCTAssertEqual(toasts.last, "Something went wrong. Try again.")
        XCTAssertEqual(errors.last, .some(nil))

        screen.errorText = "Не получилось"
        tapGetCode()
        waitForSend(3)
        source.answerSend(.error(""))
        XCTAssertTrue(spin(until: { self.toasts.count == 3 }))
        XCTAssertEqual(toasts.last, "Не получилось")
    }

    // MARK: - The code

    func testAFullCodeIsCheckedAtOnceAndSignsIn() {
        toCodeStep()
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled, "no code yet")
        screen.codeField.typeForTest("12345")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled, "not the whole code")
        settle()
        XCTAssertTrue(source.checks.isEmpty)
        screen.codeField.typeForTest("6")
        XCTAssertTrue(screen.isChecking)
        XCTAssertTrue(screen.codeStep.confirm.isLoading)
        XCTAssertFalse(screen.codeField.isEnabled, "the field waits for the answer")
        waitForCheck()
        XCTAssertEqual(source.checks, [.init(phone: "+7 900 123-45-67", code: "123456", purpose: .login, form: nil)], "a login has no form")

        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { !self.signedIn.isEmpty }))
        XCTAssertEqual(signedIn, ["+7 900 123-45-67"])
        XCTAssertFalse(screen.isChecking)
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled, "a code taken is not sent again")
        XCTAssertFalse(screen.codeField.isEnabled)
        XCTAssertNil(clock.tick, "the countdown stops")
        XCTAssertTrue(toasts.isEmpty)
    }

    /// A code of 4 digits, as the loyalty program's: the host sets `codeField.length`, and the whole step
    /// goes by it — Confirm, the check of a full code, the field's `onComplete` and `fillCode`.
    func testACodeOfFourDigitsIsCheckedAtItsFourthDigitAndByFillCode() {
        var completions: [String] = []
        screen.codeField.length = 4
        screen.codeField.onComplete = { completions.append($0) }
        toCodeStep()
        screen.codeField.typeForTest("123")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled, "three digits of four")
        settle()
        XCTAssertTrue(source.checks.isEmpty)
        screen.codeField.typeForTest("4")
        waitForCheck()
        XCTAssertEqual(source.checks, [.init(phone: "+7 900 123-45-67", code: "1234", purpose: .login, form: nil)])
        XCTAssertEqual(completions, ["1234"], "the field's onComplete stays the host's")
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))
        XCTAssertTrue(screen.codeField.danger)
        XCTAssertTrue(screen.codeStep.confirm.button.isEnabled, "Confirm is on at four digits")
        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        waitForCheck(2)
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))

        screen.fillCode("Your code: 5678. It is valid for 5 minutes")
        waitForCheck(3)
        XCTAssertEqual(source.checks.map(\.code), ["1234", "1234", "5678"], "fillCode takes the first four digits")
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.signedIn == ["+7 900 123-45-67"] }))
    }

    func testAWrongCodeIsTheFieldsErrorAndConfirmChecksItAgain() {
        toCodeStep()
        screen.codeField.typeForTest("000000")
        waitForCheck()
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))
        window.layoutIfNeeded()
        XCTAssertTrue(screen.codeField.danger)
        XCTAssertEqual(text(screen.codeField.messageLabel), "Wrong code")
        XCTAssertEqual(screen.codeField.code, "000000", "the code stays to be fixed")
        XCTAssertTrue(screen.codeField.isEnabled)
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(errors.isEmpty)
        XCTAssertTrue(signedIn.isEmpty)

        XCTAssertTrue(screen.codeStep.confirm.button.isEnabled)
        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        waitForCheck(2)
        XCTAssertEqual(source.checks.map(\.code), ["000000", "000000"])
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))

        _ = screen.codeField.input.delegate?.textField?(screen.codeField.input, shouldChangeCharactersIn: NSRange(location: 5, length: 1), replacementString: "")
        XCTAssertFalse(screen.codeField.danger, "an edit takes the error away")
    }

    func testTheWrongCodeTextIsTheHosts() {
        screen.wrongCodeText = "Неверный код"
        toCodeStep()
        screen.codeField.typeForTest("000000")
        waitForCheck()
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { self.screen.codeField.danger }))
        XCTAssertEqual(screen.codeField.messageLabel.attributedText?.string, "Неверный код")
    }

    func testACheckErrorEmptiesTheFieldWithAToast() {
        toCodeStep()
        screen.codeField.typeForTest("123456")
        waitForCheck()
        source.answerCheck(.error("Server is down"))
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))
        XCTAssertEqual(screen.codeField.code, "")
        XCTAssertFalse(screen.codeField.danger)
        XCTAssertEqual(toasts, ["Server is down"])
        XCTAssertEqual(errors, ["Server is down"])
        XCTAssertEqual(screen.step, .code)

        screen.codeField.typeForTest("654321")
        waitForCheck(2)
        source.answerCheck(.error(nil))
        XCTAssertTrue(spin(until: { self.toasts.count == 2 }))
        XCTAssertEqual(toasts.last, "Something went wrong. Try again.")
        XCTAssertTrue(signedIn.isEmpty)
    }

    func testTheResendWaits30SecondsThenSendsAgainAndCountsAgain() {
        toCodeStep()
        XCTAssertEqual(clock.started, 1)
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 30 s")
        clock.advance(1)
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 29 s")
        clock.advance(28.5)
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 1 s", "a part of a second is a second")
        XCTAssertTrue(screen.codeStep.resendLink.isHidden)
        clock.advance(0.5)
        XCTAssertNil(text(screen.codeStep.timerLabel))
        XCTAssertFalse(screen.codeStep.resendLink.isHidden)
        XCTAssertEqual(screen.codeStep.resendLink.text, "Send the code again")
        XCTAssertTrue(screen.codeStep.resendLink.isEnabled)
        XCTAssertNil(clock.tick, "the countdown stops at zero")

        screen.codeField.typeForTest("12")
        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        XCTAssertFalse(screen.codeStep.resendLink.isEnabled, "one resend at a time")
        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        waitForSend(2)
        settle()
        XCTAssertEqual(source.sends, [.init(phone: "+7 900 123-45-67", purpose: .login), .init(phone: "+7 900 123-45-67", purpose: .login)])

        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.text(self.screen.codeStep.timerLabel) == "Resend code in 30 s" }))
        XCTAssertEqual(screen.codeField.code, "", "a new code — an empty field")
        XCTAssertEqual(clock.started, 2)
        XCTAssertNotNil(clock.tick)
        XCTAssertTrue(screen.codeStep.resendLink.isHidden)
    }

    func testTheCountdownGoesByTheClockAndIsRecountedOnReturn() {
        toCodeStep()
        // Off the screen and in the background no tick comes, but the time goes.
        screen.removeFromSuperview()
        XCTAssertNil(clock.tick)
        clock.now = clock.now.addingTimeInterval(12)
        window.addSubview(screen)
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 18 s", "a return to the screen counts at once")

        clock.now = clock.now.addingTimeInterval(10)
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 8 s", "a return to the app counts at once, not at the next tick")
        clock.now = clock.now.addingTimeInterval(60)
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        XCTAssertFalse(screen.codeStep.resendLink.isHidden, "the device slept past the end: the link")
        XCTAssertNil(clock.tick, "and no ticks")
    }

    func testAResendErrorIsAToastAndTheButtonStays() {
        toCodeStep()
        clock.advance(30)
        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        waitForSend(2)
        source.answerSend(.error("Too many codes"))
        XCTAssertTrue(spin(until: { !self.toasts.isEmpty }))
        XCTAssertEqual(toasts, ["Too many codes"])
        XCTAssertEqual(errors, ["Too many codes"])
        XCTAssertFalse(screen.codeStep.resendLink.isHidden)
        XCTAssertTrue(screen.codeStep.resendLink.isEnabled)
        XCTAssertEqual(screen.step, .code)

        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        waitForSend(3)
        source.answerSend(.wrongCode)
        XCTAssertTrue(spin(until: { self.toasts.count == 2 }))
        XCTAssertEqual(toasts.last, "Something went wrong. Try again.", "a resend answered with a wrong code is an error")
        XCTAssertEqual(errors.last, .some(nil))
        XCTAssertFalse(screen.codeStep.resendLink.isHidden)
    }

    // MARK: - The resend and the check

    /// In a key window, where the code field can take the focus.
    private func showInAKeyWindow() {
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
    }

    func testNoCodeIsCheckedWhileAResendGoes() {
        toCodeStep()
        clock.advance(30)
        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        waitForSend(2)
        // The first SMS comes after all, and the autofill puts its code in.
        screen.codeField.typeForTest("123456")
        settle()
        XCTAssertTrue(source.checks.isEmpty, "no check under a resend: its answer would empty the field under the check")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled)
        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        settle()
        XCTAssertTrue(source.checks.isEmpty)

        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.clock.started == 2 }), "the new code counts anew")
        XCTAssertEqual(screen.codeField.code, "", "the new code — an empty field")
        XCTAssertFalse(screen.codeField.danger, "no Wrong code under empty cells")
        screen.codeField.typeForTest("654321")
        waitForCheck()
        XCTAssertEqual(source.checks.map(\.code), ["654321"])
    }

    func testACodeTypedUnderAResendThatFailedIsConfirmed() {
        toCodeStep()
        clock.advance(30)
        screen.codeStep.resendLink.sendActions(for: .touchUpInside)
        waitForSend(2)
        screen.codeField.typeForTest("123456")
        source.answerSend(.error(nil))
        XCTAssertTrue(spin(until: { !self.toasts.isEmpty }))
        XCTAssertEqual(screen.codeField.code, "123456", "a failed resend keeps the code")
        XCTAssertTrue(source.checks.isEmpty)
        XCTAssertTrue(screen.codeStep.confirm.button.isEnabled)
        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        waitForCheck()
        XCTAssertEqual(source.checks.map(\.code), ["123456"])
    }

    func testAfterOkTheCodeStepStopsAndSignsInOnce() {
        showInAKeyWindow()
        toCodeStep()
        XCTAssertTrue(screen.codeField.isFirstResponder)
        screen.codeField.typeForTest("123456")
        waitForCheck()
        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.signedIn.count == 1 }))
        XCTAssertFalse(screen.codeField.isFirstResponder, "no focus and no keyboard after the sign-in")
        XCTAssertNil(clock.tick, "the countdown stands")
        XCTAssertFalse(screen.codeField.isEnabled)
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled)
        XCTAssertFalse(screen.codeStep.resendLink.isEnabled)

        screen.codeStep.confirm.button.sendActions(for: .touchUpInside)
        screen.codeField.typeForTest("1")
        screen.removeFromSuperview()
        window.addSubview(screen)
        settle()
        XCTAssertNil(clock.tick, "a show after the sign-in does not start the countdown again")
        XCTAssertFalse(screen.codeField.isFirstResponder)
        XCTAssertEqual(source.checks.count, 1)
        XCTAssertEqual(signedIn, ["+7 900 123-45-67"], "one sign-in")
    }

    // MARK: - The host's code

    func testACodeTheHostPutsInIsInputAndTheFieldsCallbacksStayTheHosts() {
        var changes: [String] = []
        var completions: [String] = []
        screen.codeField.onChange = { changes.append($0) }
        screen.codeField.onComplete = { completions.append($0) }
        screen.fillCode("123456")
        XCTAssertEqual(screen.codeField.code, "", "no code on the phone step")
        toCodeStep()

        screen.fillCode("Your code: 12-34")
        XCTAssertEqual(screen.codeField.code, "1234")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled)
        screen.fillCode("Code 654321, valid for 5 minutes")
        waitForCheck()
        XCTAssertEqual(source.checks.map(\.code), ["654321"], "a whole code goes to the check, as typed")
        XCTAssertEqual(changes, ["1234", "654321"], "the field's callbacks are the host's")
        XCTAssertEqual(completions, ["654321"])
        screen.fillCode("111111")
        XCTAssertEqual(screen.codeField.code, "654321", "nothing goes into a field under the check")

        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))
        XCTAssertTrue(screen.codeField.danger)
        screen.codeField.code = "222222"
        waitForCheck(2)
        XCTAssertEqual(source.checks.map(\.code), ["654321", "222222"], "the code the host sets on the field is input too")
        source.answerCheck(.wrongCode)
        XCTAssertTrue(spin(until: { !self.screen.isChecking }))
        XCTAssertTrue(screen.codeField.danger)
        screen.codeField.code = "22233"
        XCTAssertFalse(screen.codeField.danger, "as input, the host's code takes the error away")
        XCTAssertFalse(screen.codeStep.confirm.button.isEnabled, "Confirm follows the code the host set")
        screen.codeField.code = "222333"
        waitForCheck(3)
        source.answerCheck(.ok)
        XCTAssertTrue(spin(until: { self.signedIn.count == 1 }))
        screen.fillCode("333333")
        XCTAssertTrue(screen.goBack())
        screen.codeField.code = "444444"
        settle()
        XCTAssertEqual(source.checks.count, 3, "no check after ok or off the code step")
    }

    // MARK: - A screen that is not shown

    func testCreateAnAccountWaitsForTheSend() {
        var registers = 0
        screen.onRegister = { registers += 1 }
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        tapGetCode()
        waitForSend()
        XCTAssertFalse(screen.registerLink.isEnabled, "the answer would turn a login under the registration to the code step")
        XCTAssertLessThan(screen.registerLink.alpha, 1)
        screen.registerLink.sendActions(for: .touchUpInside)
        XCTAssertEqual(registers, 0)

        source.answerSend(.error(nil))
        XCTAssertTrue(spin(until: { !self.screen.isSending }))
        XCTAssertTrue(screen.registerLink.isEnabled)
        XCTAssertEqual(screen.registerLink.alpha, 1)
        screen.registerLink.sendActions(for: .touchUpInside)
        XCTAssertEqual(registers, 1)
    }

    func testTheCodeFieldTakesTheFocusOnlyOnAShownScreen() {
        showInAKeyWindow()
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        tapGetCode()
        waitForSend()
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        XCTAssertFalse(screen.codeField.isFirstResponder, "no keyboard over what covers the screen")

        transition.finish()
        XCTAssertTrue(screen.codeField.isFirstResponder, "the focus comes with the show")
    }

    // MARK: - Late answers

    func testASendAnswerAfterLeavingTheScreenIsDropped() {
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        tapGetCode()
        waitForSend()
        screen.removeFromSuperview()
        XCTAssertFalse(screen.isSending, "no loading on a screen that is gone")
        source.answerSend(.ok)
        settle()
        XCTAssertEqual(screen.step, .phone)
        window.addSubview(screen)
        settle()
        XCTAssertEqual(screen.step, .phone)
        XCTAssertTrue(screen.getCode.button.isEnabled)

        tapGetCode()
        waitForSend(2)
        screen.removeFromSuperview()
        source.answerSend(.error("late"))
        settle()
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(errors.isEmpty)
    }

    func testACheckAnswerAfterLeavingTheScreenIsDropped() {
        toCodeStep()
        screen.codeField.typeForTest("123456")
        waitForCheck()
        screen.removeFromSuperview()
        XCTAssertFalse(screen.isChecking)
        source.answerCheck(.ok)
        settle()
        XCTAssertTrue(signedIn.isEmpty)
        window.addSubview(screen)
        settle()
        XCTAssertTrue(signedIn.isEmpty)
        XCTAssertTrue(screen.codeStep.confirm.button.isEnabled, "the code can be confirmed again")
        XCTAssertNotNil(clock.tick, "the countdown goes on by the clock")
    }

    func testACheckAnswerAfterGoingBackIsDropped() {
        toCodeStep()
        screen.codeField.typeForTest("123456")
        waitForCheck()
        XCTAssertTrue(screen.goBack())
        source.answerCheck(.ok)
        settle()
        XCTAssertTrue(signedIn.isEmpty)
        XCTAssertEqual(screen.step, .phone)
    }

    // MARK: - Back

    func testBackFromTheCodeGoesToThePhoneKeepingIt() {
        var closed = 0
        toCodeStep()
        XCTAssertTrue(screen.title.showBack)
        screen.title.onBack?()
        XCTAssertEqual(screen.step, .phone)
        XCTAssertFalse(screen.phoneStep.isHidden)
        XCTAssertTrue(screen.codeStep.isHidden)
        XCTAssertEqual(screen.phoneField.text, "+7 900 123-45-67")
        XCTAssertNil(clock.tick)
        XCTAssertFalse(screen.title.showBack, "no arrow on the phone without a handler")
        XCTAssertFalse(screen.goBack(), "the phone is the first step")

        screen.onBack = { closed += 1 }
        XCTAssertTrue(screen.title.showBack)
        screen.title.onBack?()
        XCTAssertEqual(closed, 1)

        tapGetCode()
        waitForSend(2)
        source.answerSend(.ok)
        XCTAssertTrue(spin(until: { self.screen.step == .code }))
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Resend code in 30 s", "a new send counts anew")
        screen.title.onBack?()
        XCTAssertEqual(closed, 1, "the arrow of the code step is no close")
    }

    func testTheVoiceOverBackIsTheStepBack() {
        var closed = 0
        screen.onBack = { closed += 1 }
        toCodeStep()
        XCTAssertTrue(screen.accessibilityPerformEscape(), "VoiceOver asks the screen once its element under the focus does not take the escape")
        XCTAssertEqual(screen.step, .phone, "back to the phone, not out of the screen")
        XCTAssertFalse(screen.accessibilityPerformEscape(), "the phone is the first step: the host decides")
        XCTAssertEqual(closed, 0)
    }

    // MARK: - No source

    func testWithoutASourceTheButtonIsOffAndNothingBreaks() {
        screen.source = nil
        open()
        screen.phoneField.editForTest("+7 900 123-45-67")
        XCTAssertFalse(screen.getCode.button.isEnabled)
        tapGetCode()
        settle()
        XCTAssertFalse(screen.isSending)
        XCTAssertEqual(screen.step, .phone)
        screen.source = source
        XCTAssertTrue(screen.getCode.button.isEnabled)
    }

    // MARK: - Texts and layout

    func testTheDefaultTexts() {
        screen.onRegister = {}
        open()
        XCTAssertEqual(screen.title.text, "Log in")
        XCTAssertEqual(screen.phoneField.label, "Phone")
        XCTAssertEqual(screen.getCode.button.text, "Get code")
        XCTAssertEqual(screen.registerLink.text, "Create an account")
        XCTAssertEqual(PersonalizationLoginScreen.defaultResendTimerText(7), "Resend code in 7 s")
        XCTAssertEqual(PersonalizationLoginScreen.defaultCodeSentText("+7"), "We sent an SMS with a confirmation code to +7")
        XCTAssertEqual(screen.codeField.length, 6)
        XCTAssertNil(screen.noteText)
    }

    func testTheTextsAreTheHosts() {
        screen.onRegister = {}
        screen.titleText = "Вход"
        screen.phoneLabelText = "Телефон"
        screen.getCodeText = "Получить код"
        screen.registerText = "Зарегистрироваться"
        screen.confirmText = "Подтвердить"
        screen.resendText = "Отправить ещё раз"
        screen.resendTimerText = { "Повтор через \($0) с" }
        screen.codeSentText = { "Код отправлен на \($0)" }
        XCTAssertEqual(screen.title.text, "Вход")
        XCTAssertEqual(screen.phoneField.label, "Телефон")
        XCTAssertEqual(screen.getCode.button.text, "Получить код")
        XCTAssertEqual(screen.registerLink.text, "Зарегистрироваться")
        toCodeStep()
        XCTAssertEqual(text(screen.codeStep.messageLabel), "Код отправлен на +7 900 123-45-67")
        XCTAssertEqual(text(screen.codeStep.timerLabel), "Повтор через 30 с")
        XCTAssertEqual(screen.codeStep.confirm.button.text, "Подтвердить")
        clock.advance(30)
        XCTAssertEqual(screen.codeStep.resendLink.text, "Отправить ещё раз")

        screen.titleText = nil
        screen.confirmText = ""
        XCTAssertEqual(screen.title.text, "Log in")
        XCTAssertEqual(screen.codeStep.confirm.button.text, "Confirm")
    }

    func testThePhoneStepIsTheDesigns() {
        screen.onRegister = {}
        open()
        let field = KitTest.frame(screen.phoneField, in: screen)
        let button = KitTest.frame(screen.getCode, in: screen)
        let link = KitTest.frame(screen.registerLink, in: screen)
        XCTAssertEqual(field.minX, 16, accuracy: 0.5)
        XCTAssertEqual(field.width, 358, accuracy: 0.5)
        XCTAssertEqual(button.minY - field.maxY, 32, accuracy: 0.5)
        XCTAssertEqual(button.width, 358, accuracy: 0.5)
        XCTAssertEqual(button.height, 48, accuracy: 0.5)
        XCTAssertEqual(link.minY - button.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(link.midX, 195, accuracy: 0.5)
        XCTAssertEqual(screen.phoneField.textField.keyboardType, .phonePad)
        XCTAssertEqual(screen.phoneField.textField.textContentType, .telephoneNumber)
    }

    func testTheCodeStepIsTheDesigns() throws {
        toCodeStep()
        let step = KitTest.frame(screen.codeStep, in: screen)
        let icon = KitTest.frame(screen.codeStep.icon, in: screen)
        let message = KitTest.frame(screen.codeStep.messageLabel, in: screen)
        let field = KitTest.frame(screen.codeField, in: screen)
        let confirm = KitTest.frame(screen.codeStep.confirm, in: screen)
        let timer = KitTest.frame(screen.codeStep.timerLabel, in: screen)
        XCTAssertEqual(icon.size, CGSize(width: 80, height: 80))
        XCTAssertEqual(icon.midX, 195, accuracy: 0.5)
        XCTAssertEqual(icon.minY - step.minY, 16, accuracy: 0.5)
        XCTAssertEqual(message.minX, 16, accuracy: 0.5)
        XCTAssertEqual(message.width, 358, accuracy: 0.5)
        XCTAssertEqual(message.minY - icon.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(field.minY - message.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(confirm.minY - field.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(timer.minY - confirm.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(confirm.minX, 16, accuracy: 0.5)
        XCTAssertEqual(confirm.width, 358, accuracy: 0.5)
        XCTAssertEqual(timer.height, 28, accuracy: 0.5, "the row is as tall as the countdown, not as the hidden button")
        XCTAssertEqual(KitTest.frame(screen.codeStep, in: screen).maxY - timer.maxY, 16, accuracy: 0.5)
        clock.advance(30)
        window.layoutIfNeeded()
        let row = KitTest.frame(try XCTUnwrap(screen.codeStep.resendLink.superview), in: screen)
        let link = KitTest.frame(screen.codeStep.resendLink, in: screen)
        XCTAssertEqual(row.minY - confirm.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(row.height, 28, accuracy: 0.5, "the link's row is as tall as the countdown's")
        XCTAssertEqual(link.midY, row.midY, accuracy: 0.5)
        XCTAssertEqual(link.midX, 195, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(screen.codeStep, in: screen).maxY - row.maxY, 16, accuracy: 0.5)
        let linkText = try XCTUnwrap(KitTest.views(UILabel.self, in: screen.codeStep.resendLink).first?.attributedText)
        assertColor(linkText.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor, PersonalizationColor.brandPrimary, "the link is Brand")
        XCTAssertEqual(screen.codeStep.resendLink.accessibilityLabel, "Send the code again")
        XCTAssertTrue(screen.codeStep.resendLink.accessibilityTraits.contains(.button))
        XCTAssertEqual(screen.codeStep.icon.image, PersonalizationIcons.checkRosette)
        assertColor(screen.codeStep.icon.tintColor, PersonalizationColor.semanticSuccess, "the code step's rosette is Success")
        assertText(screen.codeStep.messageLabel, 18, 28, .regular, PersonalizationColor.textSecondary)
        assertText(screen.codeStep.timerLabel, 18, 28, .regular, PersonalizationColor.textHint)
    }

    func testTheResendLinkIsTheCountdownsTextInTheBrandOfTheTheme() throws {
        let theme = PersonalizationTheme.current
        defer { PersonalizationTheme.current = theme }
        PersonalizationTheme.current.colors.brandPrimary = .systemRed
        XCTAssertNotEqual(KitTest.hex(PersonalizationColor.brandPrimary, KitTest.light), KitTest.hex(PersonalizationColor.textLink, KitTest.light))
        toCodeStep()
        clock.advance(30)
        window.layoutIfNeeded()
        let link = try XCTUnwrap(KitTest.views(UILabel.self, in: screen.codeStep.resendLink).first)
        assertText(link, 18, 28, .regular, .systemRed)
        XCTAssertEqual(KitTest.frame(screen.codeStep.resendLink, in: screen).height, 28, accuracy: 0.5, "as tall as the countdown")
    }

    // MARK: - The keyboard

    private func keyboard(height: CGFloat) {
        let frame = CGRect(x: 0, y: 844 - height, width: 390, height: height)
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
            userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: frame)]
        )
    }

    func testTheKeyboardMovesTheBottomOfTheScroll() {
        open()
        keyboard(height: 336)
        let bottom = 336 - screen.body.safeAreaInsets.bottom
        XCTAssertEqual(screen.body.scroll.contentInset.bottom, bottom, accuracy: 0.5)
        XCTAssertEqual(screen.body.keyboardOverlap, 336, accuracy: 0.5)
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        XCTAssertEqual(screen.body.scroll.contentInset.bottom, 0)

        screen.isScrollEnabled = false
        keyboard(height: 336)
        XCTAssertEqual(screen.body.scroll.contentInset.bottom, 0, "a screen in the host's scroll leaves the keyboard to it")
        screen.isScrollEnabled = true
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    func testAFloatingOrEmptyKeyboardCoversNothing() {
        open()
        for frame in [CGRect.zero, CGRect(x: 95, y: 300, width: 200, height: 260)] {
            NotificationCenter.default.post(
                name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: frame)]
            )
            XCTAssertEqual(screen.body.keyboardOverlap, 0, "\(frame) covers nothing")
            XCTAssertEqual(screen.body.scroll.contentInset.bottom, 0, "\(frame)")
        }
        keyboard(height: 336)
        XCTAssertEqual(screen.body.keyboardOverlap, 336, accuracy: 0.5, "a docked keyboard still does")
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    func testAScreenOffTheWindowIgnoresTheKeyboard() {
        keyboard(height: 336)
        XCTAssertEqual(screen.body.scroll.contentInset.bottom, 0)
    }

    // MARK: - Popups v3

    func testTheScreenNameGoesOnEveryShow() {
        open()
        XCTAssertEqual(reported, ["login"])
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(reported, ["login", "login"])
        XCTAssertEqual(PersonalizationLoginScreen.defaultScreenName, "login")
    }

    func testAScreenNameOfTheHostOrNone() {
        screen.screenName = "sign-in"
        open()
        XCTAssertEqual(reported, ["sign-in"])
        screen.removeFromSuperview()
        screen.screenName = nil
        window.addSubview(screen)
        XCTAssertEqual(reported, ["sign-in"])
    }

    func testAShowInTheMiddleOfATransitionWaitsForItsEnd() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        XCTAssertTrue(reported.isEmpty)
        transition.finish()
        XCTAssertEqual(reported, ["login"])

        screen.removeFromSuperview()
        let swipe = FakeTransition()
        screen.shows.transition = { _ in swipe }
        window.addSubview(screen)
        swipe.cancel()
        XCTAssertEqual(reported, ["login"], "a back swipe let go is no show")
    }
}
