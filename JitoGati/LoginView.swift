import SwiftUI

struct LoginView: View {
    @EnvironmentObject var session: Session
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var challengeId: String? = nil
    @State private var otpDigits: [String] = Array(repeating: "", count: 6)
    @State private var sentTo = ""
    @State private var loading = false
    @State private var error: String?
    @State private var secondsLeft = 300
    @State private var timerTask: Task<Void, Never>?
    @State private var showForgotInfo = false
    @FocusState private var focusedOTPIndex: Int?

    private var code: String { otpDigits.joined() }
    private var timeString: String { String(format: "%02d:%02d", secondsLeft / 60, secondsLeft % 60) }
    private var spectrum: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xE23B3B), Color(hex: 0xF39200), Color(hex: 0xF4C400), Color(hex: 0x3FA535), Color(hex: 0x2E6BD6), Color(hex: 0x6E3BB0)], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 340)
                .foregroundStyle(AppTheme.forest.opacity(0.05))
                .rotationEffect(.degrees(-12)).offset(x: 150, y: -260).ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    Spacer().frame(height: 50)
                    header
                    SponsorLogoStrip()
                    if challengeId == nil { signInCard } else { otpCard }
                    footer
                    Spacer().frame(height: 30)
                }
                .padding(.horizontal, 24)
            }
        }
        .onDisappear { timerTask?.cancel() }
    }

    // MARK: Header
    private var header: some View {
        VStack(spacing: 10) {
            Image("GatiLogo").resizable().scaledToFit().frame(height: 72)
            Text("JAIN BUSINESS NETWORK").font(.system(size: 10.5, weight: .bold)).tracking(2.4).foregroundStyle(AppTheme.inkSoft)
            Rectangle().fill(spectrum).frame(width: 90, height: 3).clipShape(Capsule())
        }
        .padding(.bottom, 34)
    }

    // MARK: Sign-in card
    private var signInCard: some View {
        EntryCard(icon: "person.badge.key", title: "MEMBER SIGN IN") {
            Text("Welcome back! Please sign in to continue.")
                .font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft).padding(.bottom, 2)

            fieldLabel("EMAIL ADDRESS")
            FormField(placeholder: "you@example.com", text: $email, icon: "envelope", keyboard: .emailAddress)

            fieldLabel("PASSWORD").padding(.top, 4)
            passwordField

            HStack {
                Spacer()
                Button { showForgotInfo = true } label: {
                    Text("Forgot password?").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.forest)
                }
            }

            if let error { errorBanner(error) }

            SubmitButton(title: "Sign in", icon: "arrow.right", busy: loading, enabled: true) { submit() }
                .padding(.top, 4)

            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill").font(.system(size: 11)).foregroundStyle(AppTheme.antique)
                Text("Secure. Private. Trusted by JBN members.").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .center).padding(.top, 4)
        }
        .alert("Reset your password", isPresented: $showForgotInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Contact your chapter leadership to reset your password.")
        }
    }

    private var passwordField: some View {
        HStack(spacing: 9) {
            Image(systemName: "lock").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
            Group {
                if showPassword {
                    TextField("", text: $password, prompt: Text("Enter your password").foregroundStyle(AppTheme.inkSoft.opacity(0.65)))
                } else {
                    SecureField("", text: $password, prompt: Text("Enter your password").foregroundStyle(AppTheme.inkSoft.opacity(0.65)))
                }
            }
            Button { showPassword.toggle() } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
            }
        }
        .font(.system(size: 14.5)).foregroundStyle(AppTheme.ink2)
        .padding(.horizontal, 13).padding(.vertical, 13)
        .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
    }

    // MARK: OTP card
    private var otpCard: some View {
        EntryCard(icon: "checkmark.shield", title: "ONE-TIME CODE") {
            Button { back() } label: {
                HStack(spacing: 5) { Image(systemName: "chevron.left"); Text("Back") }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest)
            }
            Text("Verify it's you").font(.system(size: 22, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2).padding(.top, 6)
            Text("Enter the 6-digit code sent to \(sentTo)").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)

            otpBoxes.padding(.vertical, 6)

            HStack(spacing: 6) {
                Text("Code expires in").font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)
                Text(timeString).font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(secondsLeft <= 30 ? Color(hex: 0xE01F26) : AppTheme.forest)
            }
            .frame(maxWidth: .infinity, alignment: .center)

            if let error { errorBanner(error) }

            SubmitButton(title: "Verify & continue", icon: "arrow.right", busy: loading, enabled: code.count == 6) { submit() }

            HStack(spacing: 4) {
                Text("Didn't receive the code?").font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)
                Button("Resend OTP") { resend() }.font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.forest)
            }
            .frame(maxWidth: .infinity, alignment: .center)

            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill").font(.system(size: 14)).foregroundStyle(AppTheme.antique)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Your security is our priority").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                    Text("We never share your information.").font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
                }
            }.padding(.top, 6)
        }
    }

    private var otpBoxes: some View {
        HStack(spacing: 8) {
            ForEach(0..<6, id: \.self) { i in
                TextField("", text: otpBinding(i))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(AppTheme.ink2)
                    .frame(width: 44, height: 52)
                    .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(focusedOTPIndex == i ? AppTheme.forest : AppTheme.line2, lineWidth: focusedOTPIndex == i ? 1.5 : 1))
                    .focused($focusedOTPIndex, equals: i)
            }
        }
    }
    private func otpBinding(_ i: Int) -> Binding<String> {
        Binding(
            get: { otpDigits[i] },
            set: { newValue in
                let filtered = newValue.filter { $0.isNumber }
                if filtered.isEmpty {
                    otpDigits[i] = ""
                    if i > 0 { focusedOTPIndex = i - 1 }
                } else if filtered.count == 1 {
                    otpDigits[i] = filtered
                    if i < 5 { focusedOTPIndex = i + 1 }
                } else {
                    // Pasted a full code across boxes
                    let chars = Array(filtered.prefix(6 - i))
                    for (offset, ch) in chars.enumerated() { otpDigits[i + offset] = String(ch) }
                    focusedOTPIndex = min(i + chars.count, 5)
                }
            }
        )
    }

    // MARK: Shared bits
    private func fieldLabel(_ t: String) -> some View {
        Text(t).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
    }
    private func errorBanner(_ msg: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color(hex: 0xE01F26))
            Text(msg).font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.ink2)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color(hex: 0xE01F26).opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0xE01F26).opacity(0.25)))
    }
    private var footer: some View {
        Text("© \(currentYear) JBN GATI. All rights reserved.")
            .font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
            .padding(.top, 26)
    }
    private var currentYear: String {
        let f = DateFormatter(); f.dateFormat = "yyyy"; return f.string(from: Date())
    }

    // MARK: Actions
    private func back() {
        challengeId = nil; otpDigits = Array(repeating: "", count: 6); error = nil; timerTask?.cancel()
    }
    private func startTimer() {
        timerTask?.cancel()
        secondsLeft = 300
        timerTask = Task { @MainActor in
            while secondsLeft > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                secondsLeft -= 1
            }
        }
    }
    private func submit() {
        error = nil; loading = true
        Task { @MainActor in
            do {
                if challengeId == nil {
                    let r = try await session.api.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
                    if r.otpRequired == true {
                        challengeId = r.challengeId; sentTo = r.sentTo ?? ""
                        startTimer(); focusedOTPIndex = 0
                    } else if let t = r.accessToken, let m = r.member { session.save(token: t, member: m) }
                } else {
                    let r = try await session.api.verify(challengeId: challengeId ?? "", code: code)
                    if let t = r.accessToken, let m = r.member { session.save(token: t, member: m) }
                }
            } catch {
                if challengeId == nil {
                    self.error = "Sign in failed. Check your details and try again."
                } else {
                    self.error = "Invalid code. Please try again."
                    otpDigits = Array(repeating: "", count: 6); focusedOTPIndex = 0
                }
            }
            loading = false
        }
    }
    private func resend() {
        error = nil
        Task { @MainActor in
            do {
                let r = try await session.api.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
                if r.otpRequired == true {
                    challengeId = r.challengeId; sentTo = r.sentTo ?? ""
                    otpDigits = Array(repeating: "", count: 6); focusedOTPIndex = 0
                    startTimer()
                }
            } catch { self.error = "Could not resend — try again." }
        }
    }
}
