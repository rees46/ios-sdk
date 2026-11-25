import XCTest
@testable import REES46

/// A component in a column of a screen after the width of the screen has changed and come back,
/// as on a rotation and in split view: the same as laid out at that width at once. Nothing holds
/// its size from outside here.
final class PersonalizationResizeTests: XCTestCase {

    private let words = "Of course the beginning of the daily work on forming a position unambiguously defines every participant as able to take decisions."
    private var picture: PersonalizationImageSource {
        .image(UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in })
    }

    /// A column as wide as the screen; the width changes as on a rotation.
    private final class Screen {
        private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1000, height: 4000))
        private let page = UIView()
        private let view: UIView

        init(_ view: UIView) {
            self.view = view
            let column = UIStackView(arrangedSubviews: [view])
            column.axis = .vertical
            column.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(column)
            window.addSubview(page)
            NSLayoutConstraint.activate([
                column.topAnchor.constraint(equalTo: page.topAnchor),
                column.leadingAnchor.constraint(equalTo: page.leadingAnchor),
                column.trailingAnchor.constraint(equalTo: page.trailingAnchor)
            ])
        }

        @discardableResult
        func frames(width: CGFloat) -> [String] {
            page.frame = CGRect(x: 0, y: 0, width: width, height: 3000)
            page.layoutIfNeeded()
            page.layoutIfNeeded()
            return frames(of: view)
        }

        private func frames(of view: UIView) -> [String] {
            guard !view.isHidden, !String(describing: type(of: view)).contains("Indicator") else { return [] }
            let frame = view.frame
            let text = (view as? UILabel)?.attributedText?.string.prefix(16) ?? ""
            let own = String(format: "%@ %.0f %.0f %.0f %.0f %@", String(describing: type(of: view)), frame.minX, frame.minY, frame.width, frame.height, String(text))
            // The inside of the system fields is theirs.
            return [own] + (view is UITextInput ? [] : view.subviews.flatMap(frames))
        }
    }

    private func assertKeepsItsLook(_ make: () -> UIView, file: StaticString = #filePath, line: UInt = #line) {
        let screen = Screen(make())
        for width in [402, 250, 402, 800, 300, 800] as [CGFloat] {
            let got = screen.frames(width: width)
            let wanted = Screen(make()).frames(width: width)
            let difference = zip(got, wanted).first { $0 != $1 }
            XCTAssertNil(difference, "at \(width)", file: file, line: line)
            XCTAssertEqual(got.count, wanted.count, "at \(width)", file: file, line: line)
        }
    }

    private func cartItem() -> PersonalizationCartItem {
        let item = PersonalizationCartItem()
        item.price = "$175"
        item.oldPrice = "$210"
        item.name = "Trail running jacket with a hood and two deep pockets"
        item.actionText = "Buy"
        item.onSelectedChange = { _ in }
        item.onFavoriteChange = { _ in }
        item.onRemove = {}
        item.onQuantityChange = { _ in }
        item.onAction = {}
        return item
    }

    private func cartBar() -> PersonalizationCartBar {
        PersonalizationCartBar(caption: "5 products for:", total: "$ 8 450", oldTotal: "$ 12 450", actionText: "Checkout")
    }

    func testTheCardsOfTheCart() {
        assertKeepsItsLook { cartItem() }
        assertKeepsItsLook { cartBar() }
        assertKeepsItsLook {
            let card = PersonalizationOrderCard()
            card.title = "Received on 30 September"
            card.delivery = words
            card.products = (0..<4).map { _ in .init(image: picture, quantityText: "2 pcs", price: "$500") }
            card.actionText = "Rate the products"
            card.onAction = {}
            return card
        }
        assertKeepsItsLook { PersonalizationCategoryCard(title: "Audio, video and headphones") }
    }

    func testTheProfileAndTheMessages() {
        assertKeepsItsLook {
            let card = PersonalizationProfileCard(name: "Anna Volkova with a very long name", details: "+1 (123) 123-45-67 and more")
            card.onEdit = {}
            return card
        }
        assertKeepsItsLook { PersonalizationMessageGroup(title: "Orders", details: words, time: "Now", unreadCount: 5) }
        assertKeepsItsLook { PersonalizationMessage(title: "Order 120", text: words, time: "9:00") }
    }

    func testTheReviews() {
        let sections: [PersonalizationReviewSection] = [.init(title: "Pros", text: words)]
        assertKeepsItsLook {
            let review = PersonalizationUserReview()
            review.rating = 5
            review.date = "19 September 2025"
            review.time = "10:35"
            review.recommendation = "I recommend this product"
            review.sections = sections
            review.photos = [picture, picture]
            return review
        }
        assertKeepsItsLook {
            let review = PersonalizationProductReview()
            review.author = "Username"
            review.date = "25.09.2026 | 10:35"
            review.rating = 4
            review.sections = sections
            return review
        }
        assertKeepsItsLook { PersonalizationRatingBars(counts: [110, 0, 1, 0, 0]) }
        assertKeepsItsLook { PersonalizationRatingSummary(value: "4.9", rating: 4.9, countText: "12 reviews") }
    }

    func testTheGalleryAndTheState() {
        assertKeepsItsLook {
            let gallery = PersonalizationProductGallery()
            gallery.images = [picture, picture, picture]
            gallery.badgeText = "Sale"
            return gallery
        }
        assertKeepsItsLook { PersonalizationState(icon: PersonalizationIcons.bags, title: words, message: words, actionText: "Again") }
    }

    // MARK: - Nothing is stretched

    func testTheOldPriceStaysNextToThePrice() throws {
        let item = cartItem()
        Screen(item).frames(width: 370)
        let price = try XCTUnwrap(KitTest.label("$175", in: item))
        let old = try XCTUnwrap(KitTest.label("$210", in: item))
        XCTAssertEqual(KitTest.frame(old, in: item).minX - KitTest.frame(price, in: item).maxX, 4, accuracy: 0.5)
        XCTAssertLessThan(KitTest.frame(price, in: item).width, 60)
        XCTAssertEqual(KitTest.frame(price, in: item).height, 24, accuracy: 0.5)
    }

    func testTheButtonOfTheCartBarKeepsItsHeight() throws {
        let bar = cartBar()
        Screen(bar).frames(width: 370)
        XCTAssertEqual(bar.bounds.height, 88, accuracy: 0.5)
        let button = try XCTUnwrap(KitTest.visible(PersonalizationButton.self, in: bar).first)
        XCTAssertEqual(KitTest.frame(button, in: bar).height, 40, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(button, in: bar).midY, 44, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(button, in: bar).maxX, 350, accuracy: 0.5)
    }

    func testTheCountsOfTheBarsAreWhole() {
        let bars = PersonalizationRatingBars(counts: [12_345, 0, 1, 0, 0])
        Screen(bars).frames(width: 370)
        for row in KitTest.views(PersonalizationRatingBars.Row.self, in: bars) {
            XCTAssertGreaterThanOrEqual(row.countLabel.bounds.width, row.countLabel.intrinsicContentSize.width - 0.5)
            XCTAssertGreaterThanOrEqual(row.digitLabel.bounds.width, row.digitLabel.intrinsicContentSize.width - 0.5)
        }
    }
}
