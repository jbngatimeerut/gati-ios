import SwiftUI

// The member-facing "dashboard" screen for a single meeting: date/time/location for everyone,
// plus a personal one-time QR code when the meeting category tracks attendance (Referral only).
// This is what "Upcoming" on Home now opens, replacing the old placeholder that sent every
// member straight into the leadership-only MarkTodayView regardless of who they were.
struct MeetingDetailView: View {
    @EnvironmentObject var session: Session
    let meeting: Meeting
    @State private var qr: MeetingQrCode?
    @State private var loadingQr = true

    private var tracksAttendance: Bool { meeting.category?.tracksAttendance ?? false }

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    header
                    if tracksAttendance { qrCard }
                    detailsCard
                    Color.clear.frame(height: 40)
                }.padding(20)
            }
        }
        .screenCaptureProtected()
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { await loadQr() }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text((meeting.category ?? .referral).label.uppercased())
                .font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            Text(meeting.title ?? "Meeting")
                .font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var qrCard: some View {
        VStack(spacing: 14) {
            Text("YOUR ATTENDANCE QR").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique)
            if loadingQr {
                ProgressView().tint(AppTheme.forest).frame(width: 200, height: 200)
            } else if let qr, let img = qrImage(from: qr.token) {
                // Excluded from screenshots/recordings outright (not just blurred) — this QR is a
                // one-time attendance token, unlike the shareable card QR elsewhere in the app.
                SecureContainer {
                    Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                        .frame(width: 200, height: 200).padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.antique, lineWidth: 2))
                }
                .frame(width: 224, height: 224)
                if qr.used {
                    Label("Attendance already recorded", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest)
                } else {
                    Text("Show this to a leadership member at the venue to be marked present. It can only be scanned once.")
                        .font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
                }
            } else {
                Text("Could not load your QR code — pull to refresh.").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
            }
        }
        .padding(20).frame(maxWidth: .infinity)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(AppTheme.line2))
        .shadow(color: AppTheme.forest.opacity(0.06), radius: 10, y: 5)
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            detailRow("calendar", "Date", dateText)
            detailRow("clock", "Time", timeText)
            if let loc = meeting.location, !loc.isEmpty { detailRow("mappin.and.ellipse", "Location", loc) }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.line2))
    }
    private func detailRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(AppTheme.forest.opacity(0.1)).frame(width: 36, height: 36)
                Image(systemName: icon).font(.system(size: 14)).foregroundStyle(AppTheme.forest)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(label.uppercased()).font(.system(size: 9.5, weight: .bold)).tracking(0.8).foregroundStyle(AppTheme.antique)
                Text(value).font(.system(size: 14.5, weight: .medium)).foregroundStyle(AppTheme.ink2)
            }
            Spacer()
        }
    }
    private var dateText: String {
        guard let s = meeting.startsAt, let d = parseISODate(s) else { return "—" }
        let f = DateFormatter(); f.dateFormat = "EEEE, d MMMM yyyy"; return f.string(from: d)
    }
    private var timeText: String {
        guard let s = meeting.startsAt, let d = parseISODate(s) else { return "—" }
        let f = DateFormatter(); f.dateFormat = "h:mm a"; return f.string(from: d)
    }
    private func loadQr() async {
        guard tracksAttendance else { loadingQr = false; return }
        qr = try? await session.api.myMeetingQr(meeting.id)
        loadingQr = false
    }
}

// Leadership-only. No tap-to-mark button here anymore — a member's attendance can only be set
// by a leadership member physically scanning that member's personal QR (ScanAttendanceView).
// This view is now a live, read-only roster plus the entry point into the scanner.
struct MarkTodayView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var events: [TodayEvent] = []
    @State private var eventId: String = ""
    @State private var list: AttendanceList?
    @State private var showScanner = false

    private var present: Int { (list?.members ?? []).filter { $0.present == true }.count }
    private var total: Int { list?.members.count ?? 0 }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("LEADERSHIP · TODAY").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Attendance").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                    }.padding(.top, 6)

                    if events.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "calendar.badge.exclamationmark").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                            Text("No referral meeting to mark today.").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
                        }.frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        if events.count > 1 {
                            Menu {
                                ForEach(events) { e in Button(e.title ?? "Event") { eventId = e.id } }
                            } label: {
                                HStack { Text(events.first { $0.id == eventId }?.title ?? "Select event").font(.system(size: 15, weight: .medium)).foregroundStyle(AppTheme.ink2); Spacer(); Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft) }
                                .padding(13).background(AppTheme.paper2, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
                            }
                        }
                        ZStack {
                            RoundedRectangle(cornerRadius: 20).fill(AppTheme.forestBG).shadow(color: AppTheme.forest.opacity(0.25), radius: 16, y: 8)
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text((list?.title ?? "Today's meeting").uppercased()).font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                                    Text("\(present) / \(total)").font(.system(size: 32, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                                    Text("present").font(.system(size: 11)).foregroundStyle(AppTheme.antique)
                                }
                                Spacer()
                                Button(role: .destructive) { close() } label: {
                                    Text("Close").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                        .padding(.horizontal, 16).padding(.vertical, 10)
                                        .background(Color.white.opacity(0.12), in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.25)))
                                }
                            }.padding(20)
                        }
                        Button { showScanner = true } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "qrcode.viewfinder").font(.system(size: 16, weight: .semibold))
                                Text("Scan QR to mark attendance").font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(AppTheme.forestBG, in: RoundedRectangle(cornerRadius: 14))
                            .shadow(color: AppTheme.forest.opacity(0.3), radius: 10, y: 5)
                        }
                        .disabled(list?.closed == true)
                        .opacity(list?.closed == true ? 0.5 : 1)
                        ForEach(list?.members ?? []) { m in
                            HStack(spacing: 12) {
                                Avatar(url: nil, name: m.name, size: 40)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(m.name ?? "").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                    if let c = m.company { Text(c).font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft) }
                                }
                                Spacer()
                                if m.present == true {
                                    HStack(spacing: 4) { Image(systemName: "checkmark.circle.fill"); Text("Present") }
                                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.forest)
                                } else {
                                    HStack(spacing: 4) { Image(systemName: "qrcode"); Text("Awaiting scan") }
                                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(AppTheme.inkSoft)
                                }
                            }
                            .padding(12).background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { events = (try? await session.api.todayEvents(chapterId: session.member?.chapterId)) ?? []; eventId = events.first?.id ?? ""; await loadList() }
        .onChange(of: eventId) { _, _ in Task { await loadList() } }
        .fullScreenCover(isPresented: $showScanner) {
            ScanAttendanceView(meetingId: eventId, onScanned: { Task { await loadList() } })
        }
    }
    private func loadList() async { if !eventId.isEmpty { list = try? await session.api.attendanceList(eventId) } }
    private func close() { Task { @MainActor in try? await session.api.closeAttendance(eventId); dismiss() } }
}

struct AttendanceHistoryView: View {
    @EnvironmentObject var session: Session
    @State private var matrix: AttendanceMatrix?

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("LEADERSHIP · RECORD").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Attendance history").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                    }.padding(.top, 6)

                    if let m = matrix, !m.events.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 0) {
                                    cell("MEMBER", width: 130, header: true)
                                    ForEach(m.events) { e in cell(shortDate(e.startsAt), width: 54, header: true) }
                                }
                                ForEach(Array(m.members.enumerated()), id: \.element.id) { i, mem in
                                    HStack(spacing: 0) {
                                        VStack(alignment: .leading, spacing: 0) {
                                            cell(mem.name ?? "", width: 130)
                                            if !mem.brandOrCompany.isEmpty {
                                                Text(mem.brandOrCompany).font(.system(size: 10)).foregroundStyle(AppTheme.inkSoft).lineLimit(1).padding(.horizontal, 8).frame(width: 130, alignment: .leading)
                                            }
                                        }
                                        ForEach(m.events) { e in
                                            let v = m.grid[mem.id]?[e.id]
                                            statusCell(v)
                                        }
                                    }
                                    .background(i % 2 == 0 ? Color.white.opacity(0.5) : Color.clear)
                                }
                            }
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
                        }
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "calendar").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                            Text("No internal meetings recorded yet.").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
                        }.frame(maxWidth: .infinity).padding(.vertical, 40)
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { matrix = try? await session.api.attendanceMatrix(chapterId: session.member?.chapterId) }
    }
    private func cell(_ t: String, width: CGFloat, header: Bool = false) -> some View {
        Text(t).font(.system(size: header ? 9.5 : 12.5, weight: header ? .bold : .regular, design: header ? .default : .default))
            .tracking(header ? 0.5 : 0)
            .foregroundStyle(header ? AppTheme.antique : AppTheme.ink2)
            .frame(width: width, height: 40, alignment: .leading).padding(.horizontal, 8).lineLimit(1)
    }
    private func statusCell(_ v: String?) -> some View {
        Group {
            if v == "P" { Text("P").foregroundStyle(AppTheme.forest) }
            else if v == "A" { Text("A").foregroundStyle(Color(hex: 0xE01F26)) }
            else { Text("·").foregroundStyle(AppTheme.inkSoft.opacity(0.4)) }
        }
        .font(.system(size: 13, weight: .bold, design: .monospaced))
        .frame(width: 54, height: 40)
    }
    private func shortDate(_ s: String?) -> String {
        guard let s, let d = parseISODate(s) else { return "" }
        let f = DateFormatter(); f.dateFormat = "d MMM"; return f.string(from: d)
    }
}
