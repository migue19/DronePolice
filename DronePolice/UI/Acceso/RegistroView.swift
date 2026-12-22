//
//  RegistroView.swift
//  DronePolice
//

import SwiftUI

@MainActor
@Observable
final class RegistroViewModel {
    var form = RegistroForm()
    var cargando = false
    var banner: Banner?
    /// Correo al que se mandó el código; al llenarse se abre la pantalla de verificación.
    var verificar: String?

    func registrar() async {
        guard !cargando else { return }
        cargando = true
        defer { cargando = false }
        do {
            verificar = try await AuthService.shared.registrar(form)
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

struct RegistroView: View {
    @State private var model = RegistroViewModel()
    @FocusState private var focus: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Crea tu cuenta para avisar a tu red de familiares y vecinos cuando necesites ayuda.")
                    .font(.brand(16))
                    .foregroundStyle(Color.tinta2)

                seccion("Tus datos") {
                    BrandField(title: "Nombre", systemImage: "person", text: $model.form.nombre,
                               contentType: .givenName, capitalization: .words)
                        .focused($focus, equals: 0)
                    BrandField(title: "Apellido paterno", systemImage: "person.text.rectangle", text: $model.form.apePaterno,
                               contentType: .familyName, capitalization: .words)
                        .focused($focus, equals: 1)
                    BrandField(title: "Apellido materno (opcional)", systemImage: "person.text.rectangle", text: $model.form.apeMaterno,
                               capitalization: .words)
                        .focused($focus, equals: 2)
                    BrandField(title: "Teléfono celular", systemImage: "phone", text: $model.form.telefono,
                               keyboard: .phonePad, contentType: .telephoneNumber)
                        .focused($focus, equals: 3)
                }

                seccion("Acceso") {
                    BrandField(title: "Correo electrónico", systemImage: "envelope", text: $model.form.email,
                               keyboard: .emailAddress, contentType: .username, capitalization: .never)
                        .focused($focus, equals: 4)
                    BrandField(title: "Contraseña (mínimo 6 caracteres)", systemImage: "lock", text: $model.form.password,
                               isSecure: true, contentType: .newPassword, capitalization: .never)
                        .focused($focus, equals: 5)
                    BrandField(title: "Repite la contraseña", systemImage: "lock.rotation", text: $model.form.confirmacion,
                               isSecure: true, contentType: .newPassword, capitalization: .never)
                        .focused($focus, equals: 6)
                }

                Button("Crear cuenta") {
                    focus = nil
                    Task { await model.registrar() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.niebla.ignoresSafeArea())
        .navigationTitle("Crear cuenta")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(Color.niebla, for: .navigationBar)
        .tint(.marino)
        .banner($model.banner)
        .loading(model.cargando)
        .navigationDestination(item: $model.verificar) { email in VerificarCorreoView(email: email) }
    }

    @ViewBuilder
    private func seccion(_ titulo: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titulo).textCase(.uppercase)
                .font(.brand(13, .semibold))
                .tracking(0.6)
                .foregroundStyle(Color.tinta2)
            content()
        }
    }
}

#Preview {
    NavigationStack { RegistroView() }
}
