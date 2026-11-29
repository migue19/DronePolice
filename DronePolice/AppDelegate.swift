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
        // El plist del proyecto de Firebase nuevo todavía no trae CLIENT_ID; mientras tanto se usa
        // el cliente de OAuth de Info.plist (GIDClientID), que también acepta el backend.
        let clientID = FirebaseApp.app()?.options.clientID
            ?? Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String
        if let clientID, !clientID.isEmpty {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }
        // Desde el SDK 13 Facebook truena al arrancar si falta FacebookClientToken en Info.plist.
        if AppDelegate.isFacebookConfigured {
            ApplicationDelegate.shared.application(application, didFinishLaunchingWithOptions: launchOptions)
        }
        return true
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
        Task { @MainActor in await AuthService.shared.registrarDispositivo(token: fcmToken) }
    }

    /// Muestra la alerta aunque la app esté abierta.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    /// Al tocar la notificación se abre el mapa de la alerta (también si la app estaba cerrada).
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let alerta = AlertaRecibida(userInfo: response.notification.request.content.userInfo)
        Task { @MainActor in
            if let alerta { AlertaRouter.shared.abierta = alerta }
            completionHandler()
        }
    }
}

