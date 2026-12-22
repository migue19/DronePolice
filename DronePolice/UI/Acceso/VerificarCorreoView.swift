//
//  VerificarCorreoView.swift
//  DronePolice
//
//  Después de crear la cuenta (o al intentar entrar sin haber confirmado), se escribe el código de 6 dígitos
//  que llegó al correo. Al confirmarlo el backend devuelve la sesión y la app entra sola.
//

import SwiftUI

@MainActor
@Observable
final class VerificarCorreoViewModel {
    let email: String
    var codigo = ""
    var cargando = false
    var banner: Banner?
    /// Segundos para poder pedir otro código (el backend no reenvía antes de un minuto).
    var espera = 60

    init(email: String) { self.email = email }

    func confirmar() async {
        guard !cargando, codigo.count == 6 else { return }
        cargando = true
        defer { cargando = false }
        do {
            try await AuthService.shared.verificar(email: email, codigo: codigo)
            // Al guardarse la sesión, la raíz de la app cambia sola a la pantalla principal.
        } catch {
            codigo = ""
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }

    func reenviar() async {
        guard espera == 0, !cargando else { return }
        cargando = true
        defer { cargando = false }
        do {
            try await AuthService.shared.reenviarCodigo(email: email)
            espera = 60
            banner = Banner(kind: .exito, text: String(localized: "Te enviamos un código nuevo."))
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

struct VerificarCorreoView: View {
    @State private var model: VerificarCorreoViewModel
    @FocusState private var enfocado: Bool

    init(email: String) {
        _model = State(initialValue: VerificarCorreoViewModel(email: email))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 52, weight: .medium))
                    .foregroundStyle(Color.acero)
                    .padding(.top, 24)

                VStack(spacing: 8) {
                    Text("Revisa tu correo").font(.brand(24, .bold)).foregroundStyle(Color.marino)
                    (Text("Enviamos un código de 6 dígitos a ") + Text(model.email).bold() + Text("."))
                        .font(.brand(16)).foregroundStyle(Color.tinta2)
                        .multilineTextAlignment(.center)
                    Text("Si no lo ves, busca en la carpeta de spam.")
                        .font(.brand(14)).foregroundStyle(Color.tinta2.opacity(0.85))
                }

                campoCodigo

                Button("Confirmar correo") {
                    enfocado = false
                    Task { await model.confirmar() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.codigo.count != 6)

                Button {
                    Task { await model.reenviar() }
                } label: {
                    Text(model.espera > 0 ? "Pedir otro código en \(model.espera) s" : "Pedir otro código")
                        .font(.brand(16, .semibold))
                }
                .disabled(model.espera > 0)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.niebla.ignoresSafeArea())
        .navigationTitle("Confirma tu correo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.niebla, for: .navigationBar)
        .tint(.marino)
        .banner($model.banner)
        .loading(model.cargando)
        .task {
            // Se enfoca hasta que termina la animación de entrada; antes iOS ignora el foco.
            try? await Task.sleep(for: .milliseconds(450))
            enfocado = true
        }
        .task {
            // Cuenta regresiva para "Pedir otro código".
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if model.espera > 0 { model.espera -= 1 }
            }
        }
    }

    /// Un solo campo con autollenado del código desde Mail o Mensajes; se ve como 6 casillas.
    private var campoCodigo: some View {
        ZStack {
            HStack(spacing: 10) {
                ForEach(0..<6, id: \.self) { i in
                    let digitos = Array(model.codigo)
                    Text(i < digitos.count ? String(digitos[i]) : "")
                        .font(.brand(26, .bold)).foregroundStyle(Color.marino)
                        .frame(width: 46, height: 56)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(i == digitos.count && enfocado ? Color.marino : Color.marino.opacity(0.15),
                                              lineWidth: i == digitos.count && enfocado ? 2 : 1)
                        )
                }
            }
            // Cubre las seis casillas: el toque cae directo en el campo y abre el teclado.
            TextField("", text: $model.codigo)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($enfocado)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(height: 56)
                .opacity(0.02)
                .onChange(of: model.codigo) { _, nuevo in
                    let limpio = String(nuevo.filter(\.isNumber).prefix(6))
                    if limpio != nuevo { model.codigo = limpio }
                    if limpio.count == 6 { Task { await model.confirmar() } }
                }
        }
        .frame(width: 6 * 46 + 5 * 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Código de verificación, \(model.codigo.count) de 6 dígitos")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { enfocado = true }
    }
}

#Preview {
    NavigationStack { VerificarCorreoView(email: "ana@example.com") }
}
