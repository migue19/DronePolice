//
//  Respuestas.swift
//  DronePolice
//
//  Respuestas del backend que usan los servicios (antes en LoginResponse.swift y LoginEntity.swift).
//

import Foundation

struct LoginResponse: Decodable {
    var estatus: Int?
    var token: String?
    var nombre: String?
}

struct RegisterResponse: Decodable {
    var estatus: Int?
    /// Siempre `true` en el registro con correo: no hay sesión hasta confirmar el código.
    var verificacionPendiente: Bool?
}

struct SocialLoginResponse: Decodable {
    var estatus: Int
    var token: String
    /// Id del usuario en Google/Facebook según el token verificado; es el usuario de Basic Auth.
    var idSocial: String?
    /// Perfil guardado en el servidor (Apple sólo manda el nombre la primera vez).
    var email: String?
    var nombre: String?
    var apePaterno: String?
    var apeMaterno: String?
}

/// Cuerpo de error del backend en respuestas 4xx/5xx: `{ "error": "…" }`.
struct GenericError: Decodable {
    let error: String
}
