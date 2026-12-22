//
//  RedView.swift
//  DronePolice
//
//  Pestaña "Mi red": une las antiguas pestañas Códigos y Usuarios.
//

import SwiftUI

@MainActor
@Observable
final class RedViewModel {
    var tipo: TipoMiembro = .familiar
    var miembros: [TipoMiembro: [MiembroRed]] = [:]
    var cargando = false
    /// Error de la última carga; mientras exista no se muestra el estado "vacío", que sería engañoso.
    var errorCarga: String?
    var ocupado = false
    var banner: Banner?

    var lista: [MiembroRed] { miembros[tipo] ?? [] }
    var cargado: Bool { miembros[tipo] != nil }

    func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            miembros[tipo] = try await RedService.shared.miembros(tipo)
            errorCarga = nil
        } catch {
            errorCarga = error.localizedDescription
        }
    }

    func agregar(_ codigo: String) async {
        ocupado = true
        defer { ocupado = false }
        do {
            try await RedService.shared.agregar(codigo: codigo, como: tipo)
            banner = Banner(kind: .exito, text: String(localized: "Listo, ya está en tus \(tipo.plural.lowercased())."))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            await cargar()
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }

    func eliminar(_ miembro: MiembroRed) async {
        ocupado = true
        defer { ocupado = false }
        do {
            try await RedService.shared.eliminar(miembro)
            miembros[tipo]?.removeAll { $0.id == miembro.id }
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

struct RedView: View {
    @State private var model = RedViewModel()
    @State private var mostrarCodigo = false
    @State private var mostrarEscaner = false
    @State private var porQuitar: MiembroRed?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Tipo", selection: $model.tipo) {
                    ForEach(TipoMiembro.allCases) { Text($0.plural).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                contenido
            }
            .background(Color.niebla)
            .navigationTitle("Mi red")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.niebla, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { mostrarCodigo = true } label: { Label("Mi código", systemImage: "qrcode") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { mostrarEscaner = true } label: { Label("Agregar", systemImage: "person.badge.plus") }
                }
            }
            .task(id: model.tipo) { model.errorCarga = nil; if !model.cargado { await model.cargar() } }
            .sheet(isPresented: $mostrarCodigo) { MiCodigoView() }
            .fullScreenCover(isPresented: $mostrarEscaner) {
                EscanerView(tipo: model.tipo) { codigo in
                    Task { await model.agregar(codigo) }
                }
            }
            .confirmationDialog("¿Quitar a \(porQuitar?.nombre ?? "")?", isPresented: Binding(get: { porQuitar != nil }, set: { if !$0 { porQuitar = nil } }),
                                titleVisibility: .visible, presenting: porQuitar) { miembro in
                Button("Quitar de mi red", role: .destructive) { Task { await model.eliminar(miembro) } }
            } message: { _ in
                Text("Dejarán de recibir tus alertas y tú las suyas.")
            }
            .banner($model.banner)
            .loading(model.ocupado)
        }
    }

    @ViewBuilder
    private var contenido: some View {
        if !model.cargado && model.cargando {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.errorCarga, !model.cargado {
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 40)).foregroundStyle(Color.acero)
                Text("No pudimos cargar tu red").font(.brand(19, .semibold)).foregroundStyle(Color.marino)
                Text(error).font(.brand(15)).foregroundStyle(Color.tinta2).multilineTextAlignment(.center)
                Button("Reintentar") { Task { await model.cargar() } }
                    .buttonStyle(PrimaryButtonStyle()).frame(maxWidth: 220).padding(.top, 6)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.lista.isEmpty {
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: model.tipo == .familiar ? "figure.2.and.child.holdinghands" : "house.and.flag")
                        .font(.system(size: 44)).foregroundStyle(Color.acero)
                    Text("Aún no tienes \(model.tipo.plural.lowercased())")
                        .font(.brand(20, .semibold)).foregroundStyle(Color.marino)
                    Text("Escanea su código o comparte el tuyo. Cuando estén en tu red, recibirán tus alertas y tú las suyas.")
                        .font(.brand(15)).foregroundStyle(Color.tinta2).multilineTextAlignment(.center)
                    VStack(spacing: 10) {
                        Button { mostrarEscaner = true } label: {
                            Label("Agregar \(model.tipo.singular)", systemImage: "qrcode.viewfinder")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        Button { mostrarCodigo = true } label: { Label("Mostrar mi código", systemImage: "qrcode") }
                            .buttonStyle(OutlineButtonStyle())
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 32)
                .padding(.top, 60)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await model.cargar() }
        } else {
            List {
                Section {
                    ForEach(model.lista) { miembro in
                        HStack(spacing: 12) {
                            Text(Self.iniciales(miembro.nombre))
                                .font(.brand(15, .semibold)).foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.acero, in: Circle())
                                .accessibilityHidden(true)
                            Text(miembro.nombre).font(.brand(17)).foregroundStyle(Color.marino)
                        }
                        .swipeActions {
                            Button("Quitar", role: .destructive) { porQuitar = miembro }
                        }
                    }
                } footer: {
                    Text("Desliza a la izquierda para quitar a alguien.").font(.brand(13))
                }
            }
            .scrollContentBackground(.hidden)
            .refreshable { await model.cargar() }
        }
    }

    static func iniciales(_ nombre: String) -> String {
        nombre.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
}

#Preview { RedView() }
