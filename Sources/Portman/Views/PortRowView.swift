import SwiftUI

struct PortRowView: View {
    let port: PortInfo
    let onKill: () -> Void
    let onShowDetail: () -> Void

    @State private var isHovered = false
    @State private var showKillConfirm = false
    @Environment(\.colorScheme) private var scheme

    private var protoColor: Color { port.protocol_ == "TCP" ? .blue : .orange }
    private var stateColor: Color {
        switch port.state?.uppercased() {
        case "LISTEN": return .green
        case "ESTABLISHED": return .cyan
        default: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            // Port number
            Text(verbatim: String(port.port))
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(width: 48, alignment: .trailing)

            // Protocol badge
            PillBadge(text: port.protocol_, color: protoColor)

            // Process icon + name
            HStack(spacing: 5) {
                AppIconView(processName: port.processName)
                    .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(port.processName)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Text(verbatim: "PID \(port.pid)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // State
            if let state = port.state {
                PillBadge(text: state, color: stateColor)
            }

            // Actions (visible on hover)
            if isHovered {
                HStack(spacing: 6) {
                    ActionButton(icon: "info.circle", tint: .blue, tip: "Details") {
                        onShowDetail()
                    }
                    ActionButton(icon: "xmark.circle.fill", tint: .red, tip: "Kill") {
                        showKillConfirm = true
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .trailing)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .modifier(GlassRow(isHovered: isHovered))
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .contextMenu {
            Button {
                onShowDetail()
            } label: {
                Label("Process Details", systemImage: "info.circle")
            }
            Divider()
            Button(role: .destructive) {
                showKillConfirm = true
            } label: {
                Label("Kill Process (SIGTERM)", systemImage: "stop.circle")
            }
            Button(role: .destructive) {
                _ = ProcessManager.kill(port.pid, force: true)
                onKill()
            } label: {
                Label("Force Kill (SIGKILL)", systemImage: "bolt.slash.fill")
            }
        }
        .confirmationDialog(
            "Kill \(port.processName)?",
            isPresented: $showKillConfirm,
            titleVisibility: .visible
        ) {
            Button("Send SIGTERM", role: .destructive) {
                _ = ProcessManager.kill(port.pid, force: false)
                onKill()
            }
            Button("Force Kill (SIGKILL)", role: .destructive) {
                _ = ProcessManager.kill(port.pid, force: true)
                onKill()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: "Port \(port.port) · PID \(port.pid)")
        }
    }
}

// MARK: - Small action button

private struct ActionButton: View {
    let icon: String
    let tint: Color
    let tip: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(tint.opacity(hovering ? 1 : 0.75))
                .scaleEffect(hovering ? 1.15 : 1)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.1), value: hovering)
        .help(tip)
    }
}

// MARK: - App icon (best-effort lookup)

struct AppIconView: View {
    let processName: String
    @State private var icon: NSImage? = nil

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            } else {
                Image(systemName: "app.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: processName) {
            icon = await fetchIcon(for: processName)
        }
    }

    private func fetchIcon(for name: String) async -> NSImage? {
        return await Task.detached(priority: .background) {
            // Try to find the app bundle via mdfind
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
            p.arguments = ["kMDItemCFBundleIdentifier == '*' && kMDItemDisplayName == '\(name)'"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = Pipe()
            try? p.run()
            p.waitUntilExit()
            let out = (String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
                .components(separatedBy: "\n")
                .first(where: { $0.hasSuffix(".app") })
            if let path = out {
                return NSWorkspace.shared.icon(forFile: path)
            }
            return nil
        }.value
    }
}
