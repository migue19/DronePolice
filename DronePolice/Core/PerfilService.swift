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
    var pais = PaisDireccion.local.rawValue
    var latitud: Double?
    var longitud: Double?

    var id: Int { direccionid ?? -1 }
    var esNueva: Bool { direccionid == nil }

    var coordenada: CLLocationCoordinate2D? {
        guard let latitud, let longitud, latitud != 0 || longitud != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: latitud, longitude: longitud)
    }

    /// Cambiarlo borra el estado, que pertenece al otro país.
    var paisCatalogo: PaisDireccion {
        get { (estadoId ?? 0) > 100 ? .estadosUnidos : PaisDireccion(rawValue: pais) ?? .mexico }
        set {
            guard newValue != paisCatalogo else { return }
            pais = newValue.rawValue
            estadoId = nil
        }
    }

    /// "Av. Juárez 120, Centro, Puebla" o, en Estados Unidos, "983 Bagby St, Downtown, Houston".
    var resumen: String {
        let calleNum = (paisCatalogo == .mexico ? [calle, noExt] : [noExt, calle]).filter { !$0.isEmpty }.joined(separator: " ")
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

/// Países con catálogo de estados. En el backend se guarda el nombre en español (`pais`).
enum PaisDireccion: String, CaseIterable, Identifiable {
    case mexico = "México"
    case estadosUnidos = "Estados Unidos"

    var id: Self { self }
    var titulo: String { self == .mexico ? String(localized: "México") : String(localized: "Estados Unidos") }

    /// El del teléfono, para direcciones nuevas.
    static var local: PaisDireccion { Locale.current.region == .unitedStates ? .estadosUnidos : .mexico }
}

struct EstadoCatalogo: Identifiable, Hashable {
    let id: Int
    let nombre: String
    let abreviatura: String
}

/// Estados de México (ids 1 a 32, mismo orden que `backend/src/estados.js`) y de Estados Unidos (desde 101).
/// Los ids se guardan en el backend: no cambiar el orden, sólo agregar al final.
enum CatalogoEstados {
    static let mexico = lista(desde: 1, [
        ("Aguascalientes", "Ags."), ("Baja California", "B.C."), ("Baja California Sur", "B.C.S."), ("Campeche", "Camp."),
        ("Coahuila", "Coah."), ("Colima", "Col."), ("Chiapas", "Chis."), ("Chihuahua", "Chih."),
        ("Ciudad de México", "CDMX"), ("Durango", "Dgo."), ("Guanajuato", "Gto."), ("Guerrero", "Gro."),
        ("Hidalgo", "Hgo."), ("Jalisco", "Jal."), ("Estado de México", "Méx."), ("Michoacán", "Mich."),
        ("Morelos", "Mor."), ("Nayarit", "Nay."), ("Nuevo León", "N.L."), ("Oaxaca", "Oax."), ("Puebla", "Pue."),
        ("Querétaro", "Qro."), ("Quintana Roo", "Q.R."), ("San Luis Potosí", "S.L.P."), ("Sinaloa", "Sin."),
        ("Sonora", "Son."), ("Tabasco", "Tab."), ("Tamaulipas", "Tamps."), ("Tlaxcala", "Tlax."), ("Veracruz", "Ver."),
        ("Yucatán", "Yuc."), ("Zacatecas", "Zac."),
    ])

    static let estadosUnidos = lista(desde: 101, [
        ("Alabama", "AL"), ("Alaska", "AK"), ("Arizona", "AZ"), ("Arkansas", "AR"), ("California", "CA"),
        ("Colorado", "CO"), ("Connecticut", "CT"), ("Delaware", "DE"), ("District of Columbia", "DC"), ("Florida", "FL"),
        ("Georgia", "GA"), ("Hawaii", "HI"), ("Idaho", "ID"), ("Illinois", "IL"), ("Indiana", "IN"), ("Iowa", "IA"),
        ("Kansas", "KS"), ("Kentucky", "KY"), ("Louisiana", "LA"), ("Maine", "ME"), ("Maryland", "MD"),
        ("Massachusetts", "MA"), ("Michigan", "MI"), ("Minnesota", "MN"), ("Mississippi", "MS"), ("Missouri", "MO"),
        ("Montana", "MT"), ("Nebraska", "NE"), ("Nevada", "NV"), ("New Hampshire", "NH"), ("New Jersey", "NJ"),
        ("New Mexico", "NM"), ("New York", "NY"), ("North Carolina", "NC"), ("North Dakota", "ND"), ("Ohio", "OH"),
        ("Oklahoma", "OK"), ("Oregon", "OR"), ("Pennsylvania", "PA"), ("Puerto Rico", "PR"), ("Rhode Island", "RI"),
        ("South Carolina", "SC"), ("South Dakota", "SD"), ("Tennessee", "TN"), ("Texas", "TX"), ("Utah", "UT"),
        ("Vermont", "VT"), ("Virginia", "VA"), ("Washington", "WA"), ("West Virginia", "WV"), ("Wisconsin", "WI"),
        ("Wyoming", "WY"),
    ])

    static func estados(de pais: PaisDireccion) -> [EstadoCatalogo] { pais == .mexico ? mexico : estadosUnidos }

    /// Busca el estado que devuelve el geocodificador: "Pue.", "CDMX", "Puebla", "TX"…
    static func id(paraNombre texto: String?, en pais: PaisDireccion) -> Int? {
        let buscado = normalizar(texto ?? "")
        guard !buscado.isEmpty else { return nil }
        let alias = ["mexicocity": "ciudaddemexico", "stateofmexico": "estadodemexico", "mexico": "estadodemexico", "qroo": "quintanaroo"]
        let b = pais == .mexico ? alias[buscado] ?? buscado : buscado
        return estados(de: pais).first { normalizar($0.nombre) == b || normalizar($0.abreviatura) == b }?.id
    }

    /// Sólo letras, sin acentos ni mayúsculas: "Q. Roo" → "qroo".
    private static func normalizar(_ texto: String) -> String {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).filter(\.isLetter).lowercased()
    }

    private static func lista(desde primero: Int, _ datos: [(String, String)]) -> [EstadoCatalogo] {
        datos.enumerated().map { EstadoCatalogo(id: primero + $0.offset, nombre: $0.element.0, abreviatura: $0.element.1) }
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
        if d.paisCatalogo == .mexico, d.colonia.trimmed.isEmpty { faltan.append(String(localized: "colonia")) }
        if d.municipio.trimmed.isEmpty { faltan.append(d.paisCatalogo == .mexico ? String(localized: "municipio") : String(localized: "ciudad")) }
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
        let pais: PaisDireccion? = switch p.isoCountryCode {
        case "MX": .mexico
        case "US": .estadosUnidos
        default: nil
        }
        if let pais {
            d.paisCatalogo = pais
            if let id = CatalogoEstados.id(paraNombre: p.administrativeArea, en: pais) { d.estadoId = id }
        }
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
