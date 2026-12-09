import UIKit

/// Настройки темы блока сторис из `settings` ленты API v3, которые читает SDK: кнопки плеера
/// (`reactions.md`) и поведение плеера (`player_behavior.md`). Без ключа — значение по умолчанию
/// контракта, так что старая лента ведёт себя как раньше. У старого API настроек нет (`nil` у
/// `PersonalizationStories.settings`).
public struct PersonalizationStoriesSettings: Equatable {

    /// Каким вертикальным свайпом закрывается плеер (`close_swipe`).
    public enum CloseSwipe: String {
        case any, down, up
    }

    /// Видео-слайд на медленной сети (`slow_network_video`): постером или видео.
    public enum SlowNetworkVideo: String {
        case poster, video
    }

    /// Просмотренные кампании (`viewed_order`): остаются на месте или уходят в конец ленты.
    public enum ViewedOrder: String {
        case keep, end
    }

    /// Кнопка «Нравится» (`like_button: visible`).
    public let likeButton: Bool
    /// Кнопка «Не нравится» (`dislike_button: visible`).
    public let dislikeButton: Bool
    /// Кнопка «Сохранить» и папка «Сохраненные» (`save_button: visible`).
    public let saveButton: Bool
    /// Цвет кнопок плеера (`action_color`); `nil` — цвет SDK.
    public let actionColor: UIColor?
    /// Цвет нажатой кнопки плеера (`action_active_color`: стоит лайк, кампания сохранена); `nil` —
    /// цвет SDK.
    public let actionActiveColor: UIColor?
    public let closeSwipe: CloseSwipe
    public let slowNetworkVideo: SlowNetworkVideo
    public let viewedOrder: ViewedOrder
    /// Сколько сохранённых кампаний блока показывается (`saved_count` ленты); 0 — папки нет.
    /// После «Сохранить» в плеере виджет пересчитывает его сам (±1), без перезапроса ленты.
    public internal(set) var savedCount: Int

    /// Кнопки плеера, включённые в теме, в порядке показа: «Нравится», «Не нравится», «Сохранить».
    public var actions: [PersonalizationStoryAction] {
        var actions: [PersonalizationStoryAction] = []
        if likeButton { actions.append(.like) }
        if dislikeButton { actions.append(.dislike) }
        if saveButton { actions.append(.save) }
        return actions
    }

    /// Папка «Сохраненные» в конце ленты: кнопка «Сохранить» включена и сохранённые есть.
    public var showsSavedFolder: Bool {
        saveButton && savedCount > 0
    }

    public init(
        likeButton: Bool = false,
        dislikeButton: Bool = false,
        saveButton: Bool = false,
        actionColor: UIColor? = nil,
        actionActiveColor: UIColor? = nil,
        closeSwipe: CloseSwipe = .any,
        slowNetworkVideo: SlowNetworkVideo = .poster,
        viewedOrder: ViewedOrder = .keep,
        savedCount: Int = 0
    ) {
        self.likeButton = likeButton
        self.dislikeButton = dislikeButton
        self.saveButton = saveButton
        self.actionColor = actionColor
        self.actionActiveColor = actionActiveColor
        self.closeSwipe = closeSwipe
        self.slowNetworkVideo = slowNetworkVideo
        self.viewedOrder = viewedOrder
        self.savedCount = savedCount
    }
}

extension PersonalizationStoriesSettings {

    static let visible = "visible"

    /// Из `payload` ленты v3: `settings` и `saved_count`. Неизвестное значение — по умолчанию.
    init(payload: [String: Any]) {
        let settings = StoriesJSON.object(payload["settings"]) ?? [:]
        func text(_ key: String) -> String? { StoriesJSON.string(settings[key]) }
        self.init(
            likeButton: text("like_button") == Self.visible,
            dislikeButton: text("dislike_button") == Self.visible,
            saveButton: text("save_button") == Self.visible,
            actionColor: PersonalizationStoryColors.parse(css: text("action_color")),
            actionActiveColor: PersonalizationStoryColors.parse(css: text("action_active_color")),
            closeSwipe: text("close_swipe").flatMap(CloseSwipe.init(rawValue:)) ?? .any,
            slowNetworkVideo: text("slow_network_video").flatMap(SlowNetworkVideo.init(rawValue:)) ?? .poster,
            viewedOrder: text("viewed_order").flatMap(ViewedOrder.init(rawValue:)) ?? .keep,
            savedCount: StoriesJSON.number(payload["saved_count"]).flatMap { $0.isFinite && $0 > 0 && $0 < 1e9 ? Int($0) : nil } ?? 0
        )
    }
}

/// Кнопка плеера сторис API v3 (`reactions.md`): «Нравится», «Не нравится», «Сохранить».
public enum PersonalizationStoryAction: String, CaseIterable {
    case like, dislike, save

    /// Нажата ли кнопка у кампании: лайк и дизлайк — по `reaction`, «Сохранить» — по `favorite`.
    public func isActive(for story: PersonalizationStory) -> Bool {
        switch self {
        case .like: return story.reaction == .like
        case .dislike: return story.reaction == .dislike
        case .save: return story.favorite
        }
    }

    /// Реакция после нажатия: повторное нажатие снимает её, нажатие второй — переключает.
    static func nextReaction(_ current: PersonalizationStory.Reaction?, _ tapped: PersonalizationStory.Reaction) -> PersonalizationStory.Reaction? {
        current == tapped ? nil : tapped
    }
}
