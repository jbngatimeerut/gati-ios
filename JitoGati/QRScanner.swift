import SwiftUI
import AVFoundation

// Real camera-based QR reader (AVCaptureSession + AVCaptureMetadataOutput) — physical-presence
// verification only means something if the "scan" is an actual camera scan, not a typed-in code.
final class QRScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onScan: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var didScan = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        previewLayer = preview
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        didScan = false
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
        }
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning { session.stopRunning() }
    }

    // Re-arm after the caller shows scan feedback and wants to scan the next person.
    func resume() {
        didScan = false
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !didScan,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              obj.type == .qr, let value = obj.stringValue else { return }
        didScan = true
        session.stopRunning()
        onScan?(value)
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    var onScan: (String) -> Void
    func makeUIViewController(context: Context) -> QRScannerController {
        let vc = QRScannerController()
        vc.onScan = onScan
        return vc
    }
    func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {}
}

// Leadership-only screen: point the camera at a member's personal meeting QR to mark them
// physically present. Loops — after each scan it shows a result banner, then automatically
// re-arms for the next person, so leadership can scan a whole line of members in one session.
struct ScanAttendanceView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let meetingId: String
    var onScanned: (() -> Void)? = nil

    @State private var resultMsg: String?
    @State private var isError = false
    @State private var scannerKey = UUID()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            QRScannerView { value in handle(value) }
                .id(scannerKey)
                .ignoresSafeArea()

            VStack {
                Spacer()
                RoundedRectangle(cornerRadius: 24)
                    .stroke(Color.white.opacity(0.9), lineWidth: 3)
                    .frame(width: 240, height: 240)
                Text("Point the camera at the member's QR code")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                    .padding(.top, 18)
                Spacer()
            }

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 30)).foregroundStyle(.white.opacity(0.9))
                    }
                    Spacer()
                }
                .padding(20)
                Spacer()
            }

            if let resultMsg {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: isError ? "xmark.circle.fill" : "checkmark.circle.fill")
                        Text(resultMsg).font(.system(size: 14.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(16).frame(maxWidth: .infinity)
                    .background(isError ? Color(hex: 0xE01F26) : AppTheme.forest, in: RoundedRectangle(cornerRadius: 14))
                    .padding(20).padding(.bottom, 20)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .navigationBarBackButtonHidden()
    }

    private func handle(_ token: String) {
        Task { @MainActor in
            do {
                let resp = try await session.api.scanMeetingAttendance(token: token)
                withAnimation { resultMsg = "\(resp.member?.name ?? "Member") marked present ✓"; isError = false }
                onScanned?()
            } catch {
                withAnimation { resultMsg = "Could not mark attendance — invalid or already-used code."; isError = true }
            }
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            withAnimation { resultMsg = nil }
            scannerKey = UUID() // remount the scanner to resume the camera for the next person
        }
    }
}
