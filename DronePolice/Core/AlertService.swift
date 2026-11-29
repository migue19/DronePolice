//
//  AlertService.swift
//  DronePolice
//
//  Botón de pánico y reporte de sospechoso. Mismos campos que `RestService`.
//

import UIKit
import CoreLocation

struct AlertaResponse: Decodable {
    let estatus: Int?
    /// Cuántas personas de la red recibieron el aviso.
    let notificados: Int?
}

enum AlertError: LocalizedError {
    case sinUbicacion
    case sinFoto
    case sinComentario

    var errorDescription: String? {
        switch self {
        case .sinUbicacion: return "Todavía no tenemos tu ubicación. Revisa que la app tenga permiso de ubicación e intenta de nuevo."
        case .sinFoto: return "Toma una foto del sospechoso."
        case .sinComentario: return "Describe brevemente lo que viste."
        }
    }
}

@MainActor
final class AlertService {
    static let shared = AlertService()
    private let api = APIClient.shared

    /// Ubicación actual o error si todavía no hay.
    func ubicacionActual() throws -> CLLocationCoordinate2D {
        let loc = DeviceInfo.coordinate
        guard loc.latitude != 0, loc.longitude != 0 else { throw AlertError.sinUbicacion }
        return loc
    }

    @discardableResult
    func panico() async throws -> AlertaResponse {
        let loc = try ubicacionActual()
        return try await api.post(Path.BOTONPANICO, [
            "imei": DeviceInfo.id, "fecha": APIClient.fecha, "latitud": loc.latitude, "longitud": loc.longitude,
        ])
    }

    /// `lugar` es donde se vio al sospechoso; si no se elige, se usa la ubicación actual.
    @discardableResult
    func sospechoso(foto: UIImage?, comentario rawComentario: String, lugar: CLLocationCoordinate2D?) async throws -> AlertaResponse {
        let comentario = rawComentario.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let foto else { throw AlertError.sinFoto }
        guard !comentario.isEmpty else { throw AlertError.sinComentario }
        let loc = try ubicacionActual()
        let alerta = lugar ?? loc
        // JPEG reducido: el backend lo guarda como .jpg y rechaza más de 10 MB.
        guard let jpeg = Self.reducir(foto, lado: 1280).jpegData(compressionQuality: 0.7) else { throw AlertError.sinFoto }
        return try await api.post(Path.ALERTASOSPECHOSO, [
            "comentarios": comentario, "fotografia": jpeg.base64EncodedString(),
            "imei": DeviceInfo.id, "fecha": APIClient.fecha,
            "latitud": loc.latitude, "longitud": loc.longitude,
            "latitudAlerta": alerta.latitude, "longitudAlerta": alerta.longitude,
        ])
    }

    static func reducir(_ image: UIImage, lado maximo: CGFloat) -> UIImage {
        let escala = min(1, maximo / max(image.size.width, image.size.height))
        guard escala < 1 else { return image }
        let size = CGSize(width: image.size.width * escala, height: image.size.height * escala)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
