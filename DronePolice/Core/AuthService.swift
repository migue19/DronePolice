//
//  AuthService.swift
//  DronePolice
//
//  Inicio de sesión y registro (correo, Google y Facebook) contra el backend.
//  Firebase Auth se mantiene como antes, pero ya no bloquea: el backend es quien valida.
//

import UIKit
import FirebaseAuth
import FirebaseMessaging
import GoogleSignIn
import FBSDKLoginKit

struct RegistroForm {
    var nombre = ""
    var apePaterno = ""
    var apeMaterno = ""
    var telefono = ""
    var email = ""
    var password = ""
    var confirmacion = ""
}

enum AuthError: LocalizedError {
    case validacion(String)
    case cancelado
    case facebookNoDisponible

    var errorDescription: String? {
        switch self {
        case .validacion(let mensaje): return mensaje
        case .cancelado: return nil
        case .facebookNoDisponible: return "El inicio de sesión con Facebook no está disponible por ahora."
        }
    }
}

@MainActor
final class AuthService {
    static let shared = AuthService()
    private let api = APIClient.shared
    private var session: SessionStore { .shared }

    // MARK: Correo y contraseña

    func login(email rawEmail: String, password: String) async throws {
        let email = rawEmail.trimmingCharacters(in: .whitespaces)
        guard !email.isEmpty, !password.isEmpty else { throw AuthError.validacion("Escribe tu correo y tu contraseña.") }
        let loc = DeviceInfo.coordinate
        let response: LoginResponse = try await api.post(Path.ACCESS_USER, [
            "imei": DeviceInfo.id, "fecha": APIClient.fecha, "email": email,
            "password": password.md5(), "latitud": loc.latitude, "longitud": loc.longitude,
        ])
        guard let token = response.token else { throw APIError.respuestaInvalida }
        await firebase { try await Auth.auth().signIn(withEmail: email, password: password) }
        let partes = Self.partesDelNombre(response.nombre ?? "")
        session.save(idUser: email, token: token, estatus: response.estatus ?? 1, nombre: partes.nombre,
                     apePaterno: partes.paterno, apeMaterno: partes.materno, email: email, urlImage: "")
        await registrarDispositivo()
    }

    func registrar(_ form: RegistroForm) async throws {
        let f = RegistroForm(nombre: form.nombre.trimmed, apePaterno: form.apePaterno.trimmed, apeMaterno: form.apeMaterno.trimmed,
                             telefono: form.telefono.trimmed, email: form.email.trimmed, password: form.password,
                             confirmacion: form.confirmacion)
        guard !f.nombre.isEmpty, !f.apePaterno.isEmpty, !f.telefono.isEmpty, !f.email.isEmpty, !f.password.isEmpty else {
            throw AuthError.validacion("Completa nombre, apellido paterno, teléfono, correo y contraseña.")
        }
        guard f.email.contains("@"), f.email.contains(".") else { throw AuthError.validacion("Revisa el correo electrónico.") }
        guard f.password.count >= 6 else { throw AuthError.validacion("La contraseña debe tener al menos 6 caracteres.") }
        guard f.password == f.confirmacion else { throw AuthError.validacion("Las contraseñas no coinciden.") }

        let loc = DeviceInfo.coordinate
        let response: RegisterResponse = try await api.post(Path.REGISTRO_SOCIAL, [
            "email": f.email, "password": f.password, "nombre": f.nombre, "numCel": f.telefono,
            "apePaterno": f.apePaterno, "apeMaterno": f.apeMaterno, "idSocial": f.email, "social": "",
            "imei": DeviceInfo.id, "fecha": APIClient.fecha, "latitud": loc.latitude, "longitud": loc.longitude,
        ])
        guard let token = response.token else { throw APIError.respuestaInvalida }
        await firebase { try await Auth.auth().createUser(withEmail: f.email, password: f.password) }
        // El backend ya devuelve la sesión: se entra directo, sin volver a escribir los datos.
        session.save(idUser: f.email, token: token, estatus: response.estatus ?? 1, nombre: f.nombre,
                     apePaterno: f.apePaterno, apeMaterno: f.apeMaterno, email: f.email, urlImage: "")
        await registrarDispositivo()
    }

    // MARK: Google

    func loginGoogle() async throws {
        guard let presenter = DeviceInfo.topViewController else { return }
        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        } catch let error as NSError where error.code == GIDSignInError.canceled.rawValue {
            throw AuthError.cancelado
        }
        let user = result.user
        if let idToken = user.idToken?.tokenString {
            let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: user.accessToken.tokenString)
            await firebase { try await Auth.auth().signIn(with: credential) }
        }
        let apellidos = Self.apellidos(user.profile?.familyName ?? "")
        try await social(email: user.profile?.email ?? "", nombre: user.profile?.givenName ?? "",
                         apePaterno: apellidos.paterno, apeMaterno: apellidos.materno,
                         idSocial: user.userID ?? "", red: "google", foto: user.profile?.imageURL(withDimension: 400))
    }

    // MARK: Facebook

    func loginFacebook() async throws {
        guard AppDelegate.isFacebookConfigured else { throw AuthError.facebookNoDisponible }
        guard let presenter = DeviceInfo.topViewController else { return }
        let result: LoginManagerLoginResult = try await withCheckedThrowingContinuation { continuation in
            LoginManager().logIn(permissions: ["email", "public_profile"], from: presenter) { result, error in
                if let error { continuation.resume(throwing: error) }
                else if let result, !result.isCancelled { continuation.resume(returning: result) }
                else { continuation.resume(throwing: AuthError.cancelado) }
            }
        }
        // Sin permiso de rastreo (ATT) el SDK usa Limited Login: no hay access token para /me,
        // pero sí `Profile.current` con id, nombre y correo.
        let id: String, nombre: String, apellido: String, email: String
        if let token = result.token?.tokenString, !(result.token?.isExpired ?? true) {
            let perfil: [String: Any] = try await withCheckedThrowingContinuation { continuation in
                GraphRequest(graphPath: "/me", parameters: ["fields": "id,email,first_name,last_name"]).start { _, data, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: data as? [String: Any] ?? [:]) }
                }
            }
            await firebase { try await Auth.auth().signIn(with: FacebookAuthProvider.credential(withAccessToken: token)) }
            id = perfil["id"] as? String ?? ""
            nombre = perfil["first_name"] as? String ?? ""
            apellido = perfil["last_name"] as? String ?? ""
            email = perfil["email"] as? String ?? ""
        } else if let perfil = Profile.current {
            id = perfil.userID
            nombre = perfil.firstName ?? perfil.name ?? ""
            apellido = perfil.lastName ?? ""
            email = perfil.email ?? ""
        } else {
            throw APIError.respuestaInvalida
        }
        let apellidos = Self.apellidos(apellido)
        // Antes se mandaban invertidos (idSocial = "facebook", social = id).
        try await social(email: email, nombre: nombre, apePaterno: apellidos.paterno, apeMaterno: apellidos.materno,
                         idSocial: id, red: "facebook",
                         foto: Profile.current?.imageURL(forMode: .normal, size: CGSize(width: 400, height: 400))
                            ?? URL(string: "https://graph.facebook.com/\(id)/picture?type=large"))
    }

    // MARK: Común

    private func social(email: String, nombre: String, apePaterno: String, apeMaterno: String,
                        idSocial: String, red: String, foto: URL?) async throws {
        guard !idSocial.isEmpty else { throw APIError.respuestaInvalida }
        let loc = DeviceInfo.coordinate
        let response: SocialLoginResponse = try await api.post(Path.REGISTRO_SOCIAL, [
            "email": email, "nombre": nombre, "apePaterno": apePaterno, "apeMaterno": apeMaterno,
            "idSocial": idSocial, "social": red, "imei": DeviceInfo.id, "fecha": APIClient.fecha,
            "latitud": loc.latitude, "longitud": loc.longitude,
        ])
        session.save(idUser: idSocial, token: response.token, estatus: response.estatus, nombre: nombre,
                     apePaterno: apePaterno, apeMaterno: apeMaterno, email: email, urlImage: foto?.absoluteString ?? "")
        if let foto { Task.detached { await Self.guardarFoto(foto) } }
        await registrarDispositivo()
    }

    /// Manda el token de notificaciones. Si falla no se bloquea el acceso:
    /// AppDelegate lo vuelve a mandar cuando Firebase entregue o renueve el token.
    private func registrarDispositivo() async {
        guard let token = try? await Messaging.messaging().token(), !token.isEmpty else { return }
        await registrarDispositivo(token: token)
    }

    /// También lo llama AppDelegate cuando Firebase entrega o renueva el token. Sin sesión no hace nada.
    func registrarDispositivo(token: String) async {
        guard !token.isEmpty, session.isLoggedIn else { return }
        let loc = DeviceInfo.coordinate
        do {
            let _: Vacio = try await api.post(Path.REGISTERDEVICE, [
                "tokenDispositivo": token, "imei": DeviceInfo.id, "fecha": APIClient.fecha,
                "latitud": loc.latitude, "longitud": loc.longitude,
            ])
        } catch {
            print("No se pudo registrar el dispositivo: ", error)
        }
    }

    /// Firebase Auth es secundario: un fallo se registra pero no impide entrar.
    private func firebase(_ operation: () async throws -> some Any) async {
        do { _ = try await operation() } catch { print("Firebase Auth: ", error.localizedDescription) }
    }

    /// Foto de Google o Facebook para el perfil; se guarda en Core Data (entidad `Imagen`).
    nonisolated static func guardarFoto(_ url: URL) async {
        guard let (data, _) = try? await URLSession.shared.data(from: url), !data.isEmpty else { return }
        await MainActor.run { SettingsDAO().InsertImageDB(data: data) }
    }

    static func partesDelNombre(_ completo: String) -> (nombre: String, paterno: String, materno: String) {
        let p = completo.split(separator: " ").map(String.init)
        switch p.count {
        case 0: return ("", "", "")
        case 1: return (p[0], "", "")
        case 2: return (p[0], p[1], "")
        default: return (p[0..<(p.count - 2)].joined(separator: " "), p[p.count - 2], p[p.count - 1])
        }
    }

    static func apellidos(_ texto: String) -> (paterno: String, materno: String) {
        let p = texto.split(separator: " ").map(String.init)
        return (p.first ?? "", p.dropFirst().joined(separator: " "))
    }
}

private struct Vacio: Decodable {}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
