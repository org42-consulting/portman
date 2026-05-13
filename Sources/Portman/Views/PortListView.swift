import SwiftUI
import AppKit

struct PortListView: View {
    @EnvironmentObject private var scanner: NetworkScanner
    @State private var selectedPort: PortInfo? = nil
    @State private var showDetail = false
    @State private var sortMode: SortMode = .port
    @Environment(\.colorScheme) private var scheme

    enum SortMode: String, CaseIterable {
        case port = "Port"
        case process = "Process"
        case proto = "Protocol"

        var icon: String {
            switch self {
            case .port: "number"
            case .process: "app.badge"
            case .proto: "network"
            }
        }
    }

    private var sorted: [PortInfo] {
        switch sortMode {
        case .port:    return scanner.filteredPorts.sorted { $0.port < $1.port }
        case .process: return scanner.filteredPorts.sorted { $0.processName < $1.processName }
        case .proto:   return scanner.filteredPorts.sorted { $0.protocol_ < $1.protocol_ }
        }
    }

    var body: some View {
        ZStack {
            GlassBackground().ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                searchBar
                Divider().opacity(0.4)
                portList
                footerBar
            }
        }
        .frame(width: 420, height: 520)
        .sheet(item: $selectedPort) { p in
            ProcessDetailView(port: p)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "network.badge.shield.half.filled")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(colors: [.blue, .cyan], startPoint: .top, endPoint: .bottom)
                )
            HStack(spacing: 5) {
                Text("Portman by")
                    .font(.system(size: 15, weight: .bold))
                OrgLogo()
            }
            Spacer()
            // Sort picker
            Menu {
                ForEach(SortMode.allCases, id: \.self) { mode in
                    Button {
                        withAnimation { sortMode = mode }
                    } label: {
                        Label(mode.rawValue, systemImage: mode.icon)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Sort by…")

            // Refresh
            Button {
                scanner.refresh()
            } label: {
                Image(systemName: scanner.isLoading ? "arrow.2.circlepath" : "arrow.clockwise")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(scanner.isLoading ? 360 : 0))
                    .animation(
                        scanner.isLoading
                            ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                            : .default,
                        value: scanner.isLoading
                    )
            }
            .buttonStyle(.plain)
            .help("Refresh")

            // Quit
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Quit Portman")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Search

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.tertiary)
                .font(.system(size: 13))
            TextField("Filter ports, processes…", text: $scanner.filter)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !scanner.filter.isEmpty {
                Button {
                    scanner.filter = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(scheme == .dark ? 0.07 : 0.4))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.2), lineWidth: 0.5)
                )
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - List

    private var portList: some View {
        Group {
            if sorted.isEmpty && !scanner.isLoading {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(sorted) { port in
                            PortRowView(
                                port: port,
                                onKill: { scanner.refresh() },
                                onShowDetail: { selectedPort = port }
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 36))
                .foregroundStyle(
                    LinearGradient(colors: [.green, .mint], startPoint: .top, endPoint: .bottom)
                )
            Text(scanner.filter.isEmpty ? "No active ports" : "No results")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            if scanner.isLoading {
                ProgressView().scaleEffect(0.6)
            } else {
                PulseDot(color: .green)
            }
            Text(verbatim: scanner.isLoading ? "Scanning…" : "\(sorted.count) port\(sorted.count == 1 ? "" : "s")")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            if let ts = scanner.lastUpdated {
                Text(ts, style: .time)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider().opacity(0.3)
        }
    }
}

// MARK: - Org42 logo (light / dark)

private struct OrgLogo: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let name = scheme == .dark ? "logo-darkmode" : "logo-lightmode"
        if let url = Bundle.module.url(forResource: name, withExtension: "png"),
           let nsImg = NSImage(contentsOf: url) {
            Image(nsImage: nsImg)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: 20)
        }
    }
}
