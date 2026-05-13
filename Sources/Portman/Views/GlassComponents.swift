import SwiftUI
import AppKit

// MARK: - Visual Effect (NSVisualEffectView bridge)

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = state
        v.wantsLayer = true
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blendingMode
        v.state = state
    }
}

// MARK: - Glass Card Modifier

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                ZStack {
                    VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                    // Subtle gradient tint
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.08 : 0.55),
                            Color.white.opacity(scheme == .dark ? 0.03 : 0.30)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.25 : 0.70),
                                Color.white.opacity(scheme == .dark ? 0.05 : 0.20)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16, padding: CGFloat = 0) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, padding: padding))
    }
}

// MARK: - Glass Row Modifier

struct GlassRow: ViewModifier {
    var isHovered: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovered
                        ? Color.white.opacity(scheme == .dark ? 0.12 : 0.5)
                        : Color.clear
                    )
                    .animation(.easeOut(duration: 0.12), value: isHovered)
            )
    }
}

// MARK: - Pill Badge

struct PillBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.85), in: Capsule())
    }
}

// MARK: - Animated Pulse Dot

struct PulseDot: View {
    var color: Color = .green
    @State private var pulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.3))
                .frame(width: 10, height: 10)
                .scaleEffect(pulsing ? 1.8 : 1)
                .opacity(pulsing ? 0 : 1)
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
    }
}

// MARK: - Glass Background for popover window

struct GlassBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            VisualEffectView(material: .menu, blendingMode: .behindWindow)
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.20, blue: 0.28).opacity(scheme == .dark ? 0.65 : 0.0),
                    Color(red: 0.10, green: 0.12, blue: 0.20).opacity(scheme == .dark ? 0.45 : 0.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Frosted highlight
            if scheme == .light {
                Color.white.opacity(0.25)
            }
        }
    }
}
