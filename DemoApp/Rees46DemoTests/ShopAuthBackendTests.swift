import XCTest
import REES46

/// The demo shop's source of codes (`ShopAuthBackend.swift`, compiled into this target as well): the
/// local keys of its "shop backend" from the build's `Info.plist`, never shown; with them and an SDK of
/// their shop the kit's `PersonalizationLoyaltyAuthSource` and codes of 4 digits without a note, without
/// them the stub of 6 digits and its note — on the login and on the registration. No server.
final class ShopAuthBackendTests: XCTestCase {

    private let keys = ShopBackendKeys(shopId: "keys-shop", shopSecret: "keys-secret-31f")!

    // MARK: - The keys

    func testTheKeysAreBothValuesOfTheInfoTrimmed() {
        let read = ShopBackendKeys(info: ["SHOP_BACKEND_ID": " keys-shop ", "SHOP_BACKEND_SECRET": "keys-secret-31f\n"])
        XCTAssertEqual(read, keys)
        XCTAssertEqual(read?.shopId, "keys-shop")
        XCTAssertEqual(read?.shopSecret, "keys-secret-31f")
    }

    func testNoKeysWithoutAValueOrWithABuildSettingLeftAsItIs() {
        XCTAssertNil(ShopBackendKeys(info: nil))
        XCTAssertNil(ShopBackendKeys(info: [:]))
        XCTAssertNil(ShopBackendKeys(info: ["SHOP_BACKEND_ID": "", "SHOP_BACKEND_SECRET": ""]), "the committed setting: both empty")
        XCTAssertNil(ShopBackendKeys(info: ["SHOP_BACKEND_ID": "keys-shop", "SHOP_BACKEND_SECRET": " "]), "no secret")
        XCTAssertNil(ShopBackendKeys(info: ["SHOP_BACKEND_ID": "", "SHOP_BACKEND_SECRET": "keys-secret-31f"]), "no shop")
        XCTAssertNil(ShopBackendKeys(info: ["SHOP_BACKEND_ID": "keys-shop", "SHOP_BACKEND_SECRET": "$(SHOP_BACKEND_SECRET)"]), "not expanded")
        XCTAssertNil(ShopBackendKeys(info: ["SHOP_BACKEND_ID": 1, "SHOP_BACKEND_SECRET": 2]))
    }

    /// The build takes both keys from the xcconfig into its `Info.plist`, expanded — empty without the local
    /// file. The test asserts on their form only: the values of a local build are not printed.
    func testTheAppsInfoHasBothKeysAsExpandedBuildSettings() throws {
        for key in [ShopBackendKeys.shopIdKey, ShopBackendKeys.shopSecretKey] {
            let value = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: key) as? String, "\(key) is in the Info.plist")
            XCTAssertFalse(value.contains("$("), "\(key) is expanded by the build")
        }
    }

    func testTheKeysNeverShowInADescriptionADumpOrAMirror() {
        var dumped = ""
        dump(keys, to: &dumped)
        let shown = [String(describing: keys), String(reflecting: keys), "\(keys)", dumped, "\(Optional(keys) as Any)"]
            + Mirror(reflecting: keys).children.map { "\($0.value)" }
        for text in shown {
            XCTAssertFalse(text.contains("keys-secret-31f"), "the secret is hidden")
            XCTAssertFalse(text.contains("keys-shop"), "the shop id too")
        }
    }

    // MARK: - The source

    func testWithoutKeysTheScreensRunOnTheStubOfSixDigitsWithItsNote() {
        let codes = ShopAuthCodes.make(keys: nil, sdk: { _ in XCTFail("no SDK is asked without keys"); return nil })
        XCTAssertTrue(codes.source is ShopAuthStub)
        XCTAssertEqual(codes.codeLength, 6)
        XCTAssertEqual(codes.note, ShopAuthStub.note)
    }

    func testWithKeysButNoSDKOfTheirShopTheScreensRunOnTheStub() {
        var asked: [String] = []
        let codes = ShopAuthCodes.make(keys: keys, sdk: { asked.append($0); return nil })
        XCTAssertEqual(asked, ["keys-shop"], "the SDK of the keys' shop")
        XCTAssertTrue(codes.source is ShopAuthStub)
        XCTAssertEqual(codes.codeLength, 6)
    }

    func testWithKeysTheScreensGetTheLoyaltyCodesOfFourDigitsWithoutANote() {
        let codes = ShopAuthCodes.make(keys: keys, sdk: { FakeSDK(shopId: $0) })
        XCTAssertTrue(codes.source is PersonalizationLoyaltyAuthSource)
        XCTAssertEqual(codes.codeLength, 4)
        XCTAssertEqual(ShopAuthCodes.loyaltyCodeLength, 4)
        XCTAssertNil(codes.note, "the stub's note would not be true")
    }

    func testTheLoginAndTheRegistrationTakeTheSourceTheLengthAndTheNote() {
        for codes in [ShopAuthCodes.make(keys: keys, sdk: { FakeSDK(shopId: $0) }), ShopAuthCodes.make(keys: nil)] {
            let login = PersonalizationLoginScreen()
            codes.apply(to: login)
            XCTAssertTrue((login.source as AnyObject?) === (codes.source as AnyObject))
            XCTAssertEqual(login.codeField.length, codes.codeLength)
            XCTAssertEqual(login.noteText, codes.note)

            let registration = PersonalizationRegistrationScreen()
            codes.apply(to: registration)
            XCTAssertTrue((registration.source as AnyObject?) === (codes.source as AnyObject))
            XCTAssertEqual(registration.codeField.length, codes.codeLength)
            XCTAssertEqual(registration.noteText, codes.note)
        }
    }
}
