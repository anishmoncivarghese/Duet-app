import AVFoundation
import PhotosUI
import SwiftUI
import Vision

struct ScannerView: View {
    let onDecoded: (URL) -> Void
    let onUseCode: () -> Void
    let onCancel: () -> Void

    @State private var photoItem: PhotosPickerItem?
    @State private var permissionDenied = false

    var body: some View {
        ZStack {
            if permissionDenied {
                permissionDeniedView
            } else {
                CameraPreview(onDecoded: onDecoded, onPermissionDenied: { permissionDenied = true })
                    .ignoresSafeArea()
                reticle
                overlays
            }
        }
        .onChange(of: photoItem) { _, newItem in
            Task { if let data = try? await newItem?.loadTransferable(type: Data.self) { decode(data: data) } }
        }
    }

    private var reticle: some View {
        RoundedRectangle(cornerRadius: DRadius.lg)
            .stroke(DColor.Brand.primary, lineWidth: 3)
            .frame(width: 260, height: 260)
    }

    private var overlays: some View {
        VStack {
            HStack {
                Button(action: onCancel) {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).padding(DSpacing.m)
                }
                .background(.ultraThinMaterial, in: Circle())
                Spacer()
                Text("Scan partner's QR").font(DType.headline).foregroundStyle(.white)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, DSpacing.l)
            .padding(.top, DSpacing.m)
            Spacer()
            VStack(spacing: DSpacing.s) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Scan from photo", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Button(action: onUseCode) {
                    Label("Enter code instead", systemImage: "keyboard")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.horizontal, DSpacing.xl)
            .padding(.bottom, DSpacing.xl)
        }
    }

    private var permissionDeniedView: some View {
        VStack(spacing: DSpacing.l) {
            Image(systemName: "camera.fill").font(.system(size: 56)).foregroundStyle(DColor.Brand.primary)
            Text("Camera access is off").font(DType.title2).foregroundStyle(DColor.Text.primary)
            Text("Let MyDuet use your camera to scan your partner's QR.")
                .font(DType.body).foregroundStyle(DColor.Text.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            PrimaryButton(title: "Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .padding(.horizontal, DSpacing.xl)
            SecondaryButton(title: "Cancel") { onCancel() }
                .padding(.horizontal, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }

    private func decode(data: Data) {
        guard let image = UIImage(data: data), let cg = image.cgImage else { return }
        let request = VNDetectBarcodesRequest { req, _ in
            guard let obs = req.results?.compactMap({ $0 as? VNBarcodeObservation }).first,
                  let payload = obs.payloadStringValue, let url = URL(string: payload) else { return }
            DispatchQueue.main.async { Haptics.success(); onDecoded(url) }
        }
        request.symbologies = [.qr]
        try? VNImageRequestHandler(cgImage: cg).perform([request])
    }
}

private struct CameraPreview: UIViewControllerRepresentable {
    let onDecoded: (URL) -> Void
    let onPermissionDenied: () -> Void

    func makeUIViewController(context: Context) -> CameraScannerVC {
        let vc = CameraScannerVC()
        vc.onDecoded = onDecoded
        vc.onPermissionDenied = onPermissionDenied
        return vc
    }
    func updateUIViewController(_ uiViewController: CameraScannerVC, context: Context) {}
}

final class CameraScannerVC: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
    var onDecoded: ((URL) -> Void)?
    var onPermissionDenied: (() -> Void)?
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "scanner")
    private let request = VNDetectBarcodesRequest()
    // One-shot guard — `stopRunning` propagates async, so the capture queue keeps
    // emitting frames after the first decode. Without this, two metadata fetches
    // fire for the same QR.
    private var didDecode = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        request.symbologies = [.qr]
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                if granted { self.setupSession() } else { self.onPermissionDenied?() }
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        queue.async { [weak self] in self?.session.stopRunning() }
    }

    private func setupSession() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        session.beginConfiguration()
        if session.canAddInput(input) { session.addInput(input) }
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)

        queue.async { [weak self] in self?.session.startRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from conn: AVCaptureConnection) {
        guard let px = CMSampleBufferGetImageBuffer(buffer) else { return }
        let handler = VNImageRequestHandler(cvPixelBuffer: px, options: [:])
        try? handler.perform([request])
        guard let obs = request.results?.first,
              let payload = obs.payloadStringValue, let url = URL(string: payload) else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.didDecode else { return }
            self.didDecode = true
            self.session.stopRunning()
            Haptics.success()
            self.onDecoded?(url)
        }
    }
}
