import Foundation
import REES46

/// The demo's "shop backend" keys: the shop id and the shop's secret, the pair the loyalty program's
/// one-time codes take (`ShopAuthCodes`). They come from a local setting that is not in git, and only
/// from it.
///
/// `ShopBackend.xcconfig` (next to this file) sets `SHOP_BACKEND_ID` and `SHOP_BACKEND_SECRET` empty: the
/// base configuration of the project's Shop and Release, so an archive (TestFlight) never has keys. Debug
/// takes `ShopBackend.debug.xcconfig`, which includes it and then `ShopBackend.local.xcconfig` if there is
/// one; the demo's `Info.plist` takes both build settings under the same keys. To run a Debug build on real
/// SMS codes, create the local file (git ignores it) and rebuild:
///
///     SHOP_BACKEND_ID = <the shop id>
///     SHOP_BACKEND_SECRET = <the shop's secret>
///
/// Without the file, with an empty value, or in Shop and Release there are no keys: the login and the
/// registration run on the stub of codes and a clean clone builds as is. A real app with a backend keeps the secret there; the
/// demo has none. The keys never show in a description or a log.
struct ShopBackendKeys: Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {

    static let shopIdKey = "SHOP_BACKEND_ID"
    static let shopSecretKey = "SHOP_BACKEND_SECRET"

    let shopId: String
    let shopSecret: String

    /// Both values set — the keys; a blank one, or a build setting the build did not expand, — none.
    init?(shopId: String?, shopSecret: String?) {
        guard let shopId = Self.value(shopId), let shopSecret = Self.value(shopSecret) else { return nil }
        self.shopId = shopId
        self.shopSecret = shopSecret
    }

    /// The keys of an `Info.plist`.
    init?(info: [String: Any]?) {
        self.init(shopId: info?[Self.shopIdKey] as? String, shopSecret: info?[Self.shopSecretKey] as? String)
    }

    /// The keys of this build; `nil` — the build has no local setting.
    static var local: ShopBackendKeys? {
        ShopBackendKeys(info: Bundle.main.infoDictionary)
    }

    var description: String { "ShopBackendKeys(<hidden>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [], displayStyle: .struct) }

    private static func value(_ text: String?) -> String? {
        let value = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.hasPrefix("$(") else { return nil }
        return value
    }
}

/// The source of codes the demo's login and registration get from the demo's "shop backend": with the
/// local keys (`ShopBackendKeys`) and an SDK instance of their shop — the kit's
/// `PersonalizationLoyaltyAuthSource`, the loyalty program's real SMS codes of `loyaltyCodeLength` digits
/// and no note; otherwise the stub (`ShopAuthStub`), no SMS, 6 digits and the stub's note. The UI Kit's
/// showcase stays on the stub.
struct ShopAuthCodes {

    /// The digits of a code the loyalty program sends: the loyalty app takes 4. Change it here only.
    static let loyaltyCodeLength = 4

    let source: PersonalizationAuthSource
    let codeLength: Int
    let note: String?

    /// `sdk` finds the SDK instance of the keys' shop; without one there are no codes to send.
    static func make(
        keys: ShopBackendKeys? = ShopBackendKeys.local,
        sdk: (String) -> PersonalizationSDK? = { try? Rees46.instance(for: $0) }
    ) -> ShopAuthCodes {
        guard let keys, let instance = sdk(keys.shopId) else {
            return ShopAuthCodes(source: ShopAuthStub(), codeLength: ShopAuthStub.codeLength, note: ShopAuthStub.note)
        }
        return ShopAuthCodes(
            source: PersonalizationLoyaltyAuthSource(sdk: instance, shopSecret: keys.shopSecret),
            codeLength: loyaltyCodeLength,
            note: nil
        )
    }

    func apply(to screen: PersonalizationLoginScreen) {
        screen.source = source
        screen.codeField.length = codeLength
        screen.noteText = note
    }

    func apply(to screen: PersonalizationRegistrationScreen) {
        screen.source = source
        screen.codeField.length = codeLength
        screen.noteText = note
    }
}
