//
//  MapaAlertaView.swift
//  DronePolice
//
//  Se abre al tocar la notificación de una alerta: dónde fue, quién la mandó y la foto del sospechoso.
//

import SwiftUI
import GoogleMaps

struct MapaAlertaView: View {
    let alerta: AlertaRecibida
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var fotoAmpliada = false

    private var color: Color { alerta.tipo == .panico ? .alerta : .marino }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if let punto = alerta.coordenada {
                    MapaConMarcador(punto: punto, titulo: alerta.titulo).ignoresSafeArea(edges: .bottom)
                } else {
                    Color.niebla.ignoresSafeArea()
                    Text("La alerta no trae ubicación.").font(.brand(16)).foregroundStyle(Color.tinta2)
                }
                tarjeta
            }
            .navigationTitle(alerta.titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(color, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }.tint(.white)
                }
            }
            .fullScreenCover(isPresented: $fotoAmpliada) { fotoCompleta }
        }
    }

    private var tarjeta: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: alerta.tipo == .panico ? "light.beacon.max.fill" : "eye.trianglebadge.exclamationmark.fill")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(color, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(alerta.nombre.isEmpty ? String(localized: "Alguien de tu red") : alerta.nombre)
                        .font(.brand(18, .bold)).foregroundStyle(Color.marino)
                    Text(alerta.tipo == .panico ? "Necesita ayuda" : "Reportó a un sospechoso")
                        .font(.brand(15)).foregroundStyle(Color.tinta2)
                }
                Spacer(minLength: 0)
                if let url = alerta.imagen {
                    Button { fotoAmpliada = true } label: {
                        AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.niebla }
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .accessibilityLabel("Ver foto del sospechoso")
                }
            }
            if alerta.tipo == .sospechoso, !alerta.comentario.isEmpty {
                Text("«\(alerta.comentario)»").font(.brand(16)).foregroundStyle(Color.marino)
            }
            HStack(spacing: 10) {
                if let punto = alerta.coordenada {
                    Button {
                        if let url = URL(string: "https://maps.apple.com/?daddr=\(punto.latitude),\(punto.longitude)&dirflg=d") {
                            openURL(url)
                        }
                    } label: { Label("Cómo llegar", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                Button {
                    if let url = URL(string: "tel://911") { openURL(url) }
                } label: { Label("Llamar al 911", systemImage: "phone.fill") }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private var fotoCompleta: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let url = alerta.imagen {
                AsyncImage(url: url) { img in img.resizable().scaledToFit() } placeholder: { ProgressView().tint(.white) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { fotoAmpliada = false } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 32)).symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            .padding(20)
            .accessibilityLabel("Cerrar foto")
        }
    }
}

private struct MapaConMarcador: UIViewRepresentable {
    let punto: CLLocationCoordinate2D
    let titulo: String

    func makeUIView(context: Context) -> GMSMapView {
        let options = GMSMapViewOptions()
        options.camera = GMSCameraPosition(target: punto, zoom: 16)
        let map = GMSMapView(options: options)
        map.isMyLocationEnabled = true
        // Deja libre la parte de abajo, donde va la tarjeta.
        map.padding = UIEdgeInsets(top: 0, left: 0, bottom: 220, right: 0)
        let marker = GMSMarker(position: punto)
        marker.title = titulo
        marker.map = map
        map.selectedMarker = marker
        return map
    }

    func updateUIView(_ uiView: GMSMapView, context: Context) {}
}
