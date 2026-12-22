//
//  RedService.swift
//  DronePolice
//
//  Red de familiares y vecinos: código QR propio, lista, agregar y quitar.
//

import Foundation

enum TipoMiembro: Int, CaseIterable, Identifiable {
    case familiar = 1
    case vecino = 2

    var id: Int { rawValue }
    var plural: String { self == .familiar ? String(localized: "Familiares") : String(localized: "Vecinos") }
    var singular: String { self == .familiar ? String(localized: "familiar") : String(localized: "vecino") }
    var path: String { self == .familiar ? Path.MIEMBROSFAMILIARES : Path.MIEMBROSVECINOS }
}

struct MiembroRed: Decodable, Identifiable, Hashable {
    let id: Int
    let nombre: String
}

private struct MiembrosEnvelope: Decodable { let miembros: [MiembroRed]? }
private struct CodigoEnvelope: Decodable { let qr: String? }
private struct Vacio: Decodable {}

enum RedError: LocalizedError {
    case codigoInvalido
    var errorDescription: String? { String(localized: "Ese no es un código de Ciudadano Vigilante. Debe empezar con DP-.") }
}

@MainActor
final class RedService {
    static let shared = RedService()
    private let api = APIClient.shared

    private var base: [String: Any] {
        let loc = DeviceInfo.coordinate
        return ["imei": DeviceInfo.id, "fecha": APIClient.fecha, "latitud": loc.latitude, "longitud": loc.longitude]
    }

    /// Código que otros escanean para agregarte. Este servicio responde `estatus` 0 cuando sale bien.
    func miCodigo() async throws -> String {
        let r: CodigoEnvelope = try await api.post(Path.GENERARCODIGO, base, exito: 0)
        guard let qr = r.qr, !qr.isEmpty else { throw APIError.respuestaInvalida }
        return qr
    }

    func miembros(_ tipo: TipoMiembro) async throws -> [MiembroRed] {
        let r: MiembrosEnvelope = try await api.post(tipo.path, base)
        return r.miembros ?? []
    }

    func agregar(codigo rawCodigo: String, como tipo: TipoMiembro) async throws {
        guard let codigo = Self.normalizar(rawCodigo) else { throw RedError.codigoInvalido }
        var body = base
        body["qr"] = codigo
        body["tipo"] = tipo.rawValue
        let _: Vacio = try await api.post(Path.AGREGARMIEMBRO, body)
    }

    func eliminar(_ miembro: MiembroRed) async throws {
        var body = base
        body["id"] = miembro.id
        let _: Vacio = try await api.post(Path.ELIMINARMIEMBRO, body)
    }

    /// Acepta el código escrito a mano con espacios o en mayúsculas/minúsculas: "dp-ABC…" → "DP-abc…".
    static func normalizar(_ texto: String) -> String? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "")
        guard t.lowercased().hasPrefix("dp-"), t.count > 3 else { return nil }
        return "DP-" + t.dropFirst(3).lowercased()
    }
}
