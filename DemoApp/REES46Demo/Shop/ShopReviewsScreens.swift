import UIKit
import REES46

/// Reviews (the layout's PersonalAccount / Reviews / My reviews): the kit's `PersonalizationReviewsScreen`
/// under the shop's header, opened from the account's "Reviews" — only for a signed-in customer. The reviews
/// come from the demo's "shop backend" (`ShopReviews`) on every show and after a sent review; "Waiting for your
/// reviews" opens the form, a product its page, "Start shopping" goes back to Home. It reports itself to popups
/// v3 as `reviews`.
final class ShopReviewsViewController: ShopCustomerViewController {

    private let screen = PersonalizationReviewsScreen(shopId: AppEnvironments.shopId)
    private var changes: NSObjectProtocol?

    deinit {
        changes.map(NotificationCenter.default.removeObserver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Sent from a form that is gone by then: the list on the screen is told, one under a screen loads on its show.
        changes = NotificationCenter.default.addObserver(forName: ShopReviews.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.screen.reload()
        }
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
                // The row is of the last load: everything may be reviewed since.
                guard !reviews.waiting.isEmpty else { self?.screen.reload(); return }
                self?.navigationController?.pushViewController(ShopNewReviewViewController(reviews: reviews, owner: owner), animated: true)
            }
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}

/// New review (the layout's PersonalAccount / Reviews / New review): the kit's `PersonalizationNewReviewScreen`
/// with the products the list has counted. No photos: REES46's reviews take none. After the last review it
/// closes, in `closeDelay`: the thanks are read first; shown with nothing left to review, it closes at once. It
/// reports itself to popups v3 as `new_review`.
final class ShopNewReviewViewController: ShopCustomerViewController {

    private static let closeDelay: TimeInterval = 1.5

    private let reviews: ShopReviews
    private let screen = PersonalizationNewReviewScreen(shopId: AppEnvironments.shopId)
    private var changes: NSObjectProtocol?

    init(reviews: ShopReviews, owner: ShopCustomer) {
        self.reviews = reviews
        super.init(owner: owner)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        changes.map(NotificationCenter.default.removeObserver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let reviews = self.reviews
        // Of another form: its review was not accepted, the product waits again.
        changes = NotificationCenter.default.addObserver(forName: ShopReviews.didChange, object: nil, queue: .main) { [weak self] _ in
            if self?.viewIfLoaded?.window != nil { self?.showWaiting() }
        }
        screen.imageLoader = { view, url in DemoImageLoader.shared.load(url, into: view) }
        screen.submit = { item, form in await reviews.submit(item, form) }
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onFinished = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDelay) { self?.shopLeaveStack() }
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showWaiting()
    }

    /// While this form sends, its own product waits for no other review: the screen has it till the answer.
    private func showWaiting() {
        guard !screen.isSubmitting else { return }
        let waiting = reviews.waiting
        screen.items = waiting
        if waiting.isEmpty { shopLeaveStack() }
    }
}

extension Shop {

    /// How long a reviewed product may take: the SDK may never come up. The list does not wait that long
    /// (`ShopReviews.namesTimeout`), a later answer is for its next show.
    private static let productTimeout: TimeInterval = 30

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
