import XCTest
@testable import REES46

/// The form of a new review over a scripted host: what is sent, the answers, the next product, the drafts,
/// Previous and Next, a new list of the host, late answers, the photos, the keyboard and the layout. Nothing
/// reaches a server.
final class PersonalizationNewReviewScreenTests: XCTestCase {

    private struct Failed: Error {}

    private var window: UIWindow!
    private var screen: PersonalizationNewReviewScreen!
    private let sdk = FakeSDK(shopId: "new-review-tests")
    private var reported: [String] = []
    private var toasts: [String] = []
    private var viewers: [PersonalizationReviewPhotoViewer] = []
    private var sent: [(item: String, form: PersonalizationReviewForm)] = []
    private var answers: [CheckedContinuation<PersonalizationReviewSubmitResult, Error>] = []
    private var submitted: [(item: String, form: PersonalizationReviewForm)] = []
    private var finished = 0
    private var picks: [Int] = []
    private var picking: [CheckedContinuation<[PersonalizationImageSource], Never>] = []

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        screen = PersonalizationNewReviewScreen()
        screen.frame = window.bounds
        screen.reportScreen = { [weak self] _, name in self?.reported.append(name) }
        screen.showToast = { [weak self] text in self?.toasts.append(text) }
        screen.presentViewer = { [weak self] viewer in self?.viewers.append(viewer) }
        screen.imageLoader = { _, _ in }
        screen.items = items("a", "b", "c")
        screen.submit = { @MainActor [weak self] item, form in
            try await withCheckedThrowingContinuation { continuation in
                guard let self else { return continuation.resume(returning: .error(nil)) }
                self.sent.append((item.id, form))
                self.answers.append(continuation)
            }
        }
        screen.onSubmitted = { [weak self] item, form in self?.submitted.append((item.id, form)) }
        screen.onFinished = { [weak self] in self?.finished += 1 }
    }

    override func tearDown() {
        answers.forEach { $0.resume(returning: .error(nil)) }
        picking.forEach { $0.resume(returning: []) }
        answers = []
        picking = []
        window.isHidden = true
        screen = nil
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func items(_ ids: String...) -> [PersonalizationReviewItem] {
        ids.map { PersonalizationReviewItem(id: $0, name: "Product \($0)", brand: "Brand", imageUrl: "https://stub.invalid/\($0).png") }
    }

    private func open() {
        screen.attach(sdk)
        window.addSubview(screen)
        window.layoutIfNeeded()
    }

    /// In a key window: the fields can take the focus.
    private func openKeyed() {
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        screen.attach(sdk)
        root.view.addSubview(screen)
        window.layoutIfNeeded()
    }

    private func rate(_ value: Int) {
        while screen.stars.filledStars < value { screen.stars.accessibilityIncrement() }
    }

    private func write(_ text: String, in field: PersonalizationInputField) {
        field.textView.text = text
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: field.textView)
    }

    private func send() {
        let count = answers.count
        screen.send.button.sendActions(for: .touchUpInside)
        XCTAssertTrue(spin(until: { self.answers.count == count + 1 }), "submit was not called")
    }

    private func answer(_ result: PersonalizationReviewSubmitResult) {
        guard !answers.isEmpty else { return XCTFail("no submit waits") }
        answers.removeFirst().resume(returning: result)
        pause()
    }

    private func pause() {
        spin(until: { false }, seconds: 0.08)
        window.layoutIfNeeded()
    }

    private func shows(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let shown = current, shown !== screen {
            if shown.isHidden { return false }
            current = shown.superview
        }
        return true
    }

    private func frame(_ view: UIView) -> CGRect { KitTest.frame(view, in: screen) }

    private func addsPhotos() {
        screen.onAddPhotos = { @MainActor [weak self] left in
            await withCheckedContinuation { continuation in
                guard let self else { return continuation.resume(returning: []) }
                self.picks.append(left)
                self.picking.append(continuation)
            }
        }
        window.layoutIfNeeded()
    }

    private func photos(_ range: Range<Int>) -> [PersonalizationImageSource] {
        range.map { .url("https://stub.invalid/photo-\($0).png") }
    }

    private func pick(_ range: Range<Int>) {
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }), "onAddPhotos was not called")
        picking.removeFirst().resume(returning: photos(range))
        pause()
    }

    // MARK: - The form

    func testTheFormByTheLayoutWithTheBlockOfPhotos() {
        addsPhotos()
        open()
        let top = frame(screen.title).maxY
        // The title of the layout ends at 150.
        let expected: [(UIView, CGFloat, CGFloat, String)] = [
            (screen.productBox, 166, 120, "product"), (screen.stars, 302, 24, "stars"), (screen.recommendField, 342, 40, "select"),
            (screen.advantagesField, 398, 104, "advantages"), (screen.disadvantagesField, 518, 104, "disadvantages"),
            (screen.commentField, 638, 104, "comment"), (screen.photosBlock, 758, 112, "photos"), (screen.photosHint, 782, 20, "hint"),
            (screen.photos, 810, 60, "tiles"), (screen.send, 902, 40, "send"), (screen.navigation, 958, 40, "navigation")
        ]
        for (view, y, height, name) in expected {
            XCTAssertEqual(frame(view).minY - top + 150, y, accuracy: 0.5, name)
            XCTAssertEqual(frame(view).height, height, accuracy: 0.5, name)
            XCTAssertEqual(frame(view).minX, 16, accuracy: 0.5, name)
        }
        XCTAssertEqual(frame(screen.send).width, 370, accuracy: 0.5)
        assertText(screen.photosLabel, 16, 20, .medium, PersonalizationColor.textSecondary)
        assertText(screen.photosHint, 14, 20, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(screen.photosHint.attributedText?.string, "Up to 5 photos")
        XCTAssertEqual(screen.recommendField.placeholder, "Would you recommend this product?")
        let navigation = KitTest.frame(screen.navigation, in: screen.body.page)
        XCTAssertEqual(screen.body.scroll.contentSize.height, navigation.maxY + 16, accuracy: 0.5, "the buttons are in the scroll")
    }

    func testThePhotosAreHiddenWithoutAHandlerAndTheFormHasNone() {
        open()
        XCTAssertFalse(shows(screen.photosBlock))
        XCTAssertEqual(frame(screen.send).minY, frame(screen.commentField).maxY + 32, accuracy: 0.5)
        addsPhotos()
        XCTAssertTrue(shows(screen.photosBlock))
        pick(0..<2)
        screen.onAddPhotos = nil
        XCTAssertFalse(shows(screen.photosBlock))
        rate(4)
        send()
        XCTAssertEqual(sent.first?.form.photos, [])
    }

    func testTheButtonNeedsARatingAndAHost() {
        open()
        XCTAssertFalse(screen.send.button.isEnabled)
        write("Good", in: screen.commentField)
        XCTAssertFalse(screen.send.button.isEnabled, "only the rating counts")
        rate(1)
        XCTAssertTrue(screen.send.button.isEnabled)
        screen.submit = nil
        XCTAssertFalse(screen.send.button.isEnabled)
    }

    func testTheReviewGoesToTheHostTrimmedAndWithoutAChoice() {
        open()
        rate(4)
        write("  Light \n", in: screen.advantagesField)
        write(" \n ", in: screen.disadvantagesField)
        send()
        XCTAssertEqual(sent.map(\.item), ["a"])
        XCTAssertEqual(sent[0].form, PersonalizationReviewForm(rating: 4, recommended: nil, advantages: "Light"))
    }

    func testTheRecommendationComesFromTheListUnderTheField() {
        openKeyed()
        rate(5)
        screen.recommendField.onSelectTap?()
        XCTAssertTrue(screen.dropdown.isShown)
        XCTAssertEqual(screen.dropdown.items.map(\.text), ["I recommend this product", "I do not recommend this product"])
        let rows = KitTest.views(PersonalizationDropdown.Row.self, in: screen.dropdown)
        rows[1].sendActions(for: .touchUpInside)
        XCTAssertFalse(screen.dropdown.isShown)
        XCTAssertEqual(screen.recommendField.text, "I do not recommend this product")
        send()
        XCTAssertEqual(sent[0].form.recommended, false)
    }

    func testTheListOfTheRecommendationClosesWithTheScreen() {
        openKeyed()
        screen.recommendField.onSelectTap?()
        XCTAssertTrue(screen.dropdown.isShown)
        screen.removeFromSuperview()
        XCTAssertFalse(screen.dropdown.isShown)
    }

    // MARK: - The sending

    func testWhileItSendsTheFormIsOffAndASecondTapDoesNothing() {
        addsPhotos()
        open()
        rate(4)
        write("Light", in: screen.advantagesField)
        screen.nextButton.sendActions(for: .touchUpInside)
        rate(3)
        send()
        XCTAssertTrue(screen.isSubmitting)
        XCTAssertTrue(screen.send.isLoading)
        XCTAssertFalse(screen.recommendField.isEnabled)
        XCTAssertFalse(screen.commentField.isEnabled)
        XCTAssertFalse(screen.previousButton.isEnabled)
        XCTAssertFalse(screen.nextButton.isEnabled)
        XCTAssertNil(screen.stars.onChange)
        screen.send.button.sendActions(for: .touchUpInside)
        screen.nextButton.sendActions(for: .touchUpInside)
        screen.photos.onAdd?()
        screen.recommendField.onSelectTap?()
        write("Late", in: screen.commentField)
        pause()
        XCTAssertEqual(sent.map(\.item), ["b"])
        XCTAssertTrue(picks.isEmpty)
        XCTAssertFalse(screen.dropdown.isShown)
        XCTAssertEqual(screen.currentItem?.id, "b")
        XCTAssertEqual(screen.commentField.text, "", "no edit during the sending")
    }

    func testASentReviewLeavesAndTheNextProductIsShownFromTheTop() {
        open()
        screen.nextButton.sendActions(for: .touchUpInside)
        rate(5)
        write("Light", in: screen.advantagesField)
        screen.body.scroll.setContentOffset(CGPoint(x: 0, y: 120), animated: false)
        send()
        answer(.ok)
        XCTAssertEqual(toasts, ["Thank you! Your review has been sent."])
        XCTAssertEqual(submitted.map(\.item), ["b"])
        XCTAssertEqual(submitted.first?.form.advantages, "Light")
        XCTAssertEqual(screen.items.map(\.id), ["a", "c"])
        XCTAssertEqual(screen.currentItem?.id, "c", "the next one")
        XCTAssertEqual(screen.stars.filledStars, 0)
        XCTAssertEqual(screen.advantagesField.text, "")
        XCTAssertEqual(screen.body.scroll.contentOffset.y, -screen.body.scroll.adjustedContentInset.top, accuracy: 0.5)
        XCTAssertFalse(screen.isSubmitting)
        XCTAssertNotNil(screen.stars.onChange)

        rate(4)
        send()
        answer(.ok)
        XCTAssertEqual(screen.currentItem?.id, "a", "no next one: the previous")
        XCTAssertFalse(shows(screen.navigation))
        XCTAssertEqual(finished, 0)

        rate(3)
        send()
        answer(.ok)
        XCTAssertNil(screen.currentItem)
        XCTAssertEqual(finished, 1)
        XCTAssertEqual(submitted.map(\.item), ["b", "c", "a"])
        XCTAssertTrue(shows(screen.finishedState))
        XCTAssertFalse(shows(screen.form))
        XCTAssertEqual(screen.finishedState.message, "You have reviewed everything.")
    }

    func testAnErrorAndAnExceptionKeepWhatWasEntered() {
        open()
        rate(2)
        write("Text", in: screen.commentField)
        send()
        answer(.error("The shop is closed"))
        send()
        answer(.error(nil))
        send()
        answers.removeFirst().resume(throwing: Failed())
        pause()
        XCTAssertEqual(toasts, ["The shop is closed", "Could not send the review. Try again.", "Could not send the review. Try again."])
        XCTAssertTrue(submitted.isEmpty)
        XCTAssertEqual(screen.currentItem?.id, "a")
        XCTAssertEqual(screen.stars.filledStars, 2)
        XCTAssertEqual(screen.commentField.text, "Text")
        XCTAssertTrue(screen.send.button.isEnabled)
        XCTAssertTrue(screen.commentField.isEnabled)
    }

    // MARK: - The products

    func testPreviousAndNextAtTheEdges() {
        open()
        XCTAssertFalse(shows(screen.previousButton))
        XCTAssertEqual(frame(screen.nextButton).width, 370, accuracy: 0.5)
        screen.nextButton.sendActions(for: .touchUpInside)
        window.layoutIfNeeded()
        XCTAssertEqual(frame(screen.previousButton).width, 179, accuracy: 0.5)
        XCTAssertEqual(frame(screen.nextButton).minX - frame(screen.previousButton).maxX, 12, accuracy: 0.5)
        screen.nextButton.sendActions(for: .touchUpInside)
        window.layoutIfNeeded()
        XCTAssertFalse(shows(screen.nextButton))
        XCTAssertEqual(frame(screen.previousButton).width, 370, accuracy: 0.5)
        screen.items = items("c")
        XCTAssertFalse(shows(screen.navigation))
    }

    func testEveryProductKeepsItsOwnDraft() {
        addsPhotos()
        open()
        rate(4)
        write("Light", in: screen.advantagesField)
        screen.dropdown.onSelected?(PersonalizationNewReviewScreen.yesId)
        pick(0..<2)
        screen.nextButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(screen.stars.filledStars, 0)
        XCTAssertEqual(screen.advantagesField.text, "")
        XCTAssertEqual(screen.recommendField.text ?? "", "")
        XCTAssertTrue(screen.photos.photos.isEmpty)
        XCTAssertFalse(screen.send.button.isEnabled)
        screen.previousButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(screen.stars.filledStars, 4)
        XCTAssertEqual(screen.advantagesField.text, "Light")
        XCTAssertEqual(screen.recommendField.text, "I recommend this product")
        XCTAssertEqual(screen.photos.photos, photos(0..<2))
    }

    func testTheStartProductIsForTheFirstShowOnly() {
        screen.startItemId = "b"
        XCTAssertEqual(screen.currentItem?.id, "b")
        screen.startItemId = "nobody"
        XCTAssertEqual(screen.currentItem?.id, "b")
        open()
        screen.startItemId = "c"
        XCTAssertEqual(screen.currentItem?.id, "b")
        let another = PersonalizationNewReviewScreen()
        another.startItemId = "c"
        another.items = items("a", "b", "c", "c")
        XCTAssertEqual(another.currentItem?.id, "c")
        XCTAssertEqual(another.items.count, 3)
    }

    func testANewListKeepsTheProductOrTakesTheNearestOne() {
        open()
        rate(4)
        screen.nextButton.sendActions(for: .touchUpInside)
        rate(3)
        screen.items = items("z", "b", "c")
        XCTAssertEqual(screen.currentItem?.id, "b")
        XCTAssertEqual(screen.stars.filledStars, 3)
        XCTAssertNil(screen.drafts["a"], "a vanished product has no draft")
        screen.items = items("z", "c")
        XCTAssertEqual(screen.currentItem?.id, "c", "the next one")
        screen.items = items("z")
        XCTAssertEqual(screen.currentItem?.id, "z", "the previous one")
        screen.items = items("x", "y")
        XCTAssertEqual(screen.currentItem?.id, "x")
        screen.items = []
        XCTAssertNil(screen.currentItem)
        XCTAssertTrue(shows(screen.finishedState))
        XCTAssertEqual(finished, 0, "nothing was sent")
    }

    func testANewListDuringTheSendingWaitsForTheAnswer() {
        open()
        rate(4)
        send()
        screen.items = items("a", "x", "c")
        XCTAssertEqual(screen.currentItem?.id, "a")
        XCTAssertEqual(screen.items.map(\.id), ["a", "x", "c"], "the host reads what it gave")
        answer(.ok)
        XCTAssertEqual(screen.items.map(\.id), ["x", "c"], "without the sent one")
        XCTAssertEqual(screen.currentItem?.id, "c", "the next of the old order")

        rate(2)
        send()
        screen.items = items("x")
        answer(.error("No"))
        XCTAssertEqual(screen.currentItem?.id, "x")
        XCTAssertEqual(toasts, ["Thank you! Your review has been sent."], "no error about a product that is not here")
    }

    func testASentProductDoesNotComeBackWithAnOldListOfTheHost() {
        screen.items = items("a", "b")
        open()
        rate(4)
        send()
        // Changed, but not read again; one during the sending as well.
        screen.items = items("a", "b", "c")
        answer(.ok)
        XCTAssertEqual(screen.items.map(\.id), ["b", "c"])
        screen.items = items("a", "c")
        XCTAssertEqual(screen.items.map(\.id), ["c"])
        rate(4)
        send()
        screen.items = items("a", "c")
        XCTAssertEqual(screen.items.map(\.id), ["c"], "the first one is sent, the second is on its way")
        answer(.ok)
        XCTAssertEqual(finished, 1)

        screen.items = items("c", "a")
        XCTAssertTrue(screen.items.isEmpty)
        XCTAssertTrue(shows(screen.finishedState), "after the end too")
        screen.items = items("a", "d")
        XCTAssertEqual(screen.currentItem?.id, "d", "a new one is not sent yet")
        XCTAssertEqual(finished, 1)
        screen.attach(FakeSDK(shopId: "new-review-other"))
        XCTAssertEqual(screen.items.map(\.id), ["a", "d"], "another customer has sent nothing")
    }

    // MARK: - Late answers

    func testAnAnswerAfterTheScreenWasLeftOnlyRemovesTheProduct() {
        screen.items = items("a")
        open()
        rate(4)
        send()
        screen.removeFromSuperview()
        answer(.ok)
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(submitted.isEmpty)
        XCTAssertEqual(finished, 0)
        XCTAssertTrue(screen.items.isEmpty)
        window.addSubview(screen)
        XCTAssertTrue(spin(until: { self.finished == 1 }), "the host closes the screen when it is shown")
        screen.removeFromSuperview()
        window.addSubview(screen)
        pause()
        XCTAssertEqual(finished, 1)
    }

    func testAnotherInstanceStartsTheFormAnewAndTheLateAnswerIsNothing() {
        open()
        rate(4)
        send()
        answer(.ok)
        XCTAssertEqual(screen.items.map(\.id), ["b", "c"])
        rate(3)
        write("Light", in: screen.advantagesField)
        send()
        toasts = []
        submitted = []
        screen.attach(FakeSDK(shopId: "new-review-other"))
        let anew = {
            XCTAssertFalse(self.screen.isSubmitting)
            XCTAssertFalse(self.screen.send.isLoading)
            XCTAssertEqual(self.screen.items.map(\.id), ["a", "b", "c"], "the host's list, the sent one too")
            XCTAssertEqual(self.screen.currentItem?.id, "a")
            XCTAssertTrue(self.screen.drafts.isEmpty)
            XCTAssertEqual(self.screen.stars.filledStars, 0)
            XCTAssertEqual(self.screen.advantagesField.text, "")
        }
        anew()
        answer(.ok)
        anew()
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertTrue(submitted.isEmpty)

        // The same instance once more is not another customer.
        rate(2)
        screen.sdk.map(screen.attach)
        XCTAssertEqual(screen.stars.filledStars, 2)
    }

    func testTheLateAnswerOfAnotherInstanceDoesNotEndTheSendingOfTheNewOne() {
        open()
        rate(4)
        send()
        screen.attach(FakeSDK(shopId: "new-review-other"))
        rate(2)
        send()
        answer(.ok)
        XCTAssertTrue(screen.isSubmitting, "the second one still goes")
        XCTAssertTrue(toasts.isEmpty)
        answer(.error("No"))
        XCTAssertEqual(toasts, ["No"])
        XCTAssertEqual(screen.items.count, 3)
    }

    func testAnotherInstanceDuringTheLastReviewDoesNotFinishTheForm() {
        screen.items = items("a")
        open()
        rate(4)
        send()
        screen.attach(FakeSDK(shopId: "new-review-other"))
        answer(.ok)
        XCTAssertEqual(screen.currentItem?.id, "a")
        XCTAssertTrue(shows(screen.form))
        XCTAssertFalse(shows(screen.finishedState))
        XCTAssertEqual(finished, 0)
        screen.removeFromSuperview()
        window.addSubview(screen)
        pause()
        XCTAssertEqual(finished, 0)
    }

    func testAnotherInstanceAfterTheLastReviewBringsTheHostsList() {
        screen.items = items("a")
        open()
        rate(4)
        send()
        screen.removeFromSuperview()
        answer(.ok)
        XCTAssertTrue(screen.items.isEmpty)
        // Sent, but `onFinished` still waits for a show: it is not of this customer.
        screen.attach(FakeSDK(shopId: "new-review-other"))
        window.addSubview(screen)
        pause()
        XCTAssertEqual(screen.currentItem?.id, "a")
        XCTAssertTrue(shows(screen.form))
        XCTAssertEqual(finished, 0)
    }

    func testAnotherShopStartsTheFormAnewToo() {
        addsPhotos()
        open()
        rate(4)
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }))
        screen.shopId = "new-review-other"
        XCTAssertFalse(screen.isPickingPhotos)
        XCTAssertEqual(screen.stars.filledStars, 0)
        picking.removeFirst().resume(returning: photos(0..<1))
        pause()
        XCTAssertTrue(screen.photos.photos.isEmpty, "picked by the former customer")
        rate(3)
        screen.shopId = "new-review-other"
        XCTAssertEqual(screen.stars.filledStars, 3, "the same shop")
        send()
        screen.shopId = nil
        answer(.ok)
        XCTAssertTrue(toasts.isEmpty)
        XCTAssertEqual(screen.items.count, 3)
    }

    func testTheScreenIsFreedWhileItSends() {
        weak var freed: PersonalizationNewReviewScreen?
        autoreleasepool {
            open()
            rate(4)
            send()
            freed = screen
            screen.removeFromSuperview()
            screen = PersonalizationNewReviewScreen()
        }
        XCTAssertTrue(spin(until: { freed == nil }))
    }

    // MARK: - The photos

    func testThePhotosAreAskedOnceAndNotOverTheLimit() {
        screen.maxPhotos = 3
        addsPhotos()
        open()
        XCTAssertEqual(screen.photosHint.attributedText?.string, "Up to 3 photos")
        screen.photos.onAdd?()
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }))
        pause()
        XCTAssertEqual(picks, [3], "one picker at a time")
        picking.removeFirst().resume(returning: [])
        pause()
        XCTAssertTrue(screen.photos.photos.isEmpty, "changed their mind")
        pick(0..<2)
        pick(2..<6)
        XCTAssertEqual(picks, [3, 3, 1])
        XCTAssertEqual(screen.photos.photos, photos(0..<3), "the extra ones are dropped")
        screen.photos.onAdd?()
        pause()
        XCTAssertEqual(picks.count, 3, "no place")
        rate(5)
        send()
        XCTAssertEqual(sent[0].form.photos, photos(0..<3))
    }

    func testPickedPhotosBelongToTheProductTheyWerePickedFor() {
        addsPhotos()
        open()
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }))
        screen.nextButton.sendActions(for: .touchUpInside)
        picking.removeFirst().resume(returning: photos(0..<1))
        pause()
        XCTAssertTrue(screen.photos.photos.isEmpty)
        screen.previousButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(screen.photos.photos, photos(0..<1))
    }

    func testTheReviewWaitsForThePhotosOnTheirWay() {
        addsPhotos()
        open()
        rate(4)
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }))
        XCTAssertFalse(screen.send.button.isEnabled)
        XCTAssertFalse(screen.send.isLoading, "off, not loading")
        screen.nextButton.sendActions(for: .touchUpInside)
        rate(5)
        XCTAssertFalse(screen.send.button.isEnabled, "of another product too")
        screen.previousButton.sendActions(for: .touchUpInside)
        screen.send.button.sendActions(for: .touchUpInside)
        pause()
        XCTAssertTrue(sent.isEmpty)
        picking.removeFirst().resume(returning: photos(0..<2))
        pause()
        XCTAssertTrue(screen.send.button.isEnabled)
        send()
        XCTAssertEqual(sent[0].form.photos, photos(0..<2))
    }

    func testAFailedPickerIsAnEmptyOne() {
        open()
        rate(4)
        var asked = 0
        screen.onAddPhotos = { @MainActor _ in
            asked += 1
            throw Failed()
        }
        screen.photos.onAdd?()
        XCTAssertFalse(screen.send.button.isEnabled)
        XCTAssertTrue(spin(until: { !self.screen.isPickingPhotos }))
        XCTAssertTrue(screen.send.button.isEnabled)
        XCTAssertTrue(screen.photos.photos.isEmpty)
        XCTAssertTrue(toasts.isEmpty)
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { asked == 2 }), "it may be asked again")
    }

    func testThePhotosOfAVanishedProductAreDropped() {
        addsPhotos()
        open()
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }))
        screen.items = items("b", "c")
        rate(4)
        picking.removeFirst().resume(returning: photos(0..<2))
        pause()
        XCTAssertNil(screen.drafts["a"])
        XCTAssertTrue(screen.photos.photos.isEmpty)
        XCTAssertTrue(screen.send.button.isEnabled)
        // The handler is taken away: nothing holds the button.
        screen.photos.onAdd?()
        XCTAssertTrue(spin(until: { !self.picking.isEmpty }))
        screen.onAddPhotos = nil
        XCTAssertTrue(screen.send.button.isEnabled)
    }

    /// The list of the recommendation and a photo over the form, really presented.
    private func openOverlays() -> UIViewController {
        openKeyed()
        let root = window.rootViewController!
        screen.presentViewer = { viewer in
            // As the kit does: the screen stays in the window under it.
            viewer.modalPresentationStyle = .overFullScreen
            root.present(viewer, animated: false)
        }
        rate(4)
        addsPhotos()
        pick(0..<2)
        return root
    }

    func testTheListAndThePhotosCloseWithTheirProductAndTheScreen() {
        let root = openOverlays()
        let cases: [(String, () -> Void)] = [
            ("the sending", { self.send(); self.answer(.error(nil)) }),
            ("another product", { self.screen.nextButton.sendActions(for: .touchUpInside); self.screen.previousButton.sendActions(for: .touchUpInside) }),
            ("a new list", { self.screen.items = self.items(self.screen.currentItem?.id == "x" ? "y" : "x", "z") }),
            ("another screen", { self.screen.removeFromSuperview(); root.view.addSubview(self.screen) }),
            ("another instance", { self.screen.attach(FakeSDK(shopId: "new-review-other")) })
        ]
        for (name, leave) in cases {
            if screen.draft.photos.isEmpty { rate(4); pick(0..<1) }
            screen.recommendField.onSelectTap?()
            XCTAssertTrue(screen.dropdown.isShown, name)
            leave()
            XCTAssertFalse(screen.dropdown.isShown, name)
            if screen.draft.photos.isEmpty { rate(4); pick(0..<1) }
            if screen.stars.filledStars == 0 { rate(4) }
            screen.photos.onPhotoTap?(0)
            XCTAssertTrue(spin(until: { root.presentedViewController is PersonalizationReviewPhotoViewer }), name)
            pause()
            XCTAssertNotNil(root.presentedViewController, "\(name): it is open till then")
            leave()
            XCTAssertTrue(spin(until: { root.presentedViewController == nil }), name)
            pause()
            XCTAssertNil(root.presentedViewController, "\(name): it does not open again")
            XCTAssertFalse(screen.dropdown.isShown, name)
        }
    }

    /// The form in a sheet of the host; `leave` comes while the viewer closes with its animation.
    private func sheetStays(_ leave: () -> Void, line: UInt = #line) {
        let root = UIViewController()
        let sheet = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        screen.items = items("a", "b")
        screen.attach(sdk)
        sheet.view.addSubview(screen)
        root.present(sheet, animated: false)
        XCTAssertTrue(spin(until: { self.screen.window != nil }), line: line)
        screen.presentViewer = { viewer in
            viewer.modalPresentationStyle = .overFullScreen
            sheet.present(viewer, animated: false)
        }
        rate(4)
        addsPhotos()
        pick(0..<1)
        write("Light", in: screen.advantagesField)
        screen.photos.onPhotoTap?(0)
        XCTAssertTrue(spin(until: { sheet.presentedViewController?.isBeingPresented == false }), line: line)
        let viewer = sheet.presentedViewController as? PersonalizationReviewPhotoViewer
        viewer?.close()
        XCTAssertEqual(viewer?.isBeingDismissed, true, line: line)
        leave()
        XCTAssertTrue(spin(until: { sheet.presentedViewController == nil }), line: line)
        spin(until: { false }, seconds: 0.6)
        XCTAssertTrue(root.presentedViewController === sheet, "the sheet of the host is closed too", line: line)
        root.dismiss(animated: false)
        spin(until: { root.presentedViewController == nil })
        screen.removeFromSuperview()
    }

    func testAViewerThatClosesDoesNotTakeTheSheetOfTheHost() {
        sheetStays { self.screen.nextButton.sendActions(for: .touchUpInside) }
        sheetStays { self.screen.items = self.items("b") }
        sheetStays { self.send() }
    }

    func testAPhotoIsRemovedOnItsTileAndInTheViewer() {
        addsPhotos()
        open()
        pick(0..<3)
        screen.photos.onRemove?(0)
        XCTAssertEqual(screen.photos.photos, photos(1..<3))
        screen.photos.onPhotoTap?(1)
        let viewer = viewers[0]
        XCTAssertEqual(viewer.selectedIndex, 1)
        viewer.onRemove?(1)
        XCTAssertEqual(screen.photos.photos, photos(1..<2))
        XCTAssertEqual(viewer.photos, photos(1..<2))
        XCTAssertEqual(screen.draft.photos, photos(1..<2))
    }

    // MARK: - The keyboard

    func testTheKeyboardKeepsTheFieldInSightAndTheButtonWithTheLastOne() {
        openKeyed()
        let keyboard = CGRect(x: 0, y: 874 - 336, width: 402, height: 336)
        for field in [screen.advantagesField, screen.commentField] {
            XCTAssertTrue(field.textView.becomeFirstResponder())
            spin(until: { false }, seconds: 0.4)
            NotificationCenter.default.post(
                name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keyboard)]
            )
            XCTAssertTrue(
                spin(until: { self.frame(field).maxY <= keyboard.minY - 15.5 && self.frame(field).minY >= 0 }, seconds: 2),
                "the field at \(frame(field))"
            )
        }
        XCTAssertTrue(spin(until: { self.frame(self.screen.send).maxY <= keyboard.minY - 15.5 }, seconds: 2), "Send at \(frame(screen.send))")
        screen.endEditing(true)
    }

    /// Types lines over a keyboard and gives the caret after each one.
    private func carets(_ size: CGSize, keyboard height: CGFloat, lines: Int = 6) -> [CGRect] {
        window.frame = CGRect(origin: .zero, size: size)
        openKeyed()
        screen.frame = CGRect(origin: .zero, size: size)
        window.layoutIfNeeded()
        let view = screen.commentField.textView
        XCTAssertTrue(view.becomeFirstResponder())
        spin(until: { false }, seconds: 0.4)
        let post = {
            NotificationCenter.default.post(
                name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: CGRect(x: 0, y: size.height - height, width: size.width, height: height))]
            )
        }
        var carets: [CGRect] = []
        for line in 0..<lines {
            view.insertText(line == 0 ? "line" : "\nline")
            window.layoutIfNeeded()
            // The simulator's own keyboard may have told of itself.
            post()
            spin(until: { false }, seconds: 0.4)
            view.insertText("s")
            window.layoutIfNeeded()
            carets.append(view.convert(view.caretRect(for: view.endOfDocument), to: screen))
        }
        return carets
    }

    func testTheLineThatIsWrittenIsOverTheKeyboardInAFieldThatDoesNotFit() {
        // Over six lines the field scrolls its text itself.
        for caret in carets(CGSize(width: 874, height: 402), keyboard: 210, lines: 9) {
            XCTAssertLessThanOrEqual(caret.maxY, 192, "the caret at \(caret)")
            XCTAssertGreaterThanOrEqual(caret.minY, 0, "the caret at \(caret)")
        }
        XCTAssertGreaterThan(frame(screen.commentField).height + 32, 192, "the whole field does not fit")
    }

    func testTheEndOfALongTextPutInAtOnceIsOverTheKeyboard() {
        _ = carets(CGSize(width: 874, height: 402), keyboard: 210, lines: 1)
        let view = screen.commentField.textView
        view.insertText(String(repeating: "\nline", count: 30))
        window.layoutIfNeeded()
        spin(until: { false }, seconds: 0.4)
        let caret = view.convert(view.caretRect(for: view.endOfDocument), to: screen)
        XCTAssertLessThanOrEqual(caret.maxY, 192, "the caret at \(caret)")
        XCTAssertGreaterThanOrEqual(caret.minY, 0, "the caret at \(caret)")
    }

    func testAFieldThatFitsStaysWholeOverTheKeyboard() {
        for caret in carets(CGSize(width: 402, height: 874), keyboard: 336) { XCTAssertLessThanOrEqual(caret.maxY, 538) }
        XCTAssertLessThanOrEqual(frame(screen.commentField).maxY, 538 - 15.5)
        XCTAssertGreaterThanOrEqual(frame(screen.commentField).minY, 0)
    }

    func testWhatTheKeyboardWritesOnLeavingIsNotTaken() {
        openKeyed()
        rate(4)
        XCTAssertTrue(screen.commentField.textView.becomeFirstResponder())
        write("Text", in: screen.commentField)
        let view = screen.commentField.textView
        let observer = NotificationCenter.default.addObserver(forName: UITextView.textDidEndEditingNotification, object: view, queue: nil) { _ in
            view.text = "Texture"
            NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: view)
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        send()
        XCTAssertEqual(sent[0].form.comment, "Text")
        XCTAssertEqual(screen.commentField.text, "Text")
        answer(.error(nil))
        XCTAssertEqual(screen.commentField.text, "Text")
    }

    func testATapPastTheFieldsHidesTheKeyboardAndOneInAFieldDoesNot() {
        open()
        XCTAssertFalse(screen.isOutsideFields(screen.commentField.textView))
        XCTAssertTrue(screen.isOutsideFields(screen.productBox))
        XCTAssertTrue(screen.isOutsideFields(screen.form))
    }

    // MARK: - The code, VoiceOver, the height

    func testTheCodeGoesOutOnEveryShowButNotWithoutAName() {
        open()
        XCTAssertEqual(reported, ["new_review"])
        screen.removeFromSuperview()
        screen.screenName = nil
        window.addSubview(screen)
        XCTAssertEqual(reported.count, 1)
    }

    func testVoiceOverNamesTheStarsAndTheFields() {
        open()
        XCTAssertEqual(screen.stars.accessibilityLabel, "Rating")
        XCTAssertEqual(screen.stars.accessibilityTraits, .adjustable)
        XCTAssertEqual(screen.advantagesField.textView.accessibilityLabel, "Advantages")
        XCTAssertEqual(screen.commentField.textView.accessibilityLabel, "Comment")
    }

    func testWithoutAScrollOfItsOwnTheHeightIsTheContents() {
        screen.isScrollEnabled = false
        screen.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(screen)
        NSLayoutConstraint.activate([
            screen.topAnchor.constraint(equalTo: window.topAnchor),
            screen.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            screen.widthAnchor.constraint(equalToConstant: 402)
        ])
        window.layoutIfNeeded()
        XCTAssertEqual(screen.bounds.height, frame(screen.navigation).maxY + 16, accuracy: 0.5)
    }
}
