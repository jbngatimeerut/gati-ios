import Foundation

let isoFormatter: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()
let isoFormatterFallback: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f
}()
func parseISODate(_ string: String) -> Date? {
    return isoFormatter.date(from: string) ?? isoFormatterFallback.date(from: string)
}

// ===== Auth =====
struct LoginReq: Codable { let email: String; let password: String }
struct VerifyReq: Codable { let challengeId: String; let code: String }
struct ChangePwReq: Codable { let currentPassword: String; let newPassword: String }

struct Member: Codable, Identifiable {
    var id: String { memberId ?? slug ?? UUID().uuidString }
    let memberId: String?
    let name: String?
    let role: String?
    let slug: String?
    let chapterId: String?
    let photoUrl: String?
    let premiumColor: String?
    enum CodingKeys: String, CodingKey { case memberId = "id", name, role, slug, chapterId, photoUrl, premiumColor }
}

struct LoginResp: Codable {
    let otpRequired: Bool?
    let accessToken: String?
    let member: Member?
    let challengeId: String?
    let sentTo: String?
}

// ===== Directory / cards =====
struct ChapterMini: Codable { let city: String?; let brandName: String?; let photoUrl: String? }
struct MiniMember: Codable { let name: String?; let company: String?; let slug: String?; let brandName: String?; let photoUrl: String?; let premiumColor: String? }

struct SearchItem: Codable, Identifiable {
    var id: String { slug ?? UUID().uuidString }
    let name: String?; let slug: String?; let company: String?; let brandName: String?; let photoUrl: String?; let category: String?; let subCategory: String?
    let verified: Bool?; let isLeader: Bool?; let roleLabel: String?
    let chapter: ChapterMini?
    let labels: String?
    let premiumColor: String?
    let paymentDue: Bool?
    let paymentOverdue: Bool?
    var displayBrand: String { (brandName?.isEmpty == false ? brandName : company) ?? "" }
}
struct SearchResp: Codable { let results: [SearchItem] }

enum MeetingCategory: String, Codable, CaseIterable {
    case referral = "REFERRAL"
    case northZone = "NORTH_ZONE"
    case interchapter = "INTERCHAPTER"
    var label: String {
        switch self {
        case .referral: return "Gati Referral Meeting"
        case .northZone: return "North Zone Meeting"
        case .interchapter: return "InterChapter / Zone Meeting"
        }
    }
    // Only referral meetings track attendance at all — everything else is informational.
    var tracksAttendance: Bool { self == .referral }
}
struct Meeting: Codable, Identifiable {
    let id: String
    let title: String?; let startsAt: String?; let location: String?; let type: String?
    let category: MeetingCategory?
}
struct Broadcast: Codable, Identifiable {
    var id: String { (title ?? "") + (createdAt ?? UUID().uuidString) }
    let title: String?; let body: String?; let message: String?; let text: String?
    let createdAt: String?; let senderName: String?; let senderRole: String?
}
struct Lead: Codable, Identifiable {
    var id: String { (name ?? "") + (phone ?? "") + (createdAt ?? UUID().uuidString) }
    let name: String?; let company: String?; let phone: String?; let email: String?; let createdAt: String?
}
struct CardProfile: Codable {
    let name: String?; let company: String?; let brandName: String?; let photoUrl: String?; let category: String?
    let subCategory: String?; let about: String?; let phone: String?; let whatsapp: String?
    let email: String?; let website: String?; let coverUrl: String?; let verified: Bool?
    let slug: String?; let chapterCity: String?; let chapterBrand: String?
    let productImages: StringList?
    let labels: String?
    let premiumColor: String?
}

// ===== Flexible number (Prisma Decimal arrives as String or number) =====
struct FlexAmount: Codable {
    let value: Double
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) { value = d }
        else if let s = try? c.decode(String.self), let d = Double(s) { value = d }
        else { value = 0 }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
    var inr: String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0
        return "₹" + (f.string(from: NSNumber(value: value)) ?? "\(Int(value))")
    }
}

// ===== Setu =====
struct SetuPost: Codable, Identifiable {
    let id: String
    let type: String?; let category: String?; let text: String?; let status: String?; let memberId: String?
    let createdAt: String?
    let member: MiniMember?
}
struct SetuReply: Codable, Identifiable { let id: String; let memberName: String?; let text: String?; let photoUrl: String?; let slug: String?; let createdAt: String?; let premiumColor: String? }
struct SetuReq: Codable { let chapterId: String; let type: String; let category: String; let text: String }
struct ReplyReq: Codable { let text: String }

// ===== Referral =====
struct ReferralReq: Codable { let chapterId: String; let toMemberId: String; let contactName: String; let detail: String; let amount: Double? }
struct CloseReferralReq: Codable { let amount: Double }
struct ReferralRow: Codable, Identifiable {
    let id: String
    let contactName: String?
    let detail: String?
    let status: String?
    let closedAmount: FlexAmount?
    let createdAt: String?
    let from: MiniMember?
    let to: MiniMember?
}
struct ReferralOversightResp: Codable {
    struct Totals: Codable { let count: Int; let closed: Int; let totalClosed: FlexAmount? }
    let totals: Totals
    let rows: [ReferralRow]
}
struct NetworkValueResp: Codable { let total: FlexAmount? }

// ===== Members list =====
struct MemberLite: Codable, Identifiable { let id: String; let name: String?; let company: String?; let brandName: String?; let photoUrl: String?; let premiumColor: String? }

// ===== Payments =====
struct PaymentDue: Codable, Identifiable {
    let id: String
    let note: String?; let upiId: String?; let bankDetails: String?; let status: String?; let memberPaid: Bool?
    let amountInr: FlexAmount?
    let dueAt: String?
    // No deadline at all -> today's existing immediate-block behavior. A future deadline is a
    // grace period (not blocking yet); a past one means the member is already restricted.
    var isOverdue: Bool { guard let d = dueAt, let date = parseISODate(d) else { return false }; return date < Date() }
}
struct PendingItem: Codable, Identifiable { let id: String; let note: String?; let amountInr: FlexAmount?; let member: MemberLite? }
struct PendingResp: Codable { let pending: [PendingItem] }
struct PaymentReq: Codable {
    let chapterId: String; let memberIds: [String]; let type: String
    let amountInr: Double; let note: String; let upiId: String; let bankDetails: String
    let dueAt: String?
}

// ===== Announcements =====
struct BroadcastReq: Codable { let chapterId: String; let scope: String; let kind: String; let title: String; let body: String }

// ===== Attendance =====
struct TodayEvent: Codable, Identifiable { let id: String; let title: String?; let startsAt: String?; let location: String? }
struct TodayResp: Codable { let events: [TodayEvent] }
struct AttMember: Codable, Identifiable { let id: String; let name: String?; let company: String?; let present: Bool? }
struct AttendanceList: Codable { let title: String?; let startsAt: String?; let closed: Bool?; let members: [AttMember] }
struct MatrixEvent: Codable, Identifiable { let id: String; let title: String?; let startsAt: String? }
struct MatrixMember: Codable, Identifiable {
    let id: String; let name: String?; let company: String?; let brandName: String?; let photoUrl: String?; let premiumColor: String?
    // Brand name if the member has one, otherwise falls back to company — never both, matching
    // how the digital card displays it.
    var brandOrCompany: String { (brandName?.isEmpty == false ? brandName : company) ?? "" }
}
struct AttendanceMatrix: Codable { let events: [MatrixEvent]; let members: [MatrixMember]; let grid: [String: [String: String]] }

// ===== QR-based attendance =====
struct MeetingQrCode: Codable {
    let id: String; let meetingId: String; let memberId: String; let token: String
    let used: Bool; let usedAt: String?
}
struct ScanReq: Codable { let token: String }
struct ScanResp: Codable { let ok: Bool; let member: MiniMember? }

// ===== Realtime notifications (cross-domain: setu, referrals, approvals, leads, broadcasts, cards) =====
// Mirrors the Notification row from gati-platform/api (realtime/notifications.service.ts) — the
// same shape arrives both from GET /notifications (history) and live over the socket, so one
// struct covers both.
struct AppNotification: Codable, Identifiable, Equatable {
    let id: String
    let type: String
    let title: String
    let body: String?
    let entityType: String?
    let entityId: String?
    var readAt: String?
    let createdAt: String?
}
struct UnreadCountResp: Codable { let count: Int }
struct DeviceTokenReq: Codable { let token: String; let platform: String }


// ===== Flexible list (comma-string or array) =====
struct StringList: Codable {
    let items: [String]
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let arr = try? c.decode([String].self) { items = arr }
        else if let str = try? c.decode(String.self) {
            items = str.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        } else { items = [] }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(items) }
}

// ===== Messaging =====

// Accepts ISO date strings from JSON (backend sends dates as ISO strings)
struct FlexDate: Codable {
    let value: String?
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let s = try? container.decode(String.self) { value = s }
        else { value = nil }
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

struct ThreadMember: Codable { let id: String?; let name: String?; let slug: String?; let photoUrl: String?; let premiumColor: String? }
struct MsgThread: Codable, Identifiable {
    var id: String { member?.id ?? member?.slug ?? UUID().uuidString }
    let member: ThreadMember?; let last: String?; let unread: Int?; let at: FlexDate?
    var atString: String? { at?.value }
}
struct ThreadsResp: Codable { let threads: [MsgThread] }
struct ThreadResp: Codable { let member: ThreadMember?; let messages: [ChatMessage] }
struct ChatMessage: Codable, Identifiable { let id: String; let body: String?; let mine: Bool?; let createdAt: String?; let kind: String?; let mediaUrl: String?; let meta: String?; let readAt: String? }
struct SendMsgReq: Codable { let toId: String?; let toSlug: String?; let body: String; let kind: String?; let mediaUrl: String?; let meta: String? }


// ===== Leadership tools =====
struct LoginEvent: Codable, Identifiable {
    var id: String { (actorName ?? "") + (createdAt ?? UUID().uuidString) }
    let action: String?; let ip: String?; let createdAt: String?; let actorName: String?
    let member: MiniMember?
}
struct FeatureDef: Codable, Identifiable { var id: String { key }; let key: String; let label: String; let description: String?; let count: Int? }
struct AdminSummary: Codable {
    let chapters: Int?; let members: Int?; let verified: Int?; let verifiedPct: Int?
    let openSetu: Int?; let liveAds: Int?; let orders: Int?; let closedBusiness: Double?
}
struct AuditEntry: Codable, Identifiable {
    var id: String { _id ?? UUID().uuidString }
    let _id: String?
    let actorName: String?; let role: String?; let action: String?; let entity: String?
    let summary: String?; let ip: String?; let createdAt: String?
    enum CodingKeys: String, CodingKey { case _id = "id", actorName, role, action, entity, summary, ip, createdAt }
}
struct FeaturesResp: Codable { let features: [FeatureDef] }
struct AccessMember: Codable, Identifiable { var id: String { (slug ?? "") + (phone ?? "") }; let name: String?; let phone: String?; let company: String?; let slug: String? }
struct AccessResp: Codable { let feature: String; let members: [AccessMember] }
struct AccessReq: Codable { let feature: String; let phone: String }

struct NfcCard: Codable, Identifiable { let id: String; let status: String?; let issuedAt: String?; let lastTapAt: String?; let memberId: String?; let member: MiniMember? }
struct NfcCardsResp: Codable { let cards: [NfcCard] }
struct IssueCardReq: Codable { let memberId: String }

struct PendingEdit: Codable, Identifiable { let id: String; let memberName: String?; let data: [String: String]?; let createdAt: String? }

struct OnboardReq: Codable {
    let name: String; let phone: String; let email: String; let company: String
    let brandName: String; let category: String; let subCategory: String; let about: String; let website: String
}

struct LeadReq: Codable { let name: String; let phone: String; let company: String; let interests: String?; let campaignId: String? }

// ===== Premium membership categories =====
struct CategoryPermission: Codable, Identifiable {
    var id: String { feature }
    let feature: String; let enabled: Bool
}
struct PremiumCategoryMember: Codable, Identifiable {
    let id: String; let name: String?; let slug: String?; let photoUrl: String?; let company: String?; let brandName: String?
}
struct PremiumCategory: Codable, Identifiable {
    let id: String
    let name: String
    let priority: Int
    let color: String
    let active: Bool
    let permissions: [CategoryPermission]?
    let members: [PremiumCategoryMember]?
}
struct CreateCategoryReq: Codable { let chapterId: String?; let name: String; let priority: Int; let color: String }
struct UpdateCategoryReq: Codable { let name: String?; let priority: Int?; let color: String?; let active: Bool? }
struct SetCategoryPermissionReq: Codable { let enabled: Bool }

// ===== Ads & sponsorship =====
struct SponsorshipTier: Codable, Identifiable {
    let id: String; let name: String; let priority: Int; let color: String; let active: Bool
}
struct SponsorMemberRef: Codable { let id: String; let slug: String; let name: String }
struct Sponsor: Codable, Identifiable {
    let id: String; let name: String; let contact: String?; let memberId: String?
    let member: SponsorMemberRef?
}
// Shared by every campaign shape the API returns — leadership listings never populate linkUrl/
// linkIsProfile (only the public serve/named-sponsors endpoints compute those), and public
// listings never populate sponsorId/chapterId, so every field beyond `id`/`title`/`slot`/`status`
// is optional and simply comes back nil where the endpoint doesn't provide it.
struct AdCampaign: Codable, Identifiable {
    let id: String; let sponsorId: String?; let tierId: String?; let slot: String
    let title: String; let imageUrl: String?; let videoUrl: String?; let logoUrl: String?
    let targetUrl: String?; let status: String
    let startsAt: String?; let endsAt: String?; let impressions: Int; let clicks: Int
    let sponsor: Sponsor?; let tier: SponsorshipTier?
    let linkUrl: String?; let linkIsProfile: Bool?
}
struct NamedSponsorLogo: Codable, Identifiable {
    let id: String; let name: String; let logoUrl: String?; let tierName: String?
    let linkUrl: String?; let linkIsProfile: Bool
}

struct CreateTierReq: Codable { let chapterId: String?; let name: String; let priority: Int; let color: String }
struct UpdateTierReq: Codable { let name: String?; let priority: Int?; let color: String?; let active: Bool? }
struct CreateSponsorReq: Codable { let name: String; let contact: String?; let memberId: String? }
struct CreateCampaignReq: Codable {
    let tierId: String?; let chapterId: String?; let sponsorId: String; let slot: String
    let title: String; let imageUrl: String?; let videoUrl: String?; let logoUrl: String?
    let targetUrl: String?; let startsAt: String?; let endsAt: String?
}
struct ActivateCampaignReq: Codable { let startsAt: String; let endsAt: String }

// ---- Signup invites (leadership -> a specific member, deadline-bound, no payment gateway) ----
struct InviteMemberRef: Codable, Identifiable { let id: String; let name: String; let slug: String?; let company: String? }
struct AdSignupInvite: Codable, Identifiable {
    let id: String; let memberId: String; let tierId: String?; let deadline: String; let status: String
    let campaignId: String?; let createdAt: String; let submittedAt: String?
    let tier: SponsorshipTier?; let member: InviteMemberRef?
}
struct CreateInviteReq: Codable { let memberId: String; let tierId: String?; let deadline: String }
struct SubmitSignupReq: Codable {
    let slot: String; let title: String; let imageUrl: String?; let videoUrl: String?
    let logoUrl: String?; let targetUrl: String?
}

// ---- Deals (self-reported closed business) + performance dashboards ----
struct AdDeal: Codable, Identifiable { let id: String; let campaignId: String; let amountInr: Double; let note: String?; let createdAt: String }
struct CreateDealReq: Codable { let amountInr: Double; let note: String? }
struct AdCampaignStats: Codable, Identifiable {
    let id: String; let title: String; let slot: String; let status: String; let tierName: String?
    let imageUrl: String?; let videoUrl: String?; let logoUrl: String?
    let startsAt: String?; let endsAt: String?; let daysRemaining: Int?
    let impressions: Int; let clicks: Int; let ctr: Double
    let leadsCount: Int; let dealsCount: Int; let dealsTotalInr: Double
    let sponsorName: String?
}
struct AdsOverviewTotals: Codable {
    let activeCampaigns: Int; let pendingApproval: Int; let impressions: Int; let clicks: Int; let leads: Int; let revenueInr: Double
}
struct AdsOverview: Codable { let totals: AdsOverviewTotals; let campaigns: [AdCampaignStats] }
