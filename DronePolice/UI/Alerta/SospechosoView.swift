//
//  SospechosoView.swift
//  DronePolice
//

import SwiftUI
import CoreLocation

@MainActor
@Observable
final class SospechosoViewModel {
    var foto: UIImage?
    var comentario = ""
    /// Dónde se vio al sospechoso; `nil` = la ubicación actual.
    var lugar: CLLocationCoordinate2D?
    var enviando = false
    var banner: Banner?
    var pedirAjustes = false

    func enviar() async {
        guard !enviando else { return }
        enviando = true
        defer { enviando = false }
        do {
            try await AlertService.shared.sospechoso(foto: foto, comentario: comentario, lugar: lugar)
            foto = nil
            comentario = ""
            lugar = nil
            banner = Banner(kind: .exito, text: String(localized: "Reporte enviado a tu red."))
        } catch UbicacionError.sinPermiso {
            pedirAjustes = true
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

struct SospechosoView: View {
    @State private var model = SospechosoViewModel()
    @State private var mostrarCamara = false
    @State private var mostrarMapa = false
    @FocusState private var escribiendo: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Reporta a una persona o vehículo sospechoso. Tu red recibirá la foto, tu comentario y el lugar.")
                    .font(.brand(15))
                    .foregroundStyle(Color.tinta2)

                seccion("Foto") { fotoCard }

                seccion("¿Qué viste?") {
                    TextField("", text: $model.comentario,
                              prompt: Text("Ej. auto gris sin placas dando vueltas en la cuadra").foregroundStyle(Color.tinta2.opacity(0.8)),
                              axis: .vertical)
                        .lineLimit(3...6)
                        .font(.brand(16))
                        .foregroundStyle(Color.marino)
                        .focused($escribiendo)
                        .padding(14)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.marino.opacity(0.12)))
                }

                seccion("¿Dónde?") { lugarCard }

                Button("Enviar reporte") {
                    escribiendo = false
                    Task { await model.enviar() }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        // El comentario es de varias líneas: Return agrega renglón, así que se cierra con "Listo".
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { escribiendo = false }.font(.brand(16, .semibold))
            }
        }
        .background(Color.niebla)
        .banner($model.banner)
        .loading(model.enviando)
        .avisoUbicacion($model.pedirAjustes)
        .fullScreenCover(isPresented: $mostrarCamara) {
            CameraPicker(image: $model.foto).ignoresSafeArea()
        }
        .sheet(isPresented: $mostrarMapa) {
            UbicacionPickerView(inicial: model.lugar) { model.lugar = $0 }
        }
    }

    private var fotoCard: some View {
        Button {
            escribiendo = false
            if CameraPicker.disponible { mostrarCamara = true }
            else { model.banner = Banner(kind: .error, text: String(localized: "Este dispositivo no tiene cámara.")) }
        } label: {
            ZStack {
                if let foto = model.foto {
                    Image(uiImage: foto).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 220).clipped()
                        .overlay(alignment: .bottomTrailing) {
                            Label("Tomar otra", systemImage: "camera.rotate")
                                .font(.brand(14, .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(.black.opacity(0.55), in: Capsule())
                                .padding(10)
                        }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "camera.fill").font(.system(size: 34)).foregroundStyle(Color.acero)
                        Text("Toca para tomar la foto").font(.brand(16, .medium)).foregroundStyle(Color.marino)
                    }
                    .frame(maxWidth: .infinity).frame(height: 180)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.marino.opacity(model.foto == nil ? 0.25 : 0.12), style: StrokeStyle(lineWidth: 1, dash: model.foto == nil ? [6] : [])))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.foto == nil ? "Tomar foto del sospechoso" : "Tomar otra foto")
    }

    private var lugarCard: some View {
        HStack(spacing: 12) {
            Image(systemName: model.lugar == nil ? "location.fill" : "mappin.and.ellipse")
                .font(.system(size: 18)).foregroundStyle(Color.acero).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.lugar == nil ? "Tu ubicación actual" : "Lugar elegido en el mapa")
                    .font(.brand(16, .medium)).foregroundStyle(Color.marino)
                Text(model.lugar == nil ? "Si lo viste en otro lado, elígelo en el mapa." : "Toca Cambiar para moverlo.")
                    .font(.brand(13)).foregroundStyle(Color.tinta2)
            }
            Spacer()
            Button(model.lugar == nil ? "Elegir" : "Cambiar") { escribiendo = false; mostrarMapa = true }
                .font(.brand(15, .semibold))
        }
        .padding(14)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.marino.opacity(0.12)))
    }

    @ViewBuilder
    private func seccion(_ titulo: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titulo).textCase(.uppercase).font(.brand(13, .semibold)).tracking(0.6).foregroundStyle(Color.tinta2)
            content()
        }
    }
}

#Preview { SospechosoView() }
