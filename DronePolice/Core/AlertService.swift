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
    /// Cuántas personas hay en la red (para distinguir "sin red" de "no se pudo avisar").
    let red: Int?
}

enum AlertError: LocalizedError {
    case sinFoto
    case sinComentario

    var errorDescription: String? {
        switch self {
        case .sinFoto: return String(localized: "Toma una foto del sospechoso.")
        case .sinComentario: return String(localized: "Describe brevemente lo que viste.")
        }
    }
}

@MainActor
final class AlertService {
    static let shared = AlertService()
    private let api = APIClient.shared


    /// El pánico nunca se bloquea por la ubicación: si no llega en `espera` segundos (o no hay permiso),
    /// la alerta sale igual sin coordenadas. Es mejor avisar sin mapa que no avisar.
    func panico(espera: Double = 6) async throws -> (respuesta: AlertaResponse, conUbicacion: Bool, sinPermiso: Bool) {
        var loc: CLLocationCoordinate2D?
        var sinPermiso = false
        do {
            loc = try await UbicacionService.shared.obtener(espera: espera)
        } catch UbicacionError.sinPermiso {
            sinPermiso = true
        } catch {
            print("Pánico sin ubicación: ", error.localizedDescription)
        }
        let respuesta: AlertaResponse = try await api.post(Path.BOTONPANICO, [
            "imei": DeviceInfo.id, "fecha": APIClient.fecha,
            "latitud": loc?.latitude ?? 0, "longitud": loc?.longitude ?? 0,
        ])
        return (respuesta, loc != nil, sinPermiso)
    }

    /// `lugar` es donde se vio al sospechoso; si no se elige, se usa la ubicación actual.
    @discardableResult
    func sospechoso(foto: UIImage?, comentario rawComentario: String, lugar: CLLocationCoordinate2D?) async throws -> AlertaResponse {
        let comentario = rawComentario.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let foto else { throw AlertError.sinFoto }
        guard !comentario.isEmpty else { throw AlertError.sinComentario }
        let loc = try await UbicacionService.shared.obtener()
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
