//
//  UbicacionService.swift
//  DronePolice
//
//  Ubicación del teléfono. Reemplaza a LocationService (que pedía permiso "Siempre" sin el texto
//  NSLocationAlwaysAndWhenInUseUsageDescription, así que iOS ignoraba la petición y nunca había ubicación).
//  Se pide permiso "Al usar la app", que es lo único que necesitan las alertas.
//

import CoreLocation
import Observation

enum UbicacionError: LocalizedError {
    case sinPermiso
    case sinSenal

    var errorDescription: String? {
        switch self {
        case .sinPermiso:
            return String(localized: "Activa la ubicación de Ciudadano Vigilante en Ajustes. Sin ella no podemos decirle a tu red dónde estás.")
        case .sinSenal:
            return String(localized: "No pudimos obtener tu ubicación. Revisa que tengas señal o sal a un lugar abierto e intenta de nuevo.")
        }
    }
}

@MainActor
@Observable
final class UbicacionService: NSObject, CLLocationManagerDelegate {
    static let shared = UbicacionService()

    /// Último permiso conocido; la vista lo observa para mostrar el aviso de "ubicación desactivada".
    private(set) var permiso: CLAuthorizationStatus
    /// Última ubicación recibida.
    private(set) var ultima: CLLocation?

    var permisoNegado: Bool { permiso == .denied || permiso == .restricted }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var esperandoPermiso: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var esperandoUbicacion: [CheckedContinuation<CLLocation?, Never>] = []

    override private init() {
        permiso = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 25
    }

    /// Al abrir la app: pide el permiso si nunca se ha pedido y, si ya lo hay, empieza a recibir ubicación.
    func iniciar() {
        switch permiso {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.startUpdatingLocation()
        default: break
        }
    }

    /// Ubicación para mandar una alerta. Pide permiso si hace falta y espera hasta `espera` segundos
    /// a tener una lectura reciente; si no llega, usa la última conocida de los últimos 10 minutos.
    func obtener(espera: Double = 10) async throws -> CLLocationCoordinate2D {
        if permiso == .notDetermined {
            manager.requestWhenInUseAuthorization()
            // Si el diálogo no aparece o nadie contesta, no se espera para siempre.
            await withTaskGroup(of: Void.self) { grupo in
                grupo.addTask { @MainActor in await withCheckedContinuation { self.esperandoPermiso.append($0) } }
                grupo.addTask { try? await Task.sleep(for: .seconds(espera * 3)) }
                await grupo.next()
                grupo.cancelAll()
                self.liberarEsperaPermiso()
            }
        }
        guard !permisoNegado else { throw UbicacionError.sinPermiso }

        if let ultima, -ultima.timestamp.timeIntervalSinceNow < 60, ultima.horizontalAccuracy <= 200 {
            return ultima.coordinate
        }
        manager.startUpdatingLocation()
        manager.requestLocation()
        let nueva: CLLocation? = await withTaskGroup(of: CLLocation?.self) { grupo in
            grupo.addTask { @MainActor in await withCheckedContinuation { self.esperandoUbicacion.append($0) } }
            grupo.addTask {
                try? await Task.sleep(for: .seconds(espera))
                return nil
            }
            let primero = await grupo.next() ?? nil
            grupo.cancelAll()
            // Si ganó el tiempo de espera, se libera a quien sigue esperando una lectura.
            self.entregar(nil)
            return primero
        }
        if let nueva { return nueva.coordinate }
        if let ultima, -ultima.timestamp.timeIntervalSinceNow < 600 { return ultima.coordinate }
        throw UbicacionError.sinSenal
    }

    private func liberarEsperaPermiso() {
        let pendientes = esperandoPermiso
        esperandoPermiso.removeAll()
        pendientes.forEach { $0.resume() }
    }

    private func entregar(_ ubicacion: CLLocation?) {
        let pendientes = esperandoUbicacion
        esperandoUbicacion.removeAll()
        pendientes.forEach { $0.resume(returning: ubicacion) }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let estado = manager.authorizationStatus
        Task { @MainActor in
            self.permiso = estado
            if estado != .notDetermined { self.liberarEsperaPermiso() }
            if estado == .authorizedWhenInUse || estado == .authorizedAlways { self.manager.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let ubicacion = locations.last else { return }
        Task { @MainActor in
            self.ultima = ubicacion
            self.entregar(ubicacion)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // kCLErrorLocationUnknown es temporal: iOS sigue intentando y avisará con didUpdateLocations.
        if (error as? CLError)?.code == .locationUnknown { return }
        Task { @MainActor in self.entregar(nil) }
    }
}
