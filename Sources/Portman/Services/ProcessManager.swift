import Foundation
import AppKit

struct ProcessDetail {
    let pid: Int
    let name: String
    let path: String
    let user: String
    let cpuPercent: Double
    let memoryMB: Double
    let ports: [Int]
    let args: [String]
}

enum KillError: Error, LocalizedError {
    case permissionDenied
    case noSuchProcess
    case other(Int32)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Permission denied — the process is owned by another user (likely root). Try killing it from Terminal with sudo."
        case .noSuchProcess:
            return "The process no longer exists."
        case .other(let code):
            return "kill failed: \(String(cString: strerror(code)))"
        }
    }
}

enum ProcessManager {
    /// The parent environment with the locale forced to C.
    ///
    /// Tool output is parsed, not displayed, so it has to be locale-independent:
    /// on a comma-decimal locale (nl_NL, de_DE, fr_FR, …) `ps` prints `%cpu` as
    /// "0,0", and `Double("0,0")` is nil — so every CPU reading came back as 0.0.
    /// Merged into the inherited environment rather than replacing it, so PATH
    /// and friends survive.
    static let cLocaleEnvironment: [String: String] = {
        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "C"
        env["LANG"] = "C"
        return env
    }()

    @discardableResult
    static func kill(_ pid: Int, force: Bool = false) -> Result<Void, KillError> {
        // Direct syscall: no subprocess spawn, and errno is available on failure.
        guard Darwin.kill(pid_t(pid), force ? SIGKILL : SIGTERM) != 0 else {
            return .success(())
        }
        switch errno {
        case EPERM:  return .failure(.permissionDenied)
        case ESRCH:  return .failure(.noSuchProcess)
        default:     return .failure(.other(errno))
        }
    }

    /// Loads process detail for the sheet, honouring cancellation: the four
    /// lookups run concurrently off the main actor, and if the caller's Task
    /// is cancelled (sheet dismissed via Back/Escape) the awaits throw
    /// `CancellationError` instead of rendering into a dead view. The detached
    /// subprocesses themselves are unstructured and run to completion — their
    /// results are simply discarded.
    static func detail(for portInfo: PortInfo) async throws -> ProcessDetail {
        try Task.checkCancellation()
        let pid = portInfo.pid
        async let path = Task.detached(priority: .userInitiated) { executablePath(pid: pid) ?? "—" }.value
        async let stats = Task.detached(priority: .userInitiated) { psStats(pid: pid) }.value
        async let args = Task.detached(priority: .userInitiated) { processArgs(pid: pid) }.value
        async let allPorts = Task.detached(priority: .userInitiated) { portsForPid(pid) }.value
        // `async let` awaits do not throw cancellation of the enclosing task;
        // collect first, then check, so a cancel landing mid-flight discards
        // the result instead of rendering it into a dismissed sheet.
        let detail = await ProcessDetail(
            pid: pid,
            name: portInfo.processName,
            path: path,
            user: portInfo.user,
            cpuPercent: stats.cpu,
            memoryMB: stats.mem,
            ports: allPorts,
            args: args
        )
        try Task.checkCancellation()
        return detail
    }

    static func revealInFinder(_ path: String) {
        guard !path.isEmpty, path != "—" else { return }
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
    }

    /// Full executable path via libproc — no subprocess needed. `nil` when the
    /// process has exited, or when its path is not readable by this user.
    /// (PROC_PIDPATHINFO_MAXSIZE = 4 * MAXPATHLEN; the macro doesn't import into Swift.)
    static func executablePath(pid: Int) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid_t(pid), &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    private static func psStats(pid: Int) -> (cpu: Double, mem: Double) {
        // `ps %cpu` is a decaying average over up to a minute of previous real
        // time — not a lifetime average, and not an instantaneous sample.
        // Note: each column needs its own `=` to suppress the header row.
        let out = run("/bin/ps", args: ["-p", "\(pid)", "-o", "%cpu=,rss="])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cols = out.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        let cpu = Double(cols.first ?? "0") ?? 0
        let mem = (Double(cols.dropFirst().first ?? "0") ?? 0) / 1024.0
        return (cpu, mem)
    }

    private static func processArgs(pid: Int) -> [String] {
        // True argv via sysctl(KERN_PROCARGS2) — no subprocess, and arguments
        // containing spaces are preserved as separate tokens.
        // Buffer layout: argc (Int32) | exec_path\0 | \0 padding | argv[0]\0 argv[1]\0 … | envp…
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, Int32(pid)]
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0 else {
            return fallbackArgs(pid: pid)
        }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &size, nil, 0) == 0,
              size > MemoryLayout<Int32>.size else {
            return fallbackArgs(pid: pid)
        }

        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        guard argc > 0 else { return fallbackArgs(pid: pid) }

        var offset = MemoryLayout<Int32>.size
        // Skip exec_path
        while offset < size, buffer[offset] != 0 { offset += 1 }
        // Skip padding nulls
        while offset < size, buffer[offset] == 0 { offset += 1 }

        var args: [String] = []
        var current: [UInt8] = []
        while offset < size, args.count < Int(argc) {
            if buffer[offset] == 0 {
                args.append(String(decoding: current, as: UTF8.self))
                current.removeAll(keepingCapacity: true)
            } else {
                current.append(buffer[offset])
            }
            offset += 1
        }
        return args.isEmpty ? fallbackArgs(pid: pid) : args
    }

    /// `ps` fallback for processes whose args sysctl denies (e.g. other users').
    private static func fallbackArgs(pid: Int) -> [String] {
        let out = run("/bin/ps", args: ["-p", "\(pid)", "-o", "args="])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? [] : [out]
    }

    private static func portsForPid(_ pid: Int) -> [Int] {
        parseLocalPorts(run("/usr/sbin/lsof", args: ["-a", "-p", "\(pid)", "-i", "-n", "-P", "-F", "n"]))
    }

    /// Local ports held by a process, sorted and without repeats.
    /// Internal rather than private so `PortmanTests` can exercise it directly.
    static func parseLocalPorts(_ raw: String) -> [Int] {
        var ports = Set<Int>()
        for line in raw.components(separatedBy: "\n") where line.hasPrefix("n") {
            let name = String(line.dropFirst())
            // Split on "->" *first*: the last colon of the whole address belongs
            // to the remote endpoint on an established connection, so reading it
            // would report the peer's port as our own.
            let local = name.components(separatedBy: "->")[0]
            guard let colon = local.range(of: ":", options: .backwards) else { continue }
            let tail = local[colon.upperBound...].components(separatedBy: " ").first ?? ""
            guard let port = Int(tail), port > 0 else { continue }
            ports.insert(port)   // one port can be held on many descriptors
        }
        return ports.sorted()
    }

    /// Internal rather than private so `PortmanTests` can assert on the
    /// environment the child sees.
    @discardableResult
    static func run(_ exe: String, args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.environment = cLocaleEnvironment
        let pipe = Pipe()
        p.standardOutput = pipe
        // nullDevice, not a Pipe: nobody drains stderr, and a full pipe buffer
        // would block the child until the watchdog kills it.
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        // Watchdog: never let a hung subprocess wedge the caller.
        let watchdog = DispatchWorkItem { [weak p] in
            if let proc = p, proc.isRunning { proc.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 10, execute: watchdog)
        // Read before waiting to avoid pipe-buffer deadlock on large output.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        watchdog.cancel()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
