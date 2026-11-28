//
//  SceneDelegate.swift
//  DronePolice
//
//  Ciclo de vida por escenas (UIScene), obligatorio con el SDK actual de iOS.
//  Aquí vive la ventana y lo que antes hacía AppDelegate con ella.
//

import UIKit
import CoreData
import FBSDKCoreKit
import GoogleSignIn

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // La ventana la crea UIKit desde Main.storyboard (UISceneStoryboardFile en Info.plist).
        guard scene is UIWindowScene else { return }
        window?.rootViewController = initialViewController()
        window?.makeKeyAndVisible()
        // La app pudo abrirse desde una URL (regreso de Google o Facebook).
        handle(connectionOptions.urlContexts)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        handle(URLContexts)
    }

    /// Con sesión guardada entra directo a las pestañas; si no, al inicio de sesión.
    private func initialViewController() -> UIViewController {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let hasSession = ((try? AppDelegate.viewContext.count(for: Settings.fetchRequest())) ?? 0) > 0
        return storyboard.instantiateViewController(withIdentifier: hasSession ? "TabBar" : "StoryBoardStart")
    }

    private func handle(_ contexts: Set<UIOpenURLContext>) {
        for context in contexts {
            let url = context.url
            if GIDSignIn.sharedInstance.handle(url) { continue }
            if AppDelegate.isFacebookConfigured {
                ApplicationDelegate.shared.application(
                    UIApplication.shared,
                    open: url,
                    sourceApplication: context.options.sourceApplication,
                    annotation: context.options.annotation
                )
            }
        }
    }
}
