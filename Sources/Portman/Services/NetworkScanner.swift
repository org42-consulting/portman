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

    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            await scan()
        }
    }

    func startAutoRefresh(interval: TimeInterval = 5) {
        stopAutoRefresh()
        autoRefreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        refresh()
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
        ports = result
        lastUpdated = Date()
        isLoading = false
        NotificationCenter.default.post(name: .portmanPortsDidChange, object: nil)
    }

    nonisolated private static func runLsof() -> [PortInfo] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-i", "-n", "-P", "-F", "pPcLnT"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do { try process.run() } catch { return [] }
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseLsofOutput(output)
    }

    nonisolated private static func parseLsofOutput(_ raw: String) -> [PortInfo] {
        // lsof -F pPcLnT output (newline-separated fields):
        // p=pid, P=protocol, c=command, L=login, f=fd(auto), n=address, T=tcp-state
        var results: [PortInfo] = []
        var pid = 0
        var command = ""
        var user = ""
        var proto = ""    // per-fd: reset on each 'f' line
        var state: String? = nil  // TST= value

        for line in raw.components(separatedBy: "\n") {
            guard !line.isEmpty else { continue }
            let key = line.first!
            let value = String(line.dropFirst())

            switch key {
            case "p": pid = Int(value) ?? 0
            case "c": command = value
            case "L": user = value
            case "f": proto = ""; state = nil   // new file descriptor – reset per-fd state
            case "P": proto = value.uppercased()
            case "T":
                // TST=LISTEN, TST=ESTABLISHED, etc.
                if value.hasPrefix("ST=") { state = String(value.dropFirst(3)) }
            case "n":
                if let info = parseNetworkName(value, proto: proto, state: state,
                                               pid: pid, command: command, user: user) {
                    results.append(info)
                }
            default: break
            }
        }
        // Deduplicate by pid+port keeping first occurrence
        var seen = Set<String>()
        return results.filter { seen.insert("\($0.pid)-\($0.port)-\($0.protocol_)").inserted }
            .sorted { $0.port < $1.port }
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
