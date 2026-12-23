import UIKit
import REES46

/// A screen of the account that belongs to the customer it was opened for: signed out or another
/// customer — it leaves the stack, wherever it is in it.
class ShopCustomerViewController: UIViewController {

    let owner: ShopCustomer?
    private var observer: NSObjectProtocol?

    init(owner: ShopCustomer?) {
        self.owner = owner
        super.init(nibName: nil, bundle: nil)
    }

    /// Of the customer signed in now: `init()` of `UIViewController` comes here.
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        owner = ShopSignIn.shared.customer
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PersonalizationColor.backgroundGeneric
        observer = NotificationCenter.default.addObserver(forName: ShopSignIn.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.follow()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        follow()
    }

    private func follow() {
        let current = ShopSignIn.shared.customer
        if owner.flatMap({ ShopProfileState.follow(current, owner: $0.confirmedPhone) }) == nil { shopLeaveStack() }
    }
}

extension UIViewController {

    /// Off the shop's stack, wherever the screen is in it.
    func shopLeaveStack() {
        guard let stack = navigationController else { return }
        stack.setViewControllers(stack.viewControllers.filter { $0 !== self }, animated: stack.topViewController === self)
    }

    /// The customer's messages on the shop's stack.
    func openShopMessages() {
        navigationController?.pushViewController(ShopMessagesViewController(), animated: true)
    }
}

/// Messages (the layout's PersonalAccount / Messages): the kit's `PersonalizationMessagesScreen` under the
/// shop's header, opened from the account's "Messages" — only for a signed-in customer. The groups come from
/// the demo's "shop backend" (`ShopInbox`) on every show; "Mark all as read" keeps the read ones on the
/// device and tells the server. A group opens its messages. It reports itself to popups v3 as `messages`.
final class ShopMessagesViewController: ShopCustomerViewController {

    private let screen = PersonalizationMessagesScreen(shopId: AppEnvironments.shopId)

    override func viewDidLoad() {
        super.viewDidLoad()
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        // Only the kind: no server's text, no address.
        screen.onError = { error in print("[demo shop] the messages: \(error)") }
        if let owner {
            let inbox = ShopInbox.of(owner)
            screen.loader = { try await inbox.groups() }
            screen.onReadAll = { await inbox.markAllRead() }
            screen.onGroupClick = { [weak self] group in
                self?.navigationController?.pushViewController(ShopMessageGroupViewController(group: group, owner: owner), animated: true)
            }
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}

/// A group's messages (the layout's second PersonalAccount / Messages): the kit's
/// `PersonalizationMessageGroupScreen` with the group the list handed over. What it shows is read. A message
/// with a link of the web opens it in the browser, the others are plain text. It reports itself to popups v3
/// as `message_group`.
final class ShopMessageGroupViewController: ShopCustomerViewController {

    private let group: PersonalizationInboxGroup
    private let screen = PersonalizationMessageGroupScreen(shopId: AppEnvironments.shopId)

    init(group: PersonalizationInboxGroup, owner: ShopCustomer) {
        self.group = group
        super.init(owner: owner)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        screen.group = group
        screen.onBack = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        screen.onError = { error in print("[demo shop] the messages of a group: \(error)") }
        if let owner {
            let inbox = ShopInbox.of(owner)
            let id = group.id
            screen.loader = { page in try await inbox.page(page, of: id) }
            screen.onRead = { messages in inbox.markRead(messages.map(\.id)) }
            screen.onMessageClick = { message in
                guard let link = inbox.link(of: message.id) else { return }
                UIApplication.shared.open(link)
            }
        }
        let header = shopAddHeader(surface: PersonalizationColor.backgroundGeneric, opensAccount: false)
        screen.shopPinScreen(to: view, under: header)
    }
}
