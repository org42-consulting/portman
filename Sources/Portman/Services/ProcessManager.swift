import Foundation
import AppKit

struct ProcessDetail {
    let pid: Int
    let name: String
    let path: String
    let user: String
    let cpuPercent: Double
    let memoryMB: Double
    let startTime: String
    let ports: [Int]
    let args: [String]
}

enum ProcessManager {
    static func kill(_ pid: Int, force: Bool = false) -> Bool {
        let sig = force ? "-9" : "-15"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/kill")
        p.arguments = [sig, "\(pid)"]
        try? p.run()
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    static func detail(for portInfo: PortInfo) -> ProcessDetail {
        let path = execPath(pid: portInfo.pid)
        let stats = psStats(pid: portInfo.pid)
        let args = processArgs(pid: portInfo.pid)
        let allPorts = portsForPid(portInfo.pid)
        return ProcessDetail(
            pid: portInfo.pid,
            name: portInfo.processName,
            path: path,
            user: portInfo.user,
            cpuPercent: stats.cpu,
            memoryMB: stats.mem,
            startTime: stats.start,
            ports: allPorts,
            args: args
        )
    }

    static func revealInFinder(_ path: String) {
        guard !path.isEmpty, path != "—" else { return }
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
    }

    private static func execPath(pid: Int) -> String {
        run("/bin/ps", args: ["-p", "\(pid)", "-o", "comm="]).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "—"
            : run("/bin/ps", args: ["-p", "\(pid)", "-o", "comm="]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func psStats(pid: Int) -> (cpu: Double, mem: Double, start: String) {
        let out = run("/bin/ps", args: ["-p", "\(pid)", "-o", "%cpu,rss,lstart="])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cols = out.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        let cpu = Double(cols.first ?? "0") ?? 0
        let mem = (Double(cols.dropFirst().first ?? "0") ?? 0) / 1024.0
        let start = cols.count > 2 ? cols.dropFirst(2).joined(separator: " ") : "—"
        return (cpu, mem, start)
    }

    private static func processArgs(pid: Int) -> [String] {
        let out = run("/bin/ps", args: ["-p", "\(pid)", "-o", "args="])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return out.components(separatedBy: " ").filter { !$0.isEmpty }
    }

    private static func portsForPid(_ pid: Int) -> [Int] {
        let out = run("/usr/sbin/lsof", args: ["-a", "-p", "\(pid)", "-i", "-n", "-P", "-F", "n"])
        return out.components(separatedBy: "\n")
            .filter { $0.hasPrefix("n") }
            .compactMap { line -> Int? in
                let name = String(line.dropFirst())
                guard let r = name.range(of: ":", options: .backwards) else { return nil }
                return Int(name[r.upperBound...].components(separatedBy: "->").first ?? "")
            }
    }

    @discardableResult
    private static func run(_ exe: String, args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        try? p.run()
        p.waitUntilExit()
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }
}
