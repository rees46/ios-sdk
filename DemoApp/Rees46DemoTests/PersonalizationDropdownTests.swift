import XCTest
@testable import REES46

/// The dropdown: its items by state, where it opens, how it scrolls, and what closes it.
final class PersonalizationDropdownTests: XCTestCase {

    private var container: UIView!
    private var anchor: UIView!

    override func setUp() {
        super.setUp()
        container = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        anchor = UIView(frame: CGRect(x: 40, y: 100, width: 80, height: 40))
        container.addSubview(anchor)
    }

    override func tearDown() {
        container = nil
        anchor = nil
        super.tearDown()
    }

    private func menu(_ count: Int = 3, selected: String? = "1") -> PersonalizationDropdown {
        PersonalizationDropdown(
            items: (1...count).map { .init(id: "\($0)", text: "Menuitem \($0)", isEnabled: $0 != 3) }, selectedId: selected
        )
    }

    private func rows(_ menu: PersonalizationDropdown) -> [PersonalizationDropdown.Row] {
        KitTest.views(PersonalizationDropdown.Row.self, in: menu)
    }

    private func check(_ row: PersonalizationDropdown.Row) -> UIImageView? {
        KitTest.visible(UIImageView.self, in: row).first
    }

    func testTheContainerAndTheItemsHaveTheSizesOfTheDesign() throws {
        let menu = menu()
        let size = KitTest.fit(menu)
        XCTAssertEqual(size.height, 108, "three items of 32, two gaps of 2 and the paddings of 4")
        XCTAssertEqual(size.height, menu.contentSize.height)
        XCTAssertEqual(size.width, menu.contentSize.width, accuracy: 1)
        let surface = menu.subviews[0]
        XCTAssertEqual(surface.layer.cornerRadius, 10)
        assertColor(surface.backgroundColor, PersonalizationColor.backgroundModal)
        XCTAssertEqual(menu.layer.shadowOpacity, 1)
        XCTAssertEqual(menu.layer.shadowOffset.height, PersonalizationElevation.e2[0].offsetY)

        let first = rows(menu)[0]
        XCTAssertEqual(KitTest.frame(first, in: menu).origin, CGPoint(x: 4, y: 4))
        XCTAssertEqual(first.bounds.height, 32)
        XCTAssertEqual(first.layer.cornerRadius, 6)
        XCTAssertEqual(KitTest.frame(try XCTUnwrap(KitTest.views(UILabel.self, in: first).first), in: first).minX, 12, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(check(first)).bounds.width, 20)
    }

    func testTheItemsByState() {
        let rows = rows(menu())
        assertColor(rows[0].backgroundColor, PersonalizationColor.textBrand)
        assertText(KitTest.label("Menuitem 1", in: rows[0]), 16, 24, .regular, PersonalizationColor.textLightPrimary)
        assertColor(check(rows[0])?.tintColor, PersonalizationColor.textLightPrimary)
        assertColor(rows[1].backgroundColor, PersonalizationColor.backgroundTransparent)
        assertText(KitTest.label("Menuitem 2", in: rows[1]), 16, 24, .regular, PersonalizationColor.textSecondary)
        XCTAssertNil(check(rows[1]))
        assertText(KitTest.label("Menuitem 3", in: rows[2]), 16, 24, .regular, PersonalizationColor.textHint)
        XCTAssertFalse(rows[2].isEnabled)
        XCTAssertEqual(rows.map(\.accessibilityTraits), [[.button, .selected], .button, [.button, .notEnabled]])
        XCTAssertEqual(rows.map(\.accessibilityLabel), ["Menuitem 1", "Menuitem 2", "Menuitem 3"])
    }

    func testItOpensUnderTheAnchorAndIsNotNarrowerThanIt() {
        let menu = menu()
        anchor.frame = CGRect(x: 40, y: 100, width: 300, height: 40)
        menu.show(under: anchor, in: container)
        XCTAssertTrue(menu.isShown)
        let frame = KitTest.frame(menu, in: container)
        XCTAssertEqual(frame.minX, 40)
        XCTAssertEqual(frame.minY, 144)
        XCTAssertEqual(frame.width, 300)
        XCTAssertEqual(frame.height, menu.contentSize.height)
    }

    func testItStaysWithinTheSideMargins() {
        let menu = menu()
        anchor.frame = CGRect(x: 360, y: 100, width: 24, height: 24)
        menu.show(under: anchor, in: container)
        XCTAssertEqual(KitTest.frame(menu, in: container).maxX, 390 - 16, accuracy: 0.01)
    }

    func testALongListScrollsInThePlaceUnderTheAnchor() {
        let menu = menu(60, selected: "50")
        menu.show(under: anchor, in: container)
        let frame = KitTest.frame(menu, in: container)
        XCTAssertEqual(frame.minY, 144)
        XCTAssertEqual(frame.maxY, 844 - 16)
        let scroll = KitTest.views(UIScrollView.self, in: menu)[0]
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertGreaterThan(scroll.contentOffset.y, 0, "the selected item is in view")
    }

    func testItOpensUpwardsWhenThereIsNoPlaceBelow() {
        let menu = menu()
        anchor.frame = CGRect(x: 40, y: 780, width: 80, height: 40)
        menu.show(under: anchor, in: container)
        XCTAssertEqual(KitTest.frame(menu, in: container).maxY, 776)
    }

    func testAChoiceIsReportedAndClosesTheMenu() {
        let menu = menu()
        var chosen: [String] = []
        var closed = 0
        menu.onSelected = { chosen.append($0) }
        menu.onDismiss = { closed += 1 }
        menu.show(under: anchor, in: container)

        rows(menu)[1].sendActions(for: .touchUpInside)

        XCTAssertEqual(chosen, ["2"])
        XCTAssertEqual(menu.selectedId, "2")
        XCTAssertEqual(closed, 1)
        XCTAssertFalse(menu.isShown)
        XCTAssertEqual(rows(menu).map(\.isChosen), [false, true, false])
    }

    func testATouchOutsideClosesItAndIsNotPassedOn() throws {
        let menu = menu()
        var closed = 0
        menu.onDismiss = { closed += 1 }
        menu.show(under: anchor, in: container)

        let outside = try XCTUnwrap(container.hitTest(CGPoint(x: 200, y: 700), with: nil) as? UIControl)
        XCTAssertFalse(outside.isDescendant(of: menu))
        let inside = container.hitTest(CGPoint(x: 60, y: 165), with: nil)
        XCTAssertTrue(inside is PersonalizationDropdown.Row)
        outside.sendActions(for: .touchUpInside)

        XCTAssertEqual(closed, 1)
        XCTAssertFalse(menu.isShown)
        XCTAssertEqual(container.subviews.count, 1, "only the anchor is left")
        menu.dismiss()
        XCTAssertEqual(closed, 1, "closed once")
    }

    func testItCanBeShownAgain() {
        let menu = menu()
        menu.show(under: anchor, in: container)
        menu.show(under: anchor, in: container)
        XCTAssertEqual(container.subviews.count, 2, "one layer over the screen")
        menu.dismiss()
        menu.show(under: anchor, in: container)
        XCTAssertTrue(menu.isShown)
    }

    func testWithoutAWindowAndAContainerThereIsNowhereToShow() {
        let menu = menu()
        menu.show(under: anchor)
        XCTAssertFalse(menu.isShown)
    }
}
