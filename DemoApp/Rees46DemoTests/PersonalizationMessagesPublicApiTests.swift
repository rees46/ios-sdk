import XCTest
import REES46

/// The account's messages as an app sees them, without `@testable`: it compiles only while everything a host
/// fills stays public. Nothing reaches a server.
final class PersonalizationMessagesPublicApiTests: XCTestCase {

    func testTheModelsWithEveryFieldAndTheirDefaults() {
        var group = PersonalizationInboxGroup(
            id: "1", title: "Orders", details: "Status updates", time: "Now", unreadCount: 5, initials: "OR",
            imageUrl: "https://example.com/1.png", avatarView: .info
        )
        group.unreadCount = 0
        let bare = PersonalizationInboxGroup(id: "2", title: "Bonuses")
        XCTAssertNil(bare.details)
        XCTAssertNil(bare.time)
        XCTAssertEqual(bare.unreadCount, 0)
        XCTAssertNil(bare.initials)
        XCTAssertNil(bare.imageUrl)
        XCTAssertEqual(bare.avatarView, .neutral)
        XCTAssertNotEqual(group, bare)

        let message = PersonalizationInboxMessage(id: "1", text: "Text", date: "Today")
        XCTAssertNil(message.title)
        XCTAssertNil(message.time)
        XCTAssertFalse(message.unread)
        XCTAssertTrue(message.clickable)
        let full = PersonalizationInboxMessage(id: "1", text: "Text", title: "Title", time: "9:00", date: "Today", unread: true, clickable: false)
        XCTAssertNotEqual(message, full)
        XCTAssertFalse(PersonalizationInboxPage(messages: [message]).hasMore)
        XCTAssertTrue(PersonalizationInboxPage(messages: [], hasMore: true).hasMore)
    }

    func testTheDefaultsAreTheSameOnEveryPlatform() {
        let list = PersonalizationMessagesScreen()
        XCTAssertEqual(list.screenName, "messages")
        XCTAssertEqual(
            [list.titleText, list.readAllText, list.readAllErrorText, list.emptyText, list.errorText, list.retryText],
            ["Messages", "Mark all as read", "Could not mark the messages as read. Try again.", "You have no messages yet.",
             "Could not load the messages.", "Retry"]
        )
        XCTAssertNil(list.groups)
        XCTAssertFalse(list.isLoading)
        XCTAssertFalse(list.isReadingAll)
        XCTAssertTrue(list.isScrollEnabled)

        let feed = PersonalizationMessageGroupScreen()
        XCTAssertEqual(feed.screenName, "message_group")
        XCTAssertEqual([feed.emptyText, feed.errorText, feed.retryText], ["No messages here yet.", "Could not load the messages.", "Retry"])
        XCTAssertNil(feed.messages)
        XCTAssertFalse(feed.isLoading)
        XCTAssertFalse(feed.isLoadingMore)
        XCTAssertFalse(feed.hasMore)
    }

    func testAHostFillsEveryInput() {
        let list = PersonalizationMessagesScreen(shopId: "messages-public")
        list.shopId = "messages-public"
        list.screenName = nil
        list.loader = { [] }
        list.titleText = "Сообщения"
        list.readAllText = "Прочитать все"
        list.readAllErrorText = "Не удалось"
        list.emptyText = "Пусто"
        list.errorText = "Ошибка"
        list.retryText = "Повторить"
        list.unreadLabel = { "\($0)" }
        list.imageLoader = { _, _ in }
        list.onBack = {}
        list.onGroupClick = { _ in }
        list.onReadAll = {}
        list.onError = { _ in }
        list.isScrollEnabled = false
        list.attach(FakeSDK(shopId: "messages-public"))
        XCTAssertNotNil(list.sdk)
        list.title.text = "Мои сообщения"
        list.emptyState.title = "Пусто"
        list.errorState.message = "Ошибка"

        let feed = PersonalizationMessageGroupScreen(shopId: "messages-public", group: PersonalizationInboxGroup(id: "1", title: "Orders"))
        feed.shopId = "messages-public"
        feed.screenName = "inbox"
        feed.group = PersonalizationInboxGroup(id: "2", title: "Bonuses")
        feed.loader = { _ in PersonalizationInboxPage(messages: []) }
        feed.emptyText = "Пусто"
        feed.errorText = "Ошибка"
        feed.retryText = "Повторить"
        feed.imageLoader = { _, _ in }
        feed.onBack = {}
        feed.onMessageClick = { _ in }
        feed.onRead = { _ in }
        feed.onError = { _ in }
        feed.attach(FakeSDK(shopId: "messages-public"))
        XCTAssertEqual(feed.title.text, "Bonuses")
        feed.emptyState.message = "Пусто"
        feed.errorState.message = "Ошибка"

        let message = PersonalizationMessage(text: "Text")
        message.onTap = {}
        XCTAssertEqual(message.accessibilityTraits, .button)
    }
}
