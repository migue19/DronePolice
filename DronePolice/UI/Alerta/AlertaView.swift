//
//  AlertaView.swift
//  DronePolice
//
//  Pestaña Alerta: botón de pánico y reporte de sospechoso.
//  "Sígueme" se quitó: sólo mostraba un mapa fijo en Puebla y no hacía nada.
//

import SwiftUI

struct AlertaView: View {
    enum Seccion: CaseIterable, Identifiable {
        case panico, sospechoso
        var id: Self { self }
        var titulo: LocalizedStringKey { self == .panico ? "Pánico" : "Sospechoso" }
    }

    @State private var seccion: Seccion = .panico

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Tipo de alerta", selection: $seccion) {
                    ForEach(Seccion.allCases) { Text($0.titulo).tag($0) }
                }
                .pickerStyle(.segmented)
                .environment(\.colorScheme, seccion == .panico ? .dark : .light)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                switch seccion {
                case .panico: PanicoView()
                case .sospechoso: SospechosoView()
                }
            }
            .background(seccion == .panico ? Color.marino : Color.niebla)
            .navigationTitle("Alerta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(seccion == .panico ? Color.marino : Color.niebla, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(seccion == .panico ? .dark : .light, for: .navigationBar)
        }
        .onAppear { UbicacionService.shared.iniciar() }
    }
}

#Preview { AlertaView() }
