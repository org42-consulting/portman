import SwiftUI

struct ProcessDetailView: View {
    let port: PortInfo
    @EnvironmentObject private var scanner: NetworkScanner
    @State private var detail: ProcessDetail? = nil
    @State private var killConfirm = false
    @State private var killError: KillError? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    /// The four detached lookups behind `loadDetail`. Held so dismissing the
    /// sheet early can cancel them instead of letting them run to completion
    /// for a result nobody will read.
    @State private var detailTask: Task<Void, Never>?

    private func performKill(force: Bool) {
        switch ProcessManager.kill(port.pid, force: force) {
        case .success, .failure(.noSuchProcess):
            // Double-tap rescan: a SIGTERM'd process rarely exits before the
            // first scan, so without this the row lingers until the next tick.
            scanner.refreshAfterKill()
            dismiss()
        case .failure(let err):
            killError = err
        }
    }

    var body: some View {
        ZStack {
            GlassBackground().ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Divider().opacity(0.4)

                ScrollView {
                    VStack(spacing: 16) {
                        headerSection
                        if let d = detail {
                            statsSection(d)
                            pathSection(d)
                            portsSection(d)
                            argsSection(d)
                        } else {
                            ProgressView().padding()
                        }
                    }
                    .padding(20)
                }
            }
        }
        .frame(width: 420, height: 500)
        .task { startDetailLoad() }
        // Dismissing before the lookups finish (Back/Escape) cancels them;
        // without this the four subprocess/sysctl calls run to completion
        // for a result nobody reads.
        .onDisappear { detailTask?.cancel() }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Back")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction) // Escape also dismisses
            .help("Back to port list")

            Spacer()

            Text("Process Details")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: Header

    private var headerSection: some View {
        HStack(spacing: 14) {
            AppIconView(processName: port.processName, pid: port.pid)
                .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(port.processName)
                    .font(.system(size: 18, weight: .semibold))
                HStack(spacing: 6) {
                    PillBadge(text: "PID \(port.pid as Int)", color: .purple)
                    PillBadge(text: port.protocol_, color: port.protocol_ == "TCP" ? .blue : .orange)
                    PillBadge(text: ":\(port.port as Int)", color: .indigo)
                }
            }
            Spacer()
            Button {
                killConfirm = true
            } label: {
                Label("Kill", systemImage: "xmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.regular)
            .help("Kill this process")
        }
        .padding(16)
        .glassCard(cornerRadius: 14)
        .confirmationDialog(Text(verbatim: "Kill \(port.processName) (PID \(port.pid))?"),
                            isPresented: $killConfirm, titleVisibility: .visible) {
            Button("Kill", role: .destructive) { performKill(force: false) }
            Button("Kill (force)", role: .destructive) { performKill(force: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Kill asks the process to quit gracefully (SIGTERM). Kill (force) terminates it immediately (SIGKILL) — unsaved data may be lost.")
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
    }

    // MARK: Stats

    private func statsSection(_ d: ProcessDetail) -> some View {
        HStack(spacing: 12) {
            // `ps %cpu` is a decaying average over the last minute, not an
            // instantaneous sample.
            StatTile(label: "CPU avg", value: String(format: "%.1f%%", d.cpuPercent), icon: "cpu", color: .orange)
            StatTile(label: "Memory", value: String(format: "%.1f MB", d.memoryMB), icon: "memorychip", color: .blue)
            StatTile(label: "User", value: d.user.isEmpty ? "—" : d.user, icon: "person", color: .green)
        }
    }

    // MARK: Path

    private func pathSection(_ d: ProcessDetail) -> some View {
        InfoRow(label: "Path", value: d.path) {
            Button {
                ProcessManager.revealInFinder(d.path)
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Reveal in Finder")
        }
        .glassCard(cornerRadius: 12, padding: 14)
    }

    // MARK: Other ports

    private func portsSection(_ d: ProcessDetail) -> some View {
        Group {
            if d.ports.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Label("All Ports", systemImage: "network")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(d.ports, id: \.self) { p in
                            PillBadge(text: ":\(p as Int)", color: p == port.port ? .indigo : .gray)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 12, padding: 14)
            }
        }
    }

    // MARK: Args

    private func argsSection(_ d: ProcessDetail) -> some View {
        Group {
            if !d.args.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Launch Arguments", systemImage: "terminal")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(d.args.joined(separator: " "))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.8))
                        .textSelection(.enabled)
                        .lineLimit(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 12, padding: 14)
            }
        }
    }

    private func loadDetail() async {
        do {
            detail = try await ProcessManager.detail(for: port)
        } catch {
            // CancellationError: the sheet was dismissed before the lookups
            // finished — nothing to show. Any other throw is unexpected.
        }
    }

    private func startDetailLoad() {
        detailTask?.cancel()
        detailTask = Task { await loadDetail() }
    }
}

// MARK: - Subviews

private struct StatTile: View {
    let label: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: 12)
    }
}

private struct InfoRow<Trailing: View>: View {
    let label: String
    let value: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(value.isEmpty ? "—" : value)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(2)
            }
            Spacer()
            trailing()
        }
    }
}

// MARK: - Simple flow layout for badges

private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x + s.width > w, x > 0 { y += rowH + spacing; x = 0; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: w, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            sv.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
