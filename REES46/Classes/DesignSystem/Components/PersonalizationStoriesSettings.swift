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
    public let closeSwipe: CloseSwipe
    public let slowNetworkVideo: SlowNetworkVideo
    public let viewedOrder: ViewedOrder
    /// Сколько сохранённых кампаний блока показывается (`saved_count` ленты); 0 — папки нет.
    public let savedCount: Int

    public init(
        likeButton: Bool = false,
        dislikeButton: Bool = false,
        saveButton: Bool = false,
        actionColor: UIColor? = nil,
        closeSwipe: CloseSwipe = .any,
        slowNetworkVideo: SlowNetworkVideo = .poster,
        viewedOrder: ViewedOrder = .keep,
        savedCount: Int = 0
    ) {
        self.likeButton = likeButton
        self.dislikeButton = dislikeButton
        self.saveButton = saveButton
        self.actionColor = actionColor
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
            closeSwipe: text("close_swipe").flatMap(CloseSwipe.init(rawValue:)) ?? .any,
            slowNetworkVideo: text("slow_network_video").flatMap(SlowNetworkVideo.init(rawValue:)) ?? .poster,
            viewedOrder: text("viewed_order").flatMap(ViewedOrder.init(rawValue:)) ?? .keep,
            savedCount: StoriesJSON.number(payload["saved_count"]).flatMap { $0.isFinite && $0 > 0 && $0 < 1e9 ? Int($0) : nil } ?? 0
        )
    }
}
