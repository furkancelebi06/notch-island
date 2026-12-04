import AVFoundation
import AppKit
import SwiftUI

/// Ayna özelliği için ön kamerayı yönetir; yalnızca sekme açıkken çalışır.
final class CameraManager: ObservableObject {
    let session = AVCaptureSession()
    @Published var authorized: Bool? = nil

    private let queue = DispatchQueue(label: "notch.camera")
    private var configured = false

    private var wanted: Bool {
        get { wantedLock.withLock { _wanted } }
        set { wantedLock.withLock { _wanted = newValue } }
    }
    private var _wanted = false
    private let wantedLock = NSLock()

    func start() {
        wanted = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                DispatchQueue.main.async {
                    self?.authorized = ok
                    if ok, self?.wanted == true { self?.run() }
                }
            }
        default:
            authorized = false
        }
    }

    func stop() {
        wanted = false
        queue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    /// Önce Mac'in kendi kamerası: varsayılan aygıt bazen yakındaki iPhone'un (Süreklilik Kamerası)
    /// kamerası oluyor, bu da iPhone'u uyandırıp aynayı yavaşlatıyordu.
    private static func builtInCamera() -> AVCaptureDevice? {
        let builtIn = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera],
                                                       mediaType: .video, position: .unspecified).devices
        return builtIn.first ?? AVCaptureDevice.default(for: .video)
    }

    private func run() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                if let dev = Self.builtInCamera(),
                   let input = try? AVCaptureDeviceInput(device: dev),
                   self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                self.session.commitConfiguration()
                self.configured = true
            }
            // Bu arada sekme kapandıysa kamerayı hiç açma (yeşil ışığın boşuna yanmasını önler).
            guard self.wanted, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }
}

final class CameraPreviewNSView: NSView {
    let preview: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 1).cgColor
        preview.videoGravity = .resizeAspectFill
        preview.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))  // ayna görüntüsü
        layer?.addSublayer(preview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmıyor") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.bounds = bounds
        preview.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> CameraPreviewNSView { CameraPreviewNSView(session: session) }
    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {}
}
