import UIKit

/// Группа сообщений покупателя для экранов сообщений кита (`PersonalizationMessagesScreen`,
/// `PersonalizationMessageGroupScreen`): «Orders», «Promotions». Всё — данные хоста: рассылки магазина
/// покупателю (`GET /notifications`) требуют секрет магазина, кит его не хранит и не шлёт. Строки хост
/// отдаёт готовыми, время («Now», «11:25») — тоже.
public struct PersonalizationInboxGroup: Equatable {
    /// Для колбэков; другой `id` — другая группа.
    public var id: String
    public var title: String
    /// Подробности под названием; `nil` или пусто — без строки.
    public var details: String?
    /// Время последнего сообщения; `nil` или пусто — без него.
    public var time: String?
    /// Число непрочитанных; ноль и меньше — без бейджа.
    public var unreadCount: Int
    /// Инициалы аватара; `nil` или пусто — первая буква названия.
    public var initials: String?
    /// Картинка аватара адресом: её грузит `imageLoader` экрана, без него — встроенный загрузчик. Пока
    /// её нет, видны инициалы.
    public var imageUrl: String?
    /// Подложка аватара.
    public var avatarView: PersonalizationAvatar.View

    public init(
        id: String,
        title: String,
        details: String? = nil,
        time: String? = nil,
        unreadCount: Int = 0,
        initials: String? = nil,
        imageUrl: String? = nil,
        avatarView: PersonalizationAvatar.View = .neutral
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.time = time
        self.unreadCount = unreadCount
        self.initials = initials
        self.imageUrl = imageUrl
        self.avatarView = avatarView
    }
}

/// Сообщение группы.
public struct PersonalizationInboxMessage: Equatable {
    /// Для колбэков и слияния страниц: сообщение с тем же `id` в ленте одно.
    public var id: String
    public var text: String
    /// `nil` или пусто — без заголовка.
    public var title: String?
    /// Время строкой хоста; `nil` или пусто — без него.
    public var time: String?
    /// Подпись дня — «20 December 2026», «Today»: подряд идущие сообщения с одной подписью стоят под ней
    /// одной секцией. Пусто — без подписи.
    /// Экран строку не разбирает: после полуночи загруженные раньше останутся под прежней до следующего показа.
    public var date: String
    public var unread: Bool
    /// Нажимается ли сообщение, когда у экрана есть `onMessageClick`: `false` — обычный текст и с ним.
    public var clickable: Bool

    public init(
        id: String,
        text: String,
        title: String? = nil,
        time: String? = nil,
        date: String,
        unread: Bool = false,
        clickable: Bool = true
    ) {
        self.id = id
        self.text = text
        self.title = title
        self.time = time
        self.date = date
        self.unread = unread
        self.clickable = clickable
    }
}

/// Страница сообщений группы: новые первыми, как их отдаёт API.
public struct PersonalizationInboxPage: Equatable {
    public var messages: [PersonalizationInboxMessage]
    /// Есть ли страница старше; пустая страница — конец ленты и с `true`.
    public var hasMore: Bool

    public init(messages: [PersonalizationInboxMessage], hasMore: Bool = false) {
        self.messages = messages
        self.hasMore = hasMore
    }
}

// MARK: - Общее экранов сообщений

/// Части, общие для списка групп и ленты.
enum InboxParts {

    /// Инициалы группы: свои или первая буква названия, заглавная; без букв — первый знак.
    static func initials(of group: PersonalizationInboxGroup) -> String? {
        if let own = group.initials, !own.isEmpty { return own }
        let title = group.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return (title.first(where: \.isLetter) ?? title.first).map { String($0).uppercased() }
    }

    /// Аватар по группе. Картинка грузится, только когда адрес другой: новое число непрочитанных её не
    /// перезагружает.
    static func apply(
        _ group: PersonalizationInboxGroup,
        previous: PersonalizationInboxGroup?,
        to avatar: PersonalizationAvatar,
        imageLoader: ((UIImageView, String) -> Void)?
    ) {
        avatar.initials = initials(of: group)
        avatar.view = group.avatarView
        let url = group.imageUrl ?? ""
        guard previous == nil || url != (previous?.imageUrl ?? "") else { return }
        avatar.image = nil
        avatar.imageLoader = url.isEmpty ? nil : { view in OrderScreenParts.loadImage(view, url: url, with: imageLoader) }
    }
}

/// Лента группы: слияние страниц и строки на экране. Сообщения — новые первыми, как в API; на экране —
/// старые сверху.
enum InboxFeed {

    /// Строка ленты и отступ над её содержимым: первая — 16, дата секции — 16, сообщение — 8.
    struct Row: Equatable {
        enum Kind: Equatable {
            /// Загрузчик страницы старше или «Retry» после её ошибки.
            case older(failed: Bool)
            case date(String)
            case message(PersonalizationInboxMessage)
        }

        let kind: Kind
        let top: CGFloat

        var messageId: String? {
            if case .message(let message) = kind { return message.id }
            return nil
        }
    }

    /// Без повторов по `id`: остаётся первое.
    static func unique(_ messages: [PersonalizationInboxMessage], except known: Set<String> = []) -> [PersonalizationInboxMessage] {
        var seen = known
        return messages.filter { seen.insert($0.id).inserted }
    }

    /// Первая страница, загруженная заново, поверх ленты. Для своего отрезка она и есть правда — состав и
    /// порядок; за ней — загруженные раньше, что старше последнего общего сообщения. `nil` — ленту надо
    /// начинать заново: общих нет, между лентой и страницей пропуск; или у общего другая подпись дня —
    /// прошла полночь, и подписи старых страниц тоже устарели. `removed` — из отрезка что-то пропало.
    static func merge(
        _ page: [PersonalizationInboxMessage],
        into feed: [PersonalizationInboxMessage]
    ) -> (messages: [PersonalizationInboxMessage], removed: Bool)? {
        let fresh = unique(page)
        let dates = Dictionary(uniqueKeysWithValues: fresh.map { ($0.id, $0.date) })
        guard let last = feed.lastIndex(where: { dates[$0.id] != nil }) else { return nil }
        let sameDays = feed.allSatisfy { dates[$0.id] == nil || dates[$0.id] == $0.date }
        guard sameDays else { return nil }
        let removed = feed[...last].contains { dates[$0.id] == nil }
        return (fresh + feed[(last + 1)...], removed)
    }

    /// Строки экрана; `older` — верхняя строка: есть ли страницы старше и не упала ли последняя.
    static func rows(_ messages: [PersonalizationInboxMessage], older: Row.Kind?) -> [Row] {
        let section = PersonalizationSpacing.xl   // 16
        let step = PersonalizationSpacing.md      // 8
        var rows: [Row] = older.map { [Row(kind: $0, top: section)] } ?? []
        var date: String?
        for message in messages.reversed() {
            let opensSection = date != message.date
            date = message.date
            if opensSection, !message.date.isEmpty {
                rows.append(Row(kind: .date(message.date), top: section))
            }
            // Секция без подписи отделена от прошлой тем же отступом, что и с ней.
            rows.append(Row(kind: .message(message), top: opensSection && message.date.isEmpty ? section : step))
        }
        return rows
    }
}
