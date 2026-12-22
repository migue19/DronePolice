//
//  DeviceInfo.swift
//  DronePolice
//

import UIKit
import CoreLocation

enum DeviceInfo {
    /// Identificador estable del teléfono para el backend (el campo se llama `imei`).
    /// Antes se generaba uno nuevo en cada inicio de sesión.
    static var id: String {
        if let saved = SettingsDAO().getDateForDescription(description: "imei"), !saved.isEmpty { return saved }
        return UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
    }

    /// Idioma en el que iOS está mostrando la app: "es" o "en".
    static var idioma: String { Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true ? "en" : "es" }

    /// Última ubicación conocida; (0, 0) si todavía no hay. Para las alertas se usa
    /// `UbicacionService.shared.obtener()`, que espera una lectura reciente.
    @MainActor
    static var coordinate: CLLocationCoordinate2D {
        UbicacionService.shared.ultima?.coordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
    }

    /// La vista que está al frente, para presentar el inicio de sesión de Google o Facebook.
    @MainActor
    static var topViewController: UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
