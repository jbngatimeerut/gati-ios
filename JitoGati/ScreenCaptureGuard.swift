import SwiftUI
import Combine

// iOS gives no way to block screen recording outright (only detect it), so sensitive screens
// react to it: blur + a notice while UIScreen.main.isCaptured is true. Screenshots fire
// AFTER the fact (userDidTakeScreenshotNotification) so blur can't preempt those — the one
// real (if hacky) technique for that is SecureContainer below, reserved for the meeting
// attendance QR specifically.
final class ScreenCaptureMonitor: ObservableObject {
    static let shared = ScreenCaptureMonitor()

    @Published var isCaptured: Bool = UIScreen.main.isCaptured
    private var cancellable: AnyCancellable?

    private init() {
        cancellable = NotificationCenter.default
            .publisher(for: UIScreen.capturedDidChangeNotification)
            .sink { [weak self] _ in self?.isCaptured = UIScreen.main.isCaptured }
    }
}

private struct ScreenCaptureBlur: ViewModifier {
    @ObservedObject private var monitor = ScreenCaptureMonitor.shared

    func body(content: Content) -> some View {
        content
            .blur(radius: monitor.isCaptured ? 24 : 0)
            .overlay {
                if monitor.isCaptured {
                    VStack(spacing: 10) {
                        Image(systemName: "eye.slash.fill").font(.system(size: 30))
                        Text("Hidden during screen recording").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .padding(24)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: monitor.isCaptured)
    }
}

extension View {
    func screenCaptureProtected() -> some View {
        modifier(ScreenCaptureBlur())
    }
}

// The UITextField(isSecureTextEntry:true) layer-hosting trick: content placed inside the
// text field's private rendering container is excluded from both screenshots and screen
// recordings by the system, the same mechanism banking apps use to hide balances. Genuinely
// blocks capture rather than just reacting to it — reserved for content that must never be
// captured at all, not applied broadly since it also makes the content non-interactive.
struct SecureContainer<Content: View>: UIViewRepresentable {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeUIView(context: Context) -> UIView {
        let secureField = UITextField()
        secureField.isSecureTextEntry = true
        secureField.isUserInteractionEnabled = false

        guard let canvasLayer = secureField.layer.sublayers?.first,
              let canvasView = canvasLayer.delegate as? UIView else {
            return secureField
        }
        canvasView.subviews.forEach { $0.removeFromSuperview() }

        let hosting = UIHostingController(rootView: content)
        hosting.view.backgroundColor = .clear
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        canvasView.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: canvasView.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: canvasView.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: canvasView.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: canvasView.bottomAnchor),
        ])
        return secureField
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
