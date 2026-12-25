import XCTest
import REES46

/// The account's reviews as an app sees them, without `@testable`: it compiles only while everything a host
/// fills stays public. Nothing reaches a server.
final class PersonalizationReviewsPublicApiTests: XCTestCase {

    func testTheModelsWithTheirDefaults() {
        let item = PersonalizationReviewItem(id: "1", name: "Product")
        XCTAssertNil(item.brand)
        XCTAssertNil(item.imageUrl)
        let record = PersonalizationReviewRecord(id: "1", name: "Product", rating: 4)
        XCTAssertNil(record.statusText)
        XCTAssertEqual(record.status, .info)
        XCTAssertTrue(record.sections.isEmpty && record.photos.isEmpty)
        let page = PersonalizationReviewsPage(reviews: [record])
        XCTAssertFalse(page.hasMore)
        XCTAssertNil(page.total)
        XCTAssertEqual(page.waitingCount, 0)
        let form = PersonalizationReviewForm(rating: 5)
        XCTAssertNil(form.recommended)
        XCTAssertEqual([form.advantages, form.disadvantages, form.comment], ["", "", ""])
        XCTAssertNotEqual(PersonalizationReviewSubmitResult.ok, .error(nil))
    }

    func testTheDefaultsAreTheSameOnEveryPlatform() {
        let list = PersonalizationReviewsScreen()
        XCTAssertEqual(list.screenName, "reviews")
        XCTAssertEqual(
            [list.titleText, list.waitingText, list.reviewsTitleText, list.countPrefix, list.countSeparator, list.loadMoreText,
             list.loadMoreErrorText, list.emptyText, list.startShoppingText, list.errorText, list.retryText],
            ["Reviews", "Waiting for your reviews", "Your reviews", "Showed", "from", "Load more",
             "Could not load more reviews. Try again.", "You have not left any reviews yet.", "Start shopping",
             "Could not load the reviews.", "Retry"]
        )
        XCTAssertNil(list.reviews)
        XCTAssertFalse(list.isLoading || list.isLoadingMore || list.hasMore)

        let form = PersonalizationNewReviewScreen()
        XCTAssertEqual(form.screenName, "new_review")
        XCTAssertEqual(
            [form.titleText, form.recommendText, form.recommendYesText, form.recommendNoText, form.advantagesLabelText, form.disadvantagesLabelText,
             form.commentLabelText, form.photosTitleText, form.sendText, form.previousText, form.nextText, form.sentText, form.errorText, form.finishedText],
            ["New review", "Would you recommend this product?", "I recommend this product", "I do not recommend this product",
             "Advantages", "Disadvantages", "Comment", "Product photos", "Send review", "Previous", "Next",
             "Thank you! Your review has been sent.", "Could not send the review. Try again.", "You have reviewed everything."]
        )
        XCTAssertEqual(form.maxPhotos, 5)
        XCTAssertNil(form.onAddPhotos)
        XCTAssertNil(form.currentItem)
        XCTAssertFalse(form.isSubmitting)
    }

    func testAHostFillsEveryInput() {
        let list = PersonalizationReviewsScreen(shopId: "reviews-public")
        list.screenName = nil
        list.loader = { _ in PersonalizationReviewsPage(reviews: []) }
        list.onBack = {}
        list.onWaitingClick = {}
        list.onProductClick = { _ in }
        list.onStartShopping = {}
        list.onError = { _ in }
        list.imageLoader = { _, _ in }
        list.photoLabel = { "\($0)/\($1)" }
        list.isScrollEnabled = false
        list.reload()
        list.emptyText = ""
        XCTAssertEqual(list.emptyText, PersonalizationReviewsScreen.defaultEmptyText, "a blank text is the default")

        let form = PersonalizationNewReviewScreen(shopId: "reviews-public")
        form.screenName = nil
        form.items = [PersonalizationReviewItem(id: "1", name: "Product")]
        form.startItemId = "1"
        form.submit = { _, _ in .ok }
        form.onAddPhotos = { _ in [] }
        form.photosHintText = { "\($0)" }
        form.onSubmitted = { _, _ in }
        form.onFinished = {}
        form.onBack = {}
        form.imageLoader = { _, _ in }
        form.isScrollEnabled = false
        XCTAssertEqual(form.currentItem?.id, "1")

        let review = PersonalizationUserReview()
        review.statusText = "Published"
        review.status = .success
        XCTAssertEqual(review.statusText, "Published")
    }
}
