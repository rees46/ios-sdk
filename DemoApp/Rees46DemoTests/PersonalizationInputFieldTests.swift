import XCTest
@testable import REES46

/// The input field: the box of every type and size, its colours by state, the label and the message
/// around it, the number with its buttons and limits, and the password with its eye.
final class PersonalizationInputFieldTests: XCTestCase {

    private var window: UIWindow!

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    /// In a window, where a field can take the focus.
    private func show(_ field: PersonalizationInputField) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        field.translatesAutoresizingMaskIntoConstraints = false
        root.view.addSubview(field)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: root.view.topAnchor, constant: 100),
            field.leadingAnchor.constraint(equalTo: root.view.leadingAnchor, constant: 16),
            field.widthAnchor.constraint(equalToConstant: 320)
        ])
        root.view.layoutIfNeeded()
        self.window = window
    }

    private func box(_ field: PersonalizationInputField) -> UIView {
        field.textField.superview?.superview ?? field
    }

    private func icons(_ field: PersonalizationInputField) -> [PersonalizationIconControl] {
        KitTest.visible(PersonalizationIconControl.self, in: field)
    }

    private func textColor(_ field: PersonalizationInputField) -> UIColor? {
        field.textField.defaultTextAttributes[.foregroundColor] as? UIColor
    }

    /// The border of the box, which is fixed for the theme of the field: the tests run in the light one.
    private func assertBorder(_ field: PersonalizationInputField, _ token: UIColor, file: StaticString = #filePath, line: UInt = #line) {
        let border = box(field).layer.borderColor.map(UIColor.init(cgColor:)) ?? .clear
        XCTAssertEqual(KitTest.hex(border, field.traitCollection), KitTest.hex(token, field.traitCollection), file: file, line: line)
    }

    // MARK: - Box

    func testEveryTypeHasTheHeightsAndThePaddingsOfTheDesign() {
        let sizes: [(PersonalizationInputField.Size, height: CGFloat, radius: CGFloat, icon: CGFloat)] = [
            (.lg, 56, 12, 32), (.md, 40, 10, 24), (.sm, 32, 8, 24)
        ]
        // Leading and trailing padding by type, for LG, MD and SM.
        let paddings: [(PersonalizationInputField.FieldType, leading: [CGFloat], trailing: [CGFloat])] = [
            (.search, [12, 8, 4], [12, 8, 4]),
            (.number, [12, 8, 4], [12, 8, 4]),
            (.input, [16, 12, 12], [16, 12, 12]),
            (.select, [16, 12, 8], [12, 8, 4]),
            (.password, [16, 12, 12], [12, 8, 4])
        ]
        for (index, size) in sizes.enumerated() {
            for (type, leading, trailing) in paddings {
                let field = PersonalizationInputField(size: size.0, type: type)
                field.text = "1"
                XCTAssertEqual(KitTest.fit(field, width: 320).height, size.height, "\(size.0) \(type)")
                XCTAssertEqual(box(field).layer.cornerRadius, size.radius, "\(size.0) \(type)")
                let content = KitTest.visible(UIControl.self, in: box(field))
                let frames = content.map { KitTest.frame($0, in: box(field)) }
                XCTAssertEqual(frames.map(\.minX).min(), leading[index], "\(size.0) \(type): leading")
                XCTAssertEqual(320 - (frames.map(\.maxX).max() ?? 0), trailing[index], "\(size.0) \(type): trailing")
                for icon in icons(field) {
                    XCTAssertEqual(icon.bounds.size, CGSize(width: size.icon, height: size.icon), "\(size.0) \(type)")
                }
            }
        }
    }

    func testTheOldInitialiserStaysAndHasNoCaptions() {
        let field = PersonalizationInputField(size: .md, type: .input, placeholder: "Name")
        XCTAssertNil(field.label)
        XCTAssertNil(field.message)
        XCTAssertFalse(field.danger)
        XCTAssertEqual(KitTest.texts(in: field).filter { $0 != "Name" }, [])
        XCTAssertEqual(KitTest.fit(field, width: 320).height, 40)
    }

    // MARK: - Colours

    func testTheIconsKeepTheColoursOfTheDesignInEveryState() {
        let search = PersonalizationInputField(size: .md, type: .search, placeholder: "Search")
        assertColor(icons(search)[0].tintColor, PersonalizationColor.textSecondary, "the magnifier of an empty field")
        assertColor(textColor(search), PersonalizationColor.textHint)
        search.text = "shoes"
        assertColor(icons(search)[0].tintColor, PersonalizationColor.textSecondary, "the magnifier of a filled field")
        assertColor(icons(search)[1].tintColor, PersonalizationColor.textHint, "the cross")
        assertColor(textColor(search), PersonalizationColor.textPrimary)

        let select = PersonalizationInputField(size: .md, type: .select, placeholder: "Size")
        assertColor(icons(select)[0].tintColor, PersonalizationColor.textHint)
        select.text = "42"
        assertColor(icons(select)[0].tintColor, PersonalizationColor.textHint)
    }

    func testTheDisabledLookIsTheSameForEveryType() {
        for type in [PersonalizationInputField.FieldType.search, .input, .select, .number, .password] {
            let field = PersonalizationInputField(size: .md, type: type, label: "Label", message: "Message")
            field.text = "1"
            assertColor(box(field).backgroundColor, PersonalizationColor.backgroundInput, "\(type)")
            field.isEnabled = false
            assertColor(box(field).backgroundColor, PersonalizationColor.backgroundInputDisabled, "\(type)")
            assertColor(textColor(field), PersonalizationColor.textHint, "\(type)")
            assertBorder(field, PersonalizationColor.lineInput)
            assertText(KitTest.label("Label", in: field), 16, 20, .medium, PersonalizationColor.textHint)
            assertText(KitTest.label("Message", in: field), 16, 20, .regular, PersonalizationColor.textHint)
            XCTAssertFalse(field.textField.isEnabled, "\(type)")
        }
        let number = PersonalizationInputField(size: .md, type: .number)
        number.isEnabled = false
        XCTAssertTrue(icons(number).allSatisfy { !$0.isEnabled })
        icons(number).forEach { assertColor($0.tintColor, PersonalizationColor.textHint) }
    }

    func testDangerColoursTheBorderTheLabelAndTheMessageAndSurvivesTheFocus() {
        let field = PersonalizationInputField(size: .lg, type: .input, label: "Email", message: "Wrong address", danger: true)
        show(field)
        assertBorder(field, PersonalizationColor.semanticDanger)
        assertText(KitTest.label("Email", in: field), 18, 24, .medium, PersonalizationColor.semanticDanger)
        assertText(KitTest.label("Wrong address", in: field), 18, 24, .regular, PersonalizationColor.semanticDanger)

        field.textField.becomeFirstResponder()
        assertBorder(field, PersonalizationColor.semanticDanger)
        field.danger = false
        assertBorder(field, PersonalizationColor.lineInputFocus)
        field.textField.resignFirstResponder()
        assertBorder(field, PersonalizationColor.lineInput)
        field.danger = true
        field.isEnabled = false
        assertBorder(field, PersonalizationColor.lineInput)
    }

    // MARK: - Label and message

    func testTheLabelAndTheMessageStandAroundTheBox() {
        let sizes: [(PersonalizationInputField.Size, label: CGFloat, box: CGFloat, message: CGFloat)] = [
            (.lg, 32, 56, 28), (.md, 28, 40, 24), (.sm, 24, 32, 20)
        ]
        for size in sizes {
            let field = PersonalizationInputField(size: size.0, type: .input, label: "Label", message: "Message")
            XCTAssertEqual(KitTest.fit(field, width: 320).height, size.label + size.box + size.message, "\(size.0)")
            XCTAssertEqual(box(field).frame.minY, size.label, "\(size.0)")
            XCTAssertEqual(box(field).frame.height, size.box, "\(size.0)")
        }
        let field = PersonalizationInputField(size: .md, type: .input, label: "Label", message: "Message")
        field.label = ""
        field.message = nil
        XCTAssertEqual(KitTest.fit(field, width: 320).height, 40)
    }

    func testTheSeparateLabelAndMessage() {
        let sizes: [(PersonalizationInputField.Size, font: CGFloat, line: CGFloat)] = [(.lg, 18, 24), (.md, 16, 20), (.sm, 14, 16)]
        let states: [(PersonalizationFieldState, UIColor)] = [
            (.normal, PersonalizationColor.textSecondary), (.danger, PersonalizationColor.semanticDanger), (.disabled, PersonalizationColor.textHint)
        ]
        for size in sizes {
            for (state, color) in states {
                let label = PersonalizationFieldLabel(text: "Label", size: size.0, state: state)
                let message = PersonalizationFieldMessage(text: "Message", size: size.0, state: state)
                XCTAssertEqual(KitTest.fit(label).height, size.line + 8)
                XCTAssertEqual(KitTest.fit(message).height, size.line + 4)
                assertText(KitTest.label("Label", in: label), size.font, size.line, .medium, color)
                assertText(KitTest.label("Message", in: message), size.font, size.line, .regular, color)
            }
        }
    }

    // MARK: - Number

    func testTheButtonsStepTheNumberWithinTheLimits() {
        let field = PersonalizationInputField(size: .md, type: .number)
        field.minimum = 1
        field.maximum = 3
        field.number = 1
        var numbers: [Double?] = []
        var texts: [String] = []
        field.onNumberChange = { numbers.append($0) }
        field.onTextChange = { texts.append($0) }
        let (minus, plus) = (icons(field)[0], icons(field)[1])
        XCTAssertFalse(minus.isEnabled, "at the lower limit")
        assertColor(minus.tintColor, PersonalizationColor.textHint)
        assertColor(plus.tintColor, PersonalizationColor.textSecondary)

        plus.sendActions(for: .touchUpInside)
        plus.sendActions(for: .touchUpInside)
        XCTAssertEqual(field.text, "3")
        XCTAssertFalse(plus.isEnabled, "at the upper limit")
        XCTAssertTrue(minus.isEnabled)
        minus.sendActions(for: .touchUpInside)

        XCTAssertEqual(numbers, [2, 3, 2])
        XCTAssertEqual(texts, ["2", "3", "2"])
        XCTAssertEqual(field.number, 2)
    }

    func testAFractionalStepAndANumberSetByTheHost() {
        let field = PersonalizationInputField(size: .md, type: .number)
        var reports = 0
        field.onNumberChange = { _ in reports += 1 }
        field.step = 0.1
        field.number = 0.2
        XCTAssertEqual(field.textField.keyboardType, .decimalPad)
        icons(field)[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(field.number ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertEqual(field.text?.count, 3, "no binary tail")
        XCTAssertEqual(reports, 1)

        field.step = 1
        XCTAssertEqual(field.textField.keyboardType, .numberPad)
        field.maximum = 5
        field.number = 40
        XCTAssertEqual(field.text, "5", "kept within the limits")
        field.number = nil
        XCTAssertEqual(field.text, "")
        XCTAssertEqual(reports, 1, "the host knows what it has set")
    }

    func testATypedNumberIsBroughtToTheLimitsWhenTheFieldLosesTheFocus() {
        let field = PersonalizationInputField(size: .md, type: .number)
        field.minimum = 5
        show(field)
        var numbers: [Double?] = []
        field.onNumberChange = { numbers.append($0) }
        field.textField.becomeFirstResponder()
        field.textField.text = "2"
        field.textField.sendActions(for: .editingChanged)
        XCTAssertEqual(field.text, "2", "not while typing")
        field.textField.resignFirstResponder()

        XCTAssertEqual(field.text, "5")
        XCTAssertEqual(numbers, [2, 5])
    }

    func testTheNumberStandsInTheMiddle() {
        let field = PersonalizationInputField(size: .lg, type: .number)
        field.number = 1
        let paragraph = field.textField.defaultTextAttributes[.paragraphStyle] as? NSParagraphStyle
        XCTAssertEqual(paragraph?.alignment, .center)
        field.type = .input
        let plain = field.textField.defaultTextAttributes[.paragraphStyle] as? NSParagraphStyle
        XCTAssertNotEqual(plain?.alignment, .center)
        XCTAssertEqual(field.textField.keyboardType, .default)
    }

    // MARK: - Password

    func testTheEyeShowsThePasswordAndTurnsBrand() {
        let field = PersonalizationInputField(size: .md, type: .password)
        field.text = "secret"
        let eye = icons(field)[0]
        XCTAssertTrue(field.textField.isSecureTextEntry)
        XCTAssertEqual(eye.icon, PersonalizationIcons.eyeSlash)
        assertColor(eye.tintColor, PersonalizationColor.textHint)
        XCTAssertEqual(eye.accessibilityLabel, "Show password")

        eye.sendActions(for: .touchUpInside)
        XCTAssertTrue(field.isPasswordVisible)
        XCTAssertFalse(field.textField.isSecureTextEntry)
        assertColor(eye.tintColor, PersonalizationColor.textBrand)
        XCTAssertEqual(eye.accessibilityLabel, "Hide password")
        XCTAssertEqual(field.text, "secret")

        eye.sendActions(for: .touchUpInside)
        XCTAssertTrue(field.textField.isSecureTextEntry)
        field.type = .input
        XCTAssertFalse(field.textField.isSecureTextEntry)
    }

    func testAnInputTheHostMadeSecureStaysSecure() {
        let field = PersonalizationInputField(size: .md, type: .input)
        field.textField.isSecureTextEntry = true
        field.size = .lg
        field.danger = true
        XCTAssertTrue(field.textField.isSecureTextEntry)
    }

    // MARK: - Many lines

    func testAFieldOfManyLinesIsTwoAndAHalfLinesAtLeast() {
        for (size, height) in [(PersonalizationInputField.Size.lg, CGFloat(104)), (.md, 76), (.sm, 68)] {
            let field = PersonalizationInputField(size: size, type: .input, placeholder: "Value", multiline: true)
            XCTAssertEqual(KitTest.fit(field, width: 320).height, height, "\(size)")
            field.text = "One line"
            field.superview?.layoutIfNeeded()
            XCTAssertEqual(field.bounds.height, height, "\(size)")
        }
    }

    func testItGrowsWithTheTextUpToSixLinesAndThenScrollsInside() {
        let field = PersonalizationInputField(size: .md, type: .input, multiline: true)
        show(field)
        func height(_ lines: Int) -> CGFloat {
            field.text = Array(repeating: "Line", count: lines).joined(separator: "\n")
            for _ in 0..<2 { window.layoutIfNeeded() }
            return field.bounds.height
        }
        XCTAssertEqual(height(2), 76, accuracy: 0.5)
        XCTAssertEqual(height(4), 16 + 24 * 4, accuracy: 1)
        XCTAssertEqual(height(6), 16 + 24 * 6, accuracy: 1)
        XCTAssertFalse(field.textView.isScrollEnabled)
        XCTAssertEqual(height(9), 16 + 24 * 6, accuracy: 1)
        XCTAssertTrue(field.textView.isScrollEnabled)
        XCTAssertEqual(height(1), 76, accuracy: 0.5)
        XCTAssertEqual(field.textView.frame.minY, 0, accuracy: 0.5, "the text is at the top")
    }

    func testTheLooksOfManyLinesAreThoseOfOne() {
        let field = PersonalizationInputField(size: .md, type: .input, placeholder: "Value", label: "Label", message: "Message", multiline: true)
        show(field)
        let box = field.textView.superview?.superview
        let hint = KitTest.label("Value", in: field).map { KitTest.frame($0, in: field).minY } ?? 0
        XCTAssertEqual(hint, KitTest.frame(field.textView, in: field).minY + field.textView.textContainerInset.top, accuracy: 0.5, "where the text will be")
        XCTAssertEqual(field.bounds.height, 28 + 76 + 24, accuracy: 0.5)
        assertColor(box?.backgroundColor, PersonalizationColor.backgroundInput)
        field.text = "Text"
        XCTAssertNil(KitTest.label("Value", in: field), "the hint goes away")
        XCTAssertEqual(field.textView.textStorage.string, "Text")
        assertColor(field.textView.textStorage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor, PersonalizationColor.textPrimary)
        field.danger = true
        let border = { box?.layer.borderColor.map(UIColor.init(cgColor:)) ?? .clear }
        XCTAssertEqual(KitTest.hex(border(), field.traitCollection), KitTest.hex(PersonalizationColor.semanticDanger, field.traitCollection))
        field.danger = false
        field.textView.becomeFirstResponder()
        XCTAssertEqual(KitTest.hex(border(), field.traitCollection), KitTest.hex(PersonalizationColor.lineInputFocus, field.traitCollection))
        field.textView.resignFirstResponder()
        field.isEnabled = false
        XCTAssertFalse(field.textView.isEditable)
        assertColor(box?.backgroundColor, PersonalizationColor.backgroundInputDisabled)
        assertColor(field.textView.textStorage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor, PersonalizationColor.textHint)
        XCTAssertEqual(field.textView.accessibilityLabel, "Label")
    }

    func testTheTextMovesBetweenOneLineAndManyAndIsReported() {
        let field = PersonalizationInputField(size: .md, type: .input)
        var texts: [String] = []
        field.onTextChange = { texts.append($0) }
        field.text = "Text"
        field.multiline = true
        XCTAssertEqual(field.textView.text, "Text")
        XCTAssertTrue(field.textField.isHidden)
        XCTAssertFalse(field.textView.isHidden)
        field.textView.text = "First\nSecond"
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: field.textView)
        XCTAssertEqual(field.text, "First\nSecond")
        XCTAssertEqual(texts, ["First\nSecond"])

        field.type = .search
        XCTAssertFalse(field.textField.isHidden, "only the input type has many lines")
        XCTAssertTrue(field.textView.isHidden)
        XCTAssertEqual(KitTest.fit(PersonalizationInputField(size: .md, type: .select, multiline: true), width: 320).height, 40)
    }

    // MARK: - Search, select, VoiceOver

    func testTheCrossClearsTheSearch() {
        let field = PersonalizationInputField(size: .md, type: .search)
        field.text = "shoes"
        var cleared = 0
        var texts: [String] = []
        field.onClear = { cleared += 1 }
        field.onTextChange = { texts.append($0) }
        icons(field)[1].sendActions(for: .touchUpInside)

        XCTAssertEqual(field.text, "")
        XCTAssertEqual(cleared, 1)
        XCTAssertEqual(texts, [""])
        XCTAssertEqual(icons(field).count, 1, "nothing to clear, no cross")
    }

    func testVoiceOverHearsTheLabelAndTheButtons() {
        let field = PersonalizationInputField(size: .md, type: .number, label: "Quantity")
        XCTAssertEqual(field.textField.accessibilityLabel, "Quantity")
        XCTAssertEqual(icons(field).map(\.accessibilityLabel), ["Decrease", "Increase"])
        field.decreaseLabel = "Меньше"
        XCTAssertEqual(icons(field)[0].accessibilityLabel, "Меньше")

        field.label = nil
        XCTAssertNil(field.textField.accessibilityLabel)
        field.textField.accessibilityLabel = "Host's own"
        field.number = 4
        field.danger = true
        XCTAssertEqual(field.textField.accessibilityLabel, "Host's own")

        let select = PersonalizationInputField(size: .md, type: .select, placeholder: "Size", label: "Your size")
        select.text = "42"
        let box = box(select)
        XCTAssertTrue(box.isAccessibilityElement)
        XCTAssertEqual(box.accessibilityLabel, "Your size")
        XCTAssertEqual(box.accessibilityValue, "42")
        XCTAssertEqual(box.accessibilityTraits, .button)
    }

    func testAnInputFieldShowsTheHostsPictureAtTheEnd() throws {
        let field = PersonalizationInputField(size: .md, type: .input, label: "Phone")
        field.text = "+7 900 123-45-67"
        _ = KitTest.fit(field, width: 320)
        XCTAssertTrue(icons(field).isEmpty, "no picture, no end")

        field.iconEnd = PersonalizationIcons.checkRosette
        field.iconEndColor = PersonalizationColor.semanticSuccess
        field.iconEndLabel = "Verified"
        XCTAssertEqual(KitTest.fit(field, width: 320).height, 20 + 8 + 40, "the field keeps its height")
        let icon = try XCTUnwrap(icons(field).first)
        XCTAssertEqual(icon.icon, PersonalizationIcons.checkRosette)
        XCTAssertEqual(icon.bounds.size, CGSize(width: 24, height: 24), "the size of the field's icons")
        XCTAssertEqual(box(field).bounds.width - KitTest.frame(icon, in: box(field)).maxX, 12, accuracy: 0.5, "the Input's padding at the end")
        assertColor(icon.tintColor, PersonalizationColor.semanticSuccess)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.addSubview(field.superview ?? field)
        window.makeKeyAndVisible()
        XCTAssertFalse(field.textField.isFirstResponder)
        icon.sendActions(for: .touchUpInside)
        XCTAssertTrue(field.textField.isFirstResponder, "a tap on the picture focuses the field")
        XCTAssertEqual(field.text, "+7 900 123-45-67", "and does nothing else")
        field.textField.resignFirstResponder()
        window.isHidden = true
        XCTAssertTrue(icon.isAccessibilityElement)
        XCTAssertEqual(icon.accessibilityLabel, "Verified")
        XCTAssertEqual(icon.accessibilityTraits, .image)

        field.iconEndLabel = nil
        XCTAssertFalse(icon.isAccessibilityElement, "without a label VoiceOver skips it")
        field.iconEndColor = nil
        assertColor(icon.tintColor, PersonalizationColor.textHint, "the field's icon colour by default")
        field.iconEnd = nil
        XCTAssertTrue(icons(field).isEmpty)

        let search = PersonalizationInputField(size: .md, type: .search)
        search.iconEnd = PersonalizationIcons.checkRosette
        search.text = "x"
        XCTAssertEqual(icons(search).map(\.icon), [PersonalizationIcons.magnifier, PersonalizationIcons.cross], "another type keeps its own end")
        search.type = .input
        XCTAssertEqual(icons(search).map(\.icon), [PersonalizationIcons.checkRosette], "an Input shows it")
        XCTAssertTrue(icons(search)[0].isUserInteractionEnabled, "a tap on it focuses the field")
        search.type = .password
        let eye = try XCTUnwrap(icons(search).first)
        XCTAssertEqual(eye.icon, PersonalizationIcons.eyeSlash)
        XCTAssertTrue(eye.isUserInteractionEnabled, "the eye is a button again")
        XCTAssertTrue(eye.isAccessibilityElement)
        XCTAssertEqual(eye.accessibilityTraits, .button)
    }
}
