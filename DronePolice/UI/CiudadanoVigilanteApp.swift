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
                MainTabView()
                    .transition(.opacity)
            } else {
                NavigationStack { LoginView() }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.isLoggedIn)
    }
}

/// Pestañas principales. Alerta ya es SwiftUI; Códigos, Usuarios y Configuración siguen en UIKit
/// (storyboard Main) y se irán reemplazando en las siguientes fases.
struct MainTabView: View {
    enum Tab { case alerta, codigos, usuarios, configuracion }
    @State private var tab: Tab = .alerta

    var body: some View {
        TabView(selection: $tab) {
            AlertaView()
                .tabItem { Label("Alerta", systemImage: "exclamationmark.shield.fill") }
                .tag(Tab.alerta)
            LegacyScreen(id: "TabCodigos")
                .tabItem { Label("Códigos", systemImage: "qrcode") }
                .tag(Tab.codigos)
            LegacyScreen(id: "TabUsuarios")
                .tabItem { Label("Usuarios", systemImage: "person.2.fill") }
                .tag(Tab.usuarios)
            LegacyScreen(id: "TabConfiguracion")
                .tabItem { Label("Configuración", systemImage: "gearshape.fill") }
                .tag(Tab.configuracion)
        }
        .tint(.marino)
    }
}

/// Pantalla UIKit del storyboard Main, por su Storyboard ID.
struct LegacyScreen: UIViewControllerRepresentable {
    let id: String

    func makeUIViewController(context: Context) -> UIViewController {
        UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: id)
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
