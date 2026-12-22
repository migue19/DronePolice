//
//  DireccionesView.swift
//  DronePolice
//

import SwiftUI

@MainActor
@Observable
final class DireccionesViewModel {
    var direcciones: [DireccionUsuario]?
    var errorCarga: String?
    var ocupado = false
    var banner: Banner?

    func cargar() async {
        do {
            direcciones = try await PerfilService.shared.direcciones()
            errorCarga = nil
        } catch {
            errorCarga = error.localizedDescription
        }
    }

    func eliminar(_ d: DireccionUsuario) async {
        ocupado = true
        defer { ocupado = false }
        do {
            try await PerfilService.shared.eliminar(d)
            direcciones?.removeAll { $0.id == d.id }
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

struct DireccionesView: View {
    @State private var model = DireccionesViewModel()
    @State private var editando: DireccionUsuario?
    @State private var porBorrar: DireccionUsuario?

    var body: some View {
        contenido
            .background(Color.niebla)
            .navigationTitle("Mis direcciones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editando = DireccionUsuario() } label: { Label("Agregar", systemImage: "plus") }
                }
            }
            .task { if model.direcciones == nil { await model.cargar() } }
            .sheet(item: $editando) { d in
                DireccionFormView(direccion: d) {
                    model.banner = Banner(kind: .exito, text: d.esNueva ? String(localized: "Dirección agregada.") : String(localized: "Dirección actualizada."))
                    Task { await model.cargar() }
                }
            }
            .confirmationDialog("¿Borrar «\(porBorrar?.identificador ?? "")»?",
                                isPresented: Binding(get: { porBorrar != nil }, set: { if !$0 { porBorrar = nil } }),
                                titleVisibility: .visible, presenting: porBorrar) { d in
                Button("Borrar dirección", role: .destructive) { Task { await model.eliminar(d) } }
            }
            .banner($model.banner)
            .loading(model.ocupado)
    }

    @ViewBuilder
    private var contenido: some View {
        if let direcciones = model.direcciones, !direcciones.isEmpty {
            List {
                ForEach(direcciones) { d in
                    Button { editando = d } label: {
                        HStack(spacing: 12) {
                            Image(systemName: Self.icono(d.identificador))
                                .font(.system(size: 18)).foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.acero, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.identificador).font(.brand(17, .semibold)).foregroundStyle(Color.marino)
                                Text(d.resumen).font(.brand(14)).foregroundStyle(Color.tinta2).lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .swipeActions { Button("Borrar", role: .destructive) { porBorrar = d } }
                }
            }
            .scrollContentBackground(.hidden)
            .refreshable { await model.cargar() }
        } else if let error = model.errorCarga {
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 40)).foregroundStyle(Color.acero)
                Text("No pudimos cargar tus direcciones").font(.brand(19, .semibold)).foregroundStyle(Color.marino)
                Text(error).font(.brand(15)).foregroundStyle(Color.tinta2)
                Button("Reintentar") { Task { await model.cargar() } }
                    .buttonStyle(PrimaryButtonStyle()).frame(maxWidth: 220).padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.direcciones == nil {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 16) {
                Image(systemName: "house").font(.system(size: 44)).foregroundStyle(Color.acero)
                Text("Sin direcciones").font(.brand(20, .semibold)).foregroundStyle(Color.marino)
                Text("Agrega tu casa o tu trabajo para que tu red sepa dónde encontrarte.")
                    .font(.brand(15)).foregroundStyle(Color.tinta2).multilineTextAlignment(.center)
                Button { editando = DireccionUsuario() } label: { Label("Agregar dirección", systemImage: "plus") }
                    .buttonStyle(PrimaryButtonStyle()).frame(maxWidth: 280).padding(.top, 6)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static func icono(_ nombre: String) -> String {
        let n = nombre.lowercased()
        if ["trabajo", "oficina", "work", "office"].contains(where: n.contains) { return "briefcase.fill" }
        if ["escuela", "school"].contains(where: n.contains) { return "graduationcap.fill" }
        return "house.fill"
    }
}
