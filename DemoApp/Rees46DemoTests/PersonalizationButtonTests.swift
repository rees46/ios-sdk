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
}
