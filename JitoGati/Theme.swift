import SwiftUI
import UIKit

extension Color {
    init(hex: UInt) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
    // Parses a "#RRGGBB"/"RRGGBB" string, e.g. a premium category color from the backend.
    // Returns nil for anything malformed rather than guessing, so callers can fall back cleanly.
    init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt(s, radix: 16) else { return nil }
        self.init(hex: value)
    }
    // The reverse of hexString — used to send a ColorPicker's selection back to the API.
    var hexString: String {
        let c = UIColor(self).cgColor.components ?? [0, 0, 0]
        let r = Int((c.count > 0 ? c[0] : 0) * 255), g = Int((c.count > 1 ? c[1] : 0) * 255), b = Int((c.count > 2 ? c[2] : 0) * 255)
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

enum AppTheme {
    // ---- Legacy navy tokens (screens not yet re-themed still use these) ----
    static let navy      = Color(hex: 0x0C1436)
    static let navyDeep  = Color(hex: 0x070C1F)
    static let navyCard  = Color(hex: 0x14224F)
    static let gold      = Color(hex: 0xF5B301)
    static let goldLite  = Color(hex: 0xFFC94D)
    static let ink       = Color(hex: 0x14205A)
    static var bg: LinearGradient { LinearGradient(colors: [navy, navyDeep], startPoint: .top, endPoint: .bottom) }

    // ---- JBN · GATI premium palette (cream / forest / antique gold) ----
    static let paper     = Color(hex: 0xF3EEE1)   // warm ivory base
    static let paper2    = Color(hex: 0xFBF7EE)   // lifted surface (search, dock)
    static let card      = Color(hex: 0xFCFAF3)   // broadcast/event surfaces
    static let forest    = Color(hex: 0x14432E)   // deep forest green
    static let forestDeep = Color(hex: 0x0C3222)
    static let antique   = Color(hex: 0xC9A24B)   // muted antique gold
    static let ink2      = Color(hex: 0x16352A)   // dark green headings
    static let inkSoft   = Color(hex: 0x5B6B60)   // muted body
    static let line2     = Color(hex: 0x14432E).opacity(0.10)

    static var paperBG: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xF6F2E8), Color(hex: 0xEDE7D8)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var forestBG: LinearGradient {
        LinearGradient(colors: [Color(hex: 0x1B5137), forestDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
