import SwiftUI
import AppKit
import ServiceManagement

struct PortListView: View {
    @EnvironmentObject private var scanner: NetworkScanner
    /// Injected by AppDelegate so it can dismiss the detail sheet when the
    /// panel closes (see `closePanel`); the view renders the sheet from it.
    /// `@ObservedObject`, not a plain `let`: writes to `selectedPort`/`showHelp`
    /// must invalidate the body, or the sheet would never present.
    @ObservedObject var sheetState: PanelSheetState
    @State private var sortMode: SortMode = .port
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String? = nil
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

    /// Ties are broken by `id` so the list can't reshuffle between refreshes —
    /// `sorted(by:)` makes no stability guarantee, and sorting by process name
    /// or protocol leaves many rows tied.
    private var sorted: [PortInfo] {
        switch sortMode {
        case .port:    return scanner.filteredPorts.sorted { ($0.port, $0.id) < ($1.port, $1.id) }
        case .process: return scanner.filteredPorts.sorted { ($0.processName, $0.id) < ($1.processName, $1.id) }
        case .proto:   return scanner.filteredPorts.sorted { ($0.protocol_, $0.id) < ($1.protocol_, $1.id) }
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
        .frame(width: AppDelegate.panelWidth, height: AppDelegate.panelHeight)
        .sheet(item: Binding(
            get: { sheetState.selectedPort },
            set: { sheetState.selectedPort = $0 }
        )) { p in
            // Injected explicitly rather than relying on sheet environment
            // inheritance — @EnvironmentObject traps at runtime if it is absent.
            ProcessDetailView(port: p)
                .environmentObject(scanner)
        }
        // Pause auto-refresh while the detail sheet is open so the
        // selected port isn't yanked out from under the user.
        .onChange(of: sheetState.selectedPort) { old, new in
            if old == nil, new != nil { scanner.pushPause() }
            if old != nil, new == nil { scanner.popPause() }
        }
        .onChange(of: scanner.lastUpdated) { _, _ in
            syncLaunchAtLoginFromSystem()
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

            // Settings
            Menu {
                // A custom binding rather than `.onChange`: writing the reverted
                // value back from inside an onChange handler re-enters it and
                // fires a second, unintended register/unregister call.
                Toggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Settings")

            // Help
            Button {
                sheetState.showHelp = true
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("?", modifiers: .command)
            .help("What the labels and states mean")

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
        // Attached to the header rather than the root view: two `.sheet`
        // modifiers on the same view conflict, and the root already carries the
        // Process Details sheet.
        .sheet(isPresented: Binding(
            get: { sheetState.showHelp },
            set: { sheetState.showHelp = $0 }
        )) {
            HelpView()
        }
        // Same courtesy as the detail sheet — don't rescan behind an open sheet.
        .onChange(of: sheetState.showHelp) { _, shown in
            if shown { scanner.pushPause() } else { scanner.popPause() }
        }
        .alert("Launch at Login", isPresented: Binding(
            get: { launchAtLoginError != nil },
            set: { if !$0 { launchAtLoginError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(launchAtLoginError ?? "")
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
        } catch {
            // Show what the service actually reports, and surface the error.
            // No second register/unregister is attempted.
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = error.localizedDescription
        }
    }

    /// The toggle is seeded once at init, so it goes stale if the user changes
    /// the setting in System Settings. Re-read it as scans land.
    private func syncLaunchAtLoginFromSystem() {
        let actual = SMAppService.mainApp.status == .enabled
        if actual != launchAtLogin { launchAtLogin = actual }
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
                                onKill: { scanner.refreshAfterKill() },
                                onShowDetail: { sheetState.selectedPort = port }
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
