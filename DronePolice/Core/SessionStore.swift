//
//  SessionStore.swift
//  DronePolice
//
//  Estado de sesión que observa la raíz de la app. Mientras dura la migración la sesión
//  sigue guardada en Core Data (`Settings`), porque las pantallas en UIKit la leen de ahí.
//

import Foundation
import Observation
import FirebaseAuth
import GoogleSignIn
import FBSDKLoginKit

@MainActor
@Observable
final class SessionStore {
    static let shared = SessionStore()

    private(set) var isLoggedIn: Bool = false

    private init() {
        refresh()
    }

    /// Vuelve a leer si hay sesión guardada.
    func refresh() {
        let count = (try? Persistence.shared.viewContext.count(for: Settings.fetchRequest())) ?? 0
        isLoggedIn = count > 0
    }

    /// Guarda la sesión que devolvió el backend y entra a la app.
    func save(idUser: String, token: String, estatus: Int, nombre: String, apePaterno: String, apeMaterno: String,
              email: String, urlImage: String) {
        SettingsDAO().insertUserInDB(idUser: idUser, token: token, estatus: estatus, name: nombre, apePaterno: apePaterno,
                                     apeMaterno: apeMaterno, email: email, urlImage: urlImage, imei: DeviceInfo.id)
        refresh()
    }

    /// Cierra la sesión en el teléfono y en Firebase, Google y Facebook, y regresa al inicio de sesión.
    func signOut() {
        let settings = SettingsDAO()
        settings.deleteAllImageDB()
        settings.deleteAllSettings()
        try? Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        if AppDelegate.isFacebookConfigured { LoginManager().logOut() }
        refresh()
    }
}
