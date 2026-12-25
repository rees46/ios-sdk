import XCTest
@testable import REES46

/// A host's save the test drives: every call waits for the test's answer; the calls are recorded on
/// the main thread and answered from it. Nothing reaches a server.
final class ScriptedProfileSource: PersonalizationProfileSource, @unchecked Sendable {

    private(set) var saves: [PersonalizationProfileForm] = []
    private var waiting: [CheckedContinuation<PersonalizationProfileSaveResult, Never>] = []

    var savesWaiting: Int { waiting.count }

    func save(form: PersonalizationProfileForm) async -> PersonalizationProfileSaveResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                self.saves.append(form)
                self.waiting.append(continuation)
            }
        }
    }

    func answer(_ result: PersonalizationProfileSaveResult, file: StaticString = #filePath, line: UInt = #line) {
        guard !waiting.isEmpty else { return XCTFail("no save waits", file: file, line: line) }
        waiting.removeFirst().resume(returning: result)
    }

    /// The calls left waiting end: no task hangs after the test.
    func finish() {
        waiting.forEach { $0.resume(returning: .error(nil)) }
        waiting = []
    }
}

/// The personal info screen over a scripted save of the host: the host's data in the fields and the
/// phone as the host formats it, "Save" only with a change, the checks under the fields and an edit
/// that takes its own error away, the rosettes of the verified phone and e-mail while unchanged,
/// "Confirm e-mail" only with a handler and a valid unconfirmed e-mail, one save at a time with the
/// fields off, ok and error, the answer after leaving, new data during a save, the avatar's initials, the
/// keys Next and Done, the layout of the mock-up, the keyboard and the screen's code for popups v3.
final class PersonalizationProfileEditScreenTests: XCTestCase {

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var source: ScriptedProfileSource!
    private var screen: PersonalizationProfileEditScreen!
    private var reported: [String] = []
    private var toasts: [String] = []
    private var errors: [String?] = []
    private var saved: [PersonalizationProfileForm] = []

    /// The mock-up's customer.
    private let user = PersonalizationProfileForm(firstName: "User", lastName: "Name", phone: "71231234568", email: "username@mail.ru")

    override func setUp() {
        super.setUp()
        // The mock-up's screen; never shown unless a test shows it.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        sdk = FakeSDK(shopId: "profile-screen-tests")
        source = ScriptedProfileSource()
        reported = []
        toasts = []
        errors = []
        saved = []
        screen = PersonalizationProfileEditScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.onError = { [weak self] message in self?.errors.append(message) }
        screen.onSaved = { [weak self] form in self?.saved.append(form) }
        screen.formatPhone = { phone in
            let digits = phone.filter(\.isNumber)
            guard digits.count == 11 else { return phone }
            let d = Array(digits)
            return "+7 (\(String(d[1...3]))) \(String(d[4...6]))-\(String(d[7...8]))-\(String(d[9...10]))"
        }
        screen.source = source
    }

    override func tearDown() {
        source.finish()
        screen = nil
        source = nil
        sdk = nil
        window.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func open(_ profile: PersonalizationProfileForm? = nil, phoneVerified: Bool = true, emailVerified: Bool = false) {
        screen.profile = profile ?? user
        screen.phoneVerified = phoneVerified
        screen.emailVerified = emailVerified
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func tapSave() {
        screen.save.button.sendActions(for: .touchUpInside)
    }

    private func settle() {
        spin(until: { false }, seconds: 0.15)
        window.layoutIfNeeded()
    }

    private func waitForSave(_ count: Int = 1, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(spin(until: { self.source.saves.count >= count && self.source.savesWaiting > 0 }), "nothing was saved", file: file, line: line)
    }

    private func rosette(_ field: PersonalizationInputField) -> PersonalizationIconControl? {
        KitTest.visible(PersonalizationIconControl.self, in: field).first
    }

    private var confirmShown: Bool {
        !screen.confirmEmailButton.isHidden
    }

    // MARK: - The host's data

    func testTheHostsDataFillsTheFieldsAndSaveWaitsForAChange() {
        open()
        XCTAssertEqual(screen.firstNameField.text, "User")
        XCTAssertEqual(screen.lastNameField.text, "Name")
        XCTAssertEqual(screen.phoneField.text, "+7 (123) 123-45-68", "the phone as the host formats it")
        XCTAssertEqual(screen.emailField.text, "username@mail.ru")
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.save.button.isEnabled, "nothing changed")
        tapSave()
        settle()
        XCTAssertTrue(source.saves.isEmpty)

        screen.lastNameField.editForTest("Names")
        XCTAssertTrue(screen.hasChanges)
        XCTAssertTrue(screen.save.button.isEnabled)
        screen.lastNameField.editForTest(" Name ")
        XCTAssertFalse(screen.save.button.isEnabled, "back as it was, spaces aside")
        screen.phoneField.editForTest("71231234568")
        XCTAssertFalse(screen.save.button.isEnabled, "the host's phone as the host gave it is no change either")
        screen.phoneField.editForTest("+7 (123) 123-45-60")
        XCTAssertTrue(screen.save.button.isEnabled)
    }

    func testTheProfileIsKeptTrimmedAndEmptyByDefault() {
        XCTAssertEqual(screen.profile, PersonalizationProfileForm())
        XCTAssertEqual(screen.firstNameField.text, "")
        screen.profile = PersonalizationProfileForm(firstName: " Anna ", lastName: "", phone: " ", email: " anna@example.com")
        XCTAssertEqual(screen.profile, PersonalizationProfileForm(firstName: "Anna", lastName: "", phone: "", email: "anna@example.com"))
        XCTAssertEqual(screen.firstNameField.text, "Anna")
        XCTAssertEqual(screen.phoneField.text, "", "no phone is no phone, not a formatted nothing")
    }

    func testWithoutASourceSaveIsOff() {
        screen.source = nil
        open()
        screen.firstNameField.editForTest("Anna")
        XCTAssertFalse(screen.save.button.isEnabled)
        tapSave()
        XCTAssertFalse(screen.isSaving)
        XCTAssertFalse(screen.firstNameField.danger)
        screen.source = source
        XCTAssertTrue(screen.save.button.isEnabled)
    }

    func testANewProfileReplacesTheFieldsAndDropsTheEditsAndTheErrors() {
        open()
        screen.firstNameField.editForTest("")
        tapSave()
        XCTAssertTrue(screen.firstNameField.danger)
        screen.emailField.editForTest("anna@example.com")

        let next = PersonalizationProfileForm(firstName: "Oleg", lastName: "Petrov", phone: "79001234567", email: "")
        screen.profile = next
        XCTAssertFalse(screen.firstNameField.danger, "the errors go with the edits")
        XCTAssertEqual(screen.firstNameField.text, "Oleg")
        XCTAssertEqual(screen.lastNameField.text, "Petrov")
        XCTAssertEqual(screen.phoneField.text, "+7 (900) 123-45-67")
        XCTAssertEqual(screen.emailField.text, "")
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.save.button.isEnabled)
        XCTAssertEqual(screen.profile, next)
    }

    func testTheHostsDataDuringASaveIsTakenAtOnceAndTheAnswerStillComes() {
        open(phoneVerified: true, emailVerified: false)
        screen.firstNameField.editForTest("Anna")
        screen.emailField.editForTest("anna@example.com")
        tapSave()
        waitForSave()

        // The host has already updated its store, before its ok.
        let stored = PersonalizationProfileForm(firstName: "Anna", lastName: "Name", phone: "79001234567", email: "anna@example.com")
        screen.profile = stored
        screen.phoneVerified = false
        screen.emailVerified = true
        XCTAssertTrue(screen.isSaving, "the save goes on until its answer")
        XCTAssertTrue(screen.save.isLoading)
        XCTAssertFalse(screen.firstNameField.isEnabled, "the fields stay off")
        XCTAssertEqual(screen.phoneField.text, "+7 (900) 123-45-67", "the host's data at once")
        XCTAssertEqual(screen.profile, stored)
        XCTAssertNil(rosette(screen.phoneField), "the rosettes are the host's")
        XCTAssertNotNil(rosette(screen.emailField))
        tapSave()
        settle()
        XCTAssertEqual(source.saves.count, 1, "no second save")

        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        let sent = PersonalizationProfileForm(firstName: "Anna", lastName: "Name", phone: "71231234568", email: "anna@example.com")
        XCTAssertEqual(toasts, ["Changes saved"], "the answer is not lost")
        XCTAssertEqual(saved, [sent], "onSaved has the sent form")
        XCTAssertEqual(screen.profile, stored, "the start stays the host's, not the sent form")
        XCTAssertFalse(screen.phoneVerified)
        XCTAssertTrue(screen.emailVerified, "the host's flags, not the sent form's")
        XCTAssertNil(rosette(screen.phoneField))
        XCTAssertNotNil(rosette(screen.emailField))
        XCTAssertFalse(screen.hasChanges)
        XCTAssertTrue(screen.firstNameField.isEnabled)

        screen.lastNameField.editForTest("Smith")
        tapSave()
        waitForSave(2)
        screen.emailVerified = false
        source.answer(.error("The server is tired"))
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertEqual(toasts.last, "The server is tired")
        XCTAssertEqual(errors, ["The server is tired"])
        XCTAssertFalse(screen.emailVerified)
    }

    func testAMarkTheHostSetsDuringASaveLeavesTheSavedFormAsTheStart() {
        // The review's case: the phone changed, the host marks it during the save.
        open(phoneVerified: true)
        screen.phoneField.editForTest("79990001122")
        tapSave()
        waitForSave()
        screen.phoneVerified = false
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertEqual(toasts, ["Changes saved"])
        XCTAssertEqual(screen.profile, source.saves.first, "the saved form is the start")
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.save.isActive, "Save is off after Changes saved")
        XCTAssertFalse(screen.phoneVerified, "the host's mark")
        settle()
        XCTAssertEqual(source.saves.count, 1)

        // The same value set again counts: the host confirmed the new phone, the screen keeps its mark.
        screen.phoneField.editForTest("79990003344")
        screen.phoneVerified = true
        tapSave()
        waitForSave(2)
        screen.phoneVerified = true
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertEqual(screen.profile, source.saves.last)
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.save.isActive)
        XCTAssertTrue(screen.phoneVerified, "the host's mark wins over the screen's own")
        XCTAssertNotNil(rosette(screen.phoneField), "the new phone is verified")

        // The e-mail's mark during a save: the same.
        screen.emailField.editForTest("anna@example.com")
        tapSave()
        waitForSave(3)
        screen.emailVerified = true
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertEqual(screen.profile.email, "anna@example.com")
        XCTAssertFalse(screen.hasChanges)
        XCTAssertTrue(screen.emailVerified)
        XCTAssertNotNil(rosette(screen.emailField))
    }

    func testAMarkIsOnlyAMarkTheEditsAndTheErrorsStay() {
        screen.validatePhone = { $0.filter(\.isNumber).count < 10 ? "Enter a valid phone number" : nil }
        open(phoneVerified: true, emailVerified: false)
        screen.firstNameField.editForTest("")
        tapSave()
        XCTAssertEqual(screen.firstNameField.message, "Enter your name")
        screen.lastNameField.editForTest("Smith")

        screen.emailVerified = true
        XCTAssertEqual(screen.lastNameField.text, "Smith", "the edit stays")
        XCTAssertEqual(screen.firstNameField.text, "")
        XCTAssertTrue(screen.hasChanges)
        XCTAssertTrue(screen.save.isActive, "Save is on")
        XCTAssertNotNil(rosette(screen.emailField), "the e-mail has the rosette")
        XCTAssertEqual(screen.firstNameField.message, "Enter your name", "the error shown stays")
        XCTAssertTrue(screen.firstNameField.danger)
        XCTAssertEqual(screen.profile, user, "the start stays")

        screen.phoneVerified = false
        XCTAssertNil(rosette(screen.phoneField))
        XCTAssertEqual(screen.lastNameField.text, "Smith")
        XCTAssertEqual(screen.firstNameField.message, "Enter your name")
        XCTAssertTrue(screen.save.isActive)
    }

    func testAFormatSetAfterTheProfileShowsAnUntouchedPhoneAnew() {
        screen.formatPhone = nil
        open()
        XCTAssertEqual(screen.phoneField.text, "71231234568")
        screen.formatPhone = { "+\($0)" }
        XCTAssertEqual(screen.phoneField.text, "+71231234568", "the untouched phone takes the new look")
        XCTAssertFalse(screen.hasChanges)
        screen.phoneField.editForTest("+7 999")
        screen.formatPhone = nil
        XCTAssertEqual(screen.phoneField.text, "+7 999", "the customer's own phone stays")
    }

    // MARK: - The checks

    func testTheErrorsAreUnderTheFieldsAndAnEditTakesItsOwnAway() {
        screen.validatePhone = { $0.filter(\.isNumber).count < 10 ? "Enter a valid phone number" : nil }
        open()
        screen.firstNameField.editForTest("  ")
        screen.phoneField.editForTest("12345")
        screen.emailField.editForTest("anna@")
        tapSave()
        XCTAssertEqual(screen.firstNameField.message, "Enter your name")
        XCTAssertTrue(screen.firstNameField.danger)
        XCTAssertEqual(screen.phoneField.message, "Enter a valid phone number")
        XCTAssertEqual(screen.emailField.message, "Enter a valid e-mail")
        XCTAssertFalse(screen.lastNameField.danger)
        settle()
        XCTAssertTrue(source.saves.isEmpty, "with errors nothing goes")

        screen.firstNameField.editForTest("Anna")
        XCTAssertFalse(screen.firstNameField.danger)
        XCTAssertNil(screen.firstNameField.message)
        XCTAssertTrue(screen.phoneField.danger, "an edit takes only its own field's error away")
        XCTAssertTrue(screen.emailField.danger)

        screen.lastNameField.editForTest("")
        screen.phoneField.editForTest("")
        screen.emailField.editForTest("")
        tapSave()
        XCTAssertFalse(screen.phoneField.danger, "a profile may have no phone")
        XCTAssertFalse(screen.emailField.danger, "and no e-mail")
        XCTAssertFalse(screen.lastNameField.danger, "and no last name")
        waitForSave()
        XCTAssertEqual(source.saves, [PersonalizationProfileForm(firstName: "Anna")])
    }

    func testTheHostsTextsOfTheChecks() {
        screen.emptyFirstNameText = "Введите имя"
        screen.invalidEmailText = "Неверная почта"
        open()
        screen.firstNameField.editForTest("")
        screen.emailField.editForTest("x")
        tapSave()
        XCTAssertEqual(screen.firstNameField.message, "Введите имя")
        XCTAssertEqual(screen.emailField.message, "Неверная почта")
    }

    // MARK: - The rosettes and Confirm e-mail

    func testTheRosettesStandWhileTheVerifiedValuesAreUnchanged() throws {
        open(phoneVerified: true, emailVerified: false)
        let phone = try XCTUnwrap(rosette(screen.phoneField), "the verified phone")
        XCTAssertEqual(phone.icon, PersonalizationIcons.checkRosetteFill, "the filled rosette of the mock-up")
        assertColor(phone.tintColor, PersonalizationColor.semanticSuccess)
        XCTAssertEqual(phone.accessibilityLabel, "Verified")
        XCTAssertNil(rosette(screen.emailField), "the e-mail is not verified")

        screen.phoneField.editForTest("+7 (123) 123-45-60")
        XCTAssertNil(rosette(screen.phoneField), "a changed phone is not verified")
        screen.phoneField.editForTest("+7 (123) 123-45-68")
        XCTAssertNotNil(rosette(screen.phoneField), "back as it was")

        screen.emailVerified = true
        XCTAssertNotNil(rosette(screen.emailField))
        screen.emailField.editForTest("other@mail.ru")
        XCTAssertNil(rosette(screen.emailField))
        screen.phoneVerified = false
        screen.phoneField.editForTest("+7 (123) 123-45-68")
        XCTAssertNil(rosette(screen.phoneField), "the host's flag")

        screen.profile = PersonalizationProfileForm(firstName: "Anna")
        screen.phoneVerified = true
        screen.emailVerified = true
        XCTAssertNil(rosette(screen.phoneField), "no phone, nothing verified")
        XCTAssertNil(rosette(screen.emailField))
    }

    func testConfirmEmailOnlyWithAHandlerAndAValidUnconfirmedEmail() {
        open(emailVerified: false)
        XCTAssertFalse(confirmShown, "no handler, no button")
        var confirmed: [String] = []
        screen.onConfirmEmail = { confirmed.append($0) }
        XCTAssertTrue(confirmShown)
        XCTAssertEqual(screen.confirmEmailButton.text, "Confirm e-mail")
        screen.confirmEmailButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(confirmed, ["username@mail.ru"])

        screen.emailField.editForTest(" anna@example.com ")
        screen.confirmEmailButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(confirmed.last, "anna@example.com", "the e-mail in the field, trimmed")
        screen.emailField.editForTest("anna@")
        XCTAssertFalse(confirmShown, "an invalid e-mail")
        screen.emailField.editForTest("")
        XCTAssertFalse(confirmShown, "no e-mail")

        screen.emailField.editForTest("username@mail.ru")
        screen.emailVerified = true
        XCTAssertFalse(confirmShown, "the e-mail is verified")
        screen.emailField.editForTest("anna@example.com")
        XCTAssertTrue(confirmShown, "a changed e-mail is not")
        screen.onConfirmEmail = nil
        XCTAssertFalse(confirmShown)
    }

    // MARK: - Saving

    func testSaveSendsTheFormOnceWithTheFieldsOff() {
        var confirmed = 0
        screen.onConfirmEmail = { _ in confirmed += 1 }
        open()
        screen.firstNameField.editForTest(" Anna ")
        screen.lastNameField.editForTest(" Lee ")
        screen.emailField.editForTest(" anna@example.com ")
        tapSave()
        XCTAssertTrue(screen.isSaving)
        XCTAssertTrue(screen.save.isLoading)
        XCTAssertFalse(screen.save.button.isEnabled)
        for field in [screen.firstNameField, screen.lastNameField, screen.phoneField, screen.emailField] {
            XCTAssertFalse(field.isEnabled)
        }
        XCTAssertFalse(screen.confirmEmailButton.isEnabled)
        screen.confirmEmailButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(confirmed, 0, "no confirmation while saving")
        tapSave()
        screen.saveForm()
        waitForSave()
        settle()
        XCTAssertEqual(
            source.saves,
            [PersonalizationProfileForm(firstName: "Anna", lastName: "Lee", phone: "71231234568", email: "anna@example.com")],
            "one save, trimmed; the untouched phone as the host gave it, not as it is shown"
        )
    }

    func testOkMakesTheSavedTheProfileWithAToastAndKeepsTheFlagsOfTheUnchanged() {
        open(phoneVerified: true, emailVerified: true)
        screen.firstNameField.editForTest("Anna")
        screen.emailField.editForTest("anna@example.com")
        tapSave()
        waitForSave()
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        let form = PersonalizationProfileForm(firstName: "Anna", lastName: "Name", phone: "71231234568", email: "anna@example.com")
        XCTAssertEqual(toasts, ["Changes saved"])
        XCTAssertEqual(saved, [form])
        XCTAssertTrue(errors.isEmpty)
        XCTAssertEqual(screen.profile, form, "the saved is the new start")
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.save.button.isEnabled)
        XCTAssertTrue(screen.firstNameField.isEnabled)
        XCTAssertEqual(screen.emailField.text, "anna@example.com")
        XCTAssertTrue(screen.phoneVerified, "the phone was not changed")
        XCTAssertNotNil(rosette(screen.phoneField))
        XCTAssertFalse(screen.emailVerified, "the changed e-mail is no longer verified")
        XCTAssertNil(rosette(screen.emailField))

        screen.phoneField.editForTest("8 900 111-22-33")
        tapSave()
        waitForSave(2)
        source.answer(.ok)
        XCTAssertTrue(spin(until: { self.saved.count == 2 }))
        XCTAssertEqual(saved.last?.phone, "8 900 111-22-33", "a changed phone as typed")
        XCTAssertFalse(screen.phoneVerified)
        XCTAssertEqual(screen.phoneField.text, "8 900 111-22-33", "the field stays as typed")
        XCTAssertFalse(screen.hasChanges)
    }

    func testAnErrorIsAToastAndTheFieldsStayAsTyped() {
        open()
        screen.firstNameField.editForTest("Anna")
        tapSave()
        waitForSave()
        source.answer(.error("The server is tired"))
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertEqual(toasts, ["The server is tired"])
        XCTAssertEqual(errors, ["The server is tired"])
        XCTAssertTrue(saved.isEmpty)
        XCTAssertEqual(screen.firstNameField.text, "Anna")
        XCTAssertEqual(screen.profile, user, "nothing became the start")
        XCTAssertTrue(screen.save.button.isEnabled, "save again")
        XCTAssertTrue(screen.firstNameField.isEnabled)

        tapSave()
        waitForSave(2)
        source.answer(.error(nil))
        XCTAssertTrue(spin(until: { self.toasts.count == 2 }))
        XCTAssertEqual(toasts.last, "Could not save the changes. Try again.")
        XCTAssertEqual(errors.last, .some(nil))
        screen.errorText = "Не сохранилось"
        tapSave()
        waitForSave(3)
        source.answer(.error(""))
        XCTAssertTrue(spin(until: { self.toasts.count == 3 }))
        XCTAssertEqual(toasts.last, "Не сохранилось", "an empty message is the screen's text")
    }

    func testAnAnswerAfterLeavingTheScreenIsDropped() {
        open()
        screen.firstNameField.editForTest("Anna")
        tapSave()
        waitForSave()
        screen.removeFromSuperview()
        XCTAssertFalse(screen.isSaving)
        source.answer(.ok)
        settle()
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(saved.isEmpty)
        XCTAssertEqual(screen.profile, user)

        window.addSubview(screen)
        XCTAssertEqual(screen.firstNameField.text, "Anna", "the edits wait for the customer")
        tapSave()
        waitForSave(2)
        source.answer(.ok)
        XCTAssertTrue(spin(until: { self.saved.count == 1 }))
    }

    /// The keyboard writes into the first name when the focus leaves it, as an autocorrection does.
    private final class Autocorrection: NSObject {
        let field: UITextField
        let text: String
        init(_ field: UITextField, _ text: String) {
            self.field = field
            self.text = text
            super.init()
            field.addTarget(self, action: #selector(left), for: .editingDidEnd)
        }
        @objc private func left() {
            field.text = text
            field.sendActions(for: .editingChanged)
        }
    }

    private func showKeyed(height: CGFloat = 874) {
        let root = UIViewController()
        window.frame = CGRect(x: 0, y: 0, width: 402, height: height)
        window.rootViewController = root
        window.makeKeyAndVisible()
        screen.frame = window.bounds
        screen.profile = user
        screen.phoneVerified = true
        screen.attach(sdk)
        root.view.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func postKeyboard(top: CGFloat, height: CGFloat = 336) {
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
            userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: CGRect(x: 0, y: top, width: 402, height: height))]
        )
    }

    func testDuringASaveTheFieldsTakeNoEditsNotEvenTheKeyboardsAfterTheTap() {
        showKeyed()
        XCTAssertEqual(screen.firstNameField.textField.autocorrectionType, .no, "no autocorrection of a name")
        XCTAssertEqual(screen.lastNameField.textField.autocorrectionType, .no)
        XCTAssertTrue(screen.firstNameField.textField.becomeFirstResponder())
        screen.firstNameField.editForTest("Anna")
        let autocorrection = Autocorrection(screen.firstNameField.textField, "Annual")
        tapSave()
        waitForSave()
        XCTAssertEqual(source.saves, [PersonalizationProfileForm(firstName: "Anna", lastName: "Name", phone: "71231234568", email: "username@mail.ru")])
        XCTAssertEqual(screen.firstNameField.text, "Anna", "what the keyboard wrote on leaving is not taken")
        screen.lastNameField.editForTest("Smith")
        XCTAssertEqual(screen.lastNameField.text, "Name", "no edit during the save")
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertFalse(screen.hasChanges, "the fields are what was saved")
        withExtendedLifetime(autocorrection) {}
        screen.lastNameField.editForTest("Smith")
        XCTAssertEqual(screen.lastNameField.text, "Smith", "after the answer the fields take edits again")
    }

    func testTheHandlersAreTheHostsAtTheAnswer() {
        open()
        screen.firstNameField.editForTest("Anna")
        tapSave()
        waitForSave()
        var late: [PersonalizationProfileForm] = []
        screen.onSaved = { late.append($0) }
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !late.isEmpty }))
        XCTAssertTrue(saved.isEmpty, "not the handler of the tap")

        screen.firstNameField.editForTest("Olga")
        tapSave()
        waitForSave(2)
        var lateErrors: [String?] = []
        screen.onError = { lateErrors.append($0) }
        source.answer(.error("no"))
        XCTAssertTrue(spin(until: { !lateErrors.isEmpty }))
        XCTAssertTrue(errors.isEmpty)
    }

    func testSaveWithErrorsFocusesTheFirstOneAndScrollsToIt() {
        showKeyed(height: 400)
        screen.lastNameField.editForTest("Smith")
        screen.emailField.editForTest("anna@")
        screen.scroll.setContentOffset(CGPoint(x: 0, y: screen.scroll.contentSize.height - screen.scroll.bounds.height + screen.scroll.adjustedContentInset.bottom), animated: false)
        screen.firstNameField.editForTest("")
        tapSave()
        XCTAssertTrue(screen.firstNameField.textField.isFirstResponder, "the first field with an error")
        XCTAssertFalse(screen.emailField.textField.isFirstResponder)
        XCTAssertTrue(spin(until: {
            let field = KitTest.frame(self.screen.firstNameField, in: self.screen.scroll)
            let visible = self.screen.scroll.bounds.inset(by: self.screen.scroll.adjustedContentInset)
            return visible.contains(field)
        }, seconds: 2), "the first name scrolled into sight")
        XCTAssertTrue(source.saves.isEmpty)
        screen.firstNameField.textField.resignFirstResponder()
    }

    func testWithTheKeyboardTheErrorAndConfirmEmailStayOverThePanel() {
        screen.onConfirmEmail = { _ in }
        showKeyed(height: 667)
        let panel = { KitTest.frame(self.screen.panel, in: self.window) }
        let email = { KitTest.frame(self.screen.emailField, in: self.window) }
        let confirm = { KitTest.frame(self.screen.confirmEmailButton, in: self.window) }

        XCTAssertTrue(screen.emailField.textField.becomeFirstResponder())
        screen.emailField.editForTest("anna@")
        // The simulator's own keyboard notes come first; then the test's keyboard.
        spin(until: { false }, seconds: 0.5)
        postKeyboard(top: 667 - 336)
        XCTAssertTrue(spin(until: { email().maxY <= panel().minY + 0.5 }, seconds: 2))
        tapSave()
        XCTAssertTrue(screen.emailField.danger)
        XCTAssertTrue(
            spin(until: { email().maxY <= panel().minY + 0.5 }, seconds: 2),
            "the error under the e-mail over the panel: the field to \(email().maxY), the panel from \(panel().minY)"
        )

        screen.emailField.editForTest("anna@example.com")
        XCTAssertTrue(confirmShown)
        XCTAssertTrue(
            spin(until: { confirm().maxY <= panel().minY + 0.5 && email().minY >= self.screen.safeAreaInsets.top - 0.5 }, seconds: 2),
            "Confirm e-mail over the panel: the button to \(confirm().maxY), the panel from \(panel().minY)"
        )
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        screen.emailField.textField.resignFirstResponder()
    }

    func testNextToAFieldWithAnErrorShowsTheErrorInFull() {
        showKeyed(height: 667)
        let panel = { KitTest.frame(self.screen.panel, in: self.window) }
        let email = { KitTest.frame(self.screen.emailField, in: self.window) }
        screen.firstNameField.editForTest("")
        screen.emailField.editForTest("anna@")
        tapSave()
        XCTAssertTrue(screen.firstNameField.textField.isFirstResponder)
        XCTAssertTrue(screen.emailField.danger)
        spin(until: { false }, seconds: 0.5)
        postKeyboard(top: 667 - 336)
        screen.firstNameField.textField.sendActions(for: .editingDidEndOnExit)
        screen.lastNameField.textField.sendActions(for: .editingDidEndOnExit)
        screen.phoneField.textField.sendActions(for: .editingDidEndOnExit)
        XCTAssertTrue(screen.emailField.textField.isFirstResponder, "Next brought the focus to the e-mail")
        XCTAssertTrue(
            spin(until: { email().maxY <= panel().minY + 0.5 }, seconds: 2),
            "the e-mail with its error over the panel: the field to \(email().maxY), the panel from \(panel().minY)"
        )
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        screen.emailField.textField.resignFirstResponder()
    }

    func testATapOnTheRosetteFocusesItsField() throws {
        showKeyed()
        let phone = try XCTUnwrap(rosette(screen.phoneField))
        phone.sendActions(for: .touchUpInside)
        XCTAssertTrue(screen.phoneField.textField.isFirstResponder)
        XCTAssertFalse(screen.hasChanges)
        screen.phoneField.textField.resignFirstResponder()
    }

    func testAFormatChangedDuringASaveLeavesTheUntouchedPhoneUntouched() throws {
        open()
        screen.firstNameField.editForTest("Anna")
        tapSave()
        waitForSave()
        screen.formatPhone = { "+\($0)" }
        screen.phoneField.textField.sendActions(for: .editingChanged)
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))
        XCTAssertEqual(screen.phoneField.text, "+71231234568", "the untouched phone in the new look")
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.save.button.isEnabled)
        XCTAssertNotNil(rosette(screen.phoneField), "the rosette in place")
        screen.lastNameField.editForTest("Lee")
        tapSave()
        waitForSave(2)
        XCTAssertEqual(source.saves.last?.phone, "71231234568", "the host's raw phone in the next save")
    }

    func testValidatePhoneGetsThePhoneThatGoesToSave() {
        var checked: [String] = []
        screen.validatePhone = { checked.append($0); return nil }
        open()
        XCTAssertEqual(screen.phoneField.text, "+7 (123) 123-45-68")
        screen.firstNameField.editForTest("Anna")
        tapSave()
        waitForSave()
        XCTAssertEqual(checked, ["71231234568"], "the host's phone, not the formatted text")
        XCTAssertEqual(source.saves.last?.phone, "71231234568")
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.screen.isSaving }))

        screen.phoneField.editForTest("8 900 111-22-33")
        tapSave()
        waitForSave(2)
        XCTAssertEqual(checked.last, "8 900 111-22-33", "a changed phone as typed")
        XCTAssertEqual(source.saves.last?.phone, "8 900 111-22-33")
    }

    // MARK: - The avatar

    func testTheAvatarHasTheInitialsOfTheFirstAndTheLastNameAsTyped() {
        open()
        XCTAssertEqual(screen.avatar.initials, "UN")
        XCTAssertEqual(screen.avatar.size, .lg)
        screen.lastNameField.editForTest("")
        XCTAssertEqual(screen.avatar.initials, "U")
        screen.firstNameField.editForTest("anna maria")
        screen.lastNameField.editForTest("lee")
        XCTAssertEqual(screen.avatar.initials, "AM", "the account card's rule: two first words with letters")
        screen.firstNameField.editForTest("")
        XCTAssertEqual(screen.avatar.initials, "L")
    }

    // MARK: - Keys and texts

    func testNextGoesFromTheFirstNameToTheEmailAndDoneOnlyHidesTheKeyboard() {
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        open()
        screen.firstNameField.editForTest("Anna")
        let fields = [screen.firstNameField, screen.lastNameField, screen.phoneField, screen.emailField]
        XCTAssertEqual(fields.map(\.textField.returnKeyType), [.next, .next, .next, .done])
        XCTAssertEqual(fields.map(\.textField.textContentType), [.givenName, .familyName, .telephoneNumber, .emailAddress])
        XCTAssertEqual(screen.phoneField.textField.keyboardType, .phonePad)
        XCTAssertEqual(screen.emailField.textField.keyboardType, .emailAddress)
        XCTAssertEqual(screen.emailField.textField.autocapitalizationType, UITextAutocapitalizationType.none)
        XCTAssertEqual(screen.firstNameField.textField.autocapitalizationType, .words)

        XCTAssertTrue(screen.firstNameField.textField.becomeFirstResponder())
        for (from, to) in zip(fields, fields.dropFirst()) {
            from.textField.sendActions(for: .editingDidEndOnExit)
            XCTAssertTrue(to.textField.isFirstResponder, "Next of \(from.label ?? "") goes to \(to.label ?? "")")
        }
        screen.emailField.textField.sendActions(for: .editingDidEndOnExit)
        XCTAssertFalse(screen.emailField.textField.isFirstResponder, "Done of the e-mail hides the keyboard")
        settle()
        XCTAssertTrue(source.saves.isEmpty, "Done saves nothing")
    }

    func testTheDefaultTexts() {
        open()
        XCTAssertEqual(screen.title.text, "Personal info")
        XCTAssertEqual(
            [screen.firstNameField.label, screen.lastNameField.label, screen.phoneField.label, screen.emailField.label],
            ["First name", "Last name", "Phone", "E-mail"]
        )
        XCTAssertEqual(screen.save.button.accessibilityLabel, "Save")
        XCTAssertEqual(screen.confirmEmailButton.text, "Confirm e-mail")
    }

    func testTheTextsAreTheHosts() {
        screen.titleText = "Персональные данные"
        screen.firstNameLabelText = "Имя"
        screen.lastNameLabelText = "Фамилия"
        screen.phoneLabelText = "Телефон"
        screen.emailLabelText = "Email"
        screen.confirmEmailText = "Подтвердить email"
        screen.saveText = "Сохранить"
        screen.savedText = "Сохранено"
        screen.verifiedLabel = "Подтверждён"
        open()
        XCTAssertEqual(screen.title.text, "Персональные данные")
        XCTAssertEqual(
            [screen.firstNameField.label, screen.lastNameField.label, screen.phoneField.label, screen.emailField.label],
            ["Имя", "Фамилия", "Телефон", "Email"]
        )
        XCTAssertEqual(screen.confirmEmailButton.text, "Подтвердить email")
        XCTAssertEqual(screen.save.button.accessibilityLabel, "Сохранить")
        XCTAssertEqual(rosette(screen.phoneField)?.accessibilityLabel, "Подтверждён")
        screen.firstNameField.editForTest("Anna")
        tapSave()
        waitForSave()
        source.answer(.ok)
        XCTAssertTrue(spin(until: { !self.toasts.isEmpty }))
        XCTAssertEqual(toasts, ["Сохранено"])
        screen.titleText = ""
        XCTAssertEqual(screen.title.text, "Personal info")
    }

    func testTheBackArrowIsTheHostsAndOnlyWithAHandler() {
        open()
        XCTAssertFalse(screen.title.showBack)
        var backs = 0
        screen.onBack = { backs += 1 }
        XCTAssertTrue(screen.title.showBack)
        screen.title.onBack?()
        XCTAssertEqual(backs, 1)
        screen.firstNameField.editForTest("Anna")
        screen.title.onBack?()
        XCTAssertEqual(backs, 2, "no question about the changes")
    }

    // MARK: - Layout

    func testTheLayoutIsTheMockUps() throws {
        screen.onBack = {}
        screen.onConfirmEmail = { _ in }
        open()
        let frame = { (view: UIView) in KitTest.frame(view, in: self.screen) }
        let title = frame(screen.title)
        let avatar = frame(screen.avatar)
        let fields = [screen.firstNameField, screen.lastNameField, screen.phoneField, screen.emailField].map(frame)
        let confirm = frame(screen.confirmEmailButton)
        let panel = frame(screen.panel)
        let save = frame(screen.save)

        XCTAssertEqual(title.height, 40, accuracy: 0.5)
        XCTAssertEqual(title.minX, 16, accuracy: 0.5)
        XCTAssertEqual(avatar.size, CGSize(width: 80, height: 80))
        XCTAssertEqual(avatar.midX, 201, accuracy: 0.5, "the avatar in the middle")
        XCTAssertEqual(avatar.minY - title.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(fields[0].minY - avatar.maxY, 16, accuracy: 0.5)
        for (above, below) in zip(fields, fields.dropFirst()) {
            XCTAssertEqual(below.minY - above.maxY, 16, accuracy: 0.5)
        }
        for field in fields {
            XCTAssertEqual(field.height, 68, accuracy: 0.5, "a field with its label")
            XCTAssertEqual(field.minX, 16, accuracy: 0.5)
            XCTAssertEqual(field.width, 370, accuracy: 0.5)
        }
        XCTAssertEqual(confirm.minY - fields[3].maxY, 16, accuracy: 0.5)
        XCTAssertEqual(confirm.height, 40, accuracy: 0.5)
        XCTAssertEqual(confirm.width, 370, accuracy: 0.5)
        XCTAssertEqual(confirm.minX, 16, accuracy: 0.5)

        XCTAssertEqual(save.height, 48, accuracy: 0.5)
        XCTAssertEqual(save.minX, 16, accuracy: 0.5)
        XCTAssertEqual(save.width, 370, accuracy: 0.5)
        XCTAssertEqual(save.minY - panel.minY, 16, accuracy: 0.5)
        XCTAssertEqual(874 - screen.safeAreaInsets.bottom - save.maxY, 16, accuracy: 0.5, "above the safe area")
        XCTAssertEqual(panel.maxY, 874, accuracy: 0.5, "the panel's fill goes to the edge")
        XCTAssertEqual(frame(screen.scroll).maxY, panel.minY, accuracy: 0.5, "the content ends over the panel")
        let confirmInContent = KitTest.frame(screen.confirmEmailButton, in: screen.scroll)
        XCTAssertEqual(screen.scroll.contentSize.height - confirmInContent.maxY, 16, accuracy: 0.5, "16 under the last block")

        let phone = try XCTUnwrap(rosette(screen.phoneField))
        XCTAssertEqual(KitTest.frame(phone, in: screen).size, CGSize(width: 24, height: 24))
        XCTAssertEqual(fields[2].maxX - KitTest.frame(phone, in: screen).maxX, 12, accuracy: 0.5)
    }

    func testWithoutTheConfirmationTheNextBlockMovesUp() {
        open()
        XCTAssertFalse(confirmShown)
        let email = KitTest.frame(screen.emailField, in: screen.scroll)
        XCTAssertEqual(screen.scroll.contentSize.height - email.maxY, 16, accuracy: 0.5)
    }

    func testANestedScreenIsAsHighAsItsContentAndThePanel() {
        screen.isScrollEnabled = false
        screen.profile = user
        let size = KitTest.fit(screen, width: 402)
        // The title 40, 16, the avatar 80, four fields of 68 with 16 between and around, the panel 80.
        let fields: CGFloat = 4 * 68 + 3 * 16
        let expected: CGFloat = 40 + 16 + 80 + 16 + fields + 16 + 80
        XCTAssertEqual(size.height, expected, accuracy: 0.5)
        XCTAssertFalse(screen.scroll.isScrollEnabled)
        XCTAssertEqual(KitTest.frame(screen.save, in: screen).maxY, size.height - 16, accuracy: 0.5)
    }

    // MARK: - The keyboard

    func testTheKeyboardKeepsTheFieldAndSaveInSight() {
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        screen.profile = user
        screen.attach(sdk)
        root.view.addSubview(screen)
        window.layoutIfNeeded()

        XCTAssertTrue(screen.emailField.textField.becomeFirstResponder())
        let keyboardTop: CGFloat = 874 - 336
        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
            userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: CGRect(x: 0, y: keyboardTop, width: 402, height: 336))]
        )
        let save = { KitTest.frame(self.screen.save, in: self.window) }
        let email = { KitTest.frame(self.screen.emailField, in: self.window) }
        let panel = { KitTest.frame(self.screen.panel, in: self.window) }
        XCTAssertEqual(save().maxY, keyboardTop - 16, accuracy: 0.5, "Save over the keyboard")
        XCTAssertTrue(
            spin(until: { email().maxY <= panel().minY - 16 + 0.5 && email().minY >= self.screen.safeAreaInsets.top - 0.5 }, seconds: 2),
            "the e-mail at \(email()), the panel from \(panel().minY)"
        )
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        window.layoutIfNeeded()
        XCTAssertEqual(save().maxY, 874 - screen.safeAreaInsets.bottom - 16, accuracy: 0.5, "back over the safe area")
        screen.emailField.textField.resignFirstResponder()
    }

    func testAFloatingOrEmptyKeyboardMovesNothing() {
        showKeyed()
        let save = { KitTest.frame(self.screen.save, in: self.window) }
        let bottom = save().maxY
        XCTAssertTrue(screen.emailField.textField.becomeFirstResponder())
        spin(until: { false }, seconds: 0.5)
        for frame in [CGRect.zero, CGRect(x: 100, y: 300, width: 200, height: 300)] {
            NotificationCenter.default.post(
                name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: frame)]
            )
            window.layoutIfNeeded()
            XCTAssertEqual(screen.keyboardOverlap, 0, "\(frame) covers nothing")
            XCTAssertEqual(save().maxY, bottom, accuracy: 0.5, "Save stays at the bottom with \(frame)")
            XCTAssertTrue(screen.isPanelPinned)
        }
        postKeyboard(top: 874 - 336)
        window.layoutIfNeeded()
        XCTAssertEqual(save().maxY, 874 - 336 - 16, accuracy: 0.5, "a docked keyboard still lifts Save")
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        screen.emailField.textField.resignFirstResponder()
    }

    func testWithLittleRoomTheFocusedEmailFallsBackToItsTextBox() {
        screen.onConfirmEmail = { _ in }
        showKeyed()
        screen.emailField.editForTest("anna@example.com")
        XCTAssertTrue(confirmShown)
        XCTAssertTrue(screen.emailField.textField.becomeFirstResponder())
        spin(until: { false }, seconds: 0.5)
        // The scroll keeps 89 over the panel: the e-mail with Confirm or with its label does not fit.
        let top = screen.safeAreaInsets.top
        let keyboard = 874 - top - 80 - 89
        postKeyboard(top: 874 - keyboard, height: keyboard)
        window.layoutIfNeeded()
        XCTAssertTrue(screen.isPanelPinned, "room for the panel and a field")
        let box = { KitTest.frame(self.screen.emailField.textField, in: self.window) }
        let panel = { KitTest.frame(self.screen.panel, in: self.window) }
        // Where the scroll comes to rest, not on its way there.
        spin(until: { false }, seconds: 1)
        XCTAssertTrue(
            box().minY >= top - 0.5 && box().maxY <= panel().minY + 0.5,
            "the e-mail's text box in sight: \(box()), the sight from \(top) to \(panel().minY)"
        )

        // Back to the first name: with its label it does not fit either, its text box is in sight.
        screen.firstNameField.textField.becomeFirstResponder()
        spin(until: { false }, seconds: 1)
        let name = KitTest.frame(screen.firstNameField.textField, in: window)
        XCTAssertTrue(name.minY >= top - 0.5 && name.maxY <= panel().minY + 0.5, "the first name's text box: \(name)")
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        screen.firstNameField.textField.resignFirstResponder()
    }

    func testWithoutRoomForThePanelAndAFieldThePanelScrollsWithTheFields() {
        showKeyed()
        XCTAssertTrue(screen.isPanelPinned)
        XCTAssertFalse(screen.panel.isDescendant(of: screen.scroll))
        XCTAssertTrue(screen.emailField.textField.becomeFirstResponder())
        spin(until: { false }, seconds: 0.5)

        // A docked keyboard of 336 leaves room: the panel stays pinned.
        postKeyboard(top: 874 - 336)
        window.layoutIfNeeded()
        XCTAssertTrue(screen.isPanelPinned)
        XCTAssertFalse(screen.panel.isDescendant(of: screen.scroll))

        // 100 over the keyboard: less than the panel and a field.
        let top = screen.safeAreaInsets.top
        let keyboard = 874 - top - 100
        postKeyboard(top: 874 - keyboard, height: keyboard)
        window.layoutIfNeeded()
        XCTAssertFalse(screen.isPanelPinned)
        XCTAssertTrue(screen.panel.isDescendant(of: screen.scroll), "the panel goes into the scroll")
        for field in [screen.firstNameField, screen.lastNameField, screen.phoneField, screen.emailField] {
            XCTAssertEqual(field.bounds.height, 68, accuracy: 0.5, "the fields keep their height")
        }
        XCTAssertEqual(screen.save.bounds.height, 48, accuracy: 0.5, "Save keeps its height")
        let scroll = screen.scroll
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height), animated: false)
        window.layoutIfNeeded()
        let save = KitTest.frame(screen.save, in: window)
        XCTAssertGreaterThanOrEqual(save.minY, top - 0.5, "Save is reachable: \(save)")
        XCTAssertLessThanOrEqual(save.maxY, 874 - keyboard + 0.5, "over the keyboard: \(save)")

        // The keyboard goes: the panel is pinned again.
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        window.layoutIfNeeded()
        XCTAssertTrue(screen.isPanelPinned)
        XCTAssertFalse(screen.panel.isDescendant(of: screen.scroll))
        XCTAssertEqual(KitTest.frame(screen.save, in: window).maxY, 874 - screen.safeAreaInsets.bottom - 16, accuracy: 0.5)
        screen.emailField.textField.resignFirstResponder()
    }

    // MARK: - Popups v3

    func testTheScreenNameIsProfileOnEveryShow() {
        XCTAssertEqual(PersonalizationProfileEditScreen.defaultScreenName, "profile")
        XCTAssertEqual(screen.screenName, "profile")
        open()
        XCTAssertEqual(reported, ["profile"])
        screen.removeFromSuperview()
        screen.screenName = "personal-info"
        window.addSubview(screen)
        XCTAssertEqual(reported, ["profile", "personal-info"])
        screen.removeFromSuperview()
        screen.screenName = nil
        window.addSubview(screen)
        XCTAssertEqual(reported, ["profile", "personal-info"])
    }
}
