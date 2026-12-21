import Foundation

/// Готовый источник кодов SMS для экранов входа и регистрации кита: одноразовые коды программы лояльности
/// (`loyalty/otp/send`, `loyalty/otp/check`) методами SDK — `sendLoyaltyCode` и `checkLoyaltyCode`, на
/// любом ядре.
///
/// **Секрет магазина в приложении можно извлечь из сборки** или из трафика, и он даёт серверный доступ к
/// магазину. Приложению с собственным бэкендом лучше реализовать `PersonalizationAuthSource` через бэкенд:
/// бэкенд держит секрет и сам зовёт OTP лояльности. Этот источник — для приложений без бэкенда, у которых
/// в магазине настроена отправка SMS.
///
/// `event` — `login` для входа, `registration` для регистрации, одинаковый в отправке и проверке.
/// Телефон уходит только цифрами: без `+`, пробелов, скобок и дефисов. Ответы:
/// - успех — `ok`; код неверный — `wrongCode`;
/// - HTTP 403 — `error(secretNotAcceptedText)`: секрет магазина не принят;
/// - отказ сервера с `message` — `error(message)`, например «Transactional campaign for SMS notifications
///   is not configured» — в магазине не настроена SMS-рассылка;
/// - сеть, таймаут и прочее — `error(nil)`: экран покажет свой текст ошибки.
///
/// Длину кода экрану задаёт хост (`codeField.length`): она та, что настроена у программы лояльности. В лог
/// идут только вызов и вид ошибки — без секрета, телефона и кода.
public final class PersonalizationLoyaltyAuthSource: PersonalizationAuthSource {

    public static let defaultSecretNotAcceptedText = "The shop's secret was not accepted"

    /// Текст ошибки на HTTP 403 — секрет магазина не принят.
    public var secretNotAcceptedText: String = PersonalizationLoyaltyAuthSource.defaultSecretNotAcceptedText

    private let sdk: PersonalizationSDK
    private let shopSecret: String

    public init(sdk: PersonalizationSDK, shopSecret: String) {
        self.sdk = sdk
        self.shopSecret = shopSecret
    }

    public func sendCode(phone: String, purpose: PersonalizationAuthPurpose) async -> PersonalizationAuthResult {
        let outcome = await LoyaltyCodes.send(sdk, shopSecret: shopSecret, phone: Self.identifier(phone), event: Self.event(purpose))
        return result(outcome, call: "send") { _ in .ok }
    }

    public func checkCode(phone: String, code: String, purpose: PersonalizationAuthPurpose, form: PersonalizationRegistrationForm?) async -> PersonalizationAuthResult {
        let outcome = await LoyaltyCodes.check(sdk, shopSecret: shopSecret, phone: Self.identifier(phone), event: Self.event(purpose), code: code)
        return result(outcome, call: "check") { $0 ? .ok : .wrongCode }
    }

    /// Только цифры телефона.
    static func identifier(_ phone: String) -> String {
        phone.filter { $0.isASCII && $0.isNumber }
    }

    static func event(_ purpose: PersonalizationAuthPurpose) -> String {
        switch purpose {
        case .login: return "login"
        case .registration: return "registration"
        }
    }

    private func result<Value>(
        _ outcome: LoyaltyCodes.Outcome<Value>,
        call: String,
        ok: (Value) -> PersonalizationAuthResult
    ) -> PersonalizationAuthResult {
        switch outcome.result {
        case .success(let value):
            return ok(value)
        case .failure(let error):
            SdkLogger.area(.ui, .warning, "the loyalty code's \(call) failed: \(error.logKind)", shopId: sdk.shopId)
            if case .http(let status, _) = error, status == 403 {
                return .error(secretNotAcceptedText)
            }
            return .error(outcome.serverMessage)
        }
    }
}
