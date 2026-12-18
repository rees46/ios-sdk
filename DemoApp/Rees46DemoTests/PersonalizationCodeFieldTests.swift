import XCTest
@testable import REES46

/// The code field: the cells in groups of three, or one group for a length not a multiple of three,
/// at the middle and narrower in a narrow field; only digits go in, a paste or an autofill fills the
/// cells, the backspace takes the last digit, `onComplete` comes once for a code, the error's cells and
/// message go with the next input, `clear()`, a disabled field and one element for VoiceOver.
final class PersonalizationCodeFieldTests: XCTestCase {

    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// What the keyboard, a paste or an autofill does: the field is asked to change `range`.
    @discardableResult
    private func type(_ text: String, in field: PersonalizationCodeField, replacing range: NSRange? = nil) -> Bool? {
        let end = field.code.utf16.count
        return field.input.delegate?.textField?(field.input, shouldChangeCharactersIn: range ?? NSRange(location: end, length: 0), replacementString: text)
    }

    private func backspace(in field: PersonalizationCodeField) {
        let end = field.code.utf16.count
        guard end > 0 else {
            type("", in: field, replacing: NSRange(location: 0, length: 0))
            return
        }
        type("", in: field, replacing: NSRange(location: end - 1, length: 1))
    }

    private func digits(_ field: PersonalizationCodeField) -> [String?] {
        field.cells.map(\.digit)
    }

    private func border(_ cell: CodeCell) -> String {
        KitTest.hex(cell.borderColor, KitTest.light)
    }

    /// In a key window, where the field can take the focus.
    private func show(_ field: PersonalizationCodeField) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        field.translatesAutoresizingMaskIntoConstraints = false
        root.view.addSubview(field)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: root.view.topAnchor, constant: 100),
            field.leadingAnchor.constraint(equalTo: root.view.leadingAnchor),
            field.widthAnchor.constraint(equalToConstant: 390)
        ])
        root.view.layoutIfNeeded()
        self.window = window
    }

    // MARK: - Input

    func testOnlyDigitsGoIn() {
        let field = PersonalizationCodeField()
        var changes: [String] = []
        field.onChange = { changes.append($0) }
        XCTAssertEqual(type("1", in: field), false, "the field shows the digits itself")
        type("a", in: field)
        type(" ", in: field)
        type("2", in: field)
        XCTAssertEqual(field.code, "12")
        type("-3x4", in: field)
        XCTAssertEqual(field.code, "1234", "a paste keeps its digits")
        type("٥", in: field)
        XCTAssertEqual(field.code, "12345", "a digit of another script is the digit")
        XCTAssertEqual(changes, ["1", "12", "1234", "12345"])
        XCTAssertEqual(digits(field), ["1", "2", "3", "4", "5", nil])
        XCTAssertEqual(field.input.text, "12345")
    }

    func testAPasteOfTheWholeCodeFillsTheCellsAndCompletesOnce() {
        let field = PersonalizationCodeField()
        var completed: [String] = []
        field.onComplete = { completed.append($0) }
        type("123 456", in: field)
        XCTAssertEqual(field.code, "123456")
        XCTAssertTrue(field.isComplete)
        XCTAssertEqual(completed, ["123456"])
        type("123456", in: field, replacing: NSRange(location: 0, length: 6))
        XCTAssertEqual(completed, ["123456"], "the same code again does not complete again")
        type("7", in: field)
        XCTAssertEqual(field.code, "123456", "a full field takes no more digits")
        XCTAssertEqual(completed, ["123456"])
        type("654321", in: field)
        XCTAssertEqual(completed, ["123456", "654321"], "another whole code replaces the code")
    }

    func testAnAutofillThatDoublesTheCodeTakesTheFirstDigits() {
        let field = PersonalizationCodeField()
        var completed: [String] = []
        field.onComplete = { completed.append($0) }
        type("1", in: field)
        type("123456123456", in: field)
        XCTAssertEqual(field.code, "123456", "a code as long as the field is the whole code, not an insertion")
        XCTAssertEqual(completed, ["123456"])
    }

    func testTypingDigitByDigitCompletesOnTheLast() {
        let field = PersonalizationCodeField()
        var completed: [String] = []
        field.onComplete = { completed.append($0) }
        for digit in "12345" { type(String(digit), in: field) }
        XCTAssertTrue(completed.isEmpty)
        XCTAssertFalse(field.isComplete)
        type("6", in: field)
        XCTAssertEqual(completed, ["123456"])
        backspace(in: field)
        XCTAssertEqual(field.code, "12345")
        type("6", in: field)
        XCTAssertEqual(completed, ["123456", "123456"], "a code typed again after a backspace is a new completion")
    }

    func testTheBackspaceTakesTheLastDigit() {
        let field = PersonalizationCodeField()
        type("123", in: field)
        backspace(in: field)
        XCTAssertEqual(field.code, "12")
        XCTAssertEqual(digits(field), ["1", "2", nil, nil, nil, nil])
        backspace(in: field)
        backspace(in: field)
        backspace(in: field)
        XCTAssertEqual(field.code, "")
    }

    func testTheCaretStaysAtTheEndAndWhatIsTypedGoesThere() throws {
        let field = PersonalizationCodeField()
        show(field)
        XCTAssertTrue(field.becomeFirstResponder())
        type("12", in: field)
        let input = field.input
        input.selectedTextRange = input.textRange(from: input.beginningOfDocument, to: input.beginningOfDocument)
        let selected = try XCTUnwrap(input.selectedTextRange)
        XCTAssertEqual(input.offset(from: input.beginningOfDocument, to: selected.start), 2, "the caret goes back to the end")
        XCTAssertTrue(selected.isEmpty)
        XCTAssertTrue(input.selectionRects(for: selected).isEmpty, "no selection handles")
        XCTAssertEqual(input.caretRect(for: selected.start), .zero, "no caret to drag")

        // Asked about another place, the field still adds at the end and takes the last digit away.
        type("3", in: field, replacing: NSRange(location: 0, length: 0))
        XCTAssertEqual(field.code, "123")
        type("45", in: field, replacing: NSRange(location: 1, length: 0))
        XCTAssertEqual(field.code, "12345")
        type("", in: field, replacing: NSRange(location: 0, length: 1))
        XCTAssertEqual(field.code, "1234")
        XCTAssertEqual(digits(field), ["1", "2", "3", "4", nil, nil])
    }

    func testTheErrorGoesWithTheNextInputDigitOrBackspace() throws {
        let field = PersonalizationCodeField()
        KitTest.fit(field, width: 390)
        type("123456", in: field)
        field.danger = true
        XCTAssertFalse(field.messageLabel.isHidden)
        XCTAssertEqual(field.messageLabel.attributedText?.string, "Wrong code")
        assertText(field.messageLabel, 18, 28, .regular, PersonalizationColor.semanticDanger)
        let style = try XCTUnwrap(field.messageLabel.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        XCTAssertEqual(style.alignment, .center)
        XCTAssertTrue(field.cells.allSatisfy { border($0) == KitTest.hex(PersonalizationColor.semanticDanger, KitTest.light) })

        backspace(in: field)
        XCTAssertFalse(field.danger)
        XCTAssertTrue(field.messageLabel.isHidden)
        XCTAssertTrue(field.cells.allSatisfy { border($0) == KitTest.hex(PersonalizationColor.lineInput, KitTest.light) })

        field.danger = true
        type("6", in: field)
        XCTAssertFalse(field.danger, "a digit takes the error away too")
    }

    func testTheErrorTextIsTheHosts() {
        let field = PersonalizationCodeField()
        field.errorText = "Неверный код"
        field.danger = true
        XCTAssertEqual(field.messageLabel.attributedText?.string, "Неверный код")
        field.errorText = nil
        XCTAssertEqual(field.messageLabel.attributedText?.string, "Wrong code")
        XCTAssertEqual(field.errorText, "Wrong code")
    }

    func testTheErrorTakesSpaceUnderTheCellsOnlyWhenShown() {
        let field = PersonalizationCodeField()
        XCTAssertEqual(KitTest.fit(field, width: 390).height, 56)
        let errorField = PersonalizationCodeField()
        errorField.danger = true
        let size = KitTest.fit(errorField, width: 390)
        let cells = KitTest.frame(errorField.cells[0], in: errorField)
        let message = KitTest.frame(errorField.messageLabel, in: errorField)
        XCTAssertEqual(message.minY - cells.maxY, 16, accuracy: 0.5)
        XCTAssertEqual(size.height, 56 + 16 + 28, accuracy: 1)
    }

    func testClearEmptiesTheFieldAndTakesTheErrorAwayWithoutCallbacks() {
        let field = PersonalizationCodeField()
        var calls = 0
        field.onChange = { _ in calls += 1 }
        field.onComplete = { _ in calls += 1 }
        field.code = "12a3456"
        XCTAssertEqual(field.code, "123456", "a code of the host: its digits")
        XCTAssertEqual(calls, 0, "a code of the host calls nothing")
        field.danger = true
        field.clear()
        XCTAssertEqual(field.code, "")
        XCTAssertFalse(field.danger)
        XCTAssertEqual(field.input.text, "")
        XCTAssertEqual(digits(field), Array(repeating: nil, count: 6))
        XCTAssertEqual(calls, 0)
    }

    func testADisabledFieldTakesNoInputAndShowsNoError() {
        let field = PersonalizationCodeField()
        type("12", in: field)
        field.danger = true
        field.isEnabled = false
        type("3", in: field)
        backspace(in: field)
        XCTAssertEqual(field.code, "12")
        XCTAssertTrue(field.danger, "the error waits for the field")
        XCTAssertTrue(field.messageLabel.isHidden)
        XCTAssertFalse(field.input.isUserInteractionEnabled)
        for cell in field.cells {
            assertColor(cell.backgroundColor, PersonalizationColor.backgroundInputDisabled)
            XCTAssertEqual(border(cell), KitTest.hex(PersonalizationColor.lineInput, KitTest.light))
        }
        assertText(field.cells[0].label, 24, 36, .regular, PersonalizationColor.textHint)
        field.isEnabled = true
        XCTAssertFalse(field.messageLabel.isHidden)
        assertColor(field.cells[0].backgroundColor, PersonalizationColor.backgroundInput)
    }

    func testALongerLengthKeepsTheDigitsAndAShorterOneCutsThem() {
        let field = PersonalizationCodeField()
        type("12345", in: field)
        field.length = 4
        XCTAssertEqual(field.code, "1234")
        XCTAssertEqual(field.cells.count, 4)
        XCTAssertTrue(field.isComplete)
        field.length = 0
        XCTAssertEqual(field.length, 1, "at least one digit")
        XCTAssertEqual(field.code, "1")
    }

    // MARK: - Look

    func testSixDigitsAreTwoGroupsOfThreeInTheMiddle() {
        let field = PersonalizationCodeField()
        KitTest.fit(field, width: 390)
        XCTAssertEqual(field.cells.count, 6)
        let frames = field.cells.map { KitTest.frame($0, in: field) }
        for frame in frames {
            XCTAssertEqual(frame.width, 36, accuracy: 0.5)
            XCTAssertEqual(frame.height, 56, accuracy: 0.5)
        }
        XCTAssertEqual(frames[1].minX - frames[0].maxX, 4, accuracy: 0.5)
        XCTAssertEqual(frames[2].minX - frames[1].maxX, 4, accuracy: 0.5)
        XCTAssertEqual(frames[3].minX - frames[2].maxX, 16, accuracy: 0.5, "the groups 16 apart")
        XCTAssertEqual(frames[5].minX - frames[4].maxX, 4, accuracy: 0.5)
        let width = 6 * 36 + 4 * 4 + 16
        XCTAssertEqual(frames[0].minX, (390 - CGFloat(width)) / 2, accuracy: 0.5, "in the middle")
        XCTAssertEqual(frames[5].maxX, (390 + CGFloat(width)) / 2, accuracy: 0.5)
    }

    func testFourDigitsAreOneGroup() {
        XCTAssertEqual(PersonalizationCodeField.groups(of: 4), [4])
        XCTAssertEqual(PersonalizationCodeField.groups(of: 5), [5])
        XCTAssertEqual(PersonalizationCodeField.groups(of: 9), [3, 3, 3])
        let field = PersonalizationCodeField(length: 4)
        KitTest.fit(field, width: 390)
        let frames = field.cells.map { KitTest.frame($0, in: field) }
        XCTAssertEqual(frames.count, 4)
        for index in 1..<4 {
            XCTAssertEqual(frames[index].minX - frames[index - 1].maxX, 4, accuracy: 0.5)
        }
        XCTAssertEqual(frames[3].maxX - frames[0].minX, 156, accuracy: 0.5)
        XCTAssertEqual(frames[0].minX, (390 - 156) / 2, accuracy: 0.5)
    }

    func testInANarrowFieldTheCellsGetNarrowerAllAlike() {
        let field = PersonalizationCodeField()
        KitTest.fit(field, width: 200)
        let frames = field.cells.map { KitTest.frame($0, in: field) }
        // 6 cells, four gaps of 4 and one of 16 in 200.
        for frame in frames {
            XCTAssertEqual(frame.width, (200 - 16 - 16) / 6, accuracy: 0.5)
            XCTAssertEqual(frame.height, 56, accuracy: 0.5)
        }
        XCTAssertEqual(frames[0].minX, 0, accuracy: 0.5)
        XCTAssertEqual(frames[5].maxX, 200, accuracy: 0.5)
    }

    func testTheCellsAreTheInputFieldsTokens() {
        let field = PersonalizationCodeField()
        KitTest.fit(field, width: 390)
        type("12", in: field)
        let cell = field.cells[0]
        XCTAssertEqual(cell.layer.cornerRadius, 12)
        XCTAssertEqual(cell.layer.borderWidth, 1)
        assertColor(cell.backgroundColor, PersonalizationColor.backgroundInput)
        XCTAssertEqual(cell.digit, "1")
        assertText(cell.label, 24, 36, .regular, PersonalizationColor.textPrimary)
        let empty = field.cells[2]
        XCTAssertNil(empty.digit)
        XCTAssertEqual(empty.label.attributedText?.string, "_")
        assertText(empty.label, 24, 36, .regular, PersonalizationColor.textHint)
        XCTAssertTrue(field.cells.allSatisfy { border($0) == KitTest.hex(PersonalizationColor.lineInput, KitTest.light) },
                      "no focus — no focused cell")
    }

    func testTheFocusedFieldMarksTheCellOfTheNextDigit() {
        let field = PersonalizationCodeField()
        show(field)
        XCTAssertTrue(field.becomeFirstResponder())
        XCTAssertTrue(field.isFirstResponder)
        let focus = KitTest.hex(PersonalizationColor.lineInputFocus, KitTest.light)
        let line = KitTest.hex(PersonalizationColor.lineInput, KitTest.light)
        XCTAssertEqual(field.cells.map(border), [focus, line, line, line, line, line])
        type("12", in: field)
        XCTAssertEqual(field.cells.map(border), [line, line, focus, line, line, line])
        type("3456", in: field)
        XCTAssertEqual(border(field.cells[5]), focus, "a full field keeps the last cell")
        field.resignFirstResponder()
        XCTAssertTrue(field.cells.allSatisfy { border($0) == line })
    }

    func testATouchAnywhereOnAnyCellFocusesTheField() {
        let field = PersonalizationCodeField()
        show(field)
        XCTAssertEqual(KitTest.frame(field.input, in: field), KitTest.frame(field.row, in: field), "the input is as large as the row of cells")
        for (index, cell) in field.cells.enumerated() {
            let bounds = cell.bounds.insetBy(dx: 1, dy: 1)
            for point in [CGPoint(x: bounds.midX, y: bounds.midY), CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.minY)] {
                let hit = field.hitTest(cell.convert(point, to: field), with: nil)
                XCTAssertTrue(hit === field.input || hit?.isDescendant(of: field.input) == true, "cell \(index) at \(point): \(String(describing: hit))")
            }
        }
    }

    // MARK: - The keyboard and VoiceOver

    func testTheKeyboardIsDigitsWithTheCodeFromTheSms() {
        let field = PersonalizationCodeField()
        XCTAssertEqual(field.input.keyboardType, .numberPad)
        XCTAssertEqual(field.input.textContentType, .oneTimeCode)
        XCTAssertEqual(field.input.autocorrectionType, .no)
        XCTAssertFalse(field.input.canPerformAction(#selector(UIResponderStandardEditActions.selectAll(_:)), withSender: nil))
        XCTAssertFalse(field.input.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
    }

    func testVoiceOverSeesOneFieldWithItsLabel() {
        let field = PersonalizationCodeField()
        XCTAssertEqual(field.accessibilityLabel, "Confirmation code")
        XCTAssertEqual(field.accessibilityElements?.count, 2)
        XCTAssertTrue(field.accessibilityElements?.first as AnyObject? === field.input)
        XCTAssertTrue(field.row.accessibilityElementsHidden, "the cells are not elements")
        field.accessibilityLabel = "Код из SMS"
        XCTAssertEqual(field.input.accessibilityLabel, "Код из SMS")
        field.accessibilityLabel = nil
        XCTAssertEqual(field.input.accessibilityLabel, "Confirmation code")
        type("12", in: field)
        XCTAssertEqual(field.input.text, "12", "the value is the digits typed")
    }

    func testTheDefaults() {
        XCTAssertEqual(PersonalizationCodeField.defaultLength, 6)
        XCTAssertEqual(PersonalizationCodeField.defaultErrorText, "Wrong code")
        XCTAssertEqual(PersonalizationCodeField().length, 6)
    }
}
