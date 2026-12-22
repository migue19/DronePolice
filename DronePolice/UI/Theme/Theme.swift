//
//  Theme.swift
//  DronePolice
//
//  Sistema de diseño de Ciudadano Vigilante (ver marca/ciudadano-vigilante/README.md).
//

import SwiftUI

// MARK: - Color

extension Color {
    /// Color principal de la marca.
    static let marino = Color(red: 28 / 255, green: 43 / 255, blue: 74 / 255)      // #1C2B4A
    /// Secundario; final del degradado.
    static let acero = Color(red: 79 / 255, green: 109 / 255, blue: 150 / 255)     // #4F6D96
    /// Fondo claro de pantallas de formulario.
    static let niebla = Color(red: 232 / 255, green: 236 / 255, blue: 242 / 255)   // #E8ECF2
    /// Sólo para el botón de pánico y las alertas.
    static let alerta = Color(red: 215 / 255, green: 50 / 255, blue: 42 / 255)     // #D7322A
    /// Texto secundario sobre fondos claros.
    static let tinta2 = Color(red: 91 / 255, green: 101 / 255, blue: 120 / 255)    // #5B6578
}

// MARK: - Tipografía

extension Font {
    /// Public Sans (variable). Si no cargara, cae a la fuente del sistema con el mismo peso.
    static func brand(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Public Sans", size: size, relativeTo: style).weight(weight)
    }
}

// MARK: - Fondos

/// El mismo degradado que el splash: marino hasta el 60 % y luego acero.
struct BrandBackground: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .marino, location: 0.6), .init(color: .acero, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

// MARK: - Botones

/// Acción principal. `onDark` invierte colores para usarse sobre el degradado.
struct PrimaryButtonStyle: ButtonStyle {
    var onDark = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.brand(17, .semibold))
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(onDark ? Color.marino : .white)
            .background(onDark ? Color.white : .marino, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
    }
}

/// Acción secundaria con contorno (p. ej. iniciar sesión con Google).
struct OutlineButtonStyle: ButtonStyle {
    var onDark = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.brand(16, .medium))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(onDark ? .white : Color.marino)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(onDark ? Color.white.opacity(configuration.isPressed ? 0.16 : 0.08) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(onDark ? Color.white.opacity(0.35) : Color.marino.opacity(0.25), lineWidth: 1)
            )
    }
}

// MARK: - Campos de texto

/// Campo con icono. `onDark` para el login (fondo translúcido); claro para formularios.
struct BrandField: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Binding var text: String
    var isSecure = false
    var onDark = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType?
    var capitalization: TextInputAutocapitalization = .sentences

    @State private var reveal = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 22)
                .foregroundStyle(onDark ? Color.white.opacity(0.75) : Color.acero)
            Group {
                if isSecure && !reveal {
                    SecureField("", text: $text, prompt: prompt)
                } else {
                    TextField("", text: $text, prompt: prompt)
                }
            }
            .font(.brand(16))
            .foregroundStyle(onDark ? .white : Color.marino)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled(isSecure || keyboard == .emailAddress)
            if isSecure {
                Button { reveal.toggle() } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .foregroundStyle(onDark ? Color.white.opacity(0.75) : Color.tinta2)
                }
                .accessibilityLabel(reveal ? "Ocultar contraseña" : "Mostrar contraseña")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(onDark ? Color.white.opacity(0.1) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(onDark ? Color.white.opacity(0.22) : Color.marino.opacity(0.12), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var prompt: Text {
        Text(title).foregroundStyle(onDark ? Color.white.opacity(0.6) : Color.tinta2.opacity(0.8))
    }
}

// MARK: - Avisos

/// Mensaje de error o confirmación que aparece arriba de la pantalla.
struct Banner: Equatable {
    enum Kind { case error, exito }
    let kind: Kind
    let text: String
}

struct BannerView: View {
    let banner: Banner

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: banner.kind == .error ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(banner.text).font(.brand(15, .medium)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(banner.kind == .error ? Color.alerta : Color(red: 30 / 255, green: 122 / 255, blue: 76 / 255),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .padding(.horizontal, 16)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityAddTraits(.isStaticText)
    }
}

extension View {
    /// Muestra un `Banner` arriba y lo oculta solo a los 4 segundos.
    func banner(_ banner: Binding<Banner?>) -> some View {
        overlay(alignment: .top) {
            if let value = banner.wrappedValue {
                BannerView(banner: value)
                    .padding(.top, 8)
                    .task(id: value) {
                        try? await Task.sleep(for: .seconds(4))
                        withAnimation { banner.wrappedValue = nil }
                    }
                    .onTapGesture { withAnimation { banner.wrappedValue = nil } }
            }
        }
        .animation(.spring(duration: 0.35), value: banner.wrappedValue)
    }

    /// Aviso cuando falta el permiso de ubicación, con botón para abrir Ajustes de la app.
    func avisoUbicacion(_ mostrar: Binding<Bool>) -> some View {
        alert("Activa tu ubicación", isPresented: mostrar) {
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Ahora no", role: .cancel) {}
        } message: {
            Text("Ciudadano Vigilante necesita tu ubicación para avisarle a tu red dónde estás. En Ajustes, elige Ubicación › Al usar la app.")
        }
    }

    /// Capa de "cargando" que bloquea la pantalla.
    func loading(_ isLoading: Bool) -> some View {
        overlay {
            if isLoading {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    ProgressView().controlSize(.large).tint(.white)
                        .padding(24)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
    }
}
