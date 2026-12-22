//
//  DireccionFormView.swift
//  DronePolice
//
//  Alta y edición de una dirección. "Ubicar en el mapa" llena los campos solo.
//

import SwiftUI

struct DireccionFormView: View {
    let onGuardado: () -> Void

    @State private var d: DireccionUsuario
    @State private var guardando = false
    @State private var ubicando = false
    @State private var mostrarMapa = false
    @State private var banner: Banner?
    @Environment(\.dismiss) private var dismiss

    init(direccion: DireccionUsuario, onGuardado: @escaping () -> Void) {
        _d = State(initialValue: direccion)
        self.onGuardado = onGuardado
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { mostrarMapa = true } label: {
                        HStack {
                            Label(d.coordenada == nil ? "Ubicar en el mapa" : "Ubicación guardada · cambiar",
                                  systemImage: d.coordenada == nil ? "map" : "mappin.circle.fill")
                                .font(.brand(16, .medium))
                            Spacer()
                            if ubicando { ProgressView() }
                        }
                    }
                } footer: {
                    Text("Elige el punto en el mapa y llenamos la dirección por ti. Revísala antes de guardar.").font(.brand(13))
                }

                Section("Nombre") {
                    campo("Casa, trabajo…", $d.identificador, capitalizacion: .sentences)
                }

                Section("Dirección") {
                    campo("Calle", $d.calle)
                    HStack {
                        campo("No. exterior", $d.noExt)
                        Divider()
                        campo("No. interior (opcional)", $d.noInt)
                    }
                    campo("Colonia", $d.colonia)
                    campo("Municipio o alcaldía", $d.municipio)
                    Picker("Estado", selection: $d.estadoId) {
                        Text("Elige…").tag(Int?.none)
                        ForEach(Array(CatalogoEstados.nombres.enumerated()), id: \.offset) { i, nombre in
                            Text(nombre).tag(Int?.some(i + 1))
                        }
                    }
                    .font(.brand(16))
                    campo("Código postal", $d.cp, teclado: .numberPad)
                    campo("País", $d.pais)
                }

                Section {
                    campo("Teléfono (opcional)", $d.telefono, teclado: .phonePad)
                    campo("Referencias (opcional): portón verde, junto a la tienda…", $d.referencia, capitalizacion: .sentences)
                } header: { Text("Para encontrarte") }
            }
            .scrollContentBackground(.hidden)
            .background(Color.niebla)
            .navigationTitle(d.esNueva ? "Nueva dirección" : "Editar dirección")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { Task { await guardar() } }.fontWeight(.semibold).disabled(guardando)
                }
            }
            .sheet(isPresented: $mostrarMapa) {
                UbicacionPickerView(inicial: d.coordenada, titulo: "Ubica la dirección",
                                    ayuda: "Mueve el mapa hasta que el pin quede sobre la entrada.") { punto in
                    Task {
                        ubicando = true
                        d = await PerfilService.shared.autocompletada(d, desde: punto)
                        ubicando = false
                    }
                }
            }
            .banner($banner)
            .loading(guardando)
        }
    }

    private func campo(_ titulo: LocalizedStringKey, _ texto: Binding<String>, teclado: UIKeyboardType = .default,
                       capitalizacion: TextInputAutocapitalization = .words) -> some View {
        TextField(titulo, text: texto)
            .font(.brand(16))
            .keyboardType(teclado)
            .textInputAutocapitalization(capitalizacion)
    }

    private func guardar() async {
        guardando = true
        defer { guardando = false }
        do {
            try await PerfilService.shared.guardar(d)
            onGuardado()
            dismiss()
        } catch {
            banner = Banner(kind: .error, text: error.localizedDescription)
        }
    }
}

#Preview { DireccionFormView(direccion: DireccionUsuario()) {} }
