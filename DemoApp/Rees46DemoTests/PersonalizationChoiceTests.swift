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
            XCTAssertEqual(KitTest.frame(KitTest.views(UILabel.self, in: checkbox)[0], in: checkbox).minX, 28, "\(size): 20 and 8")
        }
        XCTAssertEqual(PersonalizationCheckboxWithLabel(text: "Label", state: .checked).size, .md)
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
            XCTAssertEqual(KitTest.label("One", in: group)?.frame.minX, padding, "\(size)")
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
}
