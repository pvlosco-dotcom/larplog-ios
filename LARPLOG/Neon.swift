import SwiftUI

// LARPLOG neon style: mostly black and white, with a little purple. Same palette as the Android app.
enum Neon {
    static let black = Color(red: 0, green: 0, blue: 0)
    static let panel = Color(red: 0x0B / 255, green: 0x0A / 255, blue: 0x0E / 255)
    static let steel = Color(red: 0x25 / 255, green: 0x22 / 255, blue: 0x2B / 255)
    static let chalk = Color(red: 0xF4 / 255, green: 0xF2 / 255, blue: 0xF7 / 255)
    static let muted = Color(red: 0x8D / 255, green: 0x88 / 255, blue: 0x96 / 255)
    static let purple = Color(red: 0xB2 / 255, green: 0x66 / 255, blue: 0xFF / 255)
    static let deepPurple = Color(red: 0x6A / 255, green: 0x2B / 255, blue: 0xD9 / 255)
}

/// Big glowing button used on Home and for GO / STOP.
struct NeonButton: View {
    let title: String
    var subtitle: String? = nil
    var accent: Color = Neon.purple
    var enabled: Bool = true
    let action: () -> Void
    @State private var glow = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(Neon.chalk)
                    .shadow(color: accent.opacity(0.9), radius: glow ? 10 : 5)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Neon.muted)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(RoundedRectangle(cornerRadius: 18).fill(Neon.panel))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(LinearGradient(colors: [Neon.chalk, accent], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            )
            .shadow(color: accent.opacity(glow ? 0.55 : 0.25), radius: glow ? 18 : 10)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

/// Small pill used for cities, spots, travel modes and stay times.
struct Chip: View {
    let label: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: on ? .bold : .medium))
                .lineLimit(1)
                .foregroundStyle(on ? Neon.black : Neon.chalk)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(on ? Neon.chalk : Neon.steel))
                .overlay(Capsule().stroke(on ? Neon.purple : Color.clear, lineWidth: 1.5))
                .shadow(color: on ? Neon.purple.opacity(0.6) : .clear, radius: 6)
        }
        .buttonStyle(.plain)
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(2)
            .foregroundStyle(Neon.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NeonTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 28, weight: .black, design: .rounded))
            .tracking(4)
            .foregroundStyle(Neon.chalk)
            .shadow(color: Neon.purple, radius: 8)
    }
}
