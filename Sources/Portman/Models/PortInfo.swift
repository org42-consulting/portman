import Foundation

struct PortInfo: Identifiable, Equatable {
    // Stable across refreshes so SwiftUI preserves row identity
    // (rows are deduplicated by pid+port+protocol, so this is unique).
    var id: String { "\(pid)-\(protocol_)-\(port)" }
    let port: Int
    let protocol_: String   // TCP / UDP
    let localAddress: String
    let remoteAddress: String?
    let state: String?      // LISTEN, ESTABLISHED, etc.
    let pid: Int
    let processName: String
    let user: String
}
