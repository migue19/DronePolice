//
//  APIClient.swift
//  DronePolice
//
//  Cliente async/await para las pantallas en SwiftUI. Contrato del backend
//  (POST JSON con Basic Auth; `estatus` y `error` en cada respuesta) sobre ConnectionLayer.
//

import Foundation
import ConnectionLayer

enum APIError: LocalizedError {
    case servidor(String)
    case respuestaInvalida
    /// La cuenta existe pero todavía no confirma su correo (el backend responde 403 con `verificacionPendiente`).
    case correoSinVerificar(String)
    /// Para borrar una cuenta de Apple hay que confirmar con Apple (el backend responde 409 con `reautenticarApple`).
    case reautenticarApple

    var errorDescription: String? {
        switch self {
        case .servidor(let mensaje), .correoSinVerificar(let mensaje): return mensaje
        case .reautenticarApple: return String(localized: "Confirma con Apple para borrar tu cuenta.")
        case .respuestaInvalida: return String(localized: "El servidor respondió algo inesperado. Intenta de nuevo.")
        }
    }
}

/// Campos comunes de toda respuesta del backend.
private struct Envelope: Decodable {
    let estatus: Int?
    let error: String?
    let verificacionPendiente: Bool?
    let reautenticarApple: Bool?
}

final class APIClient {
    static let shared = APIClient()

    /// Credencial de arranque que la app usa antes de iniciar sesión (no es secreta).
    private let bootstrap = (user: "start@dronpolice.com", token: "tok_1234567890")
    private let connection = ConnectionLayer()
    private let decoder = JSONDecoder()

    /// POST al servicio. `exito` es el `estatus` que significa éxito (casi siempre 1; 0 en `generarCodigo`).
    func post<T: Decodable>(_ url: String, _ body: [String: Any], exito: Int = 1, as type: T.Type = T.self) async throws -> T {
        let data = try await send(url, body)
        if let envelope = try? decoder.decode(Envelope.self, from: data) {
            if let error = envelope.error, !error.isEmpty { throw APIError.servidor(error) }
            if let estatus = envelope.estatus, estatus != exito { throw APIError.servidor(String(localized: "No se pudo completar la operación.")) }
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            print("No se pudo leer la respuesta de \(url): ", error)
            throw APIError.respuestaInvalida
        }
    }

    private func send(_ url: String, _ body: [String: Any]) async throws -> Data {
        let (user, token) = credentials()
        // El backend responde los errores y manda correos y notificaciones en el idioma de la app.
        var body = body
        body["idioma"] = DeviceInfo.idioma
        let headers = HTTPHeaders([
            HTTPHeaders.authorization(username: user, password: token),
            HTTPHeaders.contentTypeJson,
            HTTPHeaders.acceptJson,
        ])
        return try await withCheckedThrowingContinuation { continuation in
            connection.connectionRequest(url: url, method: .post, headers: headers, parameters: body) { [decoder] data, error in
                let envelope = error == nil ? nil : data.flatMap { try? decoder.decode(Envelope.self, from: $0) }
                if envelope?.verificacionPendiente == true {
                    continuation.resume(throwing: APIError.correoSinVerificar(envelope?.error ?? String(localized: "Confirma tu correo.")))
                } else if envelope?.reautenticarApple == true {
                    continuation.resume(throwing: APIError.reautenticarApple)
                } else if let message = Self.errorMessage(error, data: data) {
                    continuation.resume(throwing: APIError.servidor(message))
                } else if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: APIError.respuestaInvalida)
                }
            }
        }
    }

    /// Con sesión: el `id` y el `token` guardados; sin sesión: la credencial de arranque.
    private func credentials() -> (String, String) {
        let settings = SettingsDAO()
        if let id = settings.getDateForDescription(description: "id"), !id.isEmpty,
           let token = settings.getDateForDescription(description: "token"), !token.isEmpty {
            return (id, token)
        }
        return bootstrap
    }

    /// Traduce el error de ConnectionLayer: en 4xx/5xx usa el mensaje `error` que manda el backend, si viene.
    static func errorMessage(_ error: Error?, data: Data?) -> String? {
        guard let error else { return nil }
        if let data, let body = try? JSONDecoder().decode(GenericError.self, from: data), !body.error.isEmpty {
            return body.error
        }
        if (error as NSError).domain == NSURLErrorDomain {
            return String(localized: "No hay conexión. Revisa tu internet e intenta de nuevo.")
        }
        return error.localizedDescription
    }

    /// Fecha que el backend espera en cada petición.
    static var fecha: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }
}
