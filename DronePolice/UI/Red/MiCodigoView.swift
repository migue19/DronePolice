//
//  MiCodigoView.swift
//  DronePolice
//

import SwiftUI
import CoreImage.CIFilterBuiltins

@MainActor
@Observable
final class MiCodigoViewModel {
    var codigo: String?
    var error: String?

    func cargar() async {
        error = nil
        do { codigo = try await RedService.shared.miCodigo() }
        catch { self.error = error.localizedDescription }
    }
}

struct MiCodigoView: View {
    @State private var model = MiCodigoViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Pide a tu familiar o vecino que lo escanee desde «Mi red» en su app.")
                    .font(.brand(16)).foregroundStyle(Color.tinta2).multilineTextAlignment(.center)

                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white)
                        .shadow(color: Color.marino.opacity(0.12), radius: 16, y: 6)
                    if let codigo = model.codigo, let qr = Self.qr(codigo) {
                        Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                            .padding(24)
                            .accessibilityLabel("Tu código QR")
                    } else if let error = model.error {
                        VStack(spacing: 12) {
                            Text(error).font(.brand(15)).foregroundStyle(Color.tinta2).multilineTextAlignment(.center)
                            Button("Reintentar") { Task { await model.cargar() } }.font(.brand(16, .semibold))
                        }
                        .padding(24)
                    } else {
                        ProgressView()
                    }
                }
                .frame(width: 280, height: 280)

                if let codigo = model.codigo {
                    VStack(spacing: 14) {
                        Text(codigo).font(.system(.callout, design: .monospaced)).foregroundStyle(Color.marino)
                            .textSelection(.enabled)
                        ShareLink(item: String(localized: "Agrégame a tu red en Ciudadano Vigilante con mi código: \(codigo)")) {
                            Label("Compartir código", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(OutlineButtonStyle())
                        .frame(maxWidth: 280)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .frame(maxWidth: .infinity)
            .background(Color.niebla.ignoresSafeArea())
            .navigationTitle("Mi código")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
            .task { await model.cargar() }
        }
    }

    static func qr(_ texto: String) -> UIImage? {
        let filtro = CIFilter.qrCodeGenerator()
        filtro.message = Data(texto.utf8)
        filtro.correctionLevel = "M"
        guard let salida = filtro.outputImage,
              let cg = CIContext().createCGImage(salida, from: salida.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

#Preview { MiCodigoView() }
