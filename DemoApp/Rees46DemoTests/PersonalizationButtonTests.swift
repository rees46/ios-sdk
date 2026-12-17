import XCTest
@testable import REES46

/// The button with an icon and no text: a square of 48, 40 or 32 in every view and state.
final class PersonalizationButtonTests: XCTestCase {

    private let sizes: [(PersonalizationButton.Size, side: CGFloat, icon: CGFloat)] = [(.lg, 48, 32), (.md, 40, 24), (.sm, 32, 20)]

    func testAnIconOnlyButtonIsASquareWithTheIconInTheMiddle() {
        for (size, side, icon) in sizes {
            for view in [PersonalizationButton.View.primary, .secondary, .ghost] {
                for rounded in [false, true] {
                    let button = PersonalizationButton(size: size, view: view, iconStart: PersonalizationIcons.heart)
                    button.rounded = rounded
                    XCTAssertEqual(KitTest.fit(button), CGSize(width: side, height: side), "\(size) \(view) \(rounded)")
                    let image = KitTest.visible(UIImageView.self, in: button)[0]
                    let inset = (side - icon) / 2
                    let frame = KitTest.frame(image, in: button)
                    XCTAssertEqual(frame.minX, inset, accuracy: 0.01)
                    XCTAssertEqual(frame.minY, inset, accuracy: 0.01)
                    XCTAssertEqual(frame.width, icon, accuracy: 0.01)
                    if rounded { XCTAssertEqual(button.layer.cornerRadius, side / 2, "\(size): a circle") }
                }
            }
        }
    }

    func testTheStatesDoNotChangeTheSizeOfAnIconOnlyButton() {
        for (size, side, _) in sizes {
            let button = PersonalizationButton(size: size, view: .ghost, iconEnd: PersonalizationIcons.heart)
            button.isEnabled = false
            XCTAssertEqual(KitTest.fit(button), CGSize(width: side, height: side), "\(size)")
            button.isHighlighted = true
            button.onDark = true
            button.layoutIfNeeded()
            XCTAssertEqual(button.bounds.size, CGSize(width: side, height: side), "\(size)")
        }
    }

    func testATextButtonKeepsItsPaddings() {
        for (size, height) in [(PersonalizationButton.Size.lg, CGFloat(48)), (.md, 40), (.sm, 32)] {
            XCTAssertEqual(KitTest.fit(PersonalizationButton(text: "Action", size: size)).height, height, accuracy: 0.5, "\(size)")
        }
    }

    func testAStretchedButtonKeepsTheIconNextToTheTextInTheMiddle() throws {
        let button = PersonalizationButton(text: "Repeat", size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowRotateCw)
        let own = KitTest.fit(PersonalizationButton(text: "Repeat", size: .md, view: .secondary, iconStart: PersonalizationIcons.arrowRotateCw)).width
        KitTest.fit(button, width: 300)
        let icon = try XCTUnwrap(KitTest.visible(UIImageView.self, in: button).first { $0.image != nil })
        let label = try XCTUnwrap(KitTest.visible(UILabel.self, in: button).first)
        let iconFrame = KitTest.frame(icon, in: button)
        let labelFrame = KitTest.frame(label, in: button)
        XCTAssertEqual(labelFrame.minX - iconFrame.maxX, 8, accuracy: 0.5, "the icon stays next to the text")
        XCTAssertEqual(iconFrame.minX, 300 - labelFrame.maxX - 4, accuracy: 1, "the group in the middle between the paddings 12 and 16")
        XCTAssertLessThan(own, 300)
        XCTAssertEqual(KitTest.fit(PersonalizationButton(text: "Repeat", size: .md)).width, own - 24 - 8 - 12 + 16, accuracy: 1, "its own width is still its content")
    }
}
