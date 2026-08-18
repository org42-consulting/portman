import SwiftUI

struct PortRowView: View {
    let port: PortInfo
    let onKill: () -> Void
    let onShowDetail: () -> Void

    @EnvironmentObject private var scanner: NetworkScanner
    @State private var isHovered = false
    @State private var showKillConfirm = false
    @State private var killError: KillError? = nil
    @Environment(\.colorScheme) private var scheme

    private func performKill(force: Bool) {
        switch ProcessManager.kill(port.pid, force: force) {
        case .success:
            onKill()
        case .failure(.noSuchProcess):
            onKill() // already gone — just rescan
        case .failure(let err):
            killError = err
        }
    }

    private var protoColor: Color { port.protocol_ == "TCP" ? .blue : .orange }
    /// Colour and tooltip both come from `ConnectionState`, the same glossary
    /// the Help sheet reads, so a badge and its explanation can't disagree.
    private var stateColor: Color { ConnectionState.color(for: port.state) }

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
                AppIconView(processName: port.processName, pid: port.pid)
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

            // State — hovering explains it without opening Help.
            if let state = port.state {
                PillBadge(text: state, color: stateColor)
                    .help(ConnectionState.description(for: state) ?? state)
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
            // One entry, not two: the confirmation dialog offers both Kill and
            // Kill (force). A menu item that SIGKILLs on a single click without
            // confirmation is too easy to hit by accident.
            Button(role: .destructive) {
                showKillConfirm = true
            } label: {
                Label("Kill…", systemImage: "stop.circle")
            }
        }
        .confirmationDialog(
            "Kill \(port.processName)?",
            isPresented: $showKillConfirm,
            titleVisibility: .visible
        ) {
            Button("Kill", role: .destructive) {
                performKill(force: false)
            }
            Button("Kill (force)", role: .destructive) {
                performKill(force: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: "Port \(port.port) · PID \(port.pid)\n\nKill asks the process to quit gracefully (SIGTERM). Kill (force) terminates it immediately (SIGKILL) — unsaved data may be lost.")
        }
        .alert(
            "Could not kill \(port.processName)",
            isPresented: Binding(
                get: { killError != nil },
                set: { if !$0 { killError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(killError?.errorDescription ?? "Unknown error")
        }
        // Pause auto-refresh while the kill dialog is up so the row
        // (and the dialog) aren't torn down by a background rescan.
        .onChange(of: showKillConfirm) { _, shown in
            if shown { scanner.pushPause() } else { scanner.popPause() }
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

// MARK: - App icon (cached, in-process lookup)

@MainActor
enum AppIconCache {
    private static let cache = NSCache<NSString, NSImage>()
    private static let missing = NSImage() // sentinel for "no icon found"

    static func icon(for processName: String, pid: Int) -> NSImage? {
        // Key on the executable path rather than the command name: distinct
        // binaries can share a name, and — more importantly — a lookup that
        // failed only because *this* pid had already exited must not deny an
        // icon to every future process with the same name.
        let path = ProcessManager.executablePath(pid: pid)
        let key = (path ?? processName) as NSString
        if let cached = cache.object(forKey: key) {
            return cached === missing ? nil : cached
        }

        var resolved: NSImage?
        // 1. Running GUI app? Instant, in-process.
        if let app = NSRunningApplication(processIdentifier: pid_t(pid)) {
            resolved = app.icon
        }
        // 2. Fall back to the icon of the executable file.
        if resolved == nil, let path {
            resolved = NSWorkspace.shared.icon(forFile: path)
        }

        // Only memoize a miss once the executable is actually identified;
        // otherwise the failure describes a vanished pid, not this program.
        if resolved != nil || path != nil {
            cache.setObject(resolved ?? missing, forKey: key)
        }
        return resolved
    }
}

struct AppIconView: View {
    let processName: String
    var pid: Int = 0

    var body: some View {
        if let icon = AppIconCache.icon(for: processName, pid: pid) {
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
}
