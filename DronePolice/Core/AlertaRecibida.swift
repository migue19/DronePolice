//
//  AlertaRecibida.swift
//  DronePolice
//
//  Alerta que llega por notificación (ver `notifyNetwork` en backend/src/app.js) y quién la abre.
//

import Foundation
import CoreLocation
import Observation

struct AlertaRecibida: Identifiable, Equatable {
    enum Tipo { case panico, sospechoso }

    let id: String
    let tipo: Tipo
    let nombre: String
    let titulo: String
    let descripcion: String
    let comentario: String
    let imagen: URL?
    let coordenada: CLLocationCoordinate2D?

    /// FCM manda todos los campos de `data` como texto en el primer nivel de `userInfo`.
    init?(userInfo: [AnyHashable: Any]) {
        func s(_ k: String) -> String { (userInfo[k] as? String) ?? "" }
        guard !s("tipo").isEmpty || !s("alertaId").isEmpty else { return nil }
        id = s("alertaId").isEmpty ? UUID().uuidString : s("alertaId")
        tipo = s("tipo") == "2" ? .sospechoso : .panico
        nombre = s("nombre")
        titulo = s("titulo").isEmpty ? (tipo == .sospechoso ? String(localized: "Alerta de sospechoso") : String(localized: "¡Botón de pánico!")) : s("titulo")
        descripcion = s("descripcion")
        comentario = s("comentario")
        imagen = URL(string: s("imagen")).flatMap { $0.scheme == "https" ? $0 : nil }
        if let lat = Double(s("latitud")), let lng = Double(s("longitud")), lat != 0 || lng != 0 {
            coordenada = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        } else {
            coordenada = nil
        }
    }

    static func == (a: AlertaRecibida, b: AlertaRecibida) -> Bool { a.id == b.id }
}

/// Alerta que se debe mostrar en pantalla. `AppDelegate` la llena al tocar la notificación.
@MainActor
@Observable
final class AlertaRouter {
    static let shared = AlertaRouter()
    var abierta: AlertaRecibida?
}
