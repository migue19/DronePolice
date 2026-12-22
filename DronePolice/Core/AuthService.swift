//
//  AuthService.swift
//  DronePolice
//
//  Inicio de sesión y registro (correo, Google, Facebook y Apple) contra el backend.
//  Firebase Auth se mantiene como antes, pero ya no bloquea: el backend es quien valida.
//

import UIKit
import AuthenticationServices
import CryptoKit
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
        case .facebookNoDisponible: return String(localized: "El inicio de sesión con Facebook no está disponible por ahora.")
        }
    }
}

@MainActor
final class AuthService {
    static let shared = AuthService()
    private let api = APIClient.shared
    /// Se conserva mientras dura el inicio de sesión con Facebook.
    private let facebook = LoginManager()
    private var session: SessionStore { .shared }

    // MARK: Correo y contraseña

    func login(email rawEmail: String, password: String) async throws {
        let email = rawEmail.trimmingCharacters(in: .whitespaces)
        guard !email.isEmpty, !password.isEmpty else { throw AuthError.validacion(String(localized: "Escribe tu correo y tu contraseña.")) }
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

    /// Crea la cuenta y devuelve el correo al que llegó el código de verificación.
    func registrar(_ form: RegistroForm) async throws -> String {
        let f = RegistroForm(nombre: form.nombre.trimmed, apePaterno: form.apePaterno.trimmed, apeMaterno: form.apeMaterno.trimmed,
                             telefono: form.telefono.trimmed, email: form.email.trimmed, password: form.password,
                             confirmacion: form.confirmacion)
        guard !f.nombre.isEmpty, !f.apePaterno.isEmpty, !f.telefono.isEmpty, !f.email.isEmpty, !f.password.isEmpty else {
            throw AuthError.validacion(String(localized: "Completa nombre, apellido paterno, teléfono, correo y contraseña."))
        }
        guard f.email.contains("@"), f.email.contains(".") else { throw AuthError.validacion(String(localized: "Revisa el correo electrónico.")) }
        guard f.password.count >= 6 else { throw AuthError.validacion(String(localized: "La contraseña debe tener al menos 6 caracteres.")) }
        guard f.password == f.confirmacion else { throw AuthError.validacion(String(localized: "Las contraseñas no coinciden.")) }

        let loc = DeviceInfo.coordinate
        let _: RegisterResponse = try await api.post(Path.REGISTRO_SOCIAL, [
            "email": f.email, "password": f.password, "nombre": f.nombre, "numCel": f.telefono,
            "apePaterno": f.apePaterno, "apeMaterno": f.apeMaterno, "idSocial": f.email, "social": "",
            "imei": DeviceInfo.id, "fecha": APIClient.fecha, "latitud": loc.latitude, "longitud": loc.longitude,
        ])
        await firebase { try await Auth.auth().createUser(withEmail: f.email, password: f.password) }
        // Sin sesión todavía: el backend mandó un código al correo y se entra al confirmarlo (`verificar`).
        return f.email
    }

    // MARK: Verificación de correo

    /// Confirma el código de 6 dígitos; si es correcto el backend devuelve la sesión y se entra a la app.
    func verificar(email: String, codigo rawCodigo: String) async throws {
        let codigo = rawCodigo.filter(\.isNumber)
        guard codigo.count == 6 else { throw AuthError.validacion(String(localized: "El código tiene 6 dígitos.")) }
        let response: LoginResponse = try await api.post(Path.VERIFICARCORREO, [
            "email": email, "codigo": codigo, "imei": DeviceInfo.id, "fecha": APIClient.fecha,
        ])
        guard let token = response.token else { throw APIError.respuestaInvalida }
        let partes = Self.partesDelNombre(response.nombre ?? "")
        session.save(idUser: email, token: token, estatus: response.estatus ?? 1, nombre: partes.nombre,
                     apePaterno: partes.paterno, apeMaterno: partes.materno, email: email, urlImage: "")
        await registrarDispositivo()
    }

    func reenviarCodigo(email: String) async throws {
        let _: Vacio = try await api.post(Path.REENVIARCODIGO, ["email": email, "fecha": APIClient.fecha])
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
        // El backend sólo confía en el token firmado por Google.
        guard let idToken = user.idToken?.tokenString else { throw APIError.respuestaInvalida }
        let apellidos = Self.apellidos(user.profile?.familyName ?? "")
        try await social(email: user.profile?.email ?? "", nombre: user.profile?.givenName ?? "",
                         apePaterno: apellidos.paterno, apeMaterno: apellidos.materno,
                         idSocial: user.userID ?? "", red: "google", token: ("idToken", idToken),
                         foto: user.profile?.imageURL(withDimension: 400))
    }

    // MARK: Facebook

    /// Se pide Limited Login de forma explícita: es lo que el SDK usa de todos modos sin permiso de
    /// rastreo (ATT), y así Facebook no muestra al usuario el aviso de "token de acceso no válido".
    /// Los datos salen de `Profile.current`; el token de identidad (JWT) con su nonce sirve para Firebase.
    func loginFacebook() async throws {
        guard AppDelegate.isFacebookConfigured else { throw AuthError.facebookNoDisponible }
        guard let presenter = DeviceInfo.topViewController else { return }
        let nonce = Self.nonceAleatorio()
        guard let config = LoginConfiguration(permissions: ["email", "public_profile"], tracking: .limited,
                                              nonce: Self.sha256(nonce)) else { throw APIError.respuestaInvalida }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            facebook.logIn(viewController: presenter, configuration: config) { result in
                switch result {
                case .success: continuation.resume()
                case .cancelled: continuation.resume(throwing: AuthError.cancelado)
                case .failed(let error): continuation.resume(throwing: error)
                }
            }
        }
        guard let perfil = Profile.current, !perfil.userID.isEmpty,
              let idToken = AuthenticationToken.current?.tokenString else { throw APIError.respuestaInvalida }
        let credencial = OAuthProvider.credential(providerID: .facebook, idToken: idToken, rawNonce: nonce)
        await firebase { try await Auth.auth().signIn(with: credencial) }
        let apellidos = Self.apellidos(perfil.lastName ?? "")
        try await social(email: perfil.email ?? "", nombre: perfil.firstName ?? perfil.name ?? "",
                         apePaterno: apellidos.paterno, apeMaterno: apellidos.materno,
                         idSocial: perfil.userID, red: "facebook", token: ("authToken", idToken),
                         foto: perfil.imageURL(forMode: .normal, size: CGSize(width: 400, height: 400)))
    }

    // MARK: Apple

    /// Nonce de la petición de Apple en curso. El botón pide su sha256; el backend recibe el original.
    private var nonceApple: String?

    /// Para `SignInWithAppleButton(onRequest:)`.
    func prepararApple(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.nonceAleatorio()
        nonceApple = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    /// Para `SignInWithAppleButton(onCompletion:)`. Apple sólo da nombre y correo la primera vez;
    /// el servidor los guarda y los devuelve en los siguientes accesos.
    func loginApple(_ resultado: Result<ASAuthorization, Error>) async throws {
        let autorizacion: ASAuthorization
        switch resultado {
        case .success(let a): autorizacion = a
        case .failure(let error as ASAuthorizationError) where error.code == .canceled: throw AuthError.cancelado
        case .failure(let error): throw error
        }
        guard let credencial = autorizacion.credential as? ASAuthorizationAppleIDCredential,
              let datos = credencial.identityToken, let idToken = String(data: datos, encoding: .utf8),
              let nonce = nonceApple else { throw APIError.respuestaInvalida }
        nonceApple = nil
        let apellidos = Self.apellidos(credencial.fullName?.familyName ?? "")
        try await social(email: credencial.email ?? "", nombre: credencial.fullName?.givenName ?? "",
                         apePaterno: apellidos.paterno, apeMaterno: apellidos.materno,
                         idSocial: credencial.user, red: "apple", token: ("idToken", idToken),
                         extra: ["nonce": nonce], foto: nil)
    }

    // MARK: Borrar cuenta

    /// Borra la cuenta en el servidor (y con ella su red, direcciones, alertas y fotos) y cierra la sesión.
    /// Si la cuenta es de Apple, el servidor pide confirmar con Apple para revocar el acceso de la app.
    func eliminarCuenta() async throws {
        let loc = DeviceInfo.coordinate
        var cuerpo: [String: Any] = ["imei": DeviceInfo.id, "fecha": APIClient.fecha,
                                     "latitud": loc.latitude, "longitud": loc.longitude]
        do {
            let _: Vacio = try await api.post(Path.ELIMINARCUENTA, cuerpo)
        } catch APIError.reautenticarApple {
            cuerpo["authorizationCode"] = try await ReautenticacionApple().codigo()
            let _: Vacio = try await api.post(Path.ELIMINARCUENTA, cuerpo)
        }
        // El usuario de Firebase Auth es secundario; si Firebase pide un login reciente, se ignora.
        try? await Auth.auth().currentUser?.delete()
        session.signOut()
    }

    private static func nonceAleatorio(_ largo: Int = 32) -> String {
        let letras = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<largo).map { _ in letras.randomElement()! })
    }

    private static func sha256(_ texto: String) -> String {
        SHA256.hash(data: Data(texto.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Común

    /// `token` es el JWT del proveedor (`idToken` de Google o `authToken` de Facebook); el backend lo verifica
    /// y toma de ahí el id y el correo. Los demás datos sólo sirven para llenar el perfil.
    private func social(email: String, nombre: String, apePaterno: String, apeMaterno: String,
                        idSocial: String, red: String, token: (campo: String, valor: String),
                        extra: [String: Any] = [:], foto: URL?) async throws {
        guard !idSocial.isEmpty else { throw APIError.respuestaInvalida }
        let loc = DeviceInfo.coordinate
        let cuerpo: [String: Any] = [
            "email": email, "nombre": nombre, "apePaterno": apePaterno, "apeMaterno": apeMaterno,
            "idSocial": idSocial, "social": red, token.campo: token.valor, "imei": DeviceInfo.id,
            "fecha": APIClient.fecha, "latitud": loc.latitude, "longitud": loc.longitude,
        ].merging(extra) { _, nuevo in nuevo }
        let response: SocialLoginResponse = try await api.post(Path.REGISTRO_SOCIAL, cuerpo)
        // Se prefiere lo que guardó el servidor; lo del proveedor sólo si el servidor no tiene nada.
        func dato(_ servidor: String?, _ local: String) -> String { (servidor?.isEmpty == false) ? servidor! : local }
        session.save(idUser: response.idSocial ?? idSocial, token: response.token, estatus: response.estatus,
                     nombre: dato(response.nombre, nombre), apePaterno: dato(response.apePaterno, apePaterno),
                     apeMaterno: dato(response.apeMaterno, apeMaterno), email: dato(response.email, email),
                     urlImage: foto?.absoluteString ?? "")
        if let foto { Task.detached { await Self.guardarFoto(foto) } }
        await registrarDispositivo()
    }

    /// Manda el token de notificaciones. Si falla no se bloquea el acceso:
    /// AppDelegate lo vuelve a mandar cuando Firebase entregue o renueve el token.
    private func registrarDispositivo() async {
        guard let token = try? await Messaging.messaging().token(), !token.isEmpty else { return }
        await registrarDispositivo(token: token)
    }

    /// Al abrir la app: confirma el token de notificaciones con el backend si cambió o si pasó un día.
    /// Así el servidor nunca se queda con un token viejo (por ejemplo, de otro proyecto de Firebase).
    func refrescarTokenPush() async {
        guard session.isLoggedIn else { return }
        let token: String
        do {
            token = try await Messaging.messaging().token()
        } catch {
            print("[push] No se obtuvo el token FCM: ", error.localizedDescription)
            return
        }
        print("[push] Token FCM: ", token.prefix(12), "…")
        guard !token.isEmpty else { return }
        let defaults = UserDefaults.standard
        let ultimo = defaults.string(forKey: "ultimoTokenFCM")
        let fecha = defaults.object(forKey: "ultimoTokenFCMFecha") as? Date ?? .distantPast
        guard token != ultimo || fecha.timeIntervalSinceNow < -86_400 else { return }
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
            UserDefaults.standard.set(token, forKey: "ultimoTokenFCM")
            UserDefaults.standard.set(Date(), forKey: "ultimoTokenFCMFecha")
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

/// Pide a Apple un `authorizationCode` nuevo (Face ID / contraseña) para que el servidor revoque el acceso.
@MainActor
private final class ReautenticacionApple: NSObject, ASAuthorizationControllerDelegate,
                                          ASAuthorizationControllerPresentationContextProviding {
    private var continuacion: CheckedContinuation<String, Error>?
    /// Se conserva mientras se muestra la hoja de Apple.
    private var controller: ASAuthorizationController?

    func codigo() async throws -> String {
        try await withCheckedThrowingContinuation { continuacion in
            self.continuacion = continuacion
            let controller = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            controller.performRequests()
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { DeviceInfo.topViewController?.view.window ?? ASPresentationAnchor() }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController,
                                             didCompleteWithAuthorization authorization: ASAuthorization) {
        let datos = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode
        let codigo = datos.flatMap { String(data: $0, encoding: .utf8) }
        MainActor.assumeIsolated {
            if let codigo { continuacion?.resume(returning: codigo) } else { continuacion?.resume(throwing: APIError.respuestaInvalida) }
            continuacion = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let cancelado = (error as? ASAuthorizationError)?.code == .canceled
        MainActor.assumeIsolated {
            continuacion?.resume(throwing: cancelado ? AuthError.cancelado : error)
            continuacion = nil
        }
    }
}
