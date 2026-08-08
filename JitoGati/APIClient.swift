import Foundation

enum AppConfig {
    // Pointing to the UAT environment for testing (https://uat-34-9-69-227.sslip.io).
    // Swap back to the local backend for active local development:
    //   static let apiBase = "http://127.0.0.1:4000/"
    static let apiBase = "https://uat-34-9-69-227.sslip.io/"
}

enum APIError: Error { case badURL, http(Int), noData }

final class APIClient {
    static let shared = APIClient()
    var token: String?
    // Set by Session so an expired/invalid token can force a sign-out instead of every
    // authenticated call silently failing with 401 and leaving the UI blank.
    var onUnauthorized: (() -> Void)?

    let dec = JSONDecoder()
    let enc = JSONEncoder()

    func data(_ path: String, method: String = "GET", jsonBody: Data? = nil, auth: Bool = false) async throws -> Data {
        guard let url = URL(string: AppConfig.apiBase + path) else { throw APIError.badURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth, let t = token { req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }

        // App-layer encryption on top of TLS: every JSON body is AES-GCM sealed under a
        // per-launch session key negotiated via RSA-OAEP. Degrades to plaintext if the
        // handshake can't complete, so a backend hiccup doesn't take down the whole app.
        if let jsonBody, let (envelope, sessionId) = await SecurityCrypto.shared.encryptBody(jsonBody) {
            req.setValue(sessionId, forHTTPHeaderField: "X-Session-Id")
            req.httpBody = envelope
        } else {
            if let sid = await SecurityCrypto.shared.activeSessionIdIfEstablished() {
                req.setValue(sid, forHTTPHeaderField: "X-Session-Id")
            }
            req.httpBody = jsonBody
        }

        let (rawBody, resp) = try await URLSession.shared.data(for: req)
        let body = await SecurityCrypto.shared.decryptBody(rawBody)
        guard let http = resp as? HTTPURLResponse else { throw APIError.http(0) }
        if auth && http.statusCode == 401 { onUnauthorized?() }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
        return body
    }

    // ---- Auth ----
    func login(email: String, password: String) async throws -> LoginResp {
        try dec.decode(LoginResp.self, from: try await data("api/auth/login", method: "POST", jsonBody: try enc.encode(LoginReq(email: email, password: password))))
    }
    func verify(challengeId: String, code: String) async throws -> LoginResp {
        try dec.decode(LoginResp.self, from: try await data("api/auth/verify-otp", method: "POST", jsonBody: try enc.encode(VerifyReq(challengeId: challengeId, code: code))))
    }
    func changePassword(current: String, new: String) async throws {
        _ = try await data("api/auth/change-password", method: "POST", jsonBody: try enc.encode(ChangePwReq(currentPassword: current, newPassword: new)), auth: true)
    }

    // ---- Directory / cards ----
    func search(_ q: String? = nil) async throws -> [SearchItem] {
        let path = "api/search" + (q.map { "?q=\($0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" } ?? "")
        return try dec.decode(SearchResp.self, from: try await data(path)).results
    }
    func meetings(chapterId: String?) async throws -> [Meeting] {
        let path = "api/meetings" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode([Meeting].self, from: try await data(path))) ?? []
    }
    func inbox(chapterId: String?) async throws -> [Broadcast] {
        let path = "api/broadcasts/inbox" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode([Broadcast].self, from: try await data(path, auth: true))) ?? []
    }
    func myLeads() async throws -> [Lead] {
        (try? dec.decode([Lead].self, from: try await data("api/nfc/my-leads", auth: true))) ?? []
    }
    func card(slug: String) async throws -> CardProfile {
        try dec.decode(CardProfile.self, from: try await data("api/m/\(slug)"))
    }

    // ---- Notifications ----
    func notifications(page: Int = 1) async throws -> [AppNotification] {
        (try? dec.decode([AppNotification].self, from: try await data("api/notifications?page=\(page)", auth: true))) ?? []
    }
    func unreadNotificationCount() async throws -> Int {
        (try? dec.decode(UnreadCountResp.self, from: try await data("api/notifications/unread-count", auth: true)))?.count ?? 0
    }
    func markNotificationRead(_ id: String) async throws { _ = try await data("api/notifications/\(id)/read", method: "POST", auth: true) }
    func markAllNotificationsRead() async throws { _ = try await data("api/notifications/read-all", method: "POST", auth: true) }
    func registerDeviceToken(_ token: String) async throws {
        _ = try await data("api/notifications/device-token", method: "POST", jsonBody: try enc.encode(DeviceTokenReq(token: token, platform: "ios")), auth: true)
    }

    // ---- Setu ----
    func setu(chapterId: String?, status: String) async throws -> [SetuPost] {
        let path = "api/setu?status=\(status)" + (chapterId.map { "&chapterId=\($0)" } ?? "")
        return (try? dec.decode([SetuPost].self, from: try await data(path))) ?? []
    }
    func postSetu(_ b: SetuReq) async throws { _ = try await data("api/setu", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    func setuReplies(_ id: String) async throws -> [SetuReply] {
        (try? dec.decode([SetuReply].self, from: try await data("api/setu/\(id)/replies"))) ?? []
    }
    func replySetu(_ id: String, text: String) async throws { _ = try await data("api/setu/\(id)/replies", method: "POST", jsonBody: try enc.encode(ReplyReq(text: text)), auth: true) }
    func resolveSetu(_ id: String) async throws { _ = try await data("api/setu/\(id)/resolve", method: "POST", auth: true) }

    // ---- Referral ----
    func referral(_ b: ReferralReq) async throws { _ = try await data("api/referrals", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    func networkValue(chapterId: String?) async throws -> Double {
        let path = "api/referrals/network-value" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode(NetworkValueResp.self, from: try await data(path, auth: true)).total?.value) ?? 0
    }
    // Leadership only (server-enforced) — pending/closed referrals with submitter attribution.
    func referralOversight(chapterId: String?) async throws -> ReferralOversightResp? {
        let path = "api/referrals/oversight/all" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return try? dec.decode(ReferralOversightResp.self, from: try await data(path, auth: true))
    }
    // Leadership only (server-enforced) — approves a referral, confirming/overriding its amount.
    func closeReferral(_ id: String, amount: Double) async throws {
        _ = try await data("api/referrals/\(id)/close", method: "PATCH", jsonBody: try enc.encode(CloseReferralReq(amount: amount)), auth: true)
    }

    // ---- Members ----
    func members(chapterId: String?) async throws -> [MemberLite] {
        let path = "api/members" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode([MemberLite].self, from: try await data(path))) ?? []
    }

    // ---- Payments ----
    func dues(memberId: String) async throws -> [PaymentDue] {
        (try? dec.decode([PaymentDue].self, from: try await data("api/payments/dues/\(memberId)", auth: true))) ?? []
    }
    func markPaid(_ id: String) async throws { _ = try await data("api/payments/\(id)/mark-paid", method: "PATCH", auth: true) }
    func confirmPayment(_ id: String) async throws { _ = try await data("api/payments/\(id)/confirm", method: "PATCH", auth: true) }
    func pendingPayments(chapterId: String?) async throws -> [PendingItem] {
        let path = "api/payments/pending" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode(PendingResp.self, from: try await data(path, auth: true)).pending) ?? []
    }
    func requestPayment(_ b: PaymentReq) async throws { _ = try await data("api/payments/request", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    func waivePayment(_ id: String) async throws { _ = try await data("api/payments/\(id)/waive", method: "PATCH", auth: true) }

    // ---- Premium categories (CONVENER / CO_CONVENER / TECHNOLOGY_COORDINATOR only) ----
    func premiumCategories(chapterId: String?) async throws -> [PremiumCategory] {
        let path = "api/premium/categories" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode([PremiumCategory].self, from: try await data(path, auth: true))) ?? []
    }
    func premiumFeatures() async throws -> [FeatureDef] {
        (try? dec.decode(FeaturesResp.self, from: try await data("api/premium/categories/features", auth: true)).features) ?? []
    }
    func createPremiumCategory(_ b: CreateCategoryReq) async throws { _ = try await data("api/premium/categories", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    func updatePremiumCategory(_ id: String, _ b: UpdateCategoryReq) async throws { _ = try await data("api/premium/categories/\(id)", method: "PATCH", jsonBody: try enc.encode(b), auth: true) }
    func deletePremiumCategory(_ id: String) async throws { _ = try await data("api/premium/categories/\(id)", method: "DELETE", auth: true) }
    func assignPremiumMember(categoryId: String, memberId: String) async throws {
        _ = try await data("api/premium/categories/\(categoryId)/members/\(memberId)", method: "POST", auth: true)
    }
    func unassignPremiumMember(memberId: String) async throws {
        _ = try await data("api/premium/categories/members/\(memberId)", method: "DELETE", auth: true)
    }
    func setPremiumCategoryPermission(categoryId: String, feature: String, enabled: Bool) async throws {
        _ = try await data("api/premium/categories/\(categoryId)/permissions/\(feature)", method: "PATCH", jsonBody: try enc.encode(SetCategoryPermissionReq(enabled: enabled)), auth: true)
    }
    func myFeatures() async throws -> [String] {
        struct Resp: Codable { let features: [String] }
        return (try? dec.decode(Resp.self, from: try await data("api/members/me/features", auth: true)).features) ?? []
    }

    // ---- Ads & sponsorship ----
    // Public: serving/tracking/named-sponsors need no auth — ads must render on public digital
    // card pages, and named-sponsor logos on the pre-login screen, before any member is signed in.
    func serveAds(slot: String, chapterId: String? = nil) async throws -> [AdCampaign] {
        let path = "api/ads?slot=\(slot)" + (chapterId.map { "&chapterId=\($0)" } ?? "")
        return (try? dec.decode([AdCampaign].self, from: try await data(path))) ?? []
    }
    func namedSponsorLogos() async throws -> [NamedSponsorLogo] {
        (try? dec.decode([NamedSponsorLogo].self, from: try await data("api/ads/named-sponsors"))) ?? []
    }
    func trackAdImpression(_ id: String) async throws { _ = try await data("api/ads/\(id)/impression", method: "POST") }
    func trackAdClick(_ id: String) async throws { _ = try await data("api/ads/\(id)/click", method: "POST") }

    // ---- Member self-service: pending signup invite, submitting it, own dashboard, deals ----
    func myAdInvite() async throws -> AdSignupInvite? {
        try? dec.decode(AdSignupInvite.self, from: try await data("api/ads/me/invite", auth: true))
    }
    func submitAdSignup(inviteId: String, _ b: SubmitSignupReq) async throws {
        _ = try await data("api/ads/me/invite/\(inviteId)/submit", method: "POST", jsonBody: try enc.encode(b), auth: true)
    }
    func myAdCampaigns() async throws -> [AdCampaignStats] {
        (try? dec.decode([AdCampaignStats].self, from: try await data("api/ads/me/campaigns", auth: true))) ?? []
    }
    func myAdDeals(campaignId: String) async throws -> [AdDeal] {
        (try? dec.decode([AdDeal].self, from: try await data("api/ads/me/campaigns/\(campaignId)/deals", auth: true))) ?? []
    }
    func addAdDeal(campaignId: String, _ b: CreateDealReq) async throws {
        _ = try await data("api/ads/me/campaigns/\(campaignId)/deals", method: "POST", jsonBody: try enc.encode(b), auth: true)
    }
    func uploadAdMedia(_ fileData: Data, filename: String, mime: String) async throws -> (url: String, kind: String) {
        try await uploadMedia(fileData, filename: filename, mime: mime, endpoint: "api/ads/me/upload")
    }

    // Leadership (CONVENER / CO_CONVENER / TECHNOLOGY_COORDINATOR only)
    func adTiers(chapterId: String? = nil) async throws -> [SponsorshipTier] {
        let path = "api/ads/manage/tiers" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode([SponsorshipTier].self, from: try await data(path, auth: true))) ?? []
    }
    func createAdTier(_ b: CreateTierReq) async throws { _ = try await data("api/ads/manage/tiers", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    func updateAdTier(_ id: String, _ b: UpdateTierReq) async throws { _ = try await data("api/ads/manage/tiers/\(id)", method: "PATCH", jsonBody: try enc.encode(b), auth: true) }
    func deleteAdTier(_ id: String) async throws { _ = try await data("api/ads/manage/tiers/\(id)", method: "DELETE", auth: true) }

    func adSponsors() async throws -> [Sponsor] {
        (try? dec.decode([Sponsor].self, from: try await data("api/ads/manage/sponsors", auth: true))) ?? []
    }
    func createAdSponsor(_ b: CreateSponsorReq) async throws -> Sponsor {
        try dec.decode(Sponsor.self, from: try await data("api/ads/manage/sponsors", method: "POST", jsonBody: try enc.encode(b), auth: true))
    }

    func adCampaigns(tierId: String? = nil) async throws -> [AdCampaign] {
        let path = "api/ads/manage/campaigns" + (tierId.map { "?tierId=\($0)" } ?? "")
        return (try? dec.decode([AdCampaign].self, from: try await data(path, auth: true))) ?? []
    }
    func createAdCampaign(_ b: CreateCampaignReq) async throws { _ = try await data("api/ads/manage/campaigns", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    // No payment gateway: this is where leadership confirms the offline payment and commits to a run window.
    func activateAdCampaign(_ id: String, startsAt: String, endsAt: String) async throws {
        _ = try await data("api/ads/manage/campaigns/\(id)/activate", method: "POST", jsonBody: try enc.encode(ActivateCampaignReq(startsAt: startsAt, endsAt: endsAt)), auth: true)
    }
    func pauseAdCampaign(_ id: String) async throws { _ = try await data("api/ads/manage/campaigns/\(id)/pause", method: "POST", auth: true) }
    func resumeAdCampaign(_ id: String) async throws { _ = try await data("api/ads/manage/campaigns/\(id)/resume", method: "POST", auth: true) }
    func deleteAdCampaign(_ id: String) async throws { _ = try await data("api/ads/manage/campaigns/\(id)", method: "DELETE", auth: true) }
    func uploadAdCreative(_ fileData: Data, filename: String, mime: String) async throws -> (url: String, kind: String) {
        try await uploadMedia(fileData, filename: filename, mime: mime, endpoint: "api/ads/manage/upload")
    }

    func adInvites(status: String? = nil) async throws -> [AdSignupInvite] {
        let path = "api/ads/manage/invites" + (status.map { "?status=\($0)" } ?? "")
        return (try? dec.decode([AdSignupInvite].self, from: try await data(path, auth: true))) ?? []
    }
    func createAdInvite(_ b: CreateInviteReq) async throws { _ = try await data("api/ads/manage/invites", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    func adsOverview() async throws -> AdsOverview? {
        try? dec.decode(AdsOverview.self, from: try await data("api/ads/manage/overview", auth: true))
    }

    // ---- Announcements ----
    func postBroadcast(_ b: BroadcastReq) async throws { _ = try await data("api/broadcasts", method: "POST", jsonBody: try enc.encode(b), auth: true) }

    // ---- Attendance ----
    func todayEvents(chapterId: String?) async throws -> [TodayEvent] {
        let path = "api/meetings/today" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode(TodayResp.self, from: try await data(path, auth: true)).events) ?? []
    }
    func attendanceList(_ id: String) async throws -> AttendanceList? {
        try? dec.decode(AttendanceList.self, from: try await data("api/meetings/\(id)/attendance-list", auth: true))
    }
    func closeAttendance(_ id: String) async throws { _ = try await data("api/meetings/\(id)/close-attendance", method: "POST", auth: true) }
    func attendanceMatrix(chapterId: String?) async throws -> AttendanceMatrix? {
        let path = "api/meetings/attendance-matrix" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return try? dec.decode(AttendanceMatrix.self, from: try await data(path, auth: true))
    }
    // My personal one-time QR for a referral meeting — auto-issued server-side on first fetch.
    func myMeetingQr(_ meetingId: String) async throws -> MeetingQrCode {
        try dec.decode(MeetingQrCode.self, from: try await data("api/meetings/\(meetingId)/my-qr", auth: true))
    }
    // Leadership-only: scan another member's QR to mark them physically present.
    func scanMeetingAttendance(token: String) async throws -> ScanResp {
        try dec.decode(ScanResp.self, from: try await data("api/meetings/scan", method: "POST", jsonBody: try enc.encode(ScanReq(token: token)), auth: true))
    }
    // ---- Messaging ----
    func threads() async throws -> [MsgThread] {
        let raw = try await data("api/messages/threads", auth: true)
        return (try? dec.decode(ThreadsResp.self, from: raw).threads) ?? []
    }
    func messagesWith(memberId: String) async throws -> [ChatMessage] {
        let raw = try await data("api/messages/with/\(memberId)", auth: true)
        return (try? dec.decode(ThreadResp.self, from: raw).messages) ?? []
    }
    func resolveMember(slug: String) async throws -> ThreadMember? {
        try? dec.decode(ThreadMember.self, from: try await data("api/messages/resolve/\(slug)", auth: true))
    }
    func sendMessage(toId: String?, toSlug: String?, body: String, kind: String = "TEXT", mediaUrl: String? = nil, meta: String? = nil) async throws {
        // Resolve slug to ID if needed
        var resolvedToId = toId
        if resolvedToId == nil, let slug = toSlug {
            resolvedToId = (try? await resolveMember(slug: slug))?.id
        }
        guard let finalId = resolvedToId else { return }
        _ = try await data("api/messages", method: "POST", jsonBody: try enc.encode(SendMsgReq(toId: finalId, toSlug: nil, body: body, kind: kind, mediaUrl: mediaUrl, meta: meta)), auth: true)
    }
    func deleteThread(memberId: String) async throws {
        _ = try await data("api/messages/with/\(memberId)", method: "DELETE", auth: true)
    }
    private func multipartUpload(_ fileData: Data, filename: String, mime: String, endpoint: String) async throws -> Data {
        let boundary = "Boundary-\(UUID().uuidString)"
        let crlf = "\r\n"
        var req = URLRequest(url: URL(string: AppConfig.apiBase + endpoint)!)
        req.httpMethod = "POST"
        if let t = token { req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        body.append("--\(boundary)\(crlf)".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\(crlf)".data(using: .utf8)!)
        body.append("Content-Type: \(mime)\(crlf)\(crlf)".data(using: .utf8)!)
        body.append(fileData)
        body.append("\(crlf)--\(boundary)--\(crlf)".data(using: .utf8)!)
        req.httpBody = body
        let (respData, _) = try await URLSession.shared.data(for: req)
        return respData
    }
    // Multipart upload -> returns the stored URL ("/api/uploads/..")
    func uploadData(_ fileData: Data, filename: String, mime: String, endpoint: String = "api/members/upload") async throws -> String {
        struct UploadResp: Codable { let url: String }
        return try dec.decode(UploadResp.self, from: try await multipartUpload(fileData, filename: filename, mime: mime, endpoint: endpoint)).url
    }
    // Same, but for endpoints that sniff image-vs-video (ad creatives) and report which they stored.
    func uploadMedia(_ fileData: Data, filename: String, mime: String, endpoint: String) async throws -> (url: String, kind: String) {
        struct UploadResp: Codable { let url: String; let kind: String }
        let r = try dec.decode(UploadResp.self, from: try await multipartUpload(fileData, filename: filename, mime: mime, endpoint: endpoint))
        return (r.url, r.kind)
    }

    // ---- Leadership tools ----
    func loginLog() async throws -> [LoginEvent] {
        (try? dec.decode([LoginEvent].self, from: try await data("api/admin/login-log", auth: true))) ?? []
    }
    func adminSummary() async throws -> AdminSummary? {
        try? dec.decode(AdminSummary.self, from: try await data("api/admin/summary", auth: true))
    }
    func auditLog() async throws -> [AuditEntry] {
        (try? dec.decode([AuditEntry].self, from: try await data("api/admin/audit", auth: true))) ?? []
    }
    func features() async throws -> [FeatureDef] {
        (try? dec.decode(FeaturesResp.self, from: try await data("api/admin/features", auth: true)).features) ?? []
    }
    func accessList(_ feature: String) async throws -> [AccessMember] {
        (try? dec.decode(AccessResp.self, from: try await data("api/admin/access/\(feature)", auth: true)).members) ?? []
    }
    func grantAccess(feature: String, phone: String) async throws {
        _ = try await data("api/admin/access/grant", method: "POST", jsonBody: try enc.encode(AccessReq(feature: feature, phone: phone)), auth: true)
    }
    func grantByMemberId(feature: String, memberId: String) async throws {
        struct Req: Codable { let feature: String; let memberId: String }
        _ = try await data("api/admin/access/grant-by-id", method: "POST", jsonBody: try enc.encode(Req(feature: feature, memberId: memberId)), auth: true)
    }
    func revokeAccess(feature: String, phone: String) async throws {
        _ = try await data("api/admin/access/revoke", method: "POST", jsonBody: try enc.encode(AccessReq(feature: feature, phone: phone)), auth: true)
    }
    func nfcCards() async throws -> [NfcCard] {
        (try? dec.decode(NfcCardsResp.self, from: try await data("api/nfc/cards", auth: true)).cards) ?? []
    }
    func issueCard(memberId: String) async throws { _ = try await data("api/nfc/issue", method: "POST", jsonBody: try enc.encode(IssueCardReq(memberId: memberId)), auth: true) }
    func revokeCard(_ id: String) async throws { _ = try await data("api/nfc/\(id)/revoke", method: "POST", auth: true) }
    func pendingEdits(chapterId: String?) async throws -> [PendingEdit] {
        let path = "api/members/pending-edits" + (chapterId.map { "?chapterId=\($0)" } ?? "")
        return (try? dec.decode([PendingEdit].self, from: try await data(path, auth: true))) ?? []
    }
    func approveEdit(_ id: String) async throws { _ = try await data("api/members/pending-edits/\(id)/approve", method: "POST", auth: true) }
    func rejectEdit(_ id: String) async throws { _ = try await data("api/members/pending-edits/\(id)/reject", method: "POST", auth: true) }
    func createMember(_ b: OnboardReq) async throws { _ = try await data("api/members", method: "POST", jsonBody: try enc.encode(b), auth: true) }
    // Upload a file (photo/doc) and return the server URL path
    func uploadFile(_ imageData: Data, filename: String = "attachment.jpg") async throws -> String {
        try await uploadData(imageData, filename: filename, mime: "application/octet-stream")
    }

    func createMeeting(chapterId: String, title: String, location: String, startsAt: String, category: MeetingCategory) async throws {
        struct Req: Codable { let chapterId: String; let title: String; let location: String; let startsAt: String; let type: String; let category: String }
        _ = try await data("api/meetings", method: "POST", jsonBody: try enc.encode(Req(chapterId: chapterId, title: title, location: location, startsAt: startsAt, type: "INTERNAL", category: category.rawValue)), auth: true)
    }

    func requestCallback(slug: String, name: String, phone: String, company: String, interests: [String] = [], campaignId: String? = nil) async throws {
        let req = LeadReq(name: name, phone: phone, company: company, interests: interests.isEmpty ? nil : interests.joined(separator: ","), campaignId: campaignId)
        _ = try await data("api/m/\(slug)/lead", method: "POST", jsonBody: try enc.encode(req))
    }
}

// Turns a relative API path (e.g. "/api/uploads/x.jpg") into an absolute URL for AsyncImage.
func mediaURL(_ raw: String?) -> URL? {
    guard let raw, !raw.isEmpty else { return nil }
    if raw.hasPrefix("http") { return URL(string: raw) }
    let base = AppConfig.apiBase.hasSuffix("/") ? String(AppConfig.apiBase.dropLast()) : AppConfig.apiBase
    let full = base + (raw.hasPrefix("/") ? raw : "/" + raw)
    guard let encoded = full.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return URL(string: full) }
    return URL(string: encoded)
}
