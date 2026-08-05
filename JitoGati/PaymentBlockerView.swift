import SwiftUI

struct PaymentBlockerView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let due: PaymentDue
    let onChange: () -> Void
    // true for a payment that has an optional dueAt still in the future — a grace-period
    // reminder the member can dismiss and come back to, not a hard block. false (the default)
    // is today's existing behavior: undismissable until paid, either because there's no
    // deadline at all or because the deadline has already passed.
    var dismissible: Bool = false
    @State private var showPay = false
    @State private var busy = false

    private var upiString: String {
        "upi://pay?pa=\(due.upiId ?? "")&pn=JITO&am=\(Int(due.amountInr?.value ?? 0))&tn=\(due.note ?? "JITO due")"
    }
    private var dueDateLabel: String? {
        guard let dueAtStr = due.dueAt, let date = parseISODate(dueAtStr) else { return nil }
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        return due.isOverdue ? "Overdue since \(f.string(from: date))" : "Due by \(f.string(from: date))"
    }
    var body: some View {
        ZStack {
            AppTheme.forestBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 360)
                .foregroundStyle(.white.opacity(0.04)).rotationEffect(.degrees(-12)).offset(x: 150, y: 300).ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                VStack(spacing: 16) {
                    ZStack {
                        Circle().fill(AppTheme.antique.opacity(0.15)).frame(width: 66, height: 66)
                        Image(systemName: "indianrupeesign").font(.system(size: 28, weight: .bold)).foregroundStyle(AppTheme.antique)
                    }
                    Text("PAYMENT REQUIRED").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(AppTheme.antique)
                    Text(due.amountInr?.inr ?? "₹0").font(.system(size: 44, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                    Text(due.note ?? "Chapter due").font(.system(size: 16, design: .serif)).foregroundStyle(.white.opacity(0.85))
                    Text(due.memberPaid == true ? "Payment marked — awaiting leadership confirmation." : "Complete this payment to continue.")
                        .font(.system(size: 13.5)).foregroundStyle(due.memberPaid == true ? AppTheme.antique : .white.opacity(0.7))
                        .multilineTextAlignment(.center).padding(.top, 2)
                    if let dueDateLabel {
                        Text(dueDateLabel).font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(due.isOverdue ? Color(hex: 0xE01F26) : .white.opacity(0.75))
                    }

                    if showPay, due.upiId != nil || due.bankDetails != nil {
                        VStack(spacing: 12) {
                            if due.upiId != nil, let img = qrImage(from: upiString) {
                                Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(width: 180, height: 180)
                                    .padding(12).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                                Text(due.upiId ?? "").font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.8))
                            }
                            if let b = due.bankDetails { Text(b).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center) }
                        }
                        .padding(16).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18)).padding(.top, 6)
                    }
                }
                .padding(28)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(AppTheme.antique.opacity(0.3), lineWidth: 1))
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    if due.upiId != nil || due.bankDetails != nil {
                        Button { showPay.toggle() } label: {
                            Text(showPay ? "Hide payment details" : "Show payment details").font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 14).foregroundStyle(.white)
                                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.2)))
                        }
                    }
                    if due.memberPaid != true {
                        Button { markPaid() } label: {
                            HStack(spacing: 8) { Image(systemName: "checkmark"); Text(busy ? "…" : "I've paid").font(.system(size: 16, weight: .semibold)) }
                                .foregroundStyle(AppTheme.forestDeep).frame(maxWidth: .infinity).padding(.vertical, 16)
                                .background(AppTheme.antique, in: RoundedRectangle(cornerRadius: 14))
                        }.disabled(busy)
                    }
                }.padding(.horizontal, 20).padding(.top, 16)

                Spacer()
                Text("Once leadership confirms, this clears automatically.").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
                if dismissible {
                    Button("Remind me later") { dismiss() }.font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).padding(.top, 8).padding(.bottom, 20)
                } else {
                    Button("Sign out") { session.signOut() }.font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).padding(.top, 8).padding(.bottom, 20)
                }
            }
        }
        .interactiveDismissDisabled(!dismissible)
    }
    private func markPaid() {
        busy = true
        Task { @MainActor in try? await session.api.markPaid(due.id); busy = false; onChange() }
    }
}
