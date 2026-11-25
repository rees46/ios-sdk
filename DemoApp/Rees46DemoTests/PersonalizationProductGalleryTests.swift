import XCTest
@testable import REES46

/// The gallery of a product: the sizes of the design, the pages and the dots that follow each other,
/// and the badge and the heart that stay in place.
final class PersonalizationProductGalleryTests: XCTestCase {

    private var window: UIWindow!

    override func setUp() {
        super.setUp()
        // Never shown: the pager lays out the same in a hidden window.
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    }

    override func tearDown() {
        window = nil
        super.tearDown()
    }

    private func gallery(_ count: Int, _ configure: (PersonalizationProductGallery) -> Void = { _ in }) -> PersonalizationProductGallery {
        let gallery = PersonalizationProductGallery(images: (0..<count).map { _ in .image(UIImage()) })
        configure(gallery)
        gallery.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(gallery)
        NSLayoutConstraint.activate([
            gallery.topAnchor.constraint(equalTo: window.topAnchor),
            gallery.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            gallery.widthAnchor.constraint(equalToConstant: 370)
        ])
        window.layoutIfNeeded()
        return gallery
    }

    private func pages(_ gallery: UIView) -> UICollectionView {
        KitTest.views(UICollectionView.self, in: gallery)[0]
    }

    private func dots(_ gallery: UIView) -> PersonalizationDots? {
        KitTest.visible(PersonalizationDots.self, in: gallery).first
    }

    /// Scrolls to the page as a finger or VoiceOver does.
    private func swipe(_ gallery: UIView, to page: Int) {
        pages(gallery).contentOffset = CGPoint(x: CGFloat(page) * pages(gallery).bounds.width, y: 0)
        window.layoutIfNeeded()
    }

    func testTheGalleryHasTheSizesOfTheDesign() throws {
        let gallery = gallery(5) {
            $0.badgeText = "Sale 2+1"
            $0.onFavoriteChange = { _ in }
        }
        let pager = pages(gallery)
        XCTAssertEqual(KitTest.frame(pager, in: gallery), CGRect(x: 0, y: 0, width: 370, height: 370))
        XCTAssertEqual(pager.superview?.superview?.layer.cornerRadius, 12)
        XCTAssertEqual(pager.superview?.superview?.clipsToBounds, true)
        XCTAssertEqual(gallery.bounds.height, 394)
        let dots = try XCTUnwrap(dots(gallery))
        XCTAssertEqual(dots.view, .bar)
        XCTAssertEqual(KitTest.frame(dots, in: gallery), CGRect(x: 0, y: 374, width: 370, height: 20))
        let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: gallery).first)
        XCTAssertEqual(badge.size, .sm)
        XCTAssertEqual(badge.view, .warning)
        XCTAssertEqual(KitTest.frame(badge, in: gallery).minX, 12, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(badge, in: gallery).maxY, 358, accuracy: 0.5)
        let heart = try XCTUnwrap(KitTest.visible(PersonalizationHeartBadge.self, in: gallery).first)
        XCTAssertEqual(heart.size, .lg)
        XCTAssertEqual(KitTest.frame(heart, in: gallery), CGRect(x: 326, y: 12, width: 32, height: 32))
    }

    func testTheDotsFollowThePagesAndThePagesFollowTheHost() {
        var changes: [Int] = []
        let gallery = gallery(5) { $0.onIndexChange = { changes.append($0) } }
        XCTAssertEqual(dots(gallery)?.count, 5)
        XCTAssertTrue(pages(gallery).isPagingEnabled)
        swipe(gallery, to: 2)
        XCTAssertEqual(gallery.selectedIndex, 2)
        XCTAssertEqual(dots(gallery)?.selectedIndex, 2)
        XCTAssertEqual(changes, [2])

        gallery.selectedIndex = 4
        window.layoutIfNeeded()
        XCTAssertEqual(pages(gallery).contentOffset.x, 4 * 370)
        XCTAssertEqual(dots(gallery)?.selectedIndex, 4)
        gallery.selectedIndex = 40
        XCTAssertEqual(gallery.selectedIndex, 4, "the last one")
        XCTAssertEqual(changes, [2], "the host knows what it has set")
    }

    func testAPageSetBeforeTheFirstLayoutIsShown() {
        let gallery = gallery(3) { $0.selectedIndex = 1 }
        XCTAssertEqual(pages(gallery).contentOffset.x, 370)
        XCTAssertEqual(dots(gallery)?.selectedIndex, 1)
    }

    func testAnotherWidthKeepsThePage() {
        let gallery = gallery(3) { $0.selectedIndex = 2 }
        var changes: [Int] = []
        gallery.onIndexChange = { changes.append($0) }
        gallery.constraints.first { $0.firstAttribute == .width && $0.constant == 370 }?.constant = 300
        window.layoutIfNeeded()
        XCTAssertEqual(pages(gallery).contentOffset.x, 600)
        XCTAssertEqual(pages(gallery).visibleCells.map(\.bounds.size), [CGSize(width: 300, height: 300)])
        XCTAssertEqual(changes, [])
    }

    func testOneImageHasNoDotsAndDoesNotScroll() {
        let gallery = gallery(1)
        XCTAssertNil(dots(gallery))
        XCTAssertFalse(pages(gallery).isScrollEnabled)
        XCTAssertEqual(gallery.bounds.height, 370)
    }

    func testWithoutImagesThereIsThePlaceholder() {
        let gallery = gallery(0)
        XCTAssertNil(dots(gallery))
        XCTAssertEqual(gallery.bounds.height, 370)
        assertColor(pages(gallery).superview?.superview?.backgroundColor, PersonalizationColor.neutral50)
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: gallery).count, 0)
        XCTAssertEqual(KitTest.visible(PersonalizationHeartBadge.self, in: gallery).count, 0)
    }

    func testFewerImagesKeepThePageWithinThem() {
        let gallery = gallery(5) { $0.selectedIndex = 4 }
        var changes: [Int] = []
        gallery.onIndexChange = { changes.append($0) }
        gallery.images = [.image(UIImage()), .image(UIImage())]
        window.layoutIfNeeded()
        XCTAssertEqual(gallery.selectedIndex, 1)
        XCTAssertEqual(dots(gallery)?.selectedIndex, 1)
        XCTAssertEqual(changes, [])
    }

    func testTheBadgeAndTheHeartStayInPlaceWhileThePagesScroll() throws {
        let gallery = gallery(3) {
            $0.badgeText = "Sale"
            $0.onFavoriteChange = { _ in }
        }
        let heart = try XCTUnwrap(KitTest.visible(PersonalizationHeartBadge.self, in: gallery).first)
        let badge = try XCTUnwrap(KitTest.visible(PersonalizationBadge.self, in: gallery).first)
        let before = (KitTest.frame(heart, in: gallery), KitTest.frame(badge, in: gallery))
        swipe(gallery, to: 1)
        XCTAssertEqual(KitTest.frame(heart, in: gallery), before.0)
        XCTAssertEqual(KitTest.frame(badge, in: gallery), before.1)
        gallery.badgeView = .danger
        assertColor(badge.backgroundColor, PersonalizationColor.semanticDanger)
        gallery.badgeText = ""
        XCTAssertEqual(KitTest.visible(PersonalizationBadge.self, in: gallery).count, 0)
    }

    func testTheHeartOfTheGallery() throws {
        var changes: [Bool] = []
        let gallery = gallery(2)
        XCTAssertEqual(KitTest.visible(PersonalizationHeartBadge.self, in: gallery).count, 0, "no callback, no heart")
        gallery.onFavoriteChange = { changes.append($0) }
        let heart = try XCTUnwrap(KitTest.visible(PersonalizationHeartBadge.self, in: gallery).first)
        XCTAssertEqual(heart.accessibilityLabel, "Favorite")
        heart.sendActions(for: .touchUpInside)
        XCTAssertTrue(gallery.isFavorite)
        XCTAssertEqual(changes, [true])
        gallery.isFavorite = false
        XCTAssertFalse(heart.checked)
        XCTAssertEqual(changes, [true])
    }

    func testThePagesAreNamedAndTapped() {
        let gallery = gallery(5)
        var taps: [Int] = []
        let page = { self.pages(gallery).cellForItem(at: IndexPath(item: 0, section: 0)) }
        XCTAssertEqual(page()?.accessibilityLabel, "Photo 1 of 5")
        XCTAssertEqual(page()?.accessibilityTraits, .image)
        gallery.onImageTap = { taps.append($0) }
        gallery.pageLabel = { "Фото \($0) из \($1)" }
        window.layoutIfNeeded()
        XCTAssertEqual(page()?.accessibilityLabel, "Фото 1 из 5")
        XCTAssertEqual(page()?.accessibilityTraits, [.image, .button])
        pages(gallery).delegate?.collectionView?(pages(gallery), didSelectItemAt: IndexPath(item: 3, section: 0))
        XCTAssertEqual(taps, [3])
    }

    func testRightToLeftTurnsTheOrder() {
        let gallery = gallery(3) { $0.semanticContentAttribute = .forceRightToLeft }
        for view in KitTest.views(UIView.self, in: gallery) { view.semanticContentAttribute = .forceRightToLeft }
        gallery.selectedIndex = 1
        window.layoutIfNeeded()
        gallery.selectedIndex = 0
        window.layoutIfNeeded()
        XCTAssertEqual(pages(gallery).contentOffset.x, 2 * 370, "the first page is at the right")
        swipe(gallery, to: 0)
        XCTAssertEqual(gallery.selectedIndex, 2)
    }

    func testTheHostLoadsThePicturesByTheirAddresses() {
        var loaded: [String] = []
        let gallery = gallery(0) {
            $0.imageLoader = { _, url in loaded.append(url) }
            $0.images = [.url("a"), .url("b")]
        }
        XCTAssertEqual(loaded.first, "a")
        XCTAssertFalse(loaded.contains("") || gallery.images.isEmpty)
    }
}
