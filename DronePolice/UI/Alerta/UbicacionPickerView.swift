//
//  UbicacionPickerView.swift
//  DronePolice
//
//  Mapa de Google con un pin fijo al centro: se mueve el mapa y se confirma el punto.
//

import SwiftUI
import GoogleMaps
import CoreLocation

struct UbicacionPickerView: View {
    let inicial: CLLocationCoordinate2D?
    var titulo: LocalizedStringKey = "¿Dónde lo viste?"
    var ayuda: LocalizedStringKey = "Mueve el mapa hasta que el pin quede donde viste al sospechoso."
    let onConfirmar: (CLLocationCoordinate2D) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var centro: CLLocationCoordinate2D?

    var body: some View {
        NavigationStack {
            ZStack {
                // Mapa y pin comparten el mismo marco para que el pin marque el centro real.
                GoogleMapPicker(inicial: inicial ?? Self.ubicacionActual, centro: $centro)
                // La punta del pin queda en el centro exacto del mapa.
                Image(systemName: "mappin")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.alerta)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                    .offset(y: -20)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Text(ayuda)
                        .font(.brand(14)).foregroundStyle(Color.tinta2).multilineTextAlignment(.center)
                    Button("Usar este lugar") {
                        if let centro { onConfirmar(centro) }
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(centro == nil)
                }
                .padding(16)
                .background(.regularMaterial)
            }
            .navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
    }

    private static var ubicacionActual: CLLocationCoordinate2D? {
        let loc = DeviceInfo.coordinate
        return loc.latitude == 0 && loc.longitude == 0 ? nil : loc
    }
}

private struct GoogleMapPicker: UIViewRepresentable {
    let inicial: CLLocationCoordinate2D?
    @Binding var centro: CLLocationCoordinate2D?

    func makeUIView(context: Context) -> GMSMapView {
        // Sin ubicación se muestra todo el país del teléfono.
        let camera = inicial.map { GMSCameraPosition(target: $0, zoom: 17) }
            ?? (PaisDireccion.local == .mexico ? GMSCameraPosition(latitude: 23.6, longitude: -102.5, zoom: 4)
                                               : GMSCameraPosition(latitude: 39.5, longitude: -98.4, zoom: 3))
        let options = GMSMapViewOptions()
        options.camera = camera
        let map = GMSMapView(options: options)
        map.isMyLocationEnabled = true
        map.settings.myLocationButton = true
        map.delegate = context.coordinator
        DispatchQueue.main.async { centro = camera.target }
        return map
    }

    func updateUIView(_ uiView: GMSMapView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, GMSMapViewDelegate {
        let parent: GoogleMapPicker
        init(_ parent: GoogleMapPicker) { self.parent = parent }

        func mapView(_ mapView: GMSMapView, idleAt position: GMSCameraPosition) {
            parent.centro = position.target
        }
    }
}
