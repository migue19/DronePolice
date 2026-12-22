//
//  PerfilService.swift
//  DronePolice
//
//  Datos del perfil guardados en el teléfono y direcciones del usuario en el backend.
//

import UIKit
import CoreLocation

struct DireccionUsuario: Codable, Identifiable, Hashable {
    var direccionid: Int?
    var identificador = ""
    var telefono = ""
    var referencia = ""
    var calle = ""
    var noExt = ""
    var noInt = ""
    var colonia = ""
    var municipio = ""
    var estadoId: Int?
    var cp = ""
    var pais = "México"
    var latitud: Double?
    var longitud: Double?

    var id: Int { direccionid ?? -1 }
    var esNueva: Bool { direccionid == nil }

    var coordenada: CLLocationCoordinate2D? {
        guard let latitud, let longitud, latitud != 0 || longitud != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: latitud, longitude: longitud)
    }

    /// "Av. Juárez 120, Centro"
    var resumen: String {
        let calleNum = [calle, noExt].filter { !$0.isEmpty }.joined(separator: " ")
        return [calleNum, colonia, municipio].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    init() {}

    // El backend manda null en los campos vacíos de direcciones viejas.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { ((try? c.decodeIfPresent(String.self, forKey: k)) ?? nil) ?? "" }
        direccionid = try c.decodeIfPresent(Int.self, forKey: .direccionid)
        identificador = s(.identificador); telefono = s(.telefono); referencia = s(.referencia)
        calle = s(.calle); noExt = s(.noExt); noInt = s(.noInt); colonia = s(.colonia)
        municipio = s(.municipio); cp = s(.cp); pais = s(.pais)
        estadoId = try c.decodeIfPresent(Int.self, forKey: .estadoId)
        latitud = try c.decodeIfPresent(Double.self, forKey: .latitud)
        longitud = try c.decodeIfPresent(Double.self, forKey: .longitud)
    }

    var json: [String: Any] {
        var d: [String: Any] = [
            "identificador": identificador, "telefono": telefono, "referencia": referencia, "calle": calle,
            "noExt": noExt, "noInt": noInt, "colonia": colonia, "municipio": municipio, "estadoId": estadoId ?? 0,
            "cp": cp, "pais": pais, "latitud": latitud ?? 0, "longitud": longitud ?? 0,
        ]
        if let direccionid { d["direccionid"] = direccionid }
        return d
    }
}

/// Catálogo de entidades federativas; mismo orden e ids que `backend/src/estados.js`.
enum CatalogoEstados {
    static let nombres = [
        "Aguascalientes", "Baja California", "Baja California Sur", "Campeche",
        "Coahuila", "Colima", "Chiapas", "Chihuahua", "Ciudad de México", "Durango",
        "Guanajuato", "Guerrero", "Hidalgo", "Jalisco", "Estado de México",
        "Michoacán", "Morelos", "Nayarit", "Nuevo León", "Oaxaca", "Puebla",
        "Querétaro", "Quintana Roo", "San Luis Potosí", "Sinaloa", "Sonora",
        "Tabasco", "Tamaulipas", "Tlaxcala", "Veracruz", "Yucatán", "Zacatecas",
    ]
    static func nombre(_ id: Int?) -> String? {
        guard let id, id >= 1, id <= nombres.count else { return nil }
        return nombres[id - 1]
    }
    /// Busca el estado que devuelve el geocodificador ("CDMX", "Méx.", "Puebla"…).
    static func id(paraNombre texto: String?) -> Int? {
        guard let texto, !texto.isEmpty else { return nil }
        let t = texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let alias = ["cdmx": "Ciudad de México", "mexico city": "Ciudad de México", "méx.": "Estado de México",
                     "mex.": "Estado de México", "state of mexico": "Estado de México", "mexico": "Estado de México"]
        let buscado = alias[t.lowercased()] ?? texto
        let b = buscado.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        if let i = nombres.firstIndex(where: { $0.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) == b }) {
            return i + 1
        }
        if let i = nombres.firstIndex(where: { b.contains($0.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)) }) {
            return i + 1
        }
        return nil
    }
}

private struct DireccionesEnvelope: Decodable { let direccion: [DireccionUsuario]? }
private struct Vacio: Decodable {}

enum PerfilError: LocalizedError {
    case faltan(String)
    var errorDescription: String? {
        if case .faltan(let campos) = self { return String(localized: "Falta: \(campos).") }
        return nil
    }
}

@MainActor
final class PerfilService {
    static let shared = PerfilService()
    private let api = APIClient.shared

    private var base: [String: Any] {
        let loc = DeviceInfo.coordinate
        return ["imei": DeviceInfo.id, "fecha": APIClient.fecha, "latitud": loc.latitude, "longitud": loc.longitude]
    }

    func direcciones() async throws -> [DireccionUsuario] {
        let r: DireccionesEnvelope = try await api.post(Path.OBTENERDIRECCIONES, base)
        return r.direccion ?? []
    }

    func guardar(_ d: DireccionUsuario) async throws {
        var faltan: [String] = []
        if d.identificador.trimmed.isEmpty { faltan.append(String(localized: "nombre")) }
        if d.calle.trimmed.isEmpty { faltan.append(String(localized: "calle")) }
        if d.colonia.trimmed.isEmpty { faltan.append(String(localized: "colonia")) }
        if d.municipio.trimmed.isEmpty { faltan.append(String(localized: "municipio")) }
        if d.estadoId == nil { faltan.append(String(localized: "estado")) }
        if d.cp.trimmed.isEmpty { faltan.append(String(localized: "código postal")) }
        guard faltan.isEmpty else { throw PerfilError.faltan(faltan.joined(separator: ", ")) }

        var body = base
        body["direccion"] = d.json
        if d.esNueva {
            let _: Vacio = try await api.post(Path.AGREGARDIRECCION, body)
        } else {
            body["eliminar"] = false
            let _: Vacio = try await api.post(Path.ACTUALIZARDIRECCION, body)
        }
    }

    func eliminar(_ d: DireccionUsuario) async throws {
        guard let id = d.direccionid else { return }
        var body = base
        body["direccion"] = ["direccionid": id]
        body["eliminar"] = true
        let _: Vacio = try await api.post(Path.ACTUALIZARDIRECCION, body)
    }

    /// Llena calle, número, colonia, municipio, estado, CP y país a partir de un punto del mapa.
    func autocompletada(_ original: DireccionUsuario, desde punto: CLLocationCoordinate2D) async -> DireccionUsuario {
        var d = original
        d.latitud = punto.latitude
        d.longitud = punto.longitude
        let ubicacion = CLLocation(latitude: punto.latitude, longitude: punto.longitude)
        guard let p = try? await CLGeocoder().reverseGeocodeLocation(ubicacion, preferredLocale: Locale(identifier: "es_MX")).first
        else { return d }
        if let v = p.thoroughfare { d.calle = v }
        if let v = p.subThoroughfare { d.noExt = v }
        if let v = p.subLocality { d.colonia = v }
        if let v = p.locality ?? p.subAdministrativeArea { d.municipio = v }
        if let v = p.postalCode { d.cp = v }
        if let v = p.country { d.pais = v }
        if let id = CatalogoEstados.id(paraNombre: p.administrativeArea) { d.estadoId = id }
        return d
    }
}

/// Datos del usuario que se guardaron al iniciar sesión.
struct PerfilLocal {
    let nombre: String
    let email: String
    let foto: UIImage?
    let fotoURL: URL?

    static func leer() -> PerfilLocal {
        let s = SettingsDAO()
        func v(_ k: String) -> String { s.getDateForDescription(description: k) ?? "" }
        let nombre = [v("Name"), v("ApellidoPaterno"), v("ApellidoMaterno")].filter { !$0.isEmpty }.joined(separator: " ")
        let imagenes = (try? Persistence.shared.viewContext.fetch(Imagen.fetchRequest())) ?? []
        let foto = imagenes.last?.imagen.flatMap { UIImage(data: $0) }
        return PerfilLocal(nombre: nombre.isEmpty ? String(localized: "Sin nombre") : nombre, email: v("Email"), foto: foto,
                           fotoURL: URL(string: v("ImageURL")))
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
