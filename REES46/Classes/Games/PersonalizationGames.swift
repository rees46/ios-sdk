import UIKit

// Игры (DEV-4889, мобильная часть DEV-4968): игра — HTML5-страница на CDN, SDK открывает её во весь
// экран в WKWebView и даёт ей возможности устройства. Игра — в своём окне над окнами попапов v3:
// попапы, открытые до неё, остаются под игрой; новые ждут, пока она не уйдёт (`PopupsV3Engine`). Настройки, попытку и приз страница получает
// с сервера сама. Эталон — контейнер веба (`v3/src/games/container.ts`, `protocol.ts`).
//
//   https://{cdn}/games/index.html#shop_id=…&did=…&sid=…&code=…&api=https://{хост ЛК}
//       &source=story|popup|sdk&source_id=…&platform=ios&lang=ru|en[&testmode=1]
//
// Параметры — после `#`: не попадают в логи CDN и не ломают кеш страницы. `{cdn}` — CDN кластера
// по хосту API SDK (`api.rees46.ru` → `cdn.rees46.ru`), `api` — хост ЛК, с которым SDK работает для
// сторис v3 и попапов (только https: с другим адресом страница не откроется). `testmode=1` — в
// тестовом режиме попапов (`sdk.popups.testMode`), как и тестовые попапы и сторис.
//
// Мост: игра шлёт `{r46_game: 1, type, payload}` в `window.webkit.messageHandlers.r46game`, SDK
// отвечает `window.r46GameHost.receive(<json>)`. Игра → приложение: `ready` (ответ `init` с
// платформой, возможностями и языком), `started`, `finished`, `close`, `vibrate`, `share`,
// `open_link` (только http(s)), `motion_subscribe` (акселерометр ~30 Гц сообщениями `motion`).
// События игры — слушателю событий SDK (`source: game`, `campaign_id` — код игры): `game_open`,
// `game_start`, `game_finish`, `game_close`. Одновременно открыта одна игра: новая закрывает прежнюю.

/// Откуда открыта игра: кнопка слайда сторис, кнопка попапа или код приложения.
public enum PersonalizationGameSource: String {
    case story
    case popup
    case sdk
}

/// Игры: открыть игру по коду из ЛК (Витрина → Игры), в том числе по своему диплинку.
///
///     PersonalizationGames.open("spring_wheel")
///     sdk.setEventListener(source: .game) { event in print(event.type, event.campaignId ?? "") }
public enum PersonalizationGames {

    /// CDN страницы игры без схемы (`cdn.rees46.ru`); `nil` — по хосту API SDK.
    public static var cdnHost: String?
    /// Хост ЛК для страницы игры (`app.rees46.ru`); `nil` — `PersonalizationStories.apiV3Domain`,
    /// иначе хост попапов v3 (`sdk.popups.appHost`).
    public static var apiHost: String?

    /// Открыта ли игра сейчас.
    public static var isOpen: Bool { current != nil }

    /// Открыть игру `code` во весь экран (`source: sdk`). Прежняя игра закрывается.
    ///
    /// - Parameters:
    ///   - sdk: инстанс SDK; `nil` — по `shopId` (единственный зарегистрированный).
    ///   - presenter: на сцене какого экрана показать; `nil` — верхний экран приложения.
    ///   - onClose: игра закрыта (крестиком игры, `close` страницы, `close()`) или так и не открылась:
    ///     нет `did` посетителя за 15 с (SDK ещё инициализируется) или экрана, откуда показать.
    /// - Returns: `false` — пустой код или нет инстанса SDK; игра не открывается.
    @discardableResult
    public static func open(
        _ code: String,
        sdk: PersonalizationSDK? = nil,
        shopId: String? = nil,
        from presenter: UIViewController? = nil,
        onClose: (() -> Void)? = nil
    ) -> Bool {
        let resolved: PersonalizationSDK
        do {
            resolved = try sdk ?? Rees46.instance(for: shopId)
        } catch {
            SdkLogger.area(.ui, .warning, "Games: no SDK instance to open a game")
            return false
        }
        return open(code, sdk: resolved, source: .sdk, sourceId: nil, apiHost: nil, from: presenter, onClose: onClose)
    }

    /// Закрыть открытую игру или отменить ожидающее открытие.
    public static func close() {
        MainThread.run {
            let request = pending
            pending = nil
            current?.close()
            request?.finish()
            if request != nil { leftScreenIfGone() }
        }
    }

    // MARK: - Внутреннее

    /// Открытая игра.
    static weak var current: PersonalizationGameViewController?
    /// Закрытая игра, которая ещё уходит с экрана: новую показываем после неё.
    static weak var leaving: PersonalizationGameViewController?

    /// Игра на экране: открывается, открыта или закрытая ещё уходит с экрана. Пока она есть, попапы
    /// v3 поверх приложения не показываются (`PopupsV3Engine`). На главном потоке.
    static var isOnScreen: Bool { pending != nil || current != nil || leaving != nil }

    /// Игры на экране не осталось: попапы v3, отложенные на её время, показываются. На главном потоке.
    static func leftScreenIfGone() {
        guard !isOnScreen else { return }
        NotificationCenter.default.post(name: .personalizationGameLeftScreen, object: nil)
    }

    /// Сколько открытие ждёт `did` посетителя — вместе с очередью запросов SDK, которая до ответа
    /// `/init` закрыта, — как во Flutter. Не дождались — игра не открывается, и попапы v3 больше её
    /// не ждут. Экран, откуда показать, ждём потом, со своим пределом (`awaitPresenter`).
    static var deviceIdTimeout: TimeInterval = 15

    /// Ожидающее открытие (личность посетителя или presenter); только на главном потоке.
    private final class OpenRequest {
        var onClose: (() -> Void)?
        /// `did` получен: дальше ждём экран.
        var identified = false

        init(_ onClose: (() -> Void)?) { self.onClose = onClose }

        func finish() {
            let callback = onClose
            onClose = nil
            callback?()
        }
    }

    private static var pending: OpenRequest?

    /// Ожидание экрана и показ контейнера; в тестах — подмена.
    static var awaitPresenter: (UIViewController?, @escaping (UIViewController?) -> Void) -> Void = { presenter, completion in
        let deadline = Date().addingTimeInterval(PersonalizationStories.loadTimeout)
        PersonalizationStories.awaitPresenter(presenter, until: deadline, completion)
    }
    /// Игра — в своём окне над окнами попапов v3, на сцене экрана `host`. Никогда — внутри окна
    /// попапа: после касания его кнопки «Игра» ключевое окно — окно попапа, и `host` — его контроллер,
    /// а попап тут же закрывается и снимает своё окно. Своё окно игры этого не замечает.
    static var present: (PersonalizationGameViewController, UIViewController, @escaping (Bool) -> Void) -> Void = { game, host, completion in
        let top = host.personalizationTopmost
        guard let anchor = top.viewIfLoaded?.window else { return completion(false) }
        // Статус-бар — у экрана приложения, а не у окна попапа, которое вот-вот уйдёт.
        let screen = anchor.windowLevel == .normal ? top
            : anchor.windowScene?.windows.first { !$0.isHidden && $0.windowLevel == .normal }?.rootViewController?.personalizationTopmost ?? top
        game.presentInOwnWindow(over: anchor, statusBarFrom: screen, completion: completion)
    }

    /// `block` — когда закрытая игра ушла с экрана; сразу, если уходящей нет.
    private static func afterLeaving(_ block: @escaping () -> Void) {
        guard let game = leaving else { return block() }
        game.whenDismissed(block)
    }

    private static func fail(_ request: OpenRequest) {
        guard pending === request else { return }
        pending = nil
        request.finish()
        leftScreenIfGone()
    }

    private static func noDeviceId(_ request: OpenRequest) {
        guard pending === request, !request.identified else { return }
        SdkLogger.area(.ui, .warning, "Games: no device id in \(Int(deviceIdTimeout)) s, the game is not opened")
        fail(request)
    }

    /// Игра из сторис, попапа или кода: страница с личностью посетителя после `did`.
    @discardableResult
    static func open(
        _ code: String,
        sdk: PersonalizationSDK,
        source: PersonalizationGameSource,
        sourceId: String?,
        apiHost: String?,
        from presenter: UIViewController?,
        onClose: (() -> Void)?
    ) -> Bool {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return false }
        let api = Self.apiHost ?? apiHost ?? PersonalizationStories.apiV3Domain ?? sdk.popups.appHost
        let cdn = cdnHost ?? Self.cdn(apiBase: (sdk as? SimplePersonalizationSDK)?.baseURL)
        let testMode = sdk.popups.testMode
        let events = sdk.sdkEvents
        MainThread.run {
            let request = OpenRequest(onClose)
            let previous = pending
            pending = request
            current?.close()
            previous?.finish()
            guard pending === request else { return }
            let timeout = deviceIdTimeout
            let deadline = Date().addingTimeInterval(timeout)
            // Пока SDK инициализируется, операция ждёт в закрытой очереди и может не начаться вовсе.
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { noDeviceId(request) }
            sdk.sessionQueue.addOperation {
                let did = StoriesApiV3.awaitDeviceId(sdk, until: deadline)
                let sid = sdk.sessionIdForRequest()
                MainThread.run {
                    guard pending === request else { return }
                    guard let did else { return noDeviceId(request) }
                    request.identified = true
                    guard let url = GamePage.url(
                        cdn: cdn, shopId: sdk.shopId, did: did, sid: sid, code: code, api: api,
                        source: source, sourceId: sourceId, testMode: testMode, lang: GamePage.language
                    ) else {
                        SdkLogger.area(.ui, .warning, "Games: bad CDN or API host")
                        fail(request)
                        return
                    }
                    awaitPresenter(presenter) { host in
                        guard pending === request else { return }
                        guard let host else {
                            SdkLogger.area(.ui, .warning, "Games: nothing to present the game from")
                            fail(request)
                            return
                        }
                        // Прежняя игра ещё уходит с экрана: показ поверх уходящего контроллера UIKit
                        // отклонит, и новая игра сразу закрылась бы. Показываем, когда она ушла.
                        afterLeaving {
                            guard pending === request else { return }
                            let bridge = GameBridge(code: code, source: source, sourceId: sourceId) { type, params in
                                events.emit(PersonalizationEvent(source: .game, type: type, campaignId: code, params: params))
                            }
                            let game = PersonalizationGameViewController(url: url, bridge: bridge)
                            game.onClosed = { request.finish() }
                            pending = nil
                            current = game
                            present(game, host) { shown in
                                guard current === game, !game.isClosed else { return }
                                if shown {
                                    game.didPresent()
                                } else {
                                    game.close()
                                }
                            }
                        }
                    }
                }
            }
        }
        return true
    }

    /// CDN кластера по хосту API SDK: `api.rees46.ru` → `cdn.rees46.ru`; хост без `api.` — `cdn.` + хост.
    static func cdn(apiBase: String?) -> String {
        guard let base = apiBase, let host = URL(string: base.contains("://") ? base : "https://\(base)")?.host?.lowercased(),
              !host.isEmpty else { return "cdn.rees46.ru" }
        return host.hasPrefix("api.") ? "cdn." + host.dropFirst(4) : "cdn." + host
    }
}

/// Короткое имя, как в документации мобильных SDK: `Games.open(code)`.
public typealias Games = PersonalizationGames

extension Notification.Name {
    /// Игра ушла с экрана, новой нет: попапы v3 всех инстансов показывают отложенное на её время.
    static let personalizationGameLeftScreen = Notification.Name("PersonalizationGameLeftScreen")
}

/// Адрес страницы игры.
enum GamePage {

    static let path = "/games/index.html"

    /// Язык страницы: `ru` для русского устройства, иначе `en`.
    static var language: String {
        (Locale.preferredLanguages.first ?? "").lowercased().hasPrefix("ru") ? "ru" : "en"
    }

    /// Значение параметра: всё, кроме букв, цифр и `-._~`, — в `%XX` (`+` и `&` не ломают разбор).
    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    /// Хост без схемы и слешей; `nil` — пусто.
    static func host(_ raw: String) -> String? {
        var host = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = host.range(of: "://") { host = String(host[range.upperBound...]) }
        while host.hasSuffix("/") { host.removeLast() }
        return host.isEmpty || host.contains("/") ? nil : host
    }

    static func url(
        cdn: String, shopId: String, did: String, sid: String, code: String, api: String,
        source: PersonalizationGameSource, sourceId: String?, testMode: Bool, lang: String
    ) -> URL? {
        guard let cdn = host(cdn), let api = host(api) else { return nil }
        var params: [(String, String)] = [
            ("shop_id", shopId), ("did", did), ("sid", sid), ("code", code), ("api", "https://\(api)"), ("source", source.rawValue)
        ]
        if let sourceId, !sourceId.isEmpty { params.append(("source_id", sourceId)) }
        params.append(("platform", "ios"))
        params.append(("lang", lang))
        if testMode { params.append(("testmode", "1")) }
        let hash = params.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
        return URL(string: "https://\(cdn)\(path)#\(hash)")
    }
}
