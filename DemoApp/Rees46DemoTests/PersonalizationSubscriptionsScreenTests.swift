import XCTest
@_spi(Bridge) @testable import REES46

/// The subscriptions screen over a scripted source: the toggles read from the flags by the table, a
/// request with the changed flags only, "Unsubscribe from all", the save button and its one request,
/// an error that keeps the changes, the alert on the last service channel, the host's rows, the load
/// error and its retry, links, contacts and the screen's code for popups v3. Nothing reaches a server.
final class PersonalizationSubscriptionsScreenTests: XCTestCase {

    /// `check` and `manage` keep their completions: a test answers them by hand.
    private final class ScriptedSource {
        var checks: [(Result<[SubscriptionFlag: Bool], SdkError>) -> Void] = []
        var manages: [(changes: [SubscriptionFlag: Bool], completion: (Result<Void, SdkError>) -> Void)] = []

        var source: SubscriptionsSource {
            SubscriptionsSource(
                check: { [unowned self] completion in self.checks.append(completion) },
                manage: { [unowned self] changes, completion in self.manages.append((changes, completion)) }
            )
        }
    }

    private var window: UIWindow!
    private var sdk: FakeSDK!
    private var scripted: ScriptedSource!
    private var screen: PersonalizationSubscriptionsScreen!
    private var reported: [String] = []
    private var errors: [SdkError] = []
    private var toasts: [String] = []
    private var opened: [URL] = []

    override func setUp() {
        super.setUp()
        // Never shown: the screen lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        sdk = FakeSDK(shopId: "subscriptions-screen-tests")
        scripted = ScriptedSource()
        reported = []
        errors = []
        toasts = []
        opened = []
        screen = PersonalizationSubscriptionsScreen()
        screen.frame = window.bounds
        screen.makeSource = { [unowned self] _ in self.scripted.source }
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.onError = { [weak self] error in self?.errors.append(error) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.openURL = { [weak self] url in self?.opened.append(url) }
    }

    override func tearDown() {
        screen = nil
        scripted = nil
        sdk = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// An explicit instance and the screen on the window: one show.
    private func open() {
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    /// Every flag `false` but the ones given.
    private func flags(_ on: SubscriptionFlag...) -> [SubscriptionFlag: Bool] {
        Dictionary(uniqueKeysWithValues: SubscriptionFlag.allCases.map { ($0, on.contains($0)) })
    }

    /// Shown and loaded with these flags on.
    private func loaded(_ on: SubscriptionFlag...) {
        open()
        XCTAssertEqual(scripted.checks.count, 1)
        scripted.checks.last?(.success(Dictionary(uniqueKeysWithValues: SubscriptionFlag.allCases.map { ($0, on.contains($0)) })))
        window.layoutIfNeeded()
    }

    private func row(_ toggle: SubscriptionToggle) -> SubscriptionToggleRow {
        guard let row = screen.toggleRows[toggle] else { fatalError("no row for \(toggle)") }
        return row
    }

    private func isOn(_ toggle: SubscriptionToggle) -> Bool {
        row(toggle).isOn
    }

    /// A tap on the row, as the user's.
    private func tap(_ toggle: SubscriptionToggle) {
        row(toggle).sendActions(for: .touchUpInside)
    }

    private func tapCustom(_ id: String) {
        screen.customRowViews[id]?.sendActions(for: .touchUpInside)
    }

    private func tapSave() {
        screen.saveButton.sendActions(for: .touchUpInside)
    }

    private func tapUnsubscribeAll() {
        screen.unsubscribeLink.sendActions(for: .touchUpInside)
    }

    private var alertShown: Bool {
        !screen.alert.isHidden
    }

    /// The flags of the last `manage`, by their names on the wire.
    private var lastRequest: [String: Bool] {
        Dictionary(uniqueKeysWithValues: (scripted.manages.last?.changes ?? [:]).map { ($0.key.rawValue, $0.value) })
    }

    private var formShown: Bool {
        KitTest.label("Service notifications", in: screen) != nil
    }

    // MARK: - Reading the flags

    func testEachToggleReadsItsFlagsByTheTable() {
        loaded(.emailTransactional, .mobilePushTransactional, .smsBulk, .whatsappBulk, .maxChain)
        XCTAssertTrue(isOn(.email))
        XCTAssertFalse(isOn(.sms))
        XCTAssertTrue(isOn(.push))
        XCTAssertTrue(isOn(.mailings), "one flag of three is on: the toggle is on")
        XCTAssertTrue(isOn(.messengers))
        XCTAssertTrue(isOn(.triggered))
        XCTAssertFalse(screen.hasChanges)
    }

    func testWebPushAndWalletTurnNoToggleOn() {
        loaded(.webPushTransactional, .webPushBulk, .webPushChain, .walletBulk, .walletChain, .walletTransactional, .telegramTransactional)
        for toggle in SubscriptionToggle.allCases {
            XCTAssertFalse(isOn(toggle), "\(toggle)")
        }
    }

    func testTheTableOfTheToggles() {
        XCTAssertEqual(SubscriptionToggle.email.flags, [.emailTransactional])
        XCTAssertEqual(SubscriptionToggle.sms.flags, [.smsTransactional])
        XCTAssertEqual(SubscriptionToggle.push.flags, [.mobilePushTransactional])
        XCTAssertEqual(SubscriptionToggle.mailings.flags, [.emailBulk, .smsBulk, .mobilePushBulk])
        XCTAssertEqual(SubscriptionToggle.messengers.flags, [.telegramBulk, .whatsappBulk, .maxBulk])
        XCTAssertEqual(
            SubscriptionToggle.triggered.flags,
            [.emailChain, .smsChain, .mobilePushChain, .telegramChain, .whatsappChain, .maxChain]
        )
        XCTAssertEqual(SubscriptionFlag.allCases.count, 24)
    }

    // MARK: - The request

    func testTheRequestHasTheChangedFlagsOnly() {
        loaded(.emailBulk, .emailTransactional)
        tap(.mailings)
        XCTAssertFalse(isOn(.mailings))
        tap(.messengers)
        XCTAssertTrue(isOn(.messengers))
        tapSave()

        XCTAssertEqual(scripted.manages.count, 1)
        XCTAssertEqual(lastRequest, [
            // Off: only the flag that was on changes.
            "email_bulk": false,
            // On: every flag of the toggle.
            "telegram_bulk": true, "whatsapp_bulk": true, "max_bulk": true
        ], "untouched toggles stay out")
    }

    func testTheRequestReachesTheSDKsUpdateRequest() {
        let request = SubscriptionFlag.request([.emailBulk: false, .maxChain: true, .walletChain: false])
        XCTAssertEqual(request, Rees46.SubscriptionsUpdateRequest(emailBulk: false, maxChain: true, walletChain: false))
    }

    func testACompositeTurnedOffAndOnAgainHasAllItsFlagsOn() {
        loaded(.emailBulk)
        tap(.mailings)
        tap(.mailings)
        XCTAssertTrue(isOn(.mailings))
        tapSave()
        XCTAssertEqual(lastRequest, ["sms_bulk": true, "mobile_push_bulk": true])
    }

    func testAToggleTurnedBackLeavesNothingToSave() {
        loaded(.emailTransactional)
        tap(.email)
        XCTAssertTrue(screen.hasChanges)
        XCTAssertTrue(screen.saveButton.isEnabled)
        tap(.email)
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.saveButton.isEnabled)
        tapSave()
        XCTAssertTrue(scripted.manages.isEmpty)
    }

    func testATouchAnywhereOnARowOrALinkReachesIt() {
        screen.links = [PersonalizationSubscriptionLink(title: "Mailing rules", url: URL(string: "https://example.com")!)]
        screen.contacts = "support@demostore.ru"
        screen.onContactClick = { _ in }
        loaded()
        let sms = row(.sms)
        let controls: [UIControl] = [sms, row(.triggered), screen.unsubscribeLink, screen.contactsControl] + screen.linkRows
        for control in controls {
            let center = CGPoint(x: control.bounds.midX, y: control.bounds.midY)
            XCTAssertTrue(control.hitTest(center, with: nil) === control, "\(control)")
        }
        let onTheSwitch = sms.toggle.convert(CGPoint(x: sms.toggle.bounds.midX, y: sms.toggle.bounds.midY), to: sms)
        XCTAssertTrue(sms.hitTest(onTheSwitch, with: nil) === sms, "the switch is the row's too")
    }

    // MARK: - Unsubscribe from all

    func testUnsubscribeFromAllTurnsOffEveryBulkAndChainButNotTheServiceOnes() {
        loaded(
            .emailTransactional, .smsTransactional, .emailBulk, .telegramBulk, .smsChain,
            .webPushBulk, .webPushChain, .webPushTransactional, .walletBulk, .walletChain, .walletTransactional
        )
        tapUnsubscribeAll()

        XCTAssertFalse(isOn(.mailings))
        XCTAssertFalse(isOn(.messengers))
        XCTAssertFalse(isOn(.triggered))
        XCTAssertTrue(isOn(.email))
        XCTAssertTrue(isOn(.sms))
        XCTAssertTrue(scripted.manages.isEmpty, "the action applies with Save")
        XCTAssertFalse(alertShown, "service channels are untouched")

        tapSave()
        XCTAssertEqual(lastRequest, [
            "email_bulk": false, "telegram_bulk": false, "sms_chain": false,
            "web_push_bulk": false, "web_push_chain": false, "wallet_bulk": false, "wallet_chain": false
        ])
    }

    func testUnsubscribeFromAllIsAnActionNotAToggle() {
        loaded()
        XCTAssertEqual(screen.unsubscribeLink.text, "Unsubscribe from all mailings")
        XCTAssertEqual(screen.unsubscribeLink.accessibilityTraits, .button)
        XCTAssertFalse(KitTest.visible(PersonalizationToggle.self, in: screen).contains { $0.isDescendant(of: screen.unsubscribeLink) })
        XCTAssertEqual(KitTest.visible(SubscriptionToggleRow.self, in: screen).count, SubscriptionToggle.allCases.count)
    }

    // MARK: - Save

    func testSaveIsOffWithoutChanges() {
        loaded(.emailTransactional)
        XCTAssertFalse(screen.saveButton.isEnabled)
        tapSave()
        XCTAssertTrue(scripted.manages.isEmpty)
        tap(.triggered)
        XCTAssertTrue(screen.saveButton.isEnabled)
    }

    func testASavedChangeIsTheNewLoadedState() {
        loaded()
        tap(.push)
        tapSave()
        XCTAssertTrue(screen.isSaving)
        XCTAssertFalse(screen.saveButton.isEnabled, "the button loads")
        XCTAssertNil(screen.saveButton.text)

        scripted.manages[0].completion(.success(()))
        XCTAssertFalse(screen.isSaving)
        XCTAssertFalse(screen.hasChanges)
        XCTAssertFalse(screen.saveButton.isEnabled)
        XCTAssertEqual(screen.saveButton.text, "Save changes")
        XCTAssertEqual(toasts, ["Saved"])
        XCTAssertTrue(isOn(.push))

        tap(.push)
        tapSave()
        XCTAssertEqual(lastRequest, ["mobile_push_transactional": false], "measured against what was saved")
    }

    func testASecondTapWhileSavingSendsNoSecondRequest() {
        loaded()
        tap(.email)
        tapSave()
        tapSave()
        screen.save()
        XCTAssertEqual(scripted.manages.count, 1)
    }

    func testAFailedSaveKeepsTheChanges() {
        loaded(.emailBulk)
        tap(.mailings)
        tapSave()
        scripted.manages[0].completion(.failure(.networkOfflineError))

        XCTAssertFalse(screen.isSaving)
        XCTAssertTrue(screen.hasChanges)
        XCTAssertFalse(isOn(.mailings), "the toggle stays as the user left it")
        XCTAssertTrue(screen.saveButton.isEnabled)
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(toasts, ["Could not save the changes. Try again."])

        tapSave()
        XCTAssertEqual(scripted.manages.count, 2)
        XCTAssertEqual(lastRequest, ["email_bulk": false])
    }

    func testAChangeMadeWhileSavingStaysAChange() {
        loaded()
        tap(.email)
        tapSave()
        tap(.sms)
        scripted.manages[0].completion(.success(()))
        XCTAssertTrue(screen.hasChanges)
        tapSave()
        XCTAssertEqual(lastRequest, ["sms_transactional": true])
    }

    func testTheToastTextsAreTheHosts() {
        screen.savedText = "Сохранено"
        screen.saveErrorText = "Не удалось сохранить"
        loaded()
        tap(.email)
        tapSave()
        scripted.manages[0].completion(.failure(.invalidResponse))
        tapSave()
        scripted.manages[1].completion(.success(()))
        XCTAssertEqual(toasts, ["Не удалось сохранить", "Сохранено"])
    }

    // MARK: - The alert on the last service channel

    func testTurningOffTheLastServiceChannelShowsTheAlert() {
        loaded(.emailTransactional, .smsTransactional)
        tap(.email)
        XCTAssertFalse(alertShown, "SMS is still on")
        tap(.sms)
        XCTAssertTrue(alertShown)
        XCTAssertEqual(KitTest.texts(in: screen.alert), ["Keep at least one channel, or we will not be able to tell you about your delivery"])
        XCTAssertFalse(isOn(.sms), "a warning only: nothing is turned back")
        XCTAssertTrue(screen.hasChanges)
    }

    func testTheAlertGoesOnItsCrossOrWhenAServiceChannelIsBack() {
        loaded(.emailTransactional)
        tap(.email)
        XCTAssertTrue(alertShown)
        screen.alert.onClose?()
        XCTAssertFalse(alertShown)

        tap(.email)
        tap(.email)
        XCTAssertTrue(alertShown)
        tap(.push)
        XCTAssertFalse(alertShown)
    }

    func testSaveIsTheLastRowOfTheScrollAndTheAlertSitsBelowTheScroll() throws {
        screen.contacts = "support@demostore.ru"
        loaded(.emailTransactional)
        let scroll = try XCTUnwrap(sequence(first: screen.saveButton as UIView, next: { $0.superview }).first { $0 is UIScrollView } as? UIScrollView)
        let save = screen.saveButton.convert(screen.saveButton.bounds, to: scroll)
        let contacts = screen.contactsControl.convert(screen.contactsControl.bounds, to: scroll)
        XCTAssertGreaterThan(save.minY, contacts.maxY, "Save comes after the contacts")
        XCTAssertEqual(save.maxY, scroll.contentSize.height - 16, accuracy: 0.5, "and ends the scroll")
        XCTAssertEqual(scroll.frame.maxY, screen.bounds.maxY)

        tap(.email)
        window.layoutIfNeeded()
        XCTAssertTrue(alertShown)
        XCTAssertEqual(scroll.frame.maxY, screen.alert.frame.minY, accuracy: 0.5, "the alert covers nothing of the scroll")
        screen.alert.onClose?()
        window.layoutIfNeeded()
        XCTAssertEqual(scroll.frame.maxY, screen.bounds.maxY)
    }

    func testNoAlertOnLoadOrForOtherSections() {
        loaded(.emailBulk)
        XCTAssertFalse(alertShown, "nothing on at load is no warning")
        tap(.mailings)
        tapUnsubscribeAll()
        XCTAssertFalse(alertShown)
    }

    func testAServiceRowOfTheHostCountsForTheAlert() {
        screen.customRows = [
            PersonalizationSubscriptionRow(id: "courier_call", section: .service, title: "Courier call", value: true),
            PersonalizationSubscriptionRow(id: "offers_call", section: .promo, title: "Calls with offers", value: true)
        ]
        loaded(.emailTransactional)
        tap(.email)
        XCTAssertFalse(alertShown, "the host's service row is on")
        tapCustom("offers_call")
        XCTAssertFalse(alertShown, "a promo row is no service channel")
        tapCustom("courier_call")
        XCTAssertTrue(alertShown)
        tapCustom("courier_call")
        XCTAssertFalse(alertShown)
    }

    // MARK: - The host's rows

    func testWithoutAListThereAreNoRowsOfTheHost() {
        loaded()
        XCTAssertTrue(screen.customRowViews.isEmpty)
        XCTAssertEqual(KitTest.visible(SubscriptionToggleRow.self, in: screen).count, 6)
    }

    func testTheHostsRowsStandInTheirSectionsAfterTheKitsRows() {
        screen.customRows = [
            PersonalizationSubscriptionRow(id: "courier_call", section: .service, title: "Courier call", description: "Before delivery", value: true),
            PersonalizationSubscriptionRow(id: "offers_call", section: .promo, title: "Calls with offers", value: false),
            PersonalizationSubscriptionRow(id: "news", section: .other, title: "News", value: true),
            PersonalizationSubscriptionRow(id: "news", section: .other, title: "News again", value: false)
        ]
        loaded()
        let rows = KitTest.visible(SubscriptionToggleRow.self, in: screen)
        let titles = rows.map { $0.accessibilityLabel ?? "" }
        XCTAssertEqual(titles, [
            "Email", "SMS", "Push notifications", "Courier call, Before delivery",
            "Receive mailings", "Messengers (WhatsApp/Telegram)", "Calls with offers",
            "Triggered messages, Abandoned cart, bonus reminders", "News"
        ], "a repeated id shows once")
        XCTAssertEqual(screen.customRowViews["courier_call"]?.isOn, true)
        XCTAssertEqual(screen.customRowViews["offers_call"]?.isOn, false)
    }

    func testTheHostsChangesGoToOnSaveCustomWithTheRequest() {
        var custom: [[String: Bool]] = []
        screen.onSaveCustom = { custom.append($0) }
        screen.customRows = [
            PersonalizationSubscriptionRow(id: "courier_call", section: .service, title: "Courier call", value: true),
            PersonalizationSubscriptionRow(id: "offers_call", section: .promo, title: "Calls with offers", value: false)
        ]
        loaded()
        tapCustom("offers_call")
        tap(.email)
        tapSave()
        XCTAssertEqual(custom, [["offers_call": true]], "the untouched row stays out")
        XCTAssertEqual(lastRequest, ["email_transactional": true])

        scripted.manages[0].completion(.success(()))
        XCTAssertFalse(screen.hasChanges)
    }

    func testOnlyTheHostsChangesSendNoRequest() {
        var custom: [[String: Bool]] = []
        screen.onSaveCustom = { custom.append($0) }
        screen.customRows = [PersonalizationSubscriptionRow(id: "courier_call", section: .service, title: "Courier call", value: true)]
        loaded()
        tapCustom("courier_call")
        XCTAssertTrue(screen.saveButton.isEnabled)
        tapSave()
        XCTAssertEqual(custom, [["courier_call": false]])
        XCTAssertTrue(scripted.manages.isEmpty)
        XCTAssertFalse(screen.hasChanges)
        XCTAssertEqual(toasts, ["Saved"])
    }

    func testUnsubscribeFromAllTurnsOffThePromoAndOtherRowsOfTheHost() {
        var custom: [[String: Bool]] = []
        screen.onSaveCustom = { custom.append($0) }
        screen.customRows = [
            PersonalizationSubscriptionRow(id: "courier_call", section: .service, title: "Courier call", value: true),
            PersonalizationSubscriptionRow(id: "offers_call", section: .promo, title: "Calls with offers", value: true),
            PersonalizationSubscriptionRow(id: "news", section: .other, title: "News", value: true)
        ]
        loaded()
        tapUnsubscribeAll()
        tapSave()
        XCTAssertEqual(custom, [["offers_call": false, "news": false]])
    }

    func testTheHostsRowsAreSavedWhenTheyGoToTheHostEvenIfTheRequestFails() {
        var custom: [[String: Bool]] = []
        screen.onSaveCustom = { custom.append($0) }
        screen.customRows = [PersonalizationSubscriptionRow(id: "calls", section: .promo, title: "Calls", value: false)]
        loaded()
        tap(.mailings)
        tapCustom("calls")
        tapSave()
        XCTAssertEqual(custom, [["calls": true]])
        scripted.manages[0].completion(.failure(.networkOfflineError))

        XCTAssertTrue(screen.hasChanges, "the flags are still to save")
        XCTAssertTrue(screen.customChanges.isEmpty, "the host's rows went to the host already")
        XCTAssertEqual(screen.customRowViews["calls"]?.isOn, true, "and stay as the user left them")

        tapSave()
        XCTAssertEqual(custom, [["calls": true]], "a failed request does not hand the host its rows again")
        XCTAssertEqual(scripted.manages.count, 2)
        XCTAssertEqual(lastRequest, ["email_bulk": true, "sms_bulk": true, "mobile_push_bulk": true])
    }

    func testANewValueOfTheHostReplacesTheSavedOne() {
        var custom: [[String: Bool]] = []
        screen.onSaveCustom = { custom.append($0) }
        let row = PersonalizationSubscriptionRow(id: "calls", section: .promo, title: "Calls", value: false)
        screen.customRows = [row]
        loaded()
        tapCustom("calls")
        tapSave()
        XCTAssertEqual(custom, [["calls": true]])
        XCTAssertFalse(screen.hasChanges)

        // The host learned elsewhere that the calls are off again.
        var off = row
        off.value = false
        screen.customRows = [off]
        XCTAssertEqual(screen.customRowViews["calls"]?.isOn, false, "the host's newer value, not the one saved here")
        XCTAssertFalse(screen.hasChanges)

        var on = row
        on.value = true
        screen.customRows = [on]
        XCTAssertEqual(screen.customRowViews["calls"]?.isOn, true)
        XCTAssertFalse(screen.hasChanges)
    }

    func testANewValueOfTheHostWhileTheRequestGoesStays() {
        let row = PersonalizationSubscriptionRow(id: "calls", section: .promo, title: "Calls", value: false)
        screen.customRows = [row]
        loaded()
        tapCustom("calls")
        tap(.email)
        tapSave()
        // The host changes its mind while `manage` goes.
        screen.customRows = [row]
        scripted.manages[0].completion(.success(()))
        XCTAssertEqual(screen.customRowViews["calls"]?.isOn, false, "the answer does not bring the sent value back")
        XCTAssertFalse(screen.hasChanges)
    }

    // MARK: - Loading

    func testTheLoaderWhileTheCheckGoesThenTheForm() {
        open()
        XCTAssertTrue(screen.isLoading)
        XCTAssertFalse(formShown)
        XCTAssertFalse(KitTest.visible(PersonalizationLoader.self, in: screen).isEmpty)
        XCTAssertFalse(KitTest.visible(PersonalizationButton.self, in: screen).contains { $0 === screen.saveButton }, "no save bar while loading")

        scripted.checks[0](.success(flags(.emailTransactional)))
        XCTAssertFalse(screen.isLoading)
        XCTAssertTrue(formShown)
        XCTAssertTrue(KitTest.visible(PersonalizationButton.self, in: screen).contains { $0 === screen.saveButton })
    }

    func testALoadErrorShowsTheErrorWithRetry() {
        open()
        scripted.checks[0](.failure(.networkOfflineError))
        XCTAssertEqual(errors.count, 1)
        XCTAssertFalse(screen.errorState.isHidden)
        XCTAssertEqual(KitTest.texts(in: screen.errorState), ["Something went wrong. Check your connection and try again.", "Retry"])
        XCTAssertFalse(formShown)

        screen.errorState.onAction?()
        XCTAssertEqual(scripted.checks.count, 2, "retry is a new check")
        XCTAssertTrue(screen.isLoading)
        XCTAssertTrue(screen.errorState.isHidden)
        scripted.checks[1](.success(flags()))
        XCTAssertTrue(formShown)
    }

    func testANewShowDoesNotReadAgainNorLoseTheChanges() {
        loaded()
        tap(.email)
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(scripted.checks.count, 1)
        XCTAssertTrue(screen.hasChanges)
    }

    func testANewShowAfterAnErrorReadsAgain() {
        open()
        scripted.checks[0](.failure(.invalidResponse))
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(scripted.checks.count, 2)
    }

    func testAShowAfterTheCustomerChangedReadsAgainAndDropsTheChanges() {
        loaded(.emailTransactional)
        tap(.email)
        tap(.mailings)
        XCTAssertTrue(screen.hasChanges)
        screen.removeFromSuperview()

        // deleteUserCredentials(): the device is another one now.
        sdk.deviceId = "next-device-id"
        window.addSubview(screen)
        XCTAssertEqual(scripted.checks.count, 2, "the subscriptions on screen are the deleted customer's")
        XCTAssertTrue(screen.isLoading)
        XCTAssertFalse(formShown)

        scripted.checks[1](.success(flags(.smsTransactional)))
        XCTAssertFalse(screen.hasChanges, "the changes made for the other customer are gone")
        XCTAssertFalse(isOn(.email))
        XCTAssertTrue(isOn(.sms))
        XCTAssertFalse(isOn(.mailings))

        // The same customer again: nothing is read.
        tap(.push)
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(scripted.checks.count, 2)
        XCTAssertTrue(screen.hasChanges)
    }

    func testAShowWithoutADeviceReadsAgain() {
        loaded(.emailTransactional)
        screen.removeFromSuperview()
        // deleteUserCredentials(), and the new /init has not answered yet.
        sdk.deviceId = ""
        window.addSubview(screen)
        XCTAssertEqual(scripted.checks.count, 2)
        // The check waited for the /init: it went with the new device.
        sdk.deviceId = "next-device-id"
        scripted.checks[1](.success(flags()))

        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(scripted.checks.count, 2, "loaded for the device the /init brought")
    }

    func testASaveAnsweredAfterTheCustomerChangedIsDropped() {
        loaded()
        tap(.email)
        tapSave()
        screen.removeFromSuperview()
        sdk.deviceId = "next-device-id"
        window.addSubview(screen)
        scripted.manages[0].completion(.success(()))
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(screen.isLoading)
    }

    func testAnAnswerForAnInstanceNoLongerAttachedIsDropped() {
        open()
        screen.attach(FakeSDK(shopId: "subscriptions-screen-tests-2"))
        XCTAssertEqual(scripted.checks.count, 2)
        scripted.checks[0](.success(flags(.emailTransactional)))
        XCTAssertTrue(screen.isLoading)
        scripted.checks[1](.success(flags()))
        XCTAssertFalse(isOn(.email))
    }

    // MARK: - Links and contacts

    func testNoLinksNoContactsNoBlocks() {
        loaded()
        XCTAssertTrue(KitTest.visible(SubscriptionLinkRow.self, in: screen).isEmpty)
        XCTAssertNil(KitTest.label("Contacts:", in: screen))
    }

    func testALinkGoesToTheHostOrToTheSystem() throws {
        let rules = try XCTUnwrap(URL(string: "https://example.com/rules"))
        let policy = try XCTUnwrap(URL(string: "https://example.com/policy"))
        screen.links = [
            PersonalizationSubscriptionLink(title: "Mailing rules", url: rules),
            PersonalizationSubscriptionLink(title: "Privacy policy", url: policy)
        ]
        loaded()
        let rows = KitTest.visible(SubscriptionLinkRow.self, in: screen)
        XCTAssertEqual(rows.map { $0.link.text }, ["Mailing rules", "Privacy policy"])

        rows[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(opened, [rules], "without a handler the system opens it")

        var clicked: [URL] = []
        screen.onLinkClick = { clicked.append($0) }
        rows[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(clicked, [policy])
        XCTAssertEqual(opened, [rules])
    }

    func testTheContactsGoToTheirHandler() {
        screen.contacts = "support@example.com"
        loaded()
        XCTAssertNotNil(KitTest.label("Contacts:", in: screen))
        XCTAssertEqual(screen.contactsControl.text, "support@example.com")
        XCTAssertFalse(screen.contactsControl.isUserInteractionEnabled, "no handler, no tap")

        var clicked: [String] = []
        screen.onContactClick = { clicked.append($0) }
        XCTAssertTrue(screen.contactsControl.isUserInteractionEnabled)
        screen.contactsControl.sendActions(for: .touchUpInside)
        XCTAssertEqual(clicked, ["support@example.com"])
    }

    // MARK: - Texts and the title

    func testTheDefaultTexts() {
        loaded()
        let texts = KitTest.texts(in: screen)
        for text in [
            "Subscriptions", "Choose which messages to receive:",
            "Service notifications", "About orders, delivery, payment and returns.", "Email", "SMS", "Push notifications",
            "Promotional mailings", "Sales, discounts, new arrivals. Turning them off does not affect orders and bonuses",
            "Receive mailings", "Messengers (WhatsApp/Telegram)",
            "Other messages", "Triggered messages", "Abandoned cart, bonus reminders",
            "Unsubscribe", "Unsubscribe from all mailings", "Save changes"
        ] {
            XCTAssertTrue(texts.contains(text), text)
        }
    }

    func testTheTextsAreTheHosts() {
        screen.titleText = "Подписки"
        screen.serviceTitleText = "Сервисные уведомления"
        screen.pushText = "Push-уведомления"
        screen.triggeredDescriptionText = "Брошенная корзина, напоминания о бонусах"
        screen.saveText = "Сохранить изменения"
        loaded()
        let texts = KitTest.texts(in: screen)
        for text in ["Подписки", "Сервисные уведомления", "Push-уведомления", "Брошенная корзина, напоминания о бонусах", "Сохранить изменения"] {
            XCTAssertTrue(texts.contains(text), text)
        }
    }

    func testTheBackArrowOnlyWithAHandler() {
        loaded()
        let back = { KitTest.visible(PersonalizationButton.self, in: self.screen.title) }
        XCTAssertTrue(back().isEmpty)
        var backs = 0
        screen.onBack = { backs += 1 }
        XCTAssertEqual(back().count, 1)
        back().first?.sendActions(for: .touchUpInside)
        XCTAssertEqual(backs, 1)
    }

    func testTheTitleScrollsWithTheForm() {
        loaded()
        XCTAssertTrue(screen.title.isDescendant(of: KitTest.views(UIScrollView.self, in: screen).first ?? UIView()))
    }

    // MARK: - Popups v3

    // MARK: - Toasts

    func testTheToastsStandAtTheTopClearOfTheSaveButtonAndTheAlert() {
        XCTAssertEqual(PersonalizationSubscriptionsScreen.toastPosition, .top)

        // The kit's own toast, not the recorder of the other tests.
        let real = PersonalizationSubscriptionsScreen()
        real.frame = window.bounds
        real.makeSource = { [unowned self] _ in self.scripted.source }
        real.reportScreen = { _, _ in }
        real.attach(sdk)
        window.addSubview(real)
        scripted.checks.last?(.success(flags(.mobilePushTransactional)))
        real.toggleRows[.push]?.sendActions(for: .touchUpInside)
        XCTAssertFalse(real.alert.isHidden, "the alert is at the bottom")
        real.saveButton.sendActions(for: .touchUpInside)
        scripted.manages.last?.completion(.success(()))
        window.layoutIfNeeded()

        let toasts = KitTest.views(PersonalizationToast.self, in: real)
        XCTAssertEqual(toasts.map(\.text), ["Saved"])
        guard let toast = toasts.first else { return }
        let frame = KitTest.frame(toast, in: real)
        // The kit's toast keeps 16 from the safe area: under a host's header the screen has none on top.
        XCTAssertEqual(frame.minY, real.safeAreaInsets.top + 16, accuracy: 0.5, "16 under the top edge of the screen")
        XCTAssertLessThan(frame.maxY, real.bounds.midY, "in the top half")
        XCTAssertLessThan(frame.maxY, KitTest.frame(real.alert, in: real).minY)
        PersonalizationToast.dismiss()
        real.removeFromSuperview()
    }

    func testTheScreenNameGoesOnEveryShow() {
        open()
        XCTAssertEqual(reported, ["subscriptions"])
        screen.removeFromSuperview()
        window.addSubview(screen)
        XCTAssertEqual(reported, ["subscriptions", "subscriptions"])
    }

    func testAScreenNameOfTheHost() {
        screen.screenName = "mailing_settings"
        open()
        XCTAssertEqual(reported, ["mailing_settings"])
    }

    func testNoScreenNameNoReport() {
        screen.screenName = nil
        open()
        XCTAssertTrue(reported.isEmpty)
    }

    func testNothingHappensBeforeTheScreenIsShown() {
        screen.attach(sdk)
        XCTAssertTrue(reported.isEmpty)
        XCTAssertTrue(scripted.checks.isEmpty)
    }

    // MARK: - A show in the middle of a view controller transition

    func testAShowInTheMiddleOfATransitionWaitsForItsEnd() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        XCTAssertTrue(reported.isEmpty, "not yet: the transition goes on")
        XCTAssertTrue(scripted.checks.isEmpty)
        XCTAssertTrue(screen.isLoading, "the loader meanwhile")

        transition.finish()
        XCTAssertEqual(reported, ["subscriptions"])
        XCTAssertEqual(scripted.checks.count, 1)
    }

    func testACancelledBackSwipeIsNoShowAndReadsNothingAgain() {
        open()
        scripted.checks[0](.failure(.networkOfflineError))
        XCTAssertEqual(reported, ["subscriptions"])
        screen.removeFromSuperview()

        // A back swipe from the screen above starts: this one goes into the window under it, and is let go.
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        window.addSubview(screen)
        transition.cancel()

        XCTAssertEqual(reported, ["subscriptions"], "no screenOpened for a screen the user never saw")
        XCTAssertEqual(scripted.checks.count, 1, "and no check after the error")
    }

    func testAScreenThatLeftTheWindowBeforeTheEndIsNoShow() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        open()
        screen.removeFromSuperview()
        transition.finish()
        XCTAssertTrue(reported.isEmpty)
        XCTAssertTrue(scripted.checks.isEmpty)
    }

    func testAnInstanceAttachedWhileTheTransitionGoesShowsOnceAtItsEnd() {
        let transition = FakeTransition()
        screen.shows.transition = { _ in transition }
        window.addSubview(screen)
        screen.attach(sdk)
        XCTAssertTrue(reported.isEmpty)
        XCTAssertTrue(scripted.checks.isEmpty)
        transition.finish()
        XCTAssertEqual(reported, ["subscriptions"])
        XCTAssertEqual(scripted.checks.count, 1)
    }
}
