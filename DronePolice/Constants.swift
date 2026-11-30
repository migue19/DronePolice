//
//  Constants.swift
//  DronePolice
//
//  Created by Miguel Mexicano Herrera on 14/08/20.
//  Copyright © 2020 Miguel Mexicano Herrera. All rights reserved.
//

import Foundation

struct Path {
    /// Url principal de microservicios.
    static private var base: String {
        return "https://dronepolice.nut.com.mx/dronpolice-core/secured/dronpoliceService"
    }
    /// Url para modulo de pago de servicios.
    /// Url para modulo de pago de servicios.
    static var ACCESS_USER: String {
        return Path.base + "/acceso"
    }
    /// Url para modulo de preferencias para salud financiera.
    static var REGISTRO_SOCIAL: String {
        return Path.base + "/registro"
    }
    /// Borra la cuenta y todos sus datos (App Store 5.1.1(v)).
    static var ELIMINARCUENTA: String {
        return Path.base + "/eliminarCuenta"
    }
    /// Url para migración N2 - N3.
    /// Url para migración N2 - N3.
    static var GENERARCODIGO: String {
        return Path.base + "/generarCodigo"
    }
    /// Url para migración N2 - N3.
    static var BOTONPANICO: String {
        return Path.base + "/botonPanico"
    }
    /// Url para migración N2 - N3.
    static var AGREGARDIRECCION: String {
        return Path.base + "/agregarDireccion"
    }
    /// Url para migración N2 - N3.
    static var ACTUALIZARDIRECCION: String {
        return Path.base + "/actualizarDireccion"
    }
    /// Url para migración N2 - N3.
    static var REGISTERDEVICE: String {
        return Path.base + "/registroDispositivo"
    }
    /// Url para migración N2 - N3.
    static var ALERTASOSPECHOSO: String {
        return Path.base + "/botonSospechoso"
    }
    /// Url para migración N2 - N3.
    static var OBTENERDIRECCIONES: String {
        return Path.base + "/obtenerDireccion"
    }
    /// Url para migración N2 - N3.
    static var MIEMBROSFAMILIARES: String {
        return Path.base + "/miembrosFamiliares"
    }
    /// Url para migración N2 - N3.
    static var MIEMBROSVECINOS: String {
        return Path.base + "/miembrosVecinos"
    }
    /// Url para migración N2 - N3.
    static var AGREGARMIEMBRO: String {
        return Path.base + "/agregarMiembro"
    }
    /// Url para migración N2 - N3.
    static var VERIFICARCORREO: String {
        return Path.base + "/verificarCorreo"
    }
    static var REENVIARCODIGO: String {
        return Path.base + "/reenviarCodigo"
    }
    static var ELIMINARMIEMBRO: String {
        return Path.base + "/eliminarMiembro"
    }
}
