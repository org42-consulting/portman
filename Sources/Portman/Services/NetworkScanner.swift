import Foundation
import Combine

@MainActor
final class NetworkScanner: ObservableObject {
    @Published var ports: [PortInfo] = []
    @Published var isLoading = false
    @Published var lastUpdated: Date?
    @Published var filter: String = ""

    var filteredPorts: [PortInfo] {
        guard !filter.isEmpty else { return ports }
        let q = filter.lowercased()
        return ports.filter {
            "\($0.port)".contains(q) ||
            $0.processName.lowercased().contains(q) ||
            $0.localAddress.lowercased().contains(q) ||
            $0.protocol_.lowercased().contains(q)
        }
    }

    private var refreshTask: Task<Void, Never>?
    private var autoRefreshTimer: Timer?

    /// When > 0, auto-refresh ticks are skipped (manual refresh still works).
    /// Incremented while the user is mid-interaction (detail sheet, kill dialog).
    private var pauseCount = 0

    func pushPause() { pauseCount += 1 }
    func popPause() {
        pauseCount = max(0, pauseCount - 1)
        if pauseCount == 0 { refresh() } // catch up once interaction ends
    }

    func refresh() {
        // Cancelling the wrapper Task would not stop the `lsof` it spawned
        // (`Task.detached` is unstructured), so overlapping refreshes only
        // multiply subprocesses — and a kill used to trigger three in 700 ms.
        // Coalesce instead: the in-flight scan is about to publish anyway.
        //
        // Trade-off: a refresh requested while a scan started *before* the
        // user's change is in flight is folded into that scan and may publish
        // data up to one scan old. Acceptable at the 5 s cadence; a manual
        // click during that window sees at most one stale cycle.
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            await self?.scan()
            self?.refreshTask = nil
        }
    }

    /// Refresh now and once more shortly after — a killed process rarely
    /// exits before the first rescan, so the second pass clears its rows.
    func refreshAfterKill() {
        refresh()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            self?.refresh()
        }
    }

    private func autoRefreshTick() {
        guard pauseCount == 0 else { return }
        refresh()
    }

    /// - Parameter refreshNow: scan immediately as well as on the interval.
    ///   Pass `false` when only changing cadence (e.g. the panel closing), so
    ///   the cadence change alone doesn't cost an `lsof` run.
    func startAutoRefresh(interval: TimeInterval = 5, refreshNow: Bool = true) {
        stopAutoRefresh()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.autoRefreshTick()
            }
        }
        timer.tolerance = 1.0
        // .common so the timer isn't starved while menus/scrolling track events.
        RunLoop.main.add(timer, forMode: .common)
        autoRefreshTimer = timer
        if refreshNow { refresh() }
    }

    func stopAutoRefresh() {
        autoRefreshTimer?.invalidate()
        autoRefreshTimer = nil
    }

    private func scan() async {
        isLoading = true
        let result = await Task.detached(priority: .userInitiated) {
            Self.runLsof()
        }.value
        isLoading = false
        // Avoid re-publishing (and re-rendering) identical data.
        if result != ports {
            ports = result
        }
        lastUpdated = Date()
    }

    nonisolated private static func runLsof() -> [PortInfo] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-i", "-n", "-P", "-F", "pPcLnT"]
        // Precautionary: this output is all integers and identifiers today, but
        // parsed tool output should never depend on the user's locale.
        process.environment = ProcessManager.cLocaleEnvironment

        let pipe = Pipe()
        process.standardOutput = pipe
        // nullDevice, not a Pipe: an unread stderr pipe fills its ~64 KB buffer
        // and blocks the child forever (lsof warns about unstattable sockets).
        process.standardError = FileHandle.nullDevice

        do { try process.run() } catch { return [] }

        // Watchdog: lsof can hang indefinitely (e.g. stuck NFS mounts).
        // Kill it after 10 s so a scan can never wedge the app.
        let watchdog = DispatchWorkItem { [weak process] in
            if let p = process, p.isRunning { p.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 10, execute: watchdog)

        // Read BEFORE waiting: if output exceeds the pipe buffer (~64 KB),
        // waiting first deadlocks (lsof blocks on write, we block on wait).
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()

        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseLsofOutput(output)
    }

    /// Internal rather than private so `PortmanTests` can exercise it directly.
    nonisolated static func parseLsofOutput(_ raw: String) -> [PortInfo] {
        // lsof -F pPcLnT output (newline-separated fields):
        // p=pid, P=protocol, c=command, L=login, f=fd(auto), n=address, T=tcp-state
        //
        // Fields arrive per descriptor in this order:
        //     f10 / PTCP / n*:62905 / TST=LISTEN / TQR=0 / TQS=0
        // The state therefore arrives *after* the address, so a row cannot be
        // emitted when 'n' is seen — the address is held in `pendingName` and
        // flushed once the descriptor ends (next 'f', next 'p', or end of input).
        var results: [PortInfo] = []
        var pid = 0
        var command = ""
        var user = ""
        var proto = ""              // per-fd: reset on each 'f' line
        var state: String? = nil    // per-fd: TST= value
        var pendingName: String? = nil

        func flushDescriptor() {
            guard let name = pendingName else { return }
            pendingName = nil
            if let info = parseNetworkName(name, proto: proto, state: state,
                                           pid: pid, command: command, user: user) {
                results.append(info)
            }
        }

        for line in raw.components(separatedBy: "\n") {
            guard !line.isEmpty else { continue }
            let key = line.first!
            let value = String(line.dropFirst())

            switch key {
            case "p":
                // Flush first: the pending row belongs to the *previous* process.
                flushDescriptor()
                pid = Int(value) ?? 0
                proto = ""; state = nil
            case "c": command = value
            case "L": user = value
            case "f":
                flushDescriptor()
                proto = ""; state = nil   // new file descriptor – reset per-fd state
            case "P": proto = value.uppercased()
            case "T":
                // TST=LISTEN, TST=ESTABLISHED, etc. TQR=/TQS= also start with
                // 'T' and must not be read as state.
                if value.hasPrefix("ST=") { state = String(value.dropFirst(3)) }
            case "n":
                flushDescriptor()   // defensive: a second 'n' within one fd
                pendingName = value
            default: break
            }
        }
        flushDescriptor()   // last descriptor has no following 'f'/'p' line
        // Collapse descriptors sharing pid+port+protocol. A listening socket and
        // the connections accepted on it are indistinguishable here, so prefer
        // the LISTEN row rather than whichever fd lsof walked first.
        var chosen: [String: PortInfo] = [:]
        for info in results {
            let key = "\(info.pid)-\(info.port)-\(info.protocol_)"
            guard let existing = chosen[key] else {
                chosen[key] = info
                continue
            }
            if existing.state?.uppercased() != "LISTEN", info.state?.uppercased() == "LISTEN" {
                chosen[key] = info
            }
        }
        // Sort by port, then by id: ties must not reshuffle between refreshes
        // (`sorted(by:)` gives no stability guarantee, and dictionary iteration
        // order is not defined).
        return chosen.values.sorted { ($0.port, $0.id) < ($1.port, $1.id) }
    }

    nonisolated private static func parseNetworkName(
        _ name: String, proto: String, state: String?,
        pid: Int, command: String, user: String
    ) -> PortInfo? {
        guard name.contains(":") else { return nil }
        let parts = name.components(separatedBy: "->")
        let local = parts[0]
        let remote = parts.count > 1 ? parts[1] : nil

        guard let colonRange = local.range(of: ":", options: .backwards),
              let port = Int(local[colonRange.upperBound...].components(separatedBy: " ").first ?? ""),
              port > 0 else { return nil }

        let host = String(local[..<colonRange.lowerBound])
        let resolvedProto = proto.isEmpty ? "TCP" : proto
        guard resolvedProto == "TCP" || resolvedProto == "UDP" else { return nil }

        return PortInfo(
            port: port,
            protocol_: resolvedProto,
            localAddress: host,
            remoteAddress: remote,
            state: state,
            pid: pid,
            processName: command,
            user: user
        )
    }
}
