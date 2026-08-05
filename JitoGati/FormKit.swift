import SwiftUI

// A white, rounded "entry card" with a gold header line — the shell for both forms.
struct EntryCard<Content: View>: View {
    let icon: String
    let title: String            // e.g. "NEW INTRODUCTION ENTRY"
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 12)).foregroundStyle(AppTheme.antique)
                Text(title).font(.system(size: 10, weight: .bold)).tracking(1.3).foregroundStyle(AppTheme.antique)
            }
            content
        }
        .padding(18)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(AppTheme.antique.opacity(0.22), lineWidth: 1))
        .shadow(color: AppTheme.forest.opacity(0.07), radius: 14, y: 7)
    }
}

// A numbered step on the left rail, with its content to the right.
struct StepRow<Content: View>: View {
    let number: Int
    let active: Bool
    let showRail: Bool
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(active ? AnyShapeStyle(AppTheme.forest) : AnyShapeStyle(AppTheme.paper))
                        .frame(width: 28, height: 28)
                    Circle().stroke(active ? Color.clear : AppTheme.antique.opacity(0.45), lineWidth: 1).frame(width: 28, height: 28)
                    Text("\(number)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(active ? .white : AppTheme.inkSoft)
                }
                if showRail {
                    Rectangle().fill(AppTheme.antique.opacity(0.35))
                        .frame(width: 1.5)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .frame(width: 28)

            VStack(alignment: .leading, spacing: 10) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, showRail ? 18 : 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// Field label used inside steps.
func stepLabel(_ t: String) -> some View {
    Text(t).font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
}

// Standard inset field.
struct FormField: View {
    let placeholder: String
    @Binding var text: String
    var icon: String? = nil
    var keyboard: UIKeyboardType = .default
    var multiline: Bool = false

    var body: some View {
        HStack(spacing: 9) {
            if let icon { Image(systemName: icon).font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft.opacity(0.7)) }
            if multiline {
                TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(AppTheme.inkSoft.opacity(0.65)), axis: .vertical)
                    .lineLimit(3...6)
            } else {
                TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(AppTheme.inkSoft.opacity(0.65)))
                    .keyboardType(keyboard)
            }
        }
        .font(.system(size: 14.5))
        .foregroundStyle(AppTheme.ink2)
        .padding(.horizontal, 13).padding(.vertical, 13)
        .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
    }
}

// Primary submit button with a leading glyph.
struct SubmitButton: View {
    let title: String
    let icon: String
    var busy: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(AppTheme.antique)
                Text(busy ? "Submitting…" : title).font(.system(size: 15.5, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 16)
            .background(AppTheme.forestBG, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: AppTheme.forest.opacity(0.30), radius: 10, y: 5)
        }
        .disabled(busy || !enabled)
        .opacity(enabled ? 1 : 0.55)
    }
}
