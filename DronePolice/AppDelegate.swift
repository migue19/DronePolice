//
//  AppDelegate.swift
//  DronePolice
//
//  Created by Miguel Mexicano Herrera on 23/05/17.
//  Copyright © 2017 Miguel Mexicano Herrera. All rights reserved.
//

import UIKit
import FBSDKCoreKit
import GoogleSignIn
import GoogleMaps
import GooglePlaces
import FirebaseCore
import FirebaseMessaging
import UserNotifications

/// Ya no es el punto de entrada (lo es `CiudadanoVigilanteApp`); SwiftUI lo usa vía
/// `@UIApplicationDelegateAdaptor` para Firebase, notificaciones y los SDK de Google y Facebook.
class AppDelegate: NSObject, UIApplicationDelegate {

    /// El SDK de Facebook sólo se usa si Info.plist trae `FacebookClientToken`.
    static var isFacebookConfigured: Bool {
        let token = Bundle.main.object(forInfoDictionaryKey: "FacebookClientToken") as? String
        return !(token ?? "").isEmpty
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        FirebaseApp.configure()
        setupPushNotifications(application)
        GMSServices.provideAPIKey("AIzaSyA_phjhBV0r7ng3Hnlwyb377Jpn9X831M0")
        GMSPlacesClient.provideAPIKey("AIzaSyA_phjhBV0r7ng3Hnlwyb377Jpn9X831M0")
        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }
        // Desde el SDK 13 Facebook truena al arrancar si falta FacebookClientToken en Info.plist.
        if AppDelegate.isFacebookConfigured {
            ApplicationDelegate.shared.application(application, didFinishLaunchingWithOptions: launchOptions)
        }
        return true
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable : Any], fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        print(userInfo)
        completionHandler(.noData)
    }

    func applicationWillTerminate(_ application: UIApplication) {
        Persistence.shared.save()
    }
}

// MARK: - Notificaciones push
extension AppDelegate: UNUserNotificationCenterDelegate, MessagingDelegate {
    /// Pide permiso y registra el dispositivo en APNs; sin esto Firebase nunca entrega un token FCM.
    func setupPushNotifications(_ application: UIApplication) {
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
            if let error = error {
                print("Permiso de notificaciones: ", error)
            }
        }
        application.registerForRemoteNotifications()
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("No se pudo registrar en APNs: ", error)
    }

    /// Firebase entrega el token al arrancar y cada vez que cambia: si hay sesión, se manda al backend.
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken = fcmToken else { return }
        DispatchQueue.main.async {
            AppDelegate.registerDeviceToken(fcmToken)
        }
    }

    static func registerDeviceToken(_ fcmToken: String) {
        let settingsDAO = SettingsDAO()
        guard !fcmToken.isEmpty,
              let imei = settingsDAO.getDateForDescription(description: "imei"), !imei.isEmpty,
              settingsDAO.getDateForDescription(description: "token") != nil else {
            return // Sin sesión: LoginController lo registra al iniciar sesión.
        }
        let coordinate = LocationService.sharedInstance.currentLocation?.coordinate
        RestService().RegisterDevice(latitud: coordinate?.latitude ?? 0, longitud: coordinate?.longitude ?? 0, imei: imei, token: fcmToken) { _, error in
            if let error = error {
                print("No se pudo registrar el token FCM: ", error)
            }
        }
    }

    /// Muestra la alerta aunque la app esté abierta.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

