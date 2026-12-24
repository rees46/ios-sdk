import XCTest
@testable import REES46

/// The reviews: the reviewed product, the tiles of photos and their viewer, my review and a review
/// of a product, the summary of the ratings and their bars.
final class PersonalizationReviewsTests: XCTestCase {

    private var window: UIWindow!

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    private func photos(_ count: Int) -> [PersonalizationImageSource] {
        (0..<count).map { _ in .image(UIImage()) }
    }

    // MARK: - Reviewed product

    func testTheReviewedProduct() throws {
        let product = PersonalizationReviewedProduct(brand: "Brand", name: "Product")
        XCTAssertEqual(KitTest.fit(product, width: 391).height, 120)
        XCTAssertEqual(KitTest.frame(product.image, in: product), CGRect(x: 0, y: 0, width: 120, height: 120))
        XCTAssertEqual(product.image.layer.cornerRadius, 12)
        let brand = try XCTUnwrap(KitTest.label("Brand", in: product))
        let name = try XCTUnwrap(KitTest.label("Product", in: product))
        assertText(brand, 12, 16, .regular, PersonalizationColor.textHint)
        assertText(name, 14, 20, .regular, PersonalizationColor.textPrimary)
        XCTAssertEqual(KitTest.frame(brand, in: product).origin, CGPoint(x: 132, y: 0))
        XCTAssertEqual(KitTest.frame(name, in: product).minY, 18, accuracy: 0.5)
        XCTAssertFalse(product.point(inside: CGPoint(x: 10, y: 10), with: nil))
        var taps = 0
        product.onTap = { taps += 1 }
        XCTAssertTrue(product.point(inside: CGPoint(x: 10, y: 10), with: nil))
        XCTAssertEqual(product.accessibilityTraits, .button)
        XCTAssertEqual(product.accessibilityLabel, "Brand, Product")
        product.sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, 1)
        product.brand = nil
        XCTAssertEqual(KitTest.texts(in: product), ["Product"])
    }

    // MARK: - Photos

    private func tiles(_ view: PersonalizationReviewPhotos) -> [PersonalizationReviewPhotos.Tile] {
        KitTest.views(PersonalizationReviewPhotos.Tile.self, in: view)
    }

    func testTheTilesHaveTheSizesOfTheDesign() throws {
        let view = PersonalizationReviewPhotos(photos: photos(3))
        XCTAssertEqual(KitTest.fit(view, width: 332).height, 60)
        XCTAssertEqual(tiles(view).map { KitTest.frame($0, in: view) }, [
            CGRect(x: 0, y: 0, width: 60, height: 60), CGRect(x: 68, y: 0, width: 60, height: 60), CGRect(x: 136, y: 0, width: 60, height: 60)
        ])
        let tile = tiles(view)[0]
        XCTAssertEqual(tile.layer.cornerRadius, 8)
        XCTAssertEqual(tile.imageView.layer.borderWidth, 1)
        XCTAssertEqual(tile.imageView.layer.cornerRadius, 8)
        XCTAssertEqual(tile.layer.borderWidth, 0, "the plate covers the border")
        XCTAssertEqual(tile.imageView.contentMode, .scaleAspectFill)
        XCTAssertTrue(tile.remove.isHidden, "not editable without a callback")
        XCTAssertEqual(tile.accessibilityLabel, "Photo 1 of 3")
        XCTAssertEqual(tile.accessibilityTraits, .image, "nothing to open")
    }

    func testTheRemoveCorner() throws {
        let view = PersonalizationReviewPhotos(photos: photos(2))
        var log: [String] = []
        view.onPhotoTap = { log.append("open \($0)") }
        view.onRemove = { log.append("remove \($0)") }
        KitTest.fit(view, width: 332)
        let tile = tiles(view)[1]
        XCTAssertEqual(KitTest.frame(tile.remove.plate, in: tile), CGRect(x: 42, y: 0, width: 18, height: 18))
        XCTAssertEqual(KitTest.frame(tile.remove.icon, in: tile), CGRect(x: 44, y: 0, width: 16, height: 16), "paddings of 2 at the left and at the bottom")
        assertColor(tile.remove.plate.backgroundColor, PersonalizationColor.brandBackground)
        assertColor(tile.remove.icon.tintColor, PersonalizationColor.semanticDanger)
        XCTAssertEqual(tile.remove.plate.layer.cornerRadius, 6)
        XCTAssertEqual(tile.remove.plate.layer.maskedCorners, .layerMinXMaxYCorner)
        XCTAssertEqual(tile.remove.frame, CGRect(x: 32, y: 0, width: 28, height: 28))
        XCTAssertTrue(tile.hitTest(CGPoint(x: 33, y: 27), with: nil) === tile.remove)
        for point in [CGPoint(x: 30, y: 30), CGPoint(x: 30, y: 10), CGPoint(x: 50, y: 30), CGPoint(x: 10, y: 50)] {
            XCTAssertTrue(tile.hitTest(point, with: nil) === tile, "\(point) opens")
        }
        tile.sendActions(for: .touchUpInside)
        tile.remove.sendActions(for: .touchUpInside)
        XCTAssertEqual(log, ["open 1", "remove 1"])
        XCTAssertEqual(tile.accessibilityCustomActions?.map(\.name), ["Remove photo"])
        XCTAssertEqual(tile.accessibilityTraits, [.image, .button])
    }

    func testTheRemoveCornerIsAtTheEndOfTheTile() {
        let view = PersonalizationReviewPhotos(photos: photos(1))
        view.semanticContentAttribute = .forceRightToLeft
        view.onRemove = { _ in }
        KitTest.fit(view, width: 332)
        let tile = tiles(view)[0]
        for part in [tile, tile.remove, tile.remove.plate] { part.semanticContentAttribute = .forceRightToLeft }
        tile.setNeedsLayout()
        tile.remove.setNeedsLayout()
        tile.layoutIfNeeded()
        XCTAssertEqual(tile.remove.frame, CGRect(x: 0, y: 0, width: 28, height: 28))
        XCTAssertEqual(KitTest.frame(tile.remove.plate, in: tile), CGRect(x: 0, y: 0, width: 18, height: 18))
        XCTAssertEqual(KitTest.frame(tile.remove.icon, in: tile), CGRect(x: 0, y: 0, width: 16, height: 16))
        XCTAssertTrue(tile.hitTest(CGPoint(x: 30, y: 30), with: nil) === tile, "the middle opens")
    }

    func testTheAddTileIsThereUntilTheLastPhoto() {
        let view = PersonalizationReviewPhotos(photos: photos(4))
        var adds = 0
        XCTAssertEqual(tiles(view).count, 4)
        view.onAdd = { adds += 1 }
        XCTAssertEqual(tiles(view).count, 5)
        let add = tiles(view)[4]
        XCTAssertEqual(add.accessibilityLabel, "Add photo")
        XCTAssertEqual(add.accessibilityTraits, .button)
        XCTAssertEqual(KitTest.fit(view, width: 332).height, 60)
        let plus = KitTest.visible(UIImageView.self, in: add).first { $0.image == PersonalizationIcons.plusLarge }
        XCTAssertEqual(plus.map { KitTest.frame($0, in: add) }, CGRect(x: 18, y: 18, width: 24, height: 24))
        assertColor(plus?.tintColor, PersonalizationColor.textHint)
        add.sendActions(for: .touchUpInside)
        XCTAssertEqual(adds, 1)

        view.photos = photos(5)
        XCTAssertEqual(tiles(view).count, 5, "no more than five")
        view.maxPhotos = 6
        XCTAssertEqual(tiles(view).count, 6)
        view.onAdd = nil
        view.photos = []
        XCTAssertEqual(KitTest.fit(view, width: 332).height, 0, "nothing to show, no place")
    }

    func testTilesThatDoNotFitScroll() {
        let view = PersonalizationReviewPhotos(photos: photos(8))
        KitTest.fit(view, width: 332)
        let scroll = KitTest.views(UIScrollView.self, in: view)[0]
        XCTAssertEqual(scroll.contentSize.width, 8 * 60 + 7 * 8)
        XCTAssertEqual(scroll.bounds.width, 332)
    }

    func testTheHostLoadsThePhotosByTheirAddresses() {
        var loaded: [String] = []
        let view = PersonalizationReviewPhotos()
        view.imageLoader = { _, url in loaded.append(url) }
        view.photos = [.url("a"), .image(UIImage()), .url("b")]
        XCTAssertEqual(loaded, ["a", "b"])
    }

    // MARK: - Viewer

    private func show(_ viewer: PersonalizationReviewPhotoViewer, size: CGSize = CGSize(width: 402, height: 874)) {
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = viewer
        window.isHidden = false
        window.layoutIfNeeded()
        self.window = window
    }

    private func buttons(_ viewer: PersonalizationReviewPhotoViewer) -> [PersonalizationButton] {
        KitTest.visible(PersonalizationButton.self, in: viewer.view)
    }

    private func button(_ label: String, of viewer: PersonalizationReviewPhotoViewer) -> PersonalizationButton? {
        buttons(viewer).first { $0.accessibilityLabel == label }
    }

    private func dots(_ viewer: PersonalizationReviewPhotoViewer) -> PersonalizationDots? {
        KitTest.visible(PersonalizationDots.self, in: viewer.view).first
    }

    func testTheViewerHasTheSizesOfTheDesign() throws {
        let viewer = PersonalizationReviewPhotoViewer(photos: photos(5))
        viewer.onRemove = { _ in }
        show(viewer)
        let safe = viewer.view.safeAreaInsets
        assertColor(viewer.view.backgroundColor, PersonalizationColor.brandBlack)
        XCTAssertEqual(viewer.preferredStatusBarStyle, .lightContent)
        XCTAssertEqual(viewer.overrideUserInterfaceStyle, .dark)
        XCTAssertEqual(viewer.modalPresentationStyle, .fullScreen)

        let back = try XCTUnwrap(button("Back", of: viewer))
        XCTAssertEqual(KitTest.frame(back, in: viewer.view), CGRect(x: 16, y: safe.top + 16, width: 40, height: 40))
        XCTAssertTrue(back.onDark)
        XCTAssertEqual(back.view, .secondary)

        let bottom = 874 - max(64, safe.bottom)
        let remove = try XCTUnwrap(button("Remove photo", of: viewer))
        assertColor(remove.backgroundColor, PersonalizationColor.semanticDanger)
        assertColor(KitTest.visible(UIImageView.self, in: remove).first?.tintColor, PersonalizationColor.textLightPrimary)
        XCTAssertEqual(KitTest.frame(remove, in: viewer.view).size, CGSize(width: 40, height: 40))
        XCTAssertEqual(KitTest.frame(remove, in: viewer.view).midX, 201, accuracy: 0.5)
        let dots = try XCTUnwrap(dots(viewer))
        XCTAssertTrue(dots.onDark)
        XCTAssertEqual(dots.view, .bar)
        XCTAssertEqual(KitTest.frame(dots, in: viewer.view).height, 20)
        XCTAssertEqual(KitTest.frame(remove, in: viewer.view).minY, bottom - 144 + 78, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(remove, in: viewer.view).minY - KitTest.frame(dots, in: viewer.view).maxY, 32, accuracy: 0.5)
        let middle = (KitTest.frame(dots, in: viewer.view).minY + KitTest.frame(remove, in: viewer.view).maxY) / 2
        XCTAssertEqual(middle, bottom - 72, accuracy: 0.5, "in the middle of the block of 144")
        let pager = KitTest.views(UICollectionView.self, in: viewer.view)[0]
        XCTAssertEqual(KitTest.frame(pager, in: viewer.view), CGRect(x: 0, y: safe.top, width: 402, height: bottom - 144 - safe.top))
    }

    func testTheDotsAndThePhotosOfTheViewerFollowEachOther() {
        let viewer = PersonalizationReviewPhotoViewer(photos: photos(3), selectedIndex: 1)
        var changes: [Int] = []
        viewer.onIndexChange = { changes.append($0) }
        show(viewer)
        let pager = KitTest.views(UICollectionView.self, in: viewer.view)[0]
        XCTAssertEqual(pager.contentOffset.x, 402)
        XCTAssertEqual(dots(viewer)?.selectedIndex, 1)
        pager.contentOffset = CGPoint(x: 804, y: 0)
        XCTAssertEqual(viewer.selectedIndex, 2)
        XCTAssertEqual(dots(viewer)?.selectedIndex, 2)
        XCTAssertEqual(changes, [2])
        let page = pager.cellForItem(at: IndexPath(item: 1, section: 0)) as? PersonalizationPhotoPager.Page
        XCTAssertEqual(page.map(\.imageView.contentMode) ?? .scaleAspectFit, .scaleAspectFit)
    }

    func testOnePhotoHasNoDotsAndWithoutACallbackThereIsNoDelete() {
        let viewer = PersonalizationReviewPhotoViewer(photos: photos(1))
        show(viewer)
        XCTAssertNil(dots(viewer))
        XCTAssertEqual(buttons(viewer).count, 1)
        viewer.onRemove = { _ in }
        XCTAssertEqual(buttons(viewer).count, 2)
    }

    func testDeletingAsksTheHostAndAnEmptyListCloses() {
        let viewer = PersonalizationReviewPhotoViewer(photos: photos(3), selectedIndex: 2)
        var removed: [Int] = []
        var closed = 0
        viewer.onRemove = { removed.append($0) }
        viewer.onClose = { closed += 1 }
        show(viewer)
        button("Remove photo", of: viewer)?.sendActions(for: .touchUpInside)
        XCTAssertEqual(removed, [2])
        XCTAssertEqual(viewer.photos.count, 3, "the list is the host's")
        viewer.photos = photos(2)
        XCTAssertEqual(viewer.selectedIndex, 1)
        XCTAssertEqual(dots(viewer)?.count, 2)
        XCTAssertEqual(closed, 0)
        viewer.photos = []
        XCTAssertEqual(closed, 1)
    }

    func testTheBackButtonAndVoiceOverClose() {
        let viewer = PersonalizationReviewPhotoViewer(photos: photos(2))
        var closed = 0
        viewer.onClose = { closed += 1 }
        show(viewer)
        button("Back", of: viewer)?.sendActions(for: .touchUpInside)
        XCTAssertEqual(closed, 1)
        XCTAssertTrue(viewer.accessibilityPerformEscape())
        XCTAssertEqual(closed, 2)
    }

    // MARK: - My review

    private func userReview() -> PersonalizationUserReview {
        let review = PersonalizationUserReview()
        review.product.brand = "Lenovo"
        review.product.name = "IdeaPad"
        review.rating = 5
        review.date = "19 September 2025"
        review.time = "10:35"
        review.recommendation = "I recommend"
        review.sections = [.init(title: "Pros", text: "Pros text"), .init(title: "Cons", text: "Cons text"), .init(title: "Commentary", text: "Commentary text")]
        review.photos = photos(3)
        return review
    }

    func testMyReviewHasTheSizesOfTheDesign() throws {
        let review = userReview()
        XCTAssertEqual(KitTest.fit(review, width: 402).height, 452)
        let stars = KitTest.views(PersonalizationReviewStars.self, in: review)[0]
        XCTAssertEqual(stars.size, .sm)
        XCTAssertEqual(stars.filledStars, 5)
        XCTAssertEqual(KitTest.frame(stars, in: review).origin, CGPoint(x: 0, y: 132))
        let date = try XCTUnwrap(KitTest.label("19 September 2025 | 10:35", in: review))
        assertText(date, 14, 20, .regular, PersonalizationColor.textSecondary)
        XCTAssertEqual(KitTest.frame(date, in: review).maxX, 402, accuracy: 0.5)
        let divider = date.attributedText?.attribute(.foregroundColor, at: 18, effectiveRange: nil) as? UIColor
        assertColor(divider, PersonalizationColor.textHint, "the divider")
        let recommendation = try XCTUnwrap(KitTest.label("I recommend", in: review))
        assertText(recommendation, 16, 24, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(KitTest.frame(recommendation, in: review).minY, 164, accuracy: 0.5)
        let title = try XCTUnwrap(KitTest.label("Pros", in: review))
        let text = try XCTUnwrap(KitTest.label("Pros text", in: review))
        assertText(title, 16, 24, .semibold, PersonalizationColor.textPrimary)
        assertText(text, 16, 24, .regular, PersonalizationColor.textSecondary)
        XCTAssertEqual(KitTest.frame(title, in: review).minY, 200, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(text, in: review).minY, 228, accuracy: 0.5)
        let photos = KitTest.visible(PersonalizationReviewPhotos.self, in: review)[0]
        XCTAssertEqual(KitTest.frame(photos, in: review).minY, 392, accuracy: 0.5)
        XCTAssertTrue(tiles(photos).allSatisfy(\.remove.isHidden), "not edited here")
    }

    func testEveryPartOfMyReviewIsOptional() {
        XCTAssertEqual(KitTest.fit(PersonalizationUserReview(), width: 402).height, 0)
        let dated = PersonalizationUserReview()
        dated.date = "19 September 2025"
        XCTAssertEqual(KitTest.fit(dated, width: 402).height, 20)
        XCTAssertEqual(KitTest.texts(in: dated), ["19 September 2025"], "no time, no divider")
        let text = PersonalizationUserReview()
        text.sections = [.init(title: "Pros", text: "Pros text")]
        XCTAssertEqual(KitTest.fit(text, width: 402).height, 52)
        let product = PersonalizationUserReview()
        product.product.name = "IdeaPad"
        XCTAssertEqual(KitTest.fit(product, width: 402).height, 120)
    }

    func testTheStatusOfMyReviewIsARowUnderTheStarsAndNothingWithoutAText() throws {
        let review = userReview()
        review.statusText = ""
        XCTAssertEqual(KitTest.fit(review, width: 402).height, 452, "as before")
        let moderated = userReview()
        moderated.statusText = "On moderation"
        moderated.status = .warning
        XCTAssertEqual(KitTest.fit(moderated, width: 402).height, 452 + 12 + 16, accuracy: 0.5)
        let status = try XCTUnwrap(KitTest.visible(PersonalizationStatus.self, in: moderated).first)
        XCTAssertEqual(status.status, .warning)
        XCTAssertEqual(status.size, .sm)
        XCTAssertEqual(KitTest.frame(status, in: moderated).minY, 164, accuracy: 0.5, "12 under the stars")
        let recommendation = try XCTUnwrap(KitTest.label("I recommend", in: moderated))
        XCTAssertEqual(KitTest.frame(recommendation, in: moderated).minY, KitTest.frame(status, in: moderated).maxY + 12, accuracy: 0.5)
        moderated.statusText = nil
        XCTAssertTrue(KitTest.visible(PersonalizationStatus.self, in: moderated).isEmpty)
    }

    func testTheCallbacksOfMyReview() {
        let review = userReview()
        var log: [String] = []
        review.onPhotoTap = { log.append("photo \($0)") }
        review.onProductTap = { log.append("product") }
        KitTest.fit(review, width: 402)
        tiles(KitTest.visible(PersonalizationReviewPhotos.self, in: review)[0])[2].sendActions(for: .touchUpInside)
        review.product.sendActions(for: .touchUpInside)
        XCTAssertEqual(log, ["photo 2", "product"])
    }

    func testADateThatDoesNotFitGoesUnderTheStars() throws {
        let review = userReview()
        review.date = "The nineteenth of September 2025"
        KitTest.fit(review, width: 280)
        let date = try XCTUnwrap(KitTest.label("The nineteenth of September 2025 | 10:35", in: review))
        let stars = KitTest.views(PersonalizationReviewStars.self, in: review)[0]
        XCTAssertGreaterThanOrEqual(KitTest.frame(date, in: review).minY, KitTest.frame(stars, in: review).maxY)
        XCTAssertEqual(KitTest.frame(date, in: review).minX, 0, accuracy: 0.5)
    }

    // MARK: - Review of a product

    private func productReview() -> PersonalizationProductReview {
        let review = PersonalizationProductReview()
        review.avatar.initials = "UN"
        review.author = "Username"
        review.date = "25.09.2026 | 10:35"
        review.rating = 4
        review.recommendation = "I recommend"
        review.sections = [.init(title: "Pros:", text: "Pros text"), .init(title: "Cons:", text: "No")]
        return review
    }

    func testTheReviewOfAProductHasTheSizesOfTheDesign() throws {
        let review = productReview()
        XCTAssertEqual(KitTest.fit(review, width: 402).height, 284)
        XCTAssertEqual(review.avatar.size, .sm)
        XCTAssertEqual(KitTest.frame(review.avatar, in: review), CGRect(x: 16, y: 16, width: 40, height: 40))
        let author = try XCTUnwrap(KitTest.label("Username", in: review))
        let date = try XCTUnwrap(KitTest.label("25.09.2026 | 10:35", in: review))
        assertText(author, 18, 28, .semibold, PersonalizationColor.textPrimary)
        assertText(date, 14, 20, .regular, PersonalizationColor.textHint)
        XCTAssertEqual(KitTest.frame(author, in: review).minX, 64, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(author, in: review).midY, 36, accuracy: 0.5)
        XCTAssertEqual(KitTest.frame(date, in: review).minX - KitTest.frame(author, in: review).maxX, 8, accuracy: 0.5)
        let stars = KitTest.views(PersonalizationReviewStars.self, in: review)[0]
        XCTAssertEqual(stars.size, .sm)
        XCTAssertEqual(stars.filledStars, 4)
        XCTAssertEqual(KitTest.frame(stars, in: review).origin, CGPoint(x: 16, y: 72))
        XCTAssertEqual(KitTest.label("I recommend", in: review).map { KitTest.frame($0, in: review).minY } ?? 0, 108, accuracy: 0.5)
        XCTAssertEqual(KitTest.label("Pros:", in: review).map { KitTest.frame($0, in: review).minY } ?? 0, 148, accuracy: 0.5)
    }

    func testTheDateGoesToTheNextLineWhenItDoesNotFit() throws {
        let review = productReview()
        review.author = "A user with a long name"
        KitTest.fit(review, width: 320)
        let author = try XCTUnwrap(KitTest.label("A user with a long name", in: review))
        let date = try XCTUnwrap(KitTest.label("25.09.2026 | 10:35", in: review))
        XCTAssertGreaterThanOrEqual(KitTest.frame(date, in: review).minY, KitTest.frame(author, in: review).maxY - 0.5)
        XCTAssertEqual(KitTest.frame(date, in: review).minX, 64, accuracy: 0.5)
    }

    func testAPhotoOfAProductReviewOpens() {
        let review = productReview()
        var opened: [Int] = []
        review.photos = photos(2)
        review.onPhotoTap = { opened.append($0) }
        KitTest.fit(review, width: 402)
        tiles(KitTest.visible(PersonalizationReviewPhotos.self, in: review)[0])[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(opened, [1])
    }

    // MARK: - Ratings

    func testTheSummaryOfTheRatings() throws {
        let summary = PersonalizationRatingSummary(value: "4.9", rating: 4.9, countText: "12 reviews")
        XCTAssertEqual(KitTest.fit(summary, width: 370).height, 64 + 4 + 24 + 16 + 24)
        let value = try XCTUnwrap(KitTest.label("4.9", in: summary))
        assertText(value, 60, 64, .semibold, PersonalizationColor.textPrimary)
        assertText(KitTest.label("12 reviews", in: summary), 16, 24, .regular, PersonalizationColor.textSecondary)
        let stars = KitTest.views(PersonalizationReviewStars.self, in: summary)[0]
        XCTAssertEqual(stars.size, .md)
        XCTAssertEqual(stars.filledStars, 5)
        XCTAssertEqual(KitTest.frame(stars, in: summary).minY, 68, accuracy: 0.5)
        XCTAssertEqual(summary.accessibilityLabel, "4.9, 12 reviews")
        summary.countText = nil
        XCTAssertEqual(KitTest.fit(PersonalizationRatingSummary(value: "4.9", rating: 3), width: 370).height, 92)
    }

    private func bars(_ view: PersonalizationRatingBars) -> [PersonalizationRatingBars.Row] {
        KitTest.views(PersonalizationRatingBars.Row.self, in: view)
    }

    func testTheBarsOfTheRatings() throws {
        let view = PersonalizationRatingBars(counts: [11, 0, 1, 0, 0])
        XCTAssertEqual(KitTest.fit(view, width: 370).height, 140)
        let rows = bars(view)
        XCTAssertEqual(rows.map(\.stars), [5, 4, 3, 2, 1])
        XCTAssertEqual(rows.map { KitTest.frame($0, in: view).minY }, [0, 28, 56, 84, 112])
        assertText(rows[0].digitLabel, 18, 28, .regular, PersonalizationColor.textHint)
        assertText(rows[0].countLabel, 18, 28, .semibold, PersonalizationColor.textPrimary)
        XCTAssertEqual(Set(rows.map { $0.digitLabel.bounds.width }).count, 1, "one width of the digits")
        XCTAssertEqual(Set(rows.map { $0.countLabel.bounds.width }).count, 1, "one width of the counts")
        XCTAssertEqual(KitTest.frame(rows[1].countLabel, in: view).maxX, 370, accuracy: 0.5)
        let star = try XCTUnwrap(KitTest.views(UIImageView.self, in: rows[0]).first)
        XCTAssertEqual(star.bounds.size, CGSize(width: 16, height: 16))
        assertColor(star.tintColor, PersonalizationColor.semanticWarningSubtle)
        XCTAssertEqual(KitTest.frame(star, in: view).minX - KitTest.frame(rows[0].digitLabel, in: view).maxX, 2, accuracy: 0.5)
        XCTAssertEqual(rows[0].bar.value, 11.0 / 12, accuracy: 0.001)
        XCTAssertEqual(rows[2].bar.value, 1.0 / 12, accuracy: 0.001)
        XCTAssertEqual(KitTest.frame(rows[0].bar, in: view).minX - KitTest.frame(star, in: view).maxX, 8, accuracy: 0.5)
    }

    func testWithoutRatingsTheBarsAreEmpty() {
        for counts in [[], [0, 0, 0, 0, 0], [-3]] as [[Int]] {
            let view = PersonalizationRatingBars(counts: counts)
            XCTAssertTrue(bars(view).allSatisfy { $0.bar.value == 0 }, "\(counts)")
            XCTAssertEqual(bars(view).map { $0.countLabel.attributedText?.string }, Array(repeating: "0", count: 5))
        }
    }

    func testARowOfTheBarsIsReadAsOneAndTappedOnlyWithACallback() {
        let view = PersonalizationRatingBars(counts: [11, 0, 1, 0, 0])
        KitTest.fit(view, width: 370)
        XCTAssertEqual(bars(view).map(\.accessibilityLabel), [
            "5 stars, 11 reviews", "4 stars, 0 reviews", "3 stars, 1 review", "2 stars, 0 reviews", "1 star, 0 reviews"
        ])
        XCTAssertEqual(bars(view)[0].accessibilityTraits, .staticText)
        XCTAssertFalse(bars(view)[0].point(inside: CGPoint(x: 10, y: 10), with: nil))
        var taps: [Int] = []
        view.onRowTap = { taps.append($0) }
        XCTAssertTrue(bars(view)[0].point(inside: CGPoint(x: 10, y: 10), with: nil))
        XCTAssertEqual(bars(view)[0].accessibilityTraits, .button)
        bars(view)[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(taps, [4])
        view.rowLabel = { "\($0)★ — \($1)" }
        XCTAssertEqual(bars(view)[0].accessibilityLabel, "5★ — 11")
    }
}
