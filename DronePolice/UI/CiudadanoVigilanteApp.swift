//
//  CiudadanoVigilanteApp.swift
//  DronePolice
//
//  Punto de entrada en SwiftUI. Reemplaza a @UIApplicationMain + SceneDelegate + storyboard inicial.
//

import SwiftUI
import GoogleSignIn
import FBSDKCoreKit

@main
struct CiudadanoVigilanteApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var session = SessionStore.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .tint(.marino)
                // Regreso del inicio de sesión de Google o Facebook.
                .onOpenURL { url in
                    if GIDSignIn.sharedInstance.handle(url) { return }
                    if AppDelegate.isFacebookConfigured {
                        ApplicationDelegate.shared.application(UIApplication.shared, open: url, sourceApplication: nil, annotation: nil)
                    }
                }
        }
    }
}

/// Con sesión muestra la app; sin sesión, el inicio de sesión.
struct RootView: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        Group {
            if session.isLoggedIn {
                LegacyTabsView()
                    .ignoresSafeArea()
                    .transition(.opacity)
            } else {
                NavigationStack { LoginView() }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.isLoggedIn)
    }
}

/// Pestañas que todavía están en UIKit (Alerta, Códigos, Usuarios, Configuración).
/// Se irán reemplazando por vistas SwiftUI en las siguientes fases de la migración.
struct LegacyTabsView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "TabBar")
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
