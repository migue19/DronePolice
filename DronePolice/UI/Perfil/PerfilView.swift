//
//  PerfilView.swift
//  DronePolice
//
//  Pestaña Perfil: datos del usuario, direcciones, cerrar sesión y borrar la cuenta.
//  "Historial" se quitó: sólo eran dos campos de fecha sin servicio detrás.
//

import SwiftUI

struct PerfilView: View {
    @State private var perfil = PerfilLocal.leer()
    @State private var confirmarSalida = false
    @State private var confirmarBorrado = false
    @State private var borrando = false
    @State private var banner: Banner?

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        Avatar(perfil: perfil).frame(width: 96, height: 96)
                        VStack(spacing: 4) {
                            Text(perfil.nombre).font(.brand(22, .bold)).foregroundStyle(Color.marino)
                            if !perfil.email.isEmpty {
                                Text(perfil.email).font(.brand(15)).foregroundStyle(Color.tinta2)
                            }
                        }
                        .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    NavigationLink { DireccionesView() } label: {
                        Label { Text("Mis direcciones").font(.brand(17)) } icon: {
                            Image(systemName: "house.fill").foregroundStyle(Color.acero)
                        }
                    }
                } footer: {
                    Text("Tus direcciones ayudan a tu red a saber dónde encontrarte.").font(.brand(13))
                }

                Section {
                    Link(destination: URL(string: "https://dronepolice.nut.com.mx/" + (DeviceInfo.idioma == "en" ? "privacy" : "privacidad"))!) {
                        Label { Text("Aviso de privacidad").font(.brand(17)).foregroundStyle(Color.marino) } icon: {
                            Image(systemName: "hand.raised.fill").foregroundStyle(Color.acero)
                        }
                    }
                }

                Section {
                    Button(role: .destructive) { confirmarSalida = true } label: {
                        Text("Cerrar sesión").font(.brand(17, .medium)).frame(maxWidth: .infinity)
                    }
                    // Anclado al botón para que en iOS 26 el aviso salga junto a él.
                    .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmarSalida, titleVisibility: .visible) {
                        Button("Cerrar sesión", role: .destructive) { SessionStore.shared.signOut() }
                    } message: {
                        Text("Dejarás de recibir las alertas de tu red en este teléfono hasta que vuelvas a entrar.")
                    }
                }

                Section {
                    Button(role: .destructive) { confirmarBorrado = true } label: {
                        Text("Borrar mi cuenta").font(.brand(17)).frame(maxWidth: .infinity)
                    }
                    .confirmationDialog("¿Borrar tu cuenta?", isPresented: $confirmarBorrado, titleVisibility: .visible) {
                        Button("Borrar mi cuenta", role: .destructive) { Task { await borrarCuenta() } }
                    } message: {
                        Text("Se borrarán para siempre tu perfil, tus direcciones, tu red de familiares y vecinos, y las alertas que hayas enviado. No se puede deshacer.")
                    }
                } footer: {
                    Text("Ciudadano Vigilante \(version)").font(.brand(12)).frame(maxWidth: .infinity).padding(.top, 12)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.niebla)
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.niebla, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .onAppear { perfil = PerfilLocal.leer() }
            .banner($banner)
            .loading(borrando)
        }
    }

    private func borrarCuenta() async {
        borrando = true
        defer { borrando = false }
        do {
            try await AuthService.shared.eliminarCuenta()
        } catch let error as AuthError where error.errorDescription == nil {
            return // canceló la confirmación de Apple
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

private struct Avatar: View {
    let perfil: PerfilLocal

    var body: some View {
        Group {
            if let foto = perfil.foto {
                Image(uiImage: foto).resizable().scaledToFill()
            } else if let url = perfil.fotoURL {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { iniciales }
            } else {
                iniciales
            }
        }
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
        .shadow(color: Color.marino.opacity(0.15), radius: 8, y: 3)
        .accessibilityHidden(true)
    }

    private var iniciales: some View {
        ZStack {
            Color.acero
            Text(perfil.nombre.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased())
                .font(.brand(34, .semibold)).foregroundStyle(.white)
        }
    }
}

#Preview { PerfilView() }
