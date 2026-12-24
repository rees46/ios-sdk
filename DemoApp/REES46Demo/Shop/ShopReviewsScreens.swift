import UIKit
import REES46

/// Reviews (the layout's PersonalAccount / Reviews / My reviews): the kit's `PersonalizationReviewsScreen`
/// under the shop's header, opened from the account's "Reviews" — only for a signed-in customer. The reviews
/// come from the demo's "shop backend" (`ShopReviews`) on every show; "Waiting for your reviews" opens the
/// form, a product its page, "Start shopping" goes back to Home. It reports itself to popups v3 as `reviews`.
final class ShopReviewsViewController: ShopCustomerViewController {

    private let screen = PersonalizationReviewsScreen(shopId: AppEnvironments.shopId)

    override func viewDidLoad() {
        super.viewDidLoad()
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        // Only the kind: no server's text, no address.
        screen.onError = { error in print("[demo shop] the reviews: \(error)") }
        // The stub's pictures are of the app itself.
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        screen.onStartShopping = { [weak self] in self?.navigationController?.popToRootViewController(animated: true) }
        if let owner {
            let reviews = Shop.reviews(of: owner)
            screen.loader = { page in try await reviews.page(page) }
            // The stub's products are not of the shop's catalogue: they have no page.
            if ShopBackendKeys.local != nil {
                screen.onProductClick = { [weak self] review in reviews.productId(of: review.id).map { self?.openShopProduct($0) } }
            }
            screen.onWaitingClick = { [weak self] in
                self?.navigationController?.pushViewController(ShopNewReviewViewController(reviews: reviews, owner: owner), animated: true)
            }
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}

/// New review (the layout's PersonalAccount / Reviews / New review): the kit's `PersonalizationNewReviewScreen`
/// with the products the list has counted. No photos: REES46's reviews take none. After the last review it
/// closes, in `closeDelay`: the thanks are read first. It reports itself to popups v3 as `new_review`.
final class ShopNewReviewViewController: ShopCustomerViewController {

    private static let closeDelay: TimeInterval = 1.5

    private let reviews: ShopReviews
    private let screen = PersonalizationNewReviewScreen(shopId: AppEnvironments.shopId)

    init(reviews: ShopReviews, owner: ShopCustomer) {
        self.reviews = reviews
        super.init(owner: owner)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let reviews = self.reviews
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        screen.items = reviews.waiting
        screen.submit = { item, form in await reviews.submit(item, form) }
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onFinished = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDelay) { self?.shopLeaveStack() }
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}

extension Shop {

    /// How long a reviewed product may take: the list waits for the names, and the SDK may never come up.
    private static let productTimeout: TimeInterval = 5

    /// The customer's reviews; a product that is not in the device's orders comes from the SDK
    /// (`getProductInfo`, as on the product's page).
    @MainActor
    static func reviews(of customer: ShopCustomer) -> ShopReviews {
        ShopReviews.of(customer, product: { await product(of: $0) })
    }

    @MainActor
    private static func product(of id: String) async -> ShopReviewProduct? {
        await withCheckedContinuation { continuation in
            // On the main thread only: the answer or the timeout, whichever is first.
            var waiting: Cancellable?
            var isAnswered = false
            func answer(_ product: ShopReviewProduct?) {
                guard !isAnswered else { return }
                isAnswered = true
                waiting?.cancel()
                waiting = nil
                continuation.resume(returning: product)
            }
            waiting = withSDK { sdk in
                sdk.getProductInfo(id: id) { result in
                    var product: ShopReviewProduct?
                    if case .success(let info) = result, !info.id.isEmpty, !info.name.isEmpty {
                        let card = info.shopCard
                        product = ShopReviewProduct(
                            pair: ShopReviewPair(order: "", product: id), name: card.name, brand: card.brand, imageUrl: card.imageUrl
                        )
                    }
                    DispatchQueue.main.async { answer(product) }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + productTimeout) { answer(nil) }
        }
    }
}

extension UIViewController {

    /// The customer's reviews on the shop's stack.
    func openShopReviews() {
        navigationController?.pushViewController(ShopReviewsViewController(), animated: true)
    }
}
