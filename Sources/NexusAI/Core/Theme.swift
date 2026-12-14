import SwiftUI

/// Own design system: dense, professional, edge-to-edge. No fixed-width
/// centred columns — content always uses the full screen.
enum Theme {
    static let accent = Color(red: 0.35, green: 0.48, blue: 1.0)
    static let accent2 = Color(red: 0.62, green: 0.38, blue: 0.96)
    static let green = Color(red: 0.20, green: 0.78, blue: 0.48)
    static let orange = Color(red: 1.0, green: 0.62, blue: 0.22)
    static let red = Color(red: 1.0, green: 0.36, blue: 0.38)

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.055, green: 0.065, blue: 0.09) : Color(red: 0.96, green: 0.97, blue: 0.99)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.09, green: 0.105, blue: 0.14) : .white
    }

    static func surface2(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.12, green: 0.14, blue: 0.18) : Color(red: 0.93, green: 0.94, blue: 0.97)
    }

    static func text(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.92, green: 0.94, blue: 0.98) : Color(red: 0.10, green: 0.12, blue: 0.16)
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.58, green: 0.62, blue: 0.70) : Color(red: 0.42, green: 0.45, blue: 0.52)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
    }
}

struct ThemedBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .background(Theme.background(scheme).ignoresSafeArea())
            .foregroundStyle(Theme.text(scheme))
    }
}

extension View {
    func nexusBackground() -> some View { modifier(ThemedBackground()) }
}

struct SectionTitle: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    var action: (() -> Void)? = nil
    var actionTitle: String? = nil

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(Theme.muted(scheme))
            Spacer()
            if let action, let actionTitle {
                Button(action: action) {
                    Text(actionTitle).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

struct Panel<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border(scheme), lineWidth: 1))
    }
}

struct PrimaryButton: View {
    let title: String
    let icon: String
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if busy { ProgressView().tint(.white) } else { Image(systemName: icon) }
                Text(title)
                Spacer()
                Image(systemName: "arrow.right").font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 15)
            .frame(height: 48)
            .background(Theme.accent.gradient, in: RoundedRectangle(cornerRadius: 14))
        }
        .disabled(busy)
    }
}

struct StatusDot: View {
    let active: Bool
    var body: some View {
        Circle().fill(active ? Theme.green : Theme.orange).frame(width: 8, height: 8)
            .shadow(color: (active ? Theme.green : Theme.orange).opacity(0.6), radius: 5)
    }
}
