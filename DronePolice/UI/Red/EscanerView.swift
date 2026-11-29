//
//  EscanerView.swift
//  DronePolice
//
//  Escanea el QR de otra persona. Si no hay cámara (o no se puede escanear), se escribe el código.
//

import SwiftUI
import AVFoundation

struct EscanerView: View {
    let tipo: TipoMiembro
    let onCodigo: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var permiso = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var escribir = false
    @State private var texto = ""
    @State private var errorTexto: String?

    private var hayCamara: Bool { AVCaptureDevice.default(for: .video) != nil }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if hayCamara && permiso == .authorized {
                    QRScanner { codigo in entregar(codigo) }.ignoresSafeArea()
                    marco
                } else {
                    sinCamara
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { escribir = true } label: { Label("Escribir el código", systemImage: "keyboard") }
                    .buttonStyle(OutlineButtonStyle(onDark: true))
                    .padding(20)
            }
            .navigationTitle("Agregar \(tipo.singular)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .tint(.white)
            .task {
                if hayCamara && permiso == .notDetermined {
                    permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied
                }
            }
            .alert("Escribe el código", isPresented: $escribir) {
                TextField("DP-…", text: $texto)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Agregar") { entregar(texto) }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Está debajo del QR en «Mi código» de la otra persona.")
            }
            .alert("Código no válido", isPresented: Binding(get: { errorTexto != nil }, set: { if !$0 { errorTexto = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorTexto ?? "") }
        }
    }

    private var marco: some View {
        VStack(spacing: 20) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white, lineWidth: 4)
                .frame(width: 250, height: 250)
            Text("Apunta al código QR de tu \(tipo.singular)")
                .font(.brand(16, .medium)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.black.opacity(0.5), in: Capsule())
        }
        .allowsHitTesting(false)
    }

    private var sinCamara: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill").font(.system(size: 40)).foregroundStyle(.white.opacity(0.7))
            Text(hayCamara ? "Sin permiso para usar la cámara" : "Este dispositivo no tiene cámara")
                .font(.brand(18, .semibold)).foregroundStyle(.white)
            Text(hayCamara ? "Actívalo en Ajustes o escribe el código." : "Escribe el código de la otra persona.")
                .font(.brand(15)).foregroundStyle(.white.opacity(0.75))
            if hayCamara, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Abrir Ajustes", destination: url).font(.brand(16, .semibold)).tint(.white)
            }
        }
        .multilineTextAlignment(.center)
        .padding(32)
    }

    private func entregar(_ codigo: String) {
        guard RedService.normalizar(codigo) != nil else {
            errorTexto = RedError.codigoInvalido.errorDescription
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        dismiss()
        onCodigo(codigo)
    }
}

/// Vista previa de la cámara que avisa con el primer QR leído.
private struct QRScanner: UIViewControllerRepresentable {
    let onCodigo: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        let vc = ScannerController()
        vc.onCodigo = onCodigo
        return vc
    }

    func updateUIViewController(_ uiViewController: ScannerController, context: Context) {}

    final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCodigo: ((String) -> Void)?
        private let session = AVCaptureSession()
        private var preview: AVCaptureVideoPreviewLayer?
        private var leido = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            preview = layer
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview?.frame = view.bounds
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            let session = session
            DispatchQueue.global(qos: .userInitiated).async { session.startRunning() }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            let session = session
            DispatchQueue.global(qos: .userInitiated).async { session.stopRunning() }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !leido, let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let valor = obj.stringValue else { return }
            leido = true
            onCodigo?(valor)
        }
    }
}
