import XCTest
@testable import REES46

/// The controls a choice is made with: the checkbox and the radio with their labels, the toggle and
/// the button group — sizes, colours of every state, what VoiceOver hears and what a tap reports.
final class PersonalizationChoiceTests: XCTestCase {

    // MARK: - Checkbox with label

    func testTheCheckboxLabelHasTwoSizes() {
        for (size, font) in [(PersonalizationCheckboxWithLabel.Size.md, CGFloat(16)), (.sm, 14)] {
            let checkbox = PersonalizationCheckboxWithLabel(text: "Label", size: size)
            XCTAssertEqual(KitTest.fit(checkbox).height, 20, "\(size)")
            assertText(KitTest.label("Label", in: checkbox), font, 20, .regular, PersonalizationColor.textPrimary)
            XCTAssertEqual(KitTest.frame(KitTest.views(UILabel.self, in: checkbox)[0], in: checkbox).minX, 28, accuracy: 0.01, "\(size): 20 and 8")
        }
        XCTAssertEqual(PersonalizationCheckboxWithLabel(text: "Label", state: .checked).size, .md)
    }

    func testALongLabelWrapsWithTheBoxAtTheFirstLine() {
        let control = PersonalizationCheckboxWithLabel(text: "I agree to the processing of personal data under the privacy policy")
        let size = KitTest.fit(control, width: 200)
        XCTAssertGreaterThan(size.height, 40, "more than one line")
        let label = KitTest.views(UILabel.self, in: control)[0]
        XCTAssertEqual(KitTest.frame(label, in: control).height, size.height, accuracy: 0.5, "the whole text")
        let box = KitTest.views(PersonalizationCheckbox.self, in: control)[0]
        XCTAssertEqual(KitTest.frame(box, in: control).minY, 0, accuracy: 0.5, "the box at the first line")
        XCTAssertEqual(KitTest.frame(box, in: control).height, 20, accuracy: 0.5)
    }

    func testTheDisabledCheckboxIsGreyWithAHintLabelAndAFadedMark() {
        let control = PersonalizationCheckboxWithLabel(text: "Label", state: .checked)
        control.isEnabled = false
        let checkbox = KitTest.views(PersonalizationCheckbox.self, in: control)[0]

        assertColor(checkbox.fillColor, PersonalizationColor.buttonPrimaryDisabled)
        assertColor(checkbox.glyphColor, PersonalizationColor.textLightHint)
        assertText(KitTest.label("Label", in: control), 16, 20, .regular, PersonalizationColor.textHint)

        control.checkState = .unchecked
        assertColor(checkbox.fillColor, PersonalizationColor.backgroundInputDisabled)
        assertColor(checkbox.borderColor, PersonalizationColor.lineInput)
    }

    func testVoiceOverHearsTheLabelAndTheStateOfTheCheckbox() {
        let control = PersonalizationCheckboxWithLabel(text: "In stock")
        XCTAssertTrue(control.isAccessibilityElement)
        XCTAssertEqual(control.accessibilityLabel, "In stock")
        XCTAssertEqual(control.accessibilityTraits, .button)

        control.sendActions(for: .touchUpInside)
        XCTAssertEqual(control.checkState, .checked)
        XCTAssertEqual(control.accessibilityTraits, [.button, .selected])

        control.isEnabled = false
        XCTAssertEqual(control.accessibilityTraits, [.button, .selected, .notEnabled])
    }

    // MARK: - Button group

    private func segments(_ group: PersonalizationButtonGroup) -> [UIControl] {
        KitTest.views(UIControl.self, in: group)
    }

    func testTextSegmentsHaveTheSizesOfTheDesign() {
        let sizes: [(PersonalizationButtonGroup.Size, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (.md, 40, 10, 36, 16, 16), (.sm, 32, 8, 28, 12, 14)
        ]
        for (size, height, radius, segment, padding, font) in sizes {
            let group = PersonalizationButtonGroup(items: [.init(text: "One"), .init(text: "Two")], size: size)
            XCTAssertEqual(KitTest.fit(group).height, height, "\(size)")
            XCTAssertEqual(group.layer.cornerRadius, radius, "\(size)")
            XCTAssertEqual(segments(group).map(\.bounds.height), [segment, segment], "\(size)")
            XCTAssertEqual(segments(group).map(\.layer.cornerRadius), [size == .md ? 8 : 6, size == .md ? 8 : 6])
            XCTAssertEqual(KitTest.label("One", in: group)?.frame.minX ?? 0, padding, accuracy: 0.01, "\(size)")
            assertText(KitTest.label("One", in: group), font, 24, .semibold, PersonalizationColor.textLightPrimary)
            assertText(KitTest.label("Two", in: group), font, 24, .semibold, PersonalizationColor.textHint)
        }
    }

    func testThePrimaryAndTheSecondaryViewOfTheActiveSegment() {
        let group = PersonalizationButtonGroup(items: [.init(text: "One"), .init(text: "Two")])
        assertColor(segments(group)[0].backgroundColor, PersonalizationColor.brandPrimary)
        assertColor(segments(group)[1].backgroundColor, PersonalizationColor.backgroundTransparent)
        assertColor(group.backgroundColor, PersonalizationColor.buttonSecondary)

        group.view = .secondary
        assertColor(segments(group)[0].backgroundColor, PersonalizationColor.buttonSecondaryFocus)
        assertText(KitTest.label("One", in: group), 16, 24, .semibold, PersonalizationColor.textPrimary)
        assertText(KitTest.label("Two", in: group), 16, 24, .semibold, PersonalizationColor.textHint)
    }

    func testIconSegmentsKeepTheirSizesAndSwapTheActiveIcon() {
        let plain = PersonalizationIcons.list
        let filled = PersonalizationIcons.listFill
        for (size, side) in [(PersonalizationButtonGroup.Size.md, CGFloat(36)), (.sm, 24)] {
            let group = PersonalizationButtonGroup(items: [.init(icon: PersonalizationIcons.grid2x2), .init(icon: plain, activeIcon: filled)], size: size)
            KitTest.fit(group)
            XCTAssertEqual(segments(group).map(\.bounds.size), [CGSize(width: side, height: side), CGSize(width: side, height: side)])
            let icon = KitTest.views(UIImageView.self, in: segments(group)[1]).first
            XCTAssertEqual(icon?.image, plain)
            assertColor(icon?.tintColor, PersonalizationColor.textHint)
            group.selectedIndex = 1
            XCTAssertEqual(icon?.image, filled)
            assertColor(icon?.tintColor, PersonalizationColor.textLightPrimary)
        }
    }

    func testATapSelectsASegmentAndIsReported() {
        let group = PersonalizationButtonGroup(items: [.init(text: "One"), .init(text: "Two")])
        var selected: [Int] = []
        group.onSelected = { selected.append($0) }
        XCTAssertEqual(segments(group).map(\.accessibilityLabel), ["One", "Two"])
        XCTAssertEqual(segments(group).map(\.accessibilityTraits), [[.button, .selected], .button])

        segments(group)[1].sendActions(for: .touchUpInside)

        XCTAssertEqual(group.selectedIndex, 1)
        XCTAssertEqual(selected, [1])
        XCTAssertEqual(segments(group).map(\.accessibilityTraits), [.button, [.button, .selected]])
    }

    // MARK: - Toggle

    func testTheToggleSizesAndTheKnob() {
        let sizes: [(PersonalizationToggle.Size, CGSize, knob: CGFloat)] = [
            (.md, CGSize(width: 56, height: 32), 24), (.sm, CGSize(width: 42, height: 24), 16)
        ]
        for (size, bounds, knob) in sizes {
            let toggle = PersonalizationToggle(size: size)
            XCTAssertEqual(KitTest.fit(toggle), bounds, "\(size)")
            XCTAssertEqual(toggle.layer.cornerRadius, bounds.height / 2)
            XCTAssertEqual(toggle.subviews[0].frame, CGRect(x: 4, y: 4, width: knob, height: knob), "\(size): off")
            toggle.checked = true
            toggle.layoutIfNeeded()
            XCTAssertEqual(toggle.subviews[0].frame.maxX, bounds.width - 4, "\(size): on")
            XCTAssertEqual(toggle.subviews[0].frame.width, knob, "\(size): not stretched")
        }
    }

    func testTheToggleColoursAndTheDisabledOpacity() {
        let toggle = PersonalizationToggle()
        assertColor(toggle.backgroundColor, PersonalizationColor.neutralSubtle)
        assertColor(toggle.subviews[0].backgroundColor, PersonalizationColor.textHint)
        toggle.checked = true
        assertColor(toggle.backgroundColor, PersonalizationColor.brandPrimary)
        assertColor(toggle.subviews[0].backgroundColor, PersonalizationColor.textLightPrimary)
        XCTAssertEqual(toggle.alpha, 1)
        toggle.isEnabled = false
        XCTAssertEqual(toggle.alpha, 0.55, accuracy: 0.001)
        assertColor(toggle.backgroundColor, PersonalizationColor.brandPrimary, "the colours stay")
    }

    func testATapTogglesAndAValueSetByTheHostIsNotReported() {
        let toggle = PersonalizationToggle()
        var reports: [Bool] = []
        toggle.onChange = { reports.append($0) }
        toggle.checked = true
        XCTAssertEqual(reports, [])
        toggle.sendActions(for: .touchUpInside)
        toggle.sendActions(for: .touchUpInside)
        XCTAssertEqual(reports, [false, true])
    }

    func testTheSmallToggleHasA44TouchTargetAndASwitchRole() {
        let toggle = PersonalizationToggle(size: .sm)
        KitTest.fit(toggle)
        XCTAssertTrue(toggle.point(inside: CGPoint(x: 21, y: -9), with: nil))
        XCTAssertTrue(toggle.point(inside: CGPoint(x: 42.5, y: 12), with: nil))
        XCTAssertFalse(toggle.point(inside: CGPoint(x: 21, y: -11), with: nil))
        XCTAssertTrue(toggle.isAccessibilityElement)
        if #available(iOS 17.0, *) {
            XCTAssertEqual(toggle.accessibilityTraits, .toggleButton)
            XCTAssertEqual(toggle.accessibilityValue, "0")
            toggle.checked = true
            XCTAssertEqual(toggle.accessibilityValue, "1")
        }
        toggle.isEnabled = false
        XCTAssertTrue(toggle.accessibilityTraits.contains(.notEnabled))
    }

    // MARK: - Radio

    func testTheRadioColours() {
        let radio = PersonalizationRadio()
        XCTAssertEqual(KitTest.fit(radio), CGSize(width: 20, height: 20))
        assertColor(radio.fillColor, PersonalizationColor.backgroundInput)
        radio.isEnabled = false
        assertColor(radio.fillColor, PersonalizationColor.backgroundInputDisabled)
        radio.checked = true
        assertColor(radio.fillColor, PersonalizationColor.buttonPrimaryDisabled)
        assertColor(radio.dotColor, PersonalizationColor.textLightHint)
        radio.isEnabled = true
        assertColor(radio.fillColor, PersonalizationColor.buttonPrimary)
        assertColor(radio.dotColor, PersonalizationColor.textLightPrimary)
    }

    func testATapOnlyChoosesARadio() {
        let radio = PersonalizationRadio()
        KitTest.fit(radio)
        var reports: [Bool] = []
        radio.onChange = { reports.append($0) }
        radio.sendActions(for: .touchUpInside)
        radio.sendActions(for: .touchUpInside)
        XCTAssertTrue(radio.checked)
        XCTAssertEqual(reports, [true])
        XCTAssertEqual(radio.accessibilityTraits, [.button, .selected])
        XCTAssertTrue(radio.point(inside: CGPoint(x: -11, y: 31), with: nil), "44 around the 20 of the circle")
    }

    func testTheRadioLabelHasTwoSizesAndAHintWhenDisabled() {
        for (size, font) in [(PersonalizationRadioWithLabel.Size.md, CGFloat(16)), (.sm, 14)] {
            let radio = PersonalizationRadioWithLabel(text: "Label", checked: true, size: size)
            XCTAssertEqual(KitTest.fit(radio).height, 20)
            assertText(KitTest.label("Label", in: radio), font, 20, .regular, PersonalizationColor.textPrimary)
            XCTAssertEqual(KitTest.frame(KitTest.views(UILabel.self, in: radio)[0], in: radio).minX, 28, accuracy: 0.01)
            radio.isEnabled = false
            assertText(KitTest.label("Label", in: radio), font, 20, .regular, PersonalizationColor.textHint)
            XCTAssertEqual(radio.accessibilityTraits, [.button, .selected, .notEnabled])
        }
    }

    func testTheRadioGroupKeepsOneChoice() {
        let group = PersonalizationRadioGroup(
            items: [.init(id: "a", text: "A"), .init(id: "b", text: "B"), .init(id: "c", text: "C", isEnabled: false)],
            selectedId: "a"
        )
        var chosen: [String] = []
        group.onSelected = { chosen.append($0) }
        let rows = KitTest.views(PersonalizationRadioWithLabel.self, in: group)
        XCTAssertEqual(rows.map(\.checked), [true, false, false])
        XCTAssertEqual(rows.map(\.isEnabled), [true, true, false])
        XCTAssertEqual(KitTest.fit(group).height, 84, "three rows of 20 and two gaps of 12")
        XCTAssertEqual(rows.map { KitTest.frame($0, in: group).minY }, [0, 32, 64])

        rows[1].sendActions(for: .touchUpInside)
        rows[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(rows.map(\.checked), [false, true, false])
        XCTAssertEqual(group.selectedId, "b")
        XCTAssertEqual(chosen, ["b"])

        group.selectedId = nil
        XCTAssertEqual(rows.map(\.checked), [false, false, false])
        XCTAssertEqual(chosen, ["b"], "the host knows what it has set")
    }
}
