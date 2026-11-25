import XCTest
@testable import REES46

/// The drawer of categories: the rows of every level, the stack of levels it keeps, the active
/// category, the title with its buttons and the scrollbar.
final class PersonalizationDrawerTests: XCTestCase {

    private typealias Item = PersonalizationDrawer.Item

    /// Catalog > Games > PlayStation > (PS4, PS5 > Digital), Xbox; Garden is a leaf of the first level.
    private let tree = [
        Item(id: "games", title: "Games", children: [
            Item(id: "ps", title: "PlayStation", children: [
                Item(id: "ps4", title: "PS4"),
                Item(id: "ps5", title: "PS5", children: [Item(id: "digital", title: "Digital")])
            ]),
            Item(id: "xbox", title: "Xbox")
        ]),
        Item(id: "garden", title: "Garden")
    ]

    private func drawer(_ items: [Item]? = nil, activeId: String? = nil, height: CGFloat = 700) -> PersonalizationDrawer {
        let drawer = PersonalizationDrawer(title: "Catalog", items: items ?? tree, activeId: activeId)
        drawer.frame = CGRect(x: 0, y: 0, width: 402, height: height)
        drawer.layoutIfNeeded()
        return drawer
    }

    private func table(_ drawer: PersonalizationDrawer) -> UITableView {
        KitTest.views(UITableView.self, in: drawer)[0]
    }

    private func cells(_ drawer: PersonalizationDrawer) -> [PersonalizationDrawer.Cell] {
        drawer.layoutIfNeeded()
        let table = table(drawer)
        return (0..<table.numberOfRows(inSection: 0)).compactMap {
            table.cellForRow(at: IndexPath(row: $0, section: 0)) as? PersonalizationDrawer.Cell
        }
    }

    private func titles(_ drawer: PersonalizationDrawer) -> [String] {
        cells(drawer).compactMap { $0.titleLabel.attributedText?.string }
    }

    private func tap(_ title: String, in drawer: PersonalizationDrawer) {
        guard let row = titles(drawer).firstIndex(of: title) else { return XCTFail("no \(title)") }
        drawer.tableView(table(drawer), didSelectRowAt: IndexPath(row: row, section: 0))
        drawer.layoutIfNeeded()
    }

    private func heading(_ drawer: PersonalizationDrawer) -> String? {
        drawer.subviews.compactMap { $0 as? UIStackView }.flatMap(\.arrangedSubviews).compactMap { $0 as? UILabel }.first?.attributedText?.string
    }

    /// Back and close, of those that are visible.
    private func buttons(_ drawer: PersonalizationDrawer) -> [PersonalizationIconControl] {
        KitTest.visible(PersonalizationIconControl.self, in: drawer)
    }

    // MARK: - Rows

    func testTheFirstLevelHasBoldRowsWithAnArrowWhereThereIsMoreInside() {
        let drawer = drawer()
        assertColor(drawer.backgroundColor, PersonalizationColor.backgroundGeneric)
        XCTAssertEqual(titles(drawer), ["Games", "Garden"])
        for cell in cells(drawer) {
            XCTAssertEqual(cell.bounds.height, 40)
            XCTAssertEqual(KitTest.frame(cell.titleLabel, in: cell).minX, 0)
            assertText(cell.titleLabel, 16, 24, .semibold, PersonalizationColor.textPrimary)
        }
        XCTAssertEqual(cells(drawer).map(\.arrow.isHidden), [false, true])
        assertColor(cells(drawer)[0].arrow.tintColor, PersonalizationColor.textHint)
        XCTAssertEqual(table(drawer).frame.minX, 16)
        XCTAssertEqual(table(drawer).frame.width, 370)
    }

    func testALevelShowsItsRowsAndUnderEachTheNestedOnes() {
        let drawer = drawer()
        tap("Games", in: drawer)
        XCTAssertEqual(titles(drawer), ["PlayStation", "PS4", "PS5", "Xbox"])
        XCTAssertEqual(cells(drawer).map(\.bounds.height), [32, 32, 32, 32])
        XCTAssertEqual(cells(drawer).map { KitTest.frame($0.titleLabel, in: $0).minX }, [32, 40, 40, 32])
        assertText(cells(drawer)[0].titleLabel, 16, 24, .semibold, PersonalizationColor.textPrimary)
        assertText(cells(drawer)[1].titleLabel, 16, 24, .regular, PersonalizationColor.textSecondary)
        assertText(cells(drawer)[2].titleLabel, 16, 24, .semibold, PersonalizationColor.textPrimary)
        assertText(cells(drawer)[3].titleLabel, 16, 24, .regular, PersonalizationColor.textSecondary)
        XCTAssertTrue(cells(drawer).allSatisfy(\.arrow.isHidden), "only the first level has arrows")

        tap("PlayStation", in: drawer)
        XCTAssertEqual(titles(drawer), ["PS4", "PS5", "Digital"])
        XCTAssertEqual(cells(drawer).map { KitTest.frame($0.titleLabel, in: $0).minX }, [40, 40, 48])
    }

    func testTheActiveRowIsBrandWithAnArrowBeforeTheText() {
        let drawer = drawer(activeId: "ps4")
        tap("Games", in: drawer)
        let cell = cells(drawer)[1]
        assertText(cell.titleLabel, 16, 24, .regular, PersonalizationColor.textBrand)
        XCTAssertFalse(cell.activeIcon.isHidden)
        assertColor(cell.activeIcon.tintColor, PersonalizationColor.textBrand)
        XCTAssertEqual(KitTest.frame(cell.activeIcon, in: cell).minX, 8)
        XCTAssertEqual(KitTest.frame(cell.titleLabel, in: cell).minX, 40, "the text stays in its place")
        XCTAssertEqual(cell.accessibilityTraits, [.button, .selected])
        XCTAssertTrue(cells(drawer)[2].activeIcon.isHidden)

        drawer.activeId = "ps"
        XCTAssertEqual(KitTest.frame(cells(drawer)[0].activeIcon, in: cells(drawer)[0]).minX, 0)
        assertText(cells(drawer)[0].titleLabel, 16, 24, .semibold, PersonalizationColor.textBrand)
        XCTAssertTrue(cells(drawer)[1].activeIcon.isHidden)
    }

    // MARK: - Levels

    func testTheDrawerKeepsTheStackOfLevels() {
        let drawer = drawer()
        var backs = 0
        drawer.onBack = { backs += 1 }
        XCTAssertEqual(heading(drawer), "Catalog")
        XCTAssertEqual(drawer.level, 1)
        XCTAssertEqual(buttons(drawer).map(\.accessibilityLabel), ["Close"], "no way back from the first level")

        tap("Games", in: drawer)
        tap("PlayStation", in: drawer)
        XCTAssertEqual(heading(drawer), "PlayStation")
        XCTAssertEqual(drawer.level, 3)
        XCTAssertEqual(drawer.path.map(\.id), ["games", "ps"])
        XCTAssertEqual(buttons(drawer).map(\.accessibilityLabel), ["Back", "Close"])

        buttons(drawer)[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(heading(drawer), "Games")
        buttons(drawer)[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(heading(drawer), "Catalog")
        XCTAssertEqual(backs, 2)
        drawer.back()
        XCTAssertEqual(drawer.level, 1)
    }

    func testARowOneLevelDeeperOpensFromThereAndBackReturnsToTheSameScreen() {
        let drawer = drawer()
        tap("Games", in: drawer)
        tap("PS5", in: drawer)
        XCTAssertEqual(heading(drawer), "PS5")
        XCTAssertEqual(drawer.level, 4)
        XCTAssertEqual(cells(drawer).map { KitTest.frame($0.titleLabel, in: $0).minX }, [48])
        drawer.back()
        XCTAssertEqual(heading(drawer), "Games")
    }

    func testOnlyALeafIsSelected() {
        let drawer = drawer()
        var selected: [String] = []
        var closed = 0
        drawer.onSelect = { selected.append($0.id) }
        drawer.onClose = { closed += 1 }
        tap("Games", in: drawer)
        XCTAssertEqual(selected, [])
        tap("Xbox", in: drawer)
        XCTAssertEqual(selected, ["xbox"])
        XCTAssertEqual(drawer.level, 2, "closing is the host's")
        buttons(drawer)[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(closed, 1)
    }

    func testOpenGoesToTheLevelOfACategory() {
        let drawer = drawer()
        drawer.open(id: "ps")
        XCTAssertEqual(drawer.path.map(\.id), ["games", "ps"])
        drawer.open(id: "ps4")
        XCTAssertEqual(heading(drawer), "PlayStation", "a leaf is shown among its neighbours")
        drawer.open(id: "garden")
        XCTAssertEqual(drawer.level, 1)
        drawer.open(id: "unknown")
        XCTAssertEqual(drawer.level, 1)
    }

    func testANewTreeKeepsTheLevelsItStillHas() {
        let drawer = drawer()
        tap("Games", in: drawer)
        tap("PS5", in: drawer)
        drawer.items = tree
        XCTAssertEqual(heading(drawer), "PS5")
        XCTAssertEqual(drawer.level, 4)

        drawer.items = [Item(id: "games", title: "All games", children: [Item(id: "xbox", title: "Xbox")])]
        XCTAssertEqual(heading(drawer), "All games")
        XCTAssertEqual(titles(drawer), ["Xbox"])
        drawer.items = []
        XCTAssertEqual(heading(drawer), "Catalog")
        XCTAssertEqual(titles(drawer), [])
    }

    func testTheTitleHasTheSizesOfTheDesign() {
        let drawer = drawer()
        tap("Games", in: drawer)
        let label = KitTest.label("Games", in: drawer)
        assertText(label, 20, 24, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(label.map { KitTest.frame($0, in: drawer).origin }, CGPoint(x: 48, y: 16))
        for button in buttons(drawer) {
            XCTAssertEqual(button.bounds.size, CGSize(width: 24, height: 24))
            XCTAssertTrue(button.point(inside: CGPoint(x: -9, y: 33), with: nil), "a 44 touch target")
        }
        assertColor(buttons(drawer)[0].tintColor, PersonalizationColor.textSecondary, "back")
        assertColor(buttons(drawer)[1].tintColor, PersonalizationColor.textHint, "the cross")
        XCTAssertEqual(table(drawer).frame.minY, 48)
        XCTAssertEqual(table(drawer).frame.maxY, 684)
    }

    // MARK: - Scrollbar

    func testTheScrollbarIsShownOnlyForALongListAndFollowsIt() {
        let short = drawer()
        XCTAssertTrue(KitTest.views(PersonalizationDrawer.Scrollbar.self, in: short)[0].isHidden)

        let long = drawer((1...40).map { Item(id: "\($0)", title: "Category \($0)") }, height: 464)
        let bar = KitTest.views(PersonalizationDrawer.Scrollbar.self, in: long)[0]
        XCTAssertFalse(bar.isHidden)
        XCTAssertEqual(bar.frame, CGRect(x: 386, y: 48, width: 10, height: 400))
        XCTAssertEqual(bar.thumb.frame, CGRect(x: 2, y: 2, width: 6, height: 99))
        XCTAssertEqual(bar.layer.cornerRadius, 5)
        assertColor(bar.backgroundColor, PersonalizationColor.lineGenericSubtle)
        assertColor(bar.thumb.backgroundColor, PersonalizationColor.lineGeneric)
        XCTAssertFalse(bar.isUserInteractionEnabled)

        table(long).contentOffset = CGPoint(x: 0, y: 1200)
        XCTAssertEqual(bar.thumb.frame.maxY, 398, accuracy: 0.01)
        table(long).contentOffset = CGPoint(x: 0, y: 1300)
        XCTAssertEqual(bar.thumb.frame.maxY, 398, accuracy: 0.01, "a bounce does not take the thumb out of the track")
    }
}
