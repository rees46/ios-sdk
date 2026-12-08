//
//  AppDelegate.swift
//  REES46
//
//  Created by REES46
//  Copyright (c) 2023. All rights reserved.
//

import Firebase
import FirebaseMessaging
import REES46
import SwiftUI
import UIKit
import UserNotifications

var pushGlobalToken: String = ""
var fcmGlobalToken: String = ""
var didToken: String = ""

var globalSDK: PersonalizationSDK?
var globalSDKNotificationNameMainInit = Notification.Name("globalSDK")

var globalSDKNotificationNameAdditionalInit = Notification.Name("globalSDKAdditionalInit")

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {
    
    struct Constants {
        static let actionsKey: String = "ACTIONS_IS_RUNNING"
        static let actionsPositiveValue: String = "true"
        static let actionsNegativeValue: String = "false"
    }

    /// The app hosts the SDK's tests: XCTest is loaded into its process.
    static var isRunningTests: Bool {
        NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment.keys.contains { $0.hasPrefix("XCTest") }
    }
    
    var window: UIWindow?
    
    var sdk: PersonalizationSDK!
    var sdkAdditionalInit: PersonalizationSDK!
    var notificationService: NotificationServiceProtocol?
    
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        // Under the tests the demo initializes nothing and shows an empty screen: no test reaches a
        // server, and the first initialization of a process decides its core — the old one for an app,
        // the new one for a bridge's `Rees46.initializeBridge` —, which is the tests' to choose.
        if Self.isRunningTests {
            window?.rootViewController = UIViewController()
            return true
        }

        #if SHOP_ONLY
        installShop()
        #else
        installTabBar()
        #endif
        initializationMessaging()
        sdkInitialization()
        registerPushNotification()

        return true
    }

    /// The shop-only demo (scheme `REES46Shop`, configuration `Shop` with the `SHOP_ONLY` flag):
    /// the shop's own navigation — Home → category → product, search, stories — without the tabs
    /// and the developer screens. Same SDK set-up as the full demo.
    private func installShop() {
        window?.rootViewController = ShopNavigationController(rootViewController: ShopHomeViewController())
    }

    /// The shop home when the shop is the whole app: a product tapped in a linked story opens there.
    private var shopHome: ShopHomeViewController? {
        (window?.rootViewController as? UINavigationController)?.viewControllers.first as? ShopHomeViewController
    }

    /// Wraps the storyboard screen into a tab bar: the existing screen keeps demoing the SDK
    /// methods, "UI Kit" shows the design system (with the SwiftUI stories block as one of its
    /// segments) and "Legacy UI" the UIKit stories view, so both integration styles can be compared.
    /// "Shop" is a small store built from the kit's widgets and the SDK's public methods.
    ///
    /// Runs before `sdkInitialization()`, which passes the root controller to the SDK.
    private func installTabBar() {
        guard let apiScreen = window?.rootViewController else { return }

        apiScreen.tabBarItem = UITabBarItem(
            title: "API",
            image: tabImage(systemName: "list.bullet"),
            tag: 0
        )

        let tabBarController = UITabBarController()
        tabBarController.viewControllers = [apiScreen, makeUIKitTab(), makeLegacyUITab(), makeShopTab()]
        window?.rootViewController = tabBarController
    }

    private func makeUIKitTab() -> UIViewController {
        let controller = UIKitShowcaseViewController()
        controller.tabBarItem = UITabBarItem(
            title: "UI Kit",
            image: tabImage(systemName: "square.grid.2x2"),
            tag: 1
        )
        return controller
    }

    private func makeLegacyUITab() -> UIViewController {
        let controller = LegacyStoriesViewController()
        controller.tabBarItem = UITabBarItem(
            title: "Legacy UI",
            image: tabImage(systemName: "rectangle.stack"),
            tag: 2
        )
        return controller
    }

    /// The shop keeps its own navigation stack: Home → category → product, back with the screens'
    /// own back buttons or the edge swipe.
    private func makeShopTab() -> UIViewController {
        let navigation = ShopNavigationController(rootViewController: ShopHomeViewController())
        navigation.tabBarItem = UITabBarItem(
            title: "Shop",
            image: tabImage(systemName: "bag"),
            tag: 3
        )
        return navigation
    }

    private func tabImage(systemName: String) -> UIImage? {
        UIImage(systemName: systemName)
    }
    
    func sdkInitialization(){
        sdk = createPersonalizationSDK(
            shopId: AppEnvironments.shopId,
            apiDomain: AppEnvironments.apiDomain,
            enableLogs: true,
            parentViewController: (window?.rootViewController)!,
            needReInitialization: true,
            { error in
                globalSDK = self.sdk
                NotificationCenter.default.post(name: globalSDKNotificationNameMainInit, object: nil)
            }
        )
        enablePopupsV3()
    }

    /// Popups v3 of the new popup builder: the engine sleeps until the host turns it on. The demo
    /// does not wait for the `popups_v3` flag of `/init` either, so popups work whatever the shop's
    /// setting. Screens report themselves through `DemoScreen`.
    private func enablePopupsV3() {
        sdk.popups.appHost = "app.rees46.ru"
        sdk.popups.ignoreInitFlag = true
        sdk.popups.debug = true
        // A product in a popup's recommender feed opens on the shop's stack, and the popup closes.
        sdk.popups.productHandler = { [weak self] product in
            Shop.openProduct(product.id, from: self?.window?.rootViewController)
        }
        // The game link of a popup's button opens the game here, and the popup closes, as after any
        // link its host opened itself; other links go to the system, and the popup stays.
        sdk.popups.linkHandler = { url in DemoGame.open(url) }
        sdk.popups.isEnabled = true
    }
    
    func initializationMessaging(){
        Messaging.messaging().delegate = self
    }
    
    func registerPushNotification(){
        UNUserNotificationCenter.current().delegate = self
      let notificationLogger = NotificationLogger()
      let notififcationServices = NotificationService(sdk: sdk, notificationLogger: notificationLogger)
      let notificationTracker = NotificationTracker(notificationLogger: notificationLogger, notificationService: notififcationServices)
      notificationService = notififcationServices
      
        notificationService?.pushActionDelegate = self
    }
    
    func configureFirebase() {
        let ciEnv = ProcessInfo.processInfo.environment[Constants.actionsKey] ?? Constants.actionsNegativeValue
        
        if ciEnv == Constants.actionsPositiveValue {
            print("Skipping Firebase configuration in CI")
        } else {
            FirebaseApp.configure()
            print("Firebase configured successfully")
        }
    }
    
    func getFirebaseToken(){
        Messaging.messaging().token { token, error in
            if let error = error {
                print("Error fetching FCM token: \(error.localizedDescription)")
            } else if let token = token {
                print("FCM Token: \(token)")
                self.sdk.setPushTokenNotification(
                    token: token,
                    isFirebaseNotification: true,
                    completion: {completion in
                    
                }
                )
            }
        }
    }
    
    @available(iOS 13.0, *)
    func scene(
        _ scene: UIScene,
        openURLContexts URLContexts: Set<UIOpenURLContext>
    ) {
        if let url = URLContexts.first?.url{
            print(url)
        }
    }
    
    func removeAllFilesFromTemporaryDirectory() {
        let temporaryDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let fileManager = FileManager.default
        do {
            let fileURLs = try fileManager.contentsOfDirectory(at: temporaryDirectoryURL, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            for fileURL in fileURLs {
                try fileManager.removeItem(at: fileURL)
            }
        } catch {
            print("Error when deleting files from temporary directory: \(error.localizedDescription)")
        }
    }
    
    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void) {
        }
}

extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        fcmGlobalToken = fcmToken ?? ""
        print("Push Token Firebase:\(String(describing: fcmToken)) ")
        UserDefaults.standard.set(fcmToken, forKey: "fcmGlobalToken")
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let tokenParts = deviceToken.map { data -> String in
            String(format: "%02.2hhx", data)
        }
        
        let token = tokenParts.joined()
        pushGlobalToken = token
        print("Push Token APN:", pushGlobalToken)
        UserDefaults.standard.set(token, forKey: "pushGlobalToken")
        
        Messaging.messaging().apnsToken = deviceToken
        // END TEST
        
        notificationService?.didRegisterForRemoteNotificationsWithDeviceToken(deviceToken: deviceToken)
        
        getFirebaseToken()
        
    }
    
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.alert, .badge, .sound])
    }
    
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        notificationService?.didReceiveRemoteNotifications(application, didReceiveRemoteNotification: userInfo) { backgroundResult, _ in
            completionHandler(backgroundResult)
        }
    }
    
    /// Links of the `rees46` scheme, both on a cold start and into the running app (the demo has
    /// no scene manifest, so `scene(_:openURLContexts:)` above never fires). The game link
    /// (`rees46://game`, see `DemoLinks`) opens the game over the app; a stories link — any host
    /// and path with `r46_stories` — opens its campaign; the rest goes to the SDK's deep links as
    /// before.
    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        if DemoGame.open(url) {
            NSLog("REES46Demo: open url %@ (game)", url.absoluteString)
            return true
        }
        let stories = openStoriesLink(url)
        NSLog("REES46Demo: open url %@ (%@)", url.absoluteString, stories ? "stories" : "deep link")
        if stories { return true }
        notificationService?.didReceiveDeepLink(url: url)
        return true
    }

    /// Universal Links: a stories link of the site opens its campaign on its slide, on a cold start
    /// too — `PersonalizationStories.handleLink` waits for the scene on screen. The link is
    /// `https://<site>/<path>?r46_stories=<block>&r46_story=<campaign>&r46_slide=<slide>`; with the
    /// stories feed on API v3 (`PersonalizationStories.apiV3Domain` set at start) the minimal call is
    ///
    ///     PersonalizationStories.handleLink(url) // true — a stories link, it is being opened
    ///
    /// An app takes such links with the Associated Domains capability (`applinks:<site>`) and the
    /// site's `apple-app-site-association`; the demo has no domain of its own, so here the same
    /// links come with its scheme (`application(_:open:options:)` above).
    func application(
        _ application: UIApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
    ) -> Bool {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb, let url = userActivity.webpageURL else { return false }
        let stories = openStoriesLink(url)
        NSLog("REES46Demo: universal link %@ (%@)", url.absoluteString, stories ? "stories" : "deep link")
        if !stories { notificationService?.didReceiveDeepLink(url: url) }
        return true
    }

    private func openStoriesLink(_ url: URL) -> Bool {
        // The presenter is passed explicitly. Without it the SDK shows over the window of the
        // scene on screen, and on a cold start from a link it waits for that scene to activate.
        guard DemoStoriesLinks.isStoriesLink(url),
              DemoStoriesLinks.open(url, from: window?.rootViewController, communicationDelegate: shopHome) else { return false }
        // A demo screen over the tabs (a push screen and the like) goes, so the stories open over
        // the tabs, as from the "Open" button; an open stories viewer is the SDK's to close.
        if let root = window?.rootViewController, var top = root.presentedViewController {
            while let next = top.presentedViewController { top = next }
            if !(top is PersonalizationStoriesViewController) { root.dismiss(animated: false) }
        }
        return true
    }
    
    func getDeliveredNotifications() {
        UNUserNotificationCenter.current().getDeliveredNotifications { (notifications) in
            print(notifications)
        }
    }
}


extension AppDelegate: NotificationActionsProtocol {
    func openCustom(url: String) {
        print("Open custom url \(url)")
        // A push with the game link opens the game, as the link from outside does.
        if DemoGame.open(url) { return }
        openPushVC(title: "Custom push with url = \(url)")
    }
    
    func openCategory(categoryId: String) {
        print("Open category. CategoryId = \(categoryId)")
        openPushVC(title: "Category with id = \(categoryId)")
    }
    
    func openProduct(productId: String) {
        print("Open product. ProductId = \(productId)")
        openPushVC(title: "Product with id = \(productId)")
    }
    
    func openWeb(url: String) {
        print("Open web url \(url)")
        openPushVC(title: "Web url = \(url)")
    }
    
    private func openPushVC(title: String) {
        let pushVC = PushPresentViewController()
        pushVC.pushTitle = title
        let navigationController = UINavigationController(rootViewController: pushVC)
        window?.rootViewController?.present(navigationController, animated: true)
    }
}
