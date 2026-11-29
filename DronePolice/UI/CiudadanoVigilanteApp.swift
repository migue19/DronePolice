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
    @State private var alertas = AlertaRouter.shared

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
        // Alerta abierta desde una notificación (sólo con sesión).
        .fullScreenCover(item: Binding(get: { session.isLoggedIn ? alertas.abierta : nil },
                                       set: { alertas.abierta = $0 })) { alerta in
            MapaAlertaView(alerta: alerta)
        }
    }
}

/// Pestañas principales, todas en SwiftUI.
struct MainTabView: View {
    enum Tab { case alerta, red, perfil }
    @State private var tab: Tab = .alerta

    var body: some View {
        TabView(selection: $tab) {
            AlertaView()
                .tabItem { Label("Alerta", systemImage: "exclamationmark.shield.fill") }
                .tag(Tab.alerta)
            RedView()
                .tabItem { Label("Mi red", systemImage: "person.2.fill") }
                .tag(Tab.red)
            PerfilView()
                .tabItem { Label("Perfil", systemImage: "person.crop.circle.fill") }
                .tag(Tab.perfil)
        }
        .tint(.marino)
    }
}
