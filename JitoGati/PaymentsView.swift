import SwiftUI

struct PaymentsView: View {
    @EnvironmentObject var session: Session
    @State private var members: [MemberLite] = []
    @State private var selected: Set<String> = []
    @State private var note = ""; @State private var amount = ""; @State private var upi = ""; @State private var bank = ""
    @State private var pending: [PendingItem] = []
    @State private var msg: String?
    @State private var busy = false
    // Optional — leave off for the existing immediate-block behavior; set it to give members a
    // grace period until this exact moment (see RootTabView's openDue/graceDue split).
    @State private var hasDueDate = false
    @State private var dueDate = Date().addingTimeInterval(7 * 24 * 3600)

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("LEADERSHIP · TREASURY").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Payments").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                    }.padding(.top, 6)

                    EntryCard(icon: "indianrupeesign.circle", title: "RAISE A PAYMENT") {
                        StepRow(number: 1, active: !amount.isEmpty, showRail: true) {
                            stepLabel("What & how much")
                            FormField(placeholder: "Purpose (e.g. Q2 chapter dues)", text: $note, icon: "text.alignleft")
                            FormField(placeholder: "Amount (₹)", text: $amount, icon: "indianrupeesign", keyboard: .numberPad)
                            FormField(placeholder: "UPI ID (e.g. jito@upi)", text: $upi, icon: "qrcode")
                            FormField(placeholder: "Bank details (name, a/c, IFSC)", text: $bank, multiline: true)
                            Toggle("Set a payment deadline", isOn: $hasDueDate.animation()).tint(AppTheme.forest)
                                .font(.system(size: 14))
                            if hasDueDate {
                                DatePicker("Due", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                                    .font(.system(size: 14))
                                Text("Members keep full access until this moment, then are automatically restricted (messaging, Setu, digital card) until paid.")
                                    .font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                            }
                        }
                        StepRow(number: 2, active: !selected.isEmpty, showRail: false) {
                            HStack {
                                stepLabel("Who pays")
                                Spacer()
                                Text("\(selected.count) selected").font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(AppTheme.forest)
                            }
                            HStack(spacing: 10) {
                                miniBtn("Select all") { selected = Set(members.map { $0.id }) }
                                miniBtn("Clear") { selected = [] }
                                Spacer()
                            }
                            VStack(spacing: 0) {
                                ForEach(members.sorted { ($0.name ?? "") < ($1.name ?? "") }) { m in
                                    Button { toggle(m.id) } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: selected.contains(m.id) ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(selected.contains(m.id) ? AppTheme.forest : AppTheme.inkSoft.opacity(0.4))
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(m.name ?? "").font(.system(size: 14, weight: .medium)).foregroundStyle(AppTheme.ink2)
                                                Text((m.brandName?.isEmpty == false ? m.brandName : m.company) ?? "").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
                                            }; Spacer()
                                        }.padding(.vertical, 9)
                                    }
                                    Divider().background(AppTheme.line2)
                                }
                            }
                        }
                        if let msg { Text(msg).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(msg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26)) }
                        SubmitButton(title: "Send payment request", icon: "paperplane.fill", busy: busy, enabled: !selected.isEmpty && !amount.isEmpty) { send() }
                    }

                    if !pending.isEmpty {
                        Text("AWAITING YOUR CONFIRMATION").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique).padding(.top, 6)
                        ForEach(pending) { p in
                            HStack(spacing: 12) {
                                ZStack { Circle().fill(AppTheme.antique.opacity(0.15)).frame(width: 42, height: 42); Image(systemName: "hourglass").foregroundStyle(AppTheme.antique) }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.member?.name ?? "Member").font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                    Text("\(p.amountInr?.inr ?? "") · \(p.note ?? "")").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                }
                                Spacer()
                                Button { Task { try? await session.api.confirmPayment(p.id); await loadPending() } } label: {
                                    HStack(spacing: 5) { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)); Text("Confirm").font(.system(size: 13, weight: .semibold)) }
                                        .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 34)
                                        .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                            .padding(14).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line2))
                            .shadow(color: AppTheme.forest.opacity(0.05), radius: 8, y: 4)
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? []; await loadPending() }
    }
    private func miniBtn(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.forest)
            .padding(.horizontal, 12).padding(.vertical, 6).background(AppTheme.paper2, in: Capsule()).overlay(Capsule().stroke(AppTheme.line2)) }
    }
    private func toggle(_ id: String) { if selected.contains(id) { selected.remove(id) } else { selected.insert(id) } }
    private func loadPending() async { pending = (try? await session.api.pendingPayments(chapterId: session.member?.chapterId)) ?? [] }
    private func send() {
        guard !selected.isEmpty, let amt = Double(amount) else { msg = "Select members and enter an amount."; return }
        busy = true
        Task { @MainActor in
            do {
                try await session.api.requestPayment(PaymentReq(chapterId: session.member?.chapterId ?? "", memberIds: Array(selected), type: "CUSTOM", amountInr: amt, note: note, upiId: upi, bankDetails: bank, dueAt: hasDueDate ? isoFormatterFallback.string(from: dueDate) : nil))
                msg = "Sent to \(selected.count) member(s) ✓"; selected = []; note = ""; amount = ""; upi = ""; bank = ""; hasDueDate = false
            } catch { msg = "Could not send." }
            busy = false
        }
    }
}
