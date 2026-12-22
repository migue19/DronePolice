//
//  PanicoView.swift
//  DronePolice
//

import SwiftUI

@MainActor
@Observable
final class PanicoViewModel {
    var enviando = false
    var banner: Banner?
    var pedirAjustes = false

    func enviar() async {
        guard !enviando else { return }
        enviando = true
        defer { enviando = false }
        do {
            let (respuesta, conUbicacion, sinPermiso) = try await AlertService.shared.panico()
            let notificados = respuesta.notificados ?? 0
            var texto: String
            switch (notificados, respuesta.red ?? 0) {
            case (0, 0): texto = String(localized: "Alerta registrada, pero todavía no tienes a nadie en tu red: agrega familiares y vecinos en Mi red.")
            case (0, _): texto = String(localized: "Alerta registrada, pero no pudimos avisarle a tu red por notificación. Llámales si puedes.")
            case (1, _): texto = String(localized: "Alerta enviada a 1 persona de tu red.")
            case let (n, _): texto = String(localized: "Alerta enviada a \(n) personas de tu red.")
            }
            if !conUbicacion { texto += " " + String(localized: "Salió sin tu ubicación.") }
            banner = Banner(kind: notificados > 0 ? .exito : .error, text: texto)
            UINotificationFeedbackGenerator().notificationOccurred(notificados > 0 ? .success : .warning)
            if sinPermiso { pedirAjustes = true }
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// Botón rojo que se mantiene presionado un segundo para evitar envíos accidentales.
struct PanicoView: View {
    @State private var model = PanicoViewModel()
    @State private var presionando = false
    private let duracion = 1.0

    var body: some View {
        ZStack {
            BrandBackground()
            VStack(spacing: 28) {
                Spacer()
                Text("Mantén presionado el botón para avisar a tu red que necesitas ayuda.")
                    .font(.brand(17, .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                boton

                if UbicacionService.shared.permisoNegado {
                    Button { model.pedirAjustes = true } label: {
                        Label("Tu ubicación está desactivada · Activar", systemImage: "location.slash.fill")
                            .font(.brand(14, .semibold))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Color.alerta.opacity(0.9), in: Capsule())
                    }
                    .foregroundStyle(.white)
                } else {
                    Label("Se enviará tu ubicación actual", systemImage: "location.fill")
                        .font(.brand(14))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Spacer()
            }
        }
        .banner($model.banner)
        .loading(model.enviando)
        .avisoUbicacion($model.pedirAjustes)
    }

    private var boton: some View {
        ZStack {
            Circle().fill(Color.alerta.opacity(0.18)).frame(width: 260, height: 260)
                .scaleEffect(presionando ? 1.08 : 1)
            Circle()
                .trim(from: 0, to: presionando ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 236, height: 236)
            Circle().fill(Color.alerta).frame(width: 210, height: 210)
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
            VStack(spacing: 6) {
                Image(systemName: "light.beacon.max.fill").font(.system(size: 44, weight: .semibold))
                Text("PÁNICO").font(.brand(26, .heavy)).tracking(1.5)
            }
            .foregroundStyle(.white)
        }
        .scaleEffect(presionando ? 0.97 : 1)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: duracion, maximumDistance: 40) {
            presionando = false
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            Task { await model.enviar() }
        } onPressingChanged: { activo in
            withAnimation(activo ? .linear(duration: duracion) : .easeOut(duration: 0.2)) { presionando = activo }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Botón de pánico")
        .accessibilityHint("Envía una alerta con tu ubicación a tu red")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Task { await model.enviar() } }
    }
}

#Preview { PanicoView() }
