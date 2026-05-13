import Foundation

struct PortInfo: Identifiable, Equatable {
    let id = UUID()
    let port: Int
    let protocol_: String   // TCP / UDP
    let localAddress: String
    let remoteAddress: String?
    let state: String?      // LISTEN, ESTABLISHED, etc.
    let pid: Int
    let processName: String
    let user: String

    var stateColor: String {
        switch state?.uppercased() {
        case "LISTEN":      return "portState_listen"
        case "ESTABLISHED": return "portState_established"
        default:            return "portState_other"
        }
    }

    var protocolBadgeColor: String {
        protocol_ == "TCP" ? "badge_tcp" : "badge_udp"
    }
}
