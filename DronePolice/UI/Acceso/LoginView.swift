//
//  LoginView.swift
//  DronePolice
//

import SwiftUI
import AuthenticationServices

@MainActor
@Observable
final class LoginViewModel {
    var email = ""
    var password = ""
    var cargando = false
    var banner: Banner?
    /// Cuenta que existe pero no ha confirmado su correo: se abre la pantalla del código.
    var verificar: String?

    func entrar() async { await run { try await AuthService.shared.login(email: self.email, password: self.password) } }
    func google() async { await run { try await AuthService.shared.loginGoogle() } }
    func facebook() async { await run { try await AuthService.shared.loginFacebook() } }
    func apple(_ resultado: Result<ASAuthorization, Error>) async { await run { try await AuthService.shared.loginApple(resultado) } }

    private func run(_ action: @escaping () async throws -> Void) async {
        guard !cargando else { return }
        cargando = true
        defer { cargando = false }
        do {
            try await action()
        } catch let error as AuthError where error.errorDescription == nil {
            return // el usuario canceló
        } catch APIError.correoSinVerificar {
            verificar = email.trimmingCharacters(in: .whitespaces)
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

struct LoginView: View {
    @State private var model = LoginViewModel()
    @FocusState private var focus: Campo?
    private enum Campo { case email, password }

    var body: some View {
        ZStack {
            BrandBackground()
            ScrollView {
                VStack(spacing: 28) {
                    Image("img_main_logo")
                        .resizable().scaledToFit()
                        .frame(maxWidth: 260)
                        .padding(.top, 56)
                        .accessibilityLabel("Ciudadano Vigilante")

                    Text("Tu red de vecinos, al pendiente las 24 horas.")
                        .font(.brand(16))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)

                    VStack(spacing: 12) {
                        BrandField(title: "Correo electrónico", systemImage: "envelope", text: $model.email, onDark: true,
                                   keyboard: .emailAddress, contentType: .username, capitalization: .never)
                            .focused($focus, equals: .email)
                            .submitLabel(.next)
                            .onSubmit { focus = .password }
                        BrandField(title: "Contraseña", systemImage: "lock", text: $model.password, isSecure: true, onDark: true,
                                   contentType: .password, capitalization: .never)
                            .focused($focus, equals: .password)
                            .submitLabel(.go)
                            .onSubmit { Task { await model.entrar() } }
                    }

                    Button("Iniciar sesión") {
                        focus = nil
                        Task { await model.entrar() }
                    }
                    .buttonStyle(PrimaryButtonStyle(onDark: true))

                    HStack(spacing: 12) {
                        Rectangle().fill(.white.opacity(0.25)).frame(height: 1)
                        Text("o continúa con").font(.brand(14)).foregroundStyle(.white.opacity(0.7)).fixedSize()
                        Rectangle().fill(.white.opacity(0.25)).frame(height: 1)
                    }

                    SignInWithAppleButton(.continue) { request in
                        AuthService.shared.prepararApple(request)
                    } onCompletion: { resultado in
                        Task { await model.apple(resultado) }
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack(spacing: 12) {
                        Button { Task { await model.google() } } label: {
                            Label { Text("Google") } icon: { Image("ic_google").resizable().scaledToFit().frame(width: 20, height: 20) }
                        }
                        Button { Task { await model.facebook() } } label: {
                            Label { Text("Facebook") } icon: { Image("ic_facebook").resizable().scaledToFit().frame(width: 20, height: 20) }
                        }
                    }
                    .buttonStyle(OutlineButtonStyle(onDark: true))

                    NavigationLink {
                        RegistroView()
                    } label: {
                        (Text("¿No tienes cuenta? ").foregroundStyle(.white.opacity(0.8)) + Text("Crear cuenta").bold().foregroundStyle(.white))
                            .font(.brand(16))
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .toolbar(.hidden, for: .navigationBar)
        // Fondo marino: hora y batería en blanco.
        .toolbarColorScheme(.dark, for: .navigationBar)
        .banner($model.banner)
        .loading(model.cargando)
        .navigationDestination(item: $model.verificar) { email in VerificarCorreoView(email: email) }
    }
}

#Preview {
    NavigationStack { LoginView() }
}
