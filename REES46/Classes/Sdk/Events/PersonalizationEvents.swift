import Foundation

// Публичные события SDK для внешней аналитики (DEV-4869, мобильная часть DEV-4950): каждое событие
// сторис и попапов v3 — то же, что SDK шлёт на сервер, — отдаётся слушателям приложения, например
// для пересылки в AppMetrica. Формат и имена — как у веба (`v3/src/sdk-events.ts`), чтобы аналитика
// клиента не зависела от платформы:
//
//     { "source": "stories", "type": "slide_view", "block_id": "a1b2c3", "campaign_id": 5, "slide_id": 101, "params": {} }
//
//     sdk.setEventListener(source: .stories) { event in
//         AppMetrica.reportEvent(name: "r46_\(event.source.rawValue)_\(event.type)", parameters: event.json)
//     }

/// Источник события SDK.
public enum PersonalizationEventSource: String, CaseIterable {
    case stories
    case popup
    /// Игры (`PersonalizationGames`): `campaignId` — код игры.
    case game
}

/// Событие SDK для внешней аналитики. Значение неизменяемо: слушатель получает свою копию.
///
/// Сторис (`source: .stories`): `campaign_open`, `link_open` (`url`), `slide_view`, `slide_time`
/// (`duration` — мс, `progress` — процент 0–100), `campaign_complete`, `close`, `click` (`url`,
/// `product_id`), `like` / `dislike` / `unlike`, `favorite` / `unfavorite`, `share` / `shared_open`,
/// `widget_answer` (`widget_type`, `widget_code`, `option_ids` / `text` / `rate` / `comment`).
/// `text` и `comment` — свободный ввод посетителя, в нём бывают персональные данные.
///
/// Попапы v3 (`source: .popup`): `show`, `click`, `close`, `submit`, `subscribe` (`channel`),
/// `prize`; `blockId` и `slideId` — `nil`.
///
/// Игры (`source: .game`, `campaignId` — код игры, `blockId` и `slideId` — `nil`): `game_open`,
/// `game_close` (`source` — `story` / `popup` / `sdk`, `source_id` — id кампании или попапа),
/// `game_start` (плюс `session_id`), `game_finish` (плюс `session_id`, `won`, `outcome`, `value`, `score`).
public struct PersonalizationEvent {
    public let source: PersonalizationEventSource
    /// Тип события: `slide_view`, `click`, `show`…
    public let type: String
    /// Код блока сторис; у попапов — `nil`.
    public let blockId: String?
    /// Кампания сторис или id попапа.
    public let campaignId: String?
    /// Слайд кампании (`39_0` у товарных); у попапов — `nil`.
    public let slideId: String?
    /// Параметры события; пустых значений нет.
    public let params: [String: Any]

    public init(
        source: PersonalizationEventSource,
        type: String,
        blockId: String? = nil,
        campaignId: String? = nil,
        slideId: String? = nil,
        params: [String: Any] = [:]
    ) {
        self.source = source
        self.type = type
        self.blockId = Self.nonEmpty(blockId)
        self.campaignId = Self.nonEmpty(campaignId)
        self.slideId = Self.nonEmpty(slideId)
        self.params = params.compactMapValues(Self.value)
    }

    /// Событие в формате веба: `source`, `type`, `block_id`, `campaign_id`, `slide_id`, `params`;
    /// числовые id — числами, как в ленте, прочие — строками; нет значения — `NSNull`.
    public var json: [String: Any] {
        [
            "source": source.rawValue,
            "type": type,
            "block_id": blockId ?? NSNull(),
            "campaign_id": Self.jsonId(campaignId),
            "slide_id": Self.jsonId(slideId),
            "params": params
        ]
    }

    static func jsonId(_ id: String?) -> Any {
        guard let id else { return NSNull() }
        if StoriesShareLink.isNumber(id, maxDigits: 18), let number = Int(id) { return number }
        return id
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return text
    }

    /// Значение параметра без `Optional`; `nil`, `NSNull` и пустая строка — `nil`, их нет.
    private static func value(_ value: Any) -> Any? {
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            return mirror.children.first.flatMap { Self.value($0.value) }
        }
        switch value {
        case is NSNull: return nil
        case let text as String: return text.isEmpty ? nil : text
        default: return value
        }
    }
}

/// Слушатель событий SDK. Держится SDK, пока его не уберут (`removeEventListener`).
public protocol PersonalizationEventListener: AnyObject {
    /// Событие SDK; на главном потоке.
    func personalizationSDK(didEmit event: PersonalizationEvent)
}

extension PersonalizationSDK {

    /// Слушатель-замыкание событий `source` (`nil` — всех источников): одно на источник, новый
    /// заменяет прежний, `nil` — снимает. Можно до инициализации SDK. Вызывается на главном потоке.
    ///
    /// - Returns: подписка; `cancel()` снимает это замыкание, если его ещё не заменили.
    @discardableResult
    public func setEventListener(
        source: PersonalizationEventSource? = nil,
        _ listener: ((PersonalizationEvent) -> Void)?
    ) -> Cancellable {
        sdkEvents.set(source: source, listener)
    }

    /// Добавить слушатель событий `source` (`nil` — всех источников). Тот же слушатель на тот же
    /// источник повторно не добавляется. Можно до инициализации SDK.
    public func addEventListener(_ listener: PersonalizationEventListener, source: PersonalizationEventSource? = nil) {
        sdkEvents.add(listener, source: source)
    }

    /// Убрать слушатель: с источника `source`, `nil` — со всех его подписок.
    public func removeEventListener(_ listener: PersonalizationEventListener, source: PersonalizationEventSource? = nil) {
        sdkEvents.remove(listener, source: source)
    }

    /// Слушатели этого магазина.
    var sdkEvents: SdkEvents {
        SdkEvents.of(shopId: shopId)
    }
}

/// Слушатели событий SDK одного магазина. Подписка — с любого потока, раздача — на главном,
/// каждому слушателю по снимку: слушатель, снявший себя или другого в колбэке, не ломает раздачу.
final class SdkEvents {

    private struct Entry {
        /// Слушатель-объект; у замыкания — `nil`.
        let listener: PersonalizationEventListener?
        let source: PersonalizationEventSource?
        let token: UUID
        let call: (PersonalizationEvent) -> Void
    }

    private static let registryLock = NSLock()
    private static var registry: [String: SdkEvents] = [:]

    /// Слушатели магазина: общие у всех инстансов SDK с этим `shopId`, есть и до инициализации.
    static func of(shopId: String) -> SdkEvents {
        registryLock.lock()
        defer { registryLock.unlock() }
        if let events = registry[shopId] { return events }
        let events = SdkEvents()
        registry[shopId] = events
        return events
    }

    private let lock = NSLock()
    private var entries: [Entry] = []

    var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return entries.isEmpty
    }

    func add(_ listener: PersonalizationEventListener, source: PersonalizationEventSource?) {
        lock.lock()
        defer { lock.unlock() }
        guard !entries.contains(where: { $0.listener === listener && $0.source == source }) else { return }
        entries.append(Entry(listener: listener, source: source, token: UUID()) { [unowned listener] in
            listener.personalizationSDK(didEmit: $0)
        })
    }

    func remove(_ listener: PersonalizationEventListener, source: PersonalizationEventSource?) {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll { $0.listener === listener && (source == nil || $0.source == source) }
    }

    func set(source: PersonalizationEventSource?, _ call: ((PersonalizationEvent) -> Void)?) -> Cancellable {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll { $0.listener == nil && $0.source == source }
        guard let call else { return .noop }
        let token = UUID()
        entries.append(Entry(listener: nil, source: source, token: token, call: call))
        return Cancellable { [weak self] in self?.removeEntry(token) }
    }

    private func removeEntry(_ token: UUID) {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll { $0.token == token }
    }

    /// Раздать событие слушателям его источника — на главном потоке.
    func emit(_ event: PersonalizationEvent) {
        lock.lock()
        let hasListeners = entries.contains { $0.source == nil || $0.source == event.source }
        lock.unlock()
        guard hasListeners else { return }
        MainThread.run { [self] in
            lock.lock()
            let targets = entries.filter { $0.source == nil || $0.source == event.source }
            lock.unlock()
            for target in targets where isSubscribed(target.token) {
                target.call(event)
            }
        }
    }

    /// Слушатель ещё подписан: снятый в колбэке предыдущего уже не зовётся.
    private func isSubscribed(_ token: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return entries.contains { $0.token == token }
    }
}

extension SdkEvents {

    /// Событие сторис: `event` — внутреннее событие API (`view`, `preview_click`…), публичный тип —
    /// как у веба (`storiesEventType`).
    func emitStories(_ event: String, type: String? = nil, code: String, storyId: String, slideId: String, params: [String: Any] = [:]) {
        emit(PersonalizationEvent(
            source: .stories,
            type: type ?? Self.storiesType(event),
            blockId: code,
            campaignId: storyId,
            slideId: slideId,
            params: params
        ))
    }

    /// Публичный тип события сторис: остальные — под своими именами.
    static func storiesType(_ event: String) -> String {
        switch event {
        case "preview_click": return "campaign_open"
        case "view": return "slide_view"
        case "view_time": return "slide_time"
        case "complete": return "campaign_complete"
        default: return event
        }
    }

    /// Событие попапа v3: id — числом в `json`, `channel` — только у `subscribe`.
    func emitPopup(_ event: String, popupId: Int, channel: String?) {
        emit(PersonalizationEvent(source: .popup, type: event, campaignId: String(popupId), params: ["channel": channel as Any]))
    }
}
