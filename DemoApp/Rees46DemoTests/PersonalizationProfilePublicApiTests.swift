import XCTest
import REES46

/// The personal info screen as an app sees it. This file imports the SDK without `@testable`: it
/// compiles only while everything a host fills — its save, the form and its answer, the flags of the
/// verified phone and e-mail, the checks, the texts, the handlers, the instance, the screen's code,
/// the fields, the avatar and the field's end picture — stays public. Nothing reaches a server.
final class PersonalizationProfilePublicApiTests: XCTestCase {

    /// A host's save: its own server would keep the profile.
    private final class HostSource: PersonalizationProfileSource {

        func save(form: PersonalizationProfileForm) async -> PersonalizationProfileSaveResult {
            form.email.hasSuffix("@example.com") ? .error("No example e-mails, please") : .ok
        }
    }

    func testTheModelsAndTheAnswer() async {
        var form = PersonalizationProfileForm(firstName: "Anna")
        XCTAssertEqual(form, PersonalizationProfileForm(firstName: "Anna", lastName: "", phone: "", email: ""))
        form.lastName = "Lee"
        form.phone = "+7 900 123-45-67"
        form.email = "anna@example.com"
        XCTAssertEqual(form.lastName, "Lee")

        let source: PersonalizationProfileSource = HostSource()
        let refused = await source.save(form: form)
        XCTAssertEqual(refused, .error("No example e-mails, please"))
        form.email = "anna@mail.ru"
        let saved = await source.save(form: form)
        XCTAssertEqual(saved, PersonalizationProfileSaveResult.ok)
        XCTAssertNotEqual(PersonalizationProfileSaveResult.error(nil), .error("x"))
    }

    func testTheDefaultsAreTheSameOnEveryPlatform() {
        let screen = PersonalizationProfileEditScreen()
        XCTAssertEqual(PersonalizationProfileEditScreen.defaultScreenName, "profile")
        XCTAssertEqual(screen.screenName, "profile")
        XCTAssertEqual(
            [screen.titleText, screen.firstNameLabelText, screen.lastNameLabelText, screen.phoneLabelText, screen.emailLabelText,
             screen.confirmEmailText, screen.saveText, screen.emptyFirstNameText, screen.invalidEmailText, screen.savedText,
             screen.errorText, screen.verifiedLabel],
            ["Personal info", "First name", "Last name", "Phone", "E-mail",
             "Confirm e-mail", "Save", "Enter your name", "Enter a valid e-mail", "Changes saved",
             "Could not save the changes. Try again.", "Verified"]
        )
        XCTAssertEqual(screen.profile, PersonalizationProfileForm())
        XCTAssertFalse(screen.phoneVerified)
        XCTAssertFalse(screen.emailVerified)
        XCTAssertNil(screen.source)
        XCTAssertNil(screen.sdk)
        XCTAssertFalse(screen.isSaving)
        XCTAssertFalse(screen.hasChanges)
        XCTAssertTrue(screen.isScrollEnabled)
        XCTAssertEqual(screen.avatar.size, .lg)
    }

    func testAHostFillsEveryInput() {
        let screen = PersonalizationProfileEditScreen(shopId: "profile-public")
        screen.shopId = nil
        screen.screenName = "personal-info"
        screen.attach(FakeSDK(shopId: "profile-public"))
        screen.source = HostSource()
        screen.profile = PersonalizationProfileForm(firstName: "User", lastName: "Name", phone: "+7 (123) 123-45-68", email: "username@mail.ru")
        screen.phoneVerified = true
        screen.emailVerified = false
        screen.validatePhone = { $0.count < 10 ? "Too short" : nil }
        screen.formatPhone = { $0 }
        screen.titleText = "Персональные данные"
        screen.firstNameLabelText = "Имя"
        screen.lastNameLabelText = "Фамилия"
        screen.phoneLabelText = "Телефон"
        screen.emailLabelText = "Email"
        screen.confirmEmailText = "Подтвердить email"
        screen.saveText = "Сохранить"
        screen.emptyFirstNameText = "Введите имя"
        screen.invalidEmailText = "Неверная почта"
        screen.savedText = "Сохранено"
        screen.errorText = "Ошибка"
        screen.verifiedLabel = "Подтверждён"
        screen.onBack = {}
        screen.onConfirmEmail = { _ in }
        screen.onSaved = { form in _ = form.firstName }
        screen.onError = { _ in }
        screen.isScrollEnabled = false
        screen.avatar.image = nil
        screen.avatar.imageLoader = { _ in }
        screen.firstNameField.placeholder = "Анна"
        screen.title.backLabel = "Назад"
        screen.confirmEmailButton.view = .secondary
        XCTAssertEqual(screen.profile.firstName, "User")
        XCTAssertEqual(screen.screenName, "personal-info")
        XCTAssertNotNil(screen.sdk)

        let field = PersonalizationInputField(size: .md, type: .input)
        field.iconEnd = PersonalizationIcons.checkRosette
        field.iconEndColor = PersonalizationColor.semanticSuccess
        field.iconEndLabel = "Verified"
        XCTAssertEqual(field.iconEndLabel, "Verified")
    }
}
