import Foundation

// Данные экрана подписок `PersonalizationSubscriptionsScreen`: строки хоста и ссылки — публичные,
// флаги API, переключатели кита и источник подписок — внутренние.

/// Секция экрана подписок.
public enum PersonalizationSubscriptionSection: Equatable {
    /// «Service notifications»: заказы, доставка, оплата.
    case service
    /// «Promotional mailings»: акции и новинки.
    case promo
    /// «Other messages».
    case other
}

/// Строка подписок хоста — канал, которого нет в API (например, звонки): заголовок, необязательное
/// описание под ним и значение, которое хост знает сам. Стоит в своей секции после строк кита.
/// Изменения таких строк уходят хосту в `onSaveCustom` вместе с запросом подписок; сервисные строки
/// участвуют в предупреждении о последнем сервисном канале.
public struct PersonalizationSubscriptionRow: Equatable {
    /// Ключ строки в `onSaveCustom`.
    public var id: String
    public var section: PersonalizationSubscriptionSection
    public var title: String
    /// Подпись под заголовком.
    public var description: String?
    /// Значение, с которым строка показывается; кит его не сохраняет.
    public var value: Bool

    public init(
        id: String,
        section: PersonalizationSubscriptionSection,
        title: String,
        description: String? = nil,
        value: Bool
    ) {
        self.id = id
        self.section = section
        self.title = title
        self.description = description
        self.value = value
    }
}

/// Ссылка под переключателями: «Правила рассылок», «Политика конфиденциальности».
public struct PersonalizationSubscriptionLink: Equatable {
    public var title: String
    public var url: URL

    public init(title: String, url: URL) {
        self.title = title
        self.url = url
    }
}

/// Флаг подписки API: канал и вид рассылки, `rawValue` — имя в ответе `subscriptions/check` и в теле
/// `subscriptions/manage`.
enum SubscriptionFlag: String, CaseIterable {
    case emailBulk = "email_bulk", emailChain = "email_chain", emailTransactional = "email_transactional"
    case smsBulk = "sms_bulk", smsChain = "sms_chain", smsTransactional = "sms_transactional"
    case webPushBulk = "web_push_bulk", webPushChain = "web_push_chain", webPushTransactional = "web_push_transactional"
    case mobilePushBulk = "mobile_push_bulk", mobilePushChain = "mobile_push_chain"
    case mobilePushTransactional = "mobile_push_transactional"
    case telegramBulk = "telegram_bulk", telegramChain = "telegram_chain", telegramTransactional = "telegram_transactional"
    case whatsappBulk = "whatsapp_bulk", whatsappChain = "whatsapp_chain", whatsappTransactional = "whatsapp_transactional"
    case maxBulk = "max_bulk", maxChain = "max_chain", maxTransactional = "max_transactional"
    case walletBulk = "wallet_bulk", walletChain = "wallet_chain", walletTransactional = "wallet_transactional"

    /// Сервисный (`*_transactional`): «Unsubscribe from all» его не трогает.
    var isService: Bool {
        rawValue.hasSuffix("_transactional")
    }

    /// Поле ответа `subscriptions.check`.
    var status: KeyPath<Rees46.SubscriptionStatus, Bool> {
        switch self {
        case .emailBulk: return \.emailBulk
        case .emailChain: return \.emailChain
        case .emailTransactional: return \.emailTransactional
        case .smsBulk: return \.smsBulk
        case .smsChain: return \.smsChain
        case .smsTransactional: return \.smsTransactional
        case .webPushBulk: return \.webPushBulk
        case .webPushChain: return \.webPushChain
        case .webPushTransactional: return \.webPushTransactional
        case .mobilePushBulk: return \.mobilePushBulk
        case .mobilePushChain: return \.mobilePushChain
        case .mobilePushTransactional: return \.mobilePushTransactional
        case .telegramBulk: return \.telegramBulk
        case .telegramChain: return \.telegramChain
        case .telegramTransactional: return \.telegramTransactional
        case .whatsappBulk: return \.whatsappBulk
        case .whatsappChain: return \.whatsappChain
        case .whatsappTransactional: return \.whatsappTransactional
        case .maxBulk: return \.maxBulk
        case .maxChain: return \.maxChain
        case .maxTransactional: return \.maxTransactional
        case .walletBulk: return \.walletBulk
        case .walletChain: return \.walletChain
        case .walletTransactional: return \.walletTransactional
        }
    }

    /// Поле запроса `subscriptions.manage`.
    var request: WritableKeyPath<Rees46.SubscriptionsUpdateRequest, Bool?> {
        switch self {
        case .emailBulk: return \.emailBulk
        case .emailChain: return \.emailChain
        case .emailTransactional: return \.emailTransactional
        case .smsBulk: return \.smsBulk
        case .smsChain: return \.smsChain
        case .smsTransactional: return \.smsTransactional
        case .webPushBulk: return \.webPushBulk
        case .webPushChain: return \.webPushChain
        case .webPushTransactional: return \.webPushTransactional
        case .mobilePushBulk: return \.mobilePushBulk
        case .mobilePushChain: return \.mobilePushChain
        case .mobilePushTransactional: return \.mobilePushTransactional
        case .telegramBulk: return \.telegramBulk
        case .telegramChain: return \.telegramChain
        case .telegramTransactional: return \.telegramTransactional
        case .whatsappBulk: return \.whatsappBulk
        case .whatsappChain: return \.whatsappChain
        case .whatsappTransactional: return \.whatsappTransactional
        case .maxBulk: return \.maxBulk
        case .maxChain: return \.maxChain
        case .maxTransactional: return \.maxTransactional
        case .walletBulk: return \.walletBulk
        case .walletChain: return \.walletChain
        case .walletTransactional: return \.walletTransactional
        }
    }

    /// Все флаги ответа: отсутствующий в ответе — `false`.
    static func flags(of status: Rees46.SubscriptionStatus) -> [SubscriptionFlag: Bool] {
        Dictionary(uniqueKeysWithValues: allCases.map { ($0, status[keyPath: $0.status]) })
    }

    /// Запрос `manage` ровно с этими флагами.
    static func request(_ changes: [SubscriptionFlag: Bool]) -> Rees46.SubscriptionsUpdateRequest {
        var request = Rees46.SubscriptionsUpdateRequest()
        for (flag, value) in changes {
            request[keyPath: flag.request] = value
        }
        return request
    }
}

/// Переключатель кита и его флаги. Составной включён, если включён хоть один его флаг; нажатие
/// ставит все его флаги в одно значение.
enum SubscriptionToggle: CaseIterable {
    case email, sms, push, mailings, messengers, triggered

    var section: PersonalizationSubscriptionSection {
        switch self {
        case .email, .sms, .push: return .service
        case .mailings, .messengers: return .promo
        case .triggered: return .other
        }
    }

    var flags: [SubscriptionFlag] {
        switch self {
        case .email: return [.emailTransactional]
        case .sms: return [.smsTransactional]
        // В приложении вместо веб-пушей — мобильные.
        case .push: return [.mobilePushTransactional]
        case .mailings: return [.emailBulk, .smsBulk, .mobilePushBulk]
        case .messengers: return [.telegramBulk, .whatsappBulk, .maxBulk]
        // Брошенная корзина и напоминания о бонусах по отдельности API не различает: все цепочки.
        case .triggered: return [.emailChain, .smsChain, .mobilePushChain, .telegramChain, .whatsappChain, .maxChain]
        }
    }

    func isOn(in flags: [SubscriptionFlag: Bool]) -> Bool {
        self.flags.contains { flags[$0] == true }
    }
}

/// Откуда экран читает подписки и куда их пишет. Ответы приходят с любой очереди; ошибки — старые
/// `SdkError`, как у остальных виджетов кита.
///
/// Неймспейс `subscriptions` работает только на новом ядре (мосты), а приложение на iOS живёт на
/// старом. Поэтому на старом ядре экран шлёт те же `GET subscriptions/check` и
/// `POST subscriptions/manage` запросами инстанса, как старые методы подписок: в очереди сессии, с
/// магазином, устройством и сеансом.
struct SubscriptionsSource {

    let check: (@escaping (Result<[SubscriptionFlag: Bool], SdkError>) -> Void) -> Void
    let manage: (_ changes: [SubscriptionFlag: Bool], _ completion: @escaping (Result<Void, SdkError>) -> Void) -> Void

    static let checkPath = "subscriptions/check"
    static let managePath = "subscriptions/manage"

    /// Источник инстанса: неймспейс на новом ядре, запросы инстанса на старом.
    static func of(_ sdk: PersonalizationSDK) -> SubscriptionsSource {
        if let instance = sdk as? SimplePersonalizationSDK, instance.usesCoreV2 {
            return namespace(sdk.subscriptions)
        }
        return legacy(sdk)
    }

    /// `sdk.subscriptions` нового ядра.
    static func namespace(_ api: SubscriptionsAPI) -> SubscriptionsSource {
        SubscriptionsSource(
            check: { completion in
                api.check { result in
                    completion(result.map(SubscriptionFlag.flags(of:)).mapError { SdkError.legacy($0) })
                }
            },
            manage: { changes, completion in
                api.manage(SubscriptionFlag.request(changes)) { result in
                    completion(result.mapError { SdkError.legacy($0) })
                }
            }
        )
    }

    /// Те же запросы через старое ядро инстанса.
    static func legacy(_ sdk: PersonalizationSDK) -> SubscriptionsSource {
        SubscriptionsSource(
            check: { completion in
                sdk.sessionQueue.addOperation {
                    let params = basicParams(sdk)
                    guard let instance = sdk as? SimplePersonalizationSDK else {
                        return sdk.getRequest(path: checkPath, params: params, timeout: nil) { result in
                            completion(result.flatMap(Self.flags(ofAnswer:)))
                        }
                    }
                    // Через ядро, а не `getRequest`: ответ без тела — «подписок нет», как у неймспейса,
                    // а `getRequest` старого ядра считает его неразобранным.
                    instance.core.send(CoreRequest(method: .get, path: checkPath, query: params)) { response in
                        completion(Self.flags(of: response))
                    }
                }
            },
            manage: { changes, completion in
                sdk.sessionQueue.addOperation {
                    var params: [String: Any] = basicParams(sdk)
                    for (flag, value) in changes {
                        params[flag.rawValue] = value
                    }
                    // Попапы v3 перечитывают ленту после смены подписок, как после `manageSubscription`.
                    (sdk as? SimplePersonalizationSDK)?.popupsV3.contextChanged(
                        "subscription",
                        signature: changes.map { "\($0.key.rawValue)=\($0.value)" }.sorted().joined(separator: ",")
                    )
                    sdk.postRequest(path: managePath, params: params, timeout: nil) { result in
                        completion(result.map { _ in () })
                    }
                }
            }
        )
    }

    /// Магазин, устройство, сеанс и A/B-группа — как у старых методов подписок.
    static func basicParams(_ sdk: PersonalizationSDK) -> [String: String] {
        [
            "shop_id": sdk.shopId,
            "did": sdk.deviceId,
            "seance": sdk.requestSeance,
            "sid": sdk.requestSeance,
            "segment": sdk.segment
        ]
    }

    /// Флаги ответа ядра на `subscriptions/check`: успешный ответ без тела — без подписок; устройство,
    /// которого сервер не знает (`isUnknownClient`), — тоже без подписок, а не ошибка.
    static func flags(of response: CoreResponse) -> Result<[SubscriptionFlag: Bool], SdkError> {
        if let status = response.status, (200..<300).contains(status) {
            return flags(ofBody: response.body.isEmpty ? Data("{}".utf8) : response.body)
        }
        if isUnknownClient(response) {
            return flags(ofBody: Data("{}".utf8))
        }
        switch response.result {
        case .failure(let error): return .failure(error)
        case .success: return .failure(.invalidResponse)
        }
    }

    /// `message` ответа сервера про устройство, которого он не знает.
    static let unknownClientMessage = "Client not found"

    /// Ответ `subscriptions/check` для устройства, которого сервер ещё не знает (новый покупатель):
    /// HTTP 400 и в теле `message` «Client not found». Покупатель ни на что не подписан — экран
    /// рабочий, всё выключено. Любой другой отказ, 400 с другим текстом тоже, — ошибка.
    static func isUnknownClient(_ response: CoreResponse) -> Bool {
        guard response.status == 400,
              !response.body.isEmpty,
              let json = (try? JSONSerialization.jsonObject(with: response.body)) as? [String: Any] else {
            return false
        }
        return json["message"] as? String == unknownClientMessage
    }

    static func flags(ofBody body: Data) -> Result<[SubscriptionFlag: Bool], SdkError> {
        guard let status = try? Readable<Rees46.SubscriptionStatus>.read(body) else {
            return .failure(.decodeError)
        }
        return .success(SubscriptionFlag.flags(of: status))
    }

    /// Флаги ответа `subscriptions/check` старого ядра, тем же разбором, что у неймспейса.
    static func flags(ofAnswer json: [String: Any]) -> Result<[SubscriptionFlag: Bool], SdkError> {
        guard let data = try? JSONSerialization.data(withJSONObject: json),
              let status = try? Readable<Rees46.SubscriptionStatus>.read(data) else {
            return .failure(.decodeError)
        }
        return .success(SubscriptionFlag.flags(of: status))
    }
}
