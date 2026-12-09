import Foundation

// Клиент попапов v3. Хост ЛК (`appHost`, например `app.rees46.ru`):
//
//   GET  /api/v3/storefront/popups?shop_id&did&sid&channel=mobile[&testmode=true][&debug=1]
//   GET  /api/v3/storefront/popups/:id?shop_id&did&sid[&testmode=true]
//   POST /api/v3/storefront/popups/:id/events   {shop_id, did, sid, event[, channel], stream}
//   POST /api/v3/storefront/popups/:id/wheel_spins {shop_id, did, sid, element_id[, testmode: true]}
//
// `stream` событий — платформа приложения (`ios`, у мостов — своя), то же, что SDK шлёт в `/push`:
// по нему отчёт ЛК делит события попапов по платформам (DEV-4945).
//
// Промокод — на API-хосте SDK: `GET /promo_codes/fetch?shop_id&did&sid&id=<список>` → `{code}`.
// Запросы идут тем же транспортом и в той же очереди сессии SDK, что сторис и опросы API v3
// (`StoriesApiV3`): тесты подменяют `StoriesApiV3.transport`.

/// Исход запроса списка.
enum PopupsV3ListResult {
    case list(PopupsV3List)
    /// 4xx или неожиданный ответ: список считается пустым на `ttl` по умолчанию.
    case clientError(Int)
    /// Нет сети, таймаут, 5xx: не кешируется, повтор при следующем поводе.
    case failure
}

/// Что движку нужно от сети; в тестах — подмена.
protocol PopupsV3Backend: AnyObject {
    func fetchList(testMode: Bool, debug: Bool, completion: @escaping (PopupsV3ListResult) -> Void)
    func fetchPopup(id: Int, testMode: Bool, completion: @escaping (PopupV3?) -> Void)
    func sendEvent(popupId: Int, event: String, channel: String?)
    /// Событие с ответом: `completion` — запрос закончился (успех, ошибка или пропуск), на главной
    /// очереди. По нему попытка колеса ждёт событие формы (DEV-4972).
    func sendEvent(popupId: Int, event: String, channel: String?, completion: @escaping () -> Void)
    func fetchPromoCode(listId: String, completion: @escaping (String?) -> Void)
    /// Попытка колеса фортуны (DEV-4955); ответ — на главной очереди.
    func spinWheel(popupId: Int, elementId: String, testMode: Bool, completion: @escaping (PopupV3WheelAnswer) -> Void)
}

extension PopupsV3Backend {
    func sendEvent(popupId: Int, event: String, channel: String?, completion: @escaping () -> Void) {
        sendEvent(popupId: popupId, event: event, channel: channel)
        completion()
    }

    func spinWheel(popupId: Int, elementId: String, testMode: Bool, completion: @escaping (PopupV3WheelAnswer) -> Void) {
        completion(.failure(.error))
    }
}

final class PopupsV3API: PopupsV3Backend {

    /// Сколько ждать промокод.
    static var promoTimeout: TimeInterval = 10
    /// Сколько помнить выданный промокод списка.
    static let promoTTL: TimeInterval = 2 * 60 * 60
    /// Пауза событий после 429.
    static let rateLimitPause: TimeInterval = 60

    private weak var sdkObject: AnyObject?
    private let appHost: () -> String
    private let apiHost: String
    private let now: () -> Date

    /// Трогаются только на главном потоке.
    private var promoCodes: [String: (code: String, expires: Date)] = [:]
    private var eventsPausedUntil: Date?

    init(sdk: PersonalizationSDK & AnyObject, appHost: @escaping () -> String, apiHost: String, now: @escaping () -> Date = Date.init) {
        self.sdkObject = sdk
        self.appHost = appHost
        self.apiHost = apiHost
        self.now = now
    }

    private var sdk: PersonalizationSDK? { sdkObject as? PersonalizationSDK }

    // MARK: - Адреса

    static func listURL(host: String, shopId: String, did: String, sid: String, testMode: Bool, debug: Bool) -> URL? {
        var query = identity(shopId: shopId, did: did, sid: sid)
        query.append(URLQueryItem(name: "channel", value: "mobile"))
        if testMode { query.append(URLQueryItem(name: "testmode", value: "true")) }
        if debug { query.append(URLQueryItem(name: "debug", value: "1")) }
        return url(host: host, path: "/api/v3/storefront/popups", query: query)
    }

    static func popupURL(host: String, id: Int, shopId: String, did: String, sid: String, testMode: Bool) -> URL? {
        var query = identity(shopId: shopId, did: did, sid: sid)
        if testMode { query.append(URLQueryItem(name: "testmode", value: "true")) }
        return url(host: host, path: "/api/v3/storefront/popups/\(id)", query: query)
    }

    static func eventsURL(host: String, id: Int) -> URL? {
        url(host: host, path: "/api/v3/storefront/popups/\(id)/events", query: [])
    }

    static func eventBody(shopId: String, did: String, sid: String, event: String, channel: String?, stream: String? = nil) -> [String: Any] {
        var body: [String: Any] = ["shop_id": shopId, "did": did, "sid": sid, "event": event]
        if let channel { body["channel"] = channel }
        // Сервер принимает до 64 символов: длиннее — 400, событие лучше записать без платформы.
        if let stream, !stream.isEmpty, stream.count <= 64 { body["stream"] = stream }
        return body
    }

    static func wheelSpinsURL(host: String, id: Int) -> URL? {
        url(host: host, path: "/api/v3/storefront/popups/\(id)/wheel_spins", query: [])
    }

    /// Тело попытки; в тестовом режиме — `testmode: true` (попап в статусе `test` без него — 404).
    static func wheelSpinBody(shopId: String, did: String, sid: String, elementId: String, testMode: Bool) -> [String: Any] {
        var body: [String: Any] = ["shop_id": shopId, "did": did, "sid": sid, "element_id": elementId]
        if testMode { body["testmode"] = true }
        return body
    }

    static func promoURL(apiHost: String, shopId: String, did: String, sid: String, listId: String) -> URL? {
        var query = identity(shopId: shopId, did: did, sid: sid)
        query.append(URLQueryItem(name: "id", value: listId))
        return url(host: apiHost, path: "/promo_codes/fetch", query: query)
    }

    private static func identity(shopId: String, did: String, sid: String) -> [URLQueryItem] {
        [URLQueryItem(name: "shop_id", value: shopId), URLQueryItem(name: "did", value: did), URLQueryItem(name: "sid", value: sid)]
    }

    /// Хост без схемы (`app.rees46.ru`) или с ней (`https://app.rees46.ru/`).
    static func url(host: String, path: String, query: [URLQueryItem]) -> URL? {
        var base = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.hasPrefix("https://") { base.removeFirst(8) } else if base.hasPrefix("http://") { base.removeFirst(7) }
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty, var components = URLComponents(string: "https://\(base)\(path)") else { return nil }
        if !query.isEmpty { components.queryItems = query }
        return components.url
    }

    // MARK: - Разбор ответов

    static func listResult(status: Int, json: [String: Any]?, error: Error?) -> PopupsV3ListResult {
        if error != nil || status == 0 || status >= 500 { return .failure }
        guard (200..<300).contains(status) else { return .clientError(status) }
        guard let json, json["status"] as? String == "success", let payload = json["payload"] as? [String: Any] else {
            return .clientError(status)
        }
        return .list(PopupsV3List(payload: payload))
    }

    static func popupResult(status: Int, json: [String: Any]?) -> PopupV3? {
        guard (200..<300).contains(status), json?["status"] as? String == "success",
              let popup = (json?["payload"] as? [String: Any])?["popup"] as? [String: Any] else { return nil }
        return PopupV3(json: popup)
    }

    static func promoResult(status: Int, json: [String: Any]?) -> String? {
        guard (200..<300).contains(status), let code = PopupV3Value.string(json?["code"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              !code.isEmpty else { return nil }
        // Значение витринной переменной безопасно для разметки, как у веба.
        let cleaned = code.filter { !"<>\"'&".contains($0) }
        return cleaned.isEmpty ? nil : cleaned
    }

    /// Ответ попытки: `payload` успеха; 409 `no_prizes` / `form_required` — свои причины; 429, 404,
    /// 400, сеть и прочее — общая ошибка.
    static func wheelResult(status: Int, json: [String: Any]?, error: Error?) -> PopupV3WheelAnswer {
        if error == nil, (200..<300).contains(status), json?["status"] as? String == "success",
           let payload = json?["payload"] as? [String: Any] {
            return .spin(PopupV3WheelSpin(payload: payload))
        }
        if error == nil, status == 409, let message = json?["message"] as? String,
           let reason = PopupV3WheelFailure(rawValue: message), reason != .error {
            return .failure(reason)
        }
        return .failure(.error)
    }

    // MARK: - Запросы

    func fetchList(testMode: Bool, debug: Bool, completion: @escaping (PopupsV3ListResult) -> Void) {
        let host = appHost()
        get(url: { sdk, did, sid in Self.listURL(host: host, shopId: sdk.shopId, did: did, sid: sid, testMode: testMode, debug: debug) },
            timeout: 15) { status, json, error in
            let result = Self.listResult(status: status, json: json, error: error)
            // The code only: the answer's message often repeats the request's data.
            if case .clientError(let code) = result {
                PopupsV3Log.log("list request failed: HTTP \(code)")
            } else if case .failure = result {
                PopupsV3Log.log("list request failed: \(Self.reason(status: status, error: error))")
            }
            completion(result)
        }
    }

    func fetchPopup(id: Int, testMode: Bool, completion: @escaping (PopupV3?) -> Void) {
        let host = appHost()
        get(url: { sdk, did, sid in Self.popupURL(host: host, id: id, shopId: sdk.shopId, did: did, sid: sid, testMode: testMode) },
            timeout: 15) { status, json, error in
            let popup = Self.popupResult(status: status, json: json)
            if popup == nil {
                PopupsV3Log.log("popup \(id) request failed: \(Self.reason(status: status, error: error))")
            }
            completion(popup)
        }
    }

    func fetchPromoCode(listId: String, completion: @escaping (String?) -> Void) {
        if let cached = promoCodes[listId], cached.expires > now() { return completion(cached.code) }
        let apiHost = self.apiHost
        get(url: { sdk, did, sid in Self.promoURL(apiHost: apiHost, shopId: sdk.shopId, did: did, sid: sid, listId: listId) },
            timeout: Self.promoTimeout) { [weak self] status, json, error in
            let code = Self.promoResult(status: status, json: json)
            if let code, let self {
                self.promoCodes[listId] = (code, self.now().addingTimeInterval(Self.promoTTL))
            } else if code == nil {
                PopupsV3Log.log("no promo code from the list \(listId): \(Self.reason(status: status, error: error))")
            }
            completion(code)
        }
    }

    /// Событие «выстрелил и забыл»: один повтор при сети или 5xx, 4xx не повторяется, после 429 —
    /// минута тишины.
    func sendEvent(popupId: Int, event: String, channel: String?) {
        sendEvent(popupId: popupId, event: event, channel: channel) {}
    }

    func sendEvent(popupId: Int, event: String, channel: String?, completion: @escaping () -> Void) {
        if let paused = eventsPausedUntil, paused > now() {
            PopupsV3Log.log("popup \(popupId) event \(event) dropped: too many requests")
            return completion()
        }
        send(popupId: popupId, event: event, channel: channel, attempt: 1, completion: completion)
    }

    private func send(popupId: Int, event: String, channel: String?, attempt: Int, completion: @escaping () -> Void) {
        guard let sdk, let url = Self.eventsURL(host: appHost(), id: popupId) else { return completion() }
        // Built on the session queue: the session of the moment, renewed first when it ended.
        let stream = sdk.requestStream
        let body = { (did: String) in
            Self.eventBody(shopId: sdk.shopId, did: did, sid: sdk.sessionIdForRequest(), event: event, channel: channel, stream: stream)
        }
        StoriesApiV3(domain: appHost()).post(sdk: sdk, url: url, body: body) { [weak self] _, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            MainThread.run {
                guard let self else { return completion() }
                if (200..<300).contains(status) {
                    PopupsV3Log.log("popup \(popupId) event \(event)\(channel.map { " (\($0))" } ?? "") sent")
                } else if status == 429 {
                    self.eventsPausedUntil = self.now().addingTimeInterval(Self.rateLimitPause)
                    PopupsV3Log.log("popup \(popupId) event \(event): HTTP 429, events paused")
                } else if (error != nil || status == 0 || status >= 500) && attempt == 1 {
                    return self.send(popupId: popupId, event: event, channel: channel, attempt: 2, completion: completion)
                } else {
                    PopupsV3Log.log("popup \(popupId) event \(event) failed: \(Self.reason(status: status, error: error))")
                }
                completion()
            }
        }
    }

    /// Попытка колеса: без повторов — попытку записывает сервер.
    func spinWheel(popupId: Int, elementId: String, testMode: Bool, completion: @escaping (PopupV3WheelAnswer) -> Void) {
        guard let sdk, let url = Self.wheelSpinsURL(host: appHost(), id: popupId) else {
            return MainThread.run { completion(.failure(.error)) }
        }
        let body = { (did: String) in
            Self.wheelSpinBody(shopId: sdk.shopId, did: did, sid: sdk.sessionIdForRequest(), elementId: elementId, testMode: testMode)
        }
        StoriesApiV3(domain: appHost()).post(sdk: sdk, url: url, body: body) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            let answer = Self.wheelResult(status: status, json: json, error: error)
            switch answer {
            case .spin(let spin):
                PopupsV3Log.log("popup \(popupId) wheel \(elementId): sector \(spin.sectorIndex.map(String.init) ?? "nil")\(spin.isRepeat ? " (repeat)" : "")")
            case .failure(let reason):
                PopupsV3Log.log("popup \(popupId) wheel \(elementId) failed: \(reason.rawValue), \(Self.reason(status: status, error: error))")
            }
            MainThread.run { completion(answer) }
        }
    }

    /// Why a request failed, for the log: the kind of the error or the HTTP code. Never the error's
    /// text, which repeats the URL with the device id and the session, or the answer's message.
    static func reason(status: Int, error: Error?) -> String {
        error.map { SdkLogger.errorKind($0) } ?? "HTTP \(status)"
    }

    /// GET в очереди сессии SDK, когда есть `did`; ответ — на главной очереди.
    /// A `GET` on the session queue, once the SDK has a device id, with the session of the moment —
    /// on the new core renewed first when its window ended (`sessionIdForRequest`).
    private func get(
        url: @escaping (PersonalizationSDK, String, String) -> URL?,
        timeout: TimeInterval,
        completion: @escaping (Int, [String: Any]?, Error?) -> Void
    ) {
        guard let sdk else { return MainThread.run { completion(0, nil, nil) } }
        sdk.sessionQueue.addOperation {
            guard let did = StoriesApiV3.awaitDeviceId(sdk), let address = url(sdk, did, sdk.sessionIdForRequest()) else {
                return MainThread.run { completion(0, nil, SdkError.custom(error: "Popups v3: no did or bad host")) }
            }
            var request = URLRequest(url: address, timeoutInterval: timeout)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.httpShouldHandleCookies = false
            StoriesApiV3.transport(request) { data, response, error in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
                MainThread.run { completion(status, json, error) }
            }
        }
    }
}
