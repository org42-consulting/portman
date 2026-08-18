import SwiftUI

/// Plain-English glossary of the TCP connection states `lsof` can report,
/// shared by the state badge in `PortRowView` and the Help sheet so the
/// explanation a user reads can never drift from the badge they are looking at.
///
/// State names verified against the macOS `lsof` binary (Darwin 25.6): it emits
/// exactly the eleven names below, and `SYN_RCVD` rather than Linux's
/// `SYN_RECV`.
enum ConnectionState {

    struct Entry: Identifiable {
        let name: String
        /// One sentence, written for someone who does not know TCP.
        let meaning: String
        let color: Color
        var id: String { name }
    }

    /// Ordered for reading rather than alphabetically: the two states that fill
    /// a real port list come first, then setup and teardown in lifecycle order.
    ///
    /// Colour is triage, and the palette is deliberately four wide — Help prints
    /// a key for it, and `ConnectionStateTests` pins it so a new state cannot
    /// introduce a fifth colour without that key being updated:
    ///
    /// - `green` — serving (LISTEN)
    /// - `cyan` — carrying traffic (ESTABLISHED)
    /// - `orange` — worth a look (CLOSE_WAIT, the only state that reports a
    ///   problem rather than progress)
    /// - `gray` — handshake and teardown, which clear themselves
    ///
    /// Amber across the whole teardown group was considered and rejected twice
    /// over: `PillBadge` draws white text, which fails contrast on yellow, and
    /// flagging the very common TIME_WAIT would cry wolf.
    static let glossary: [Entry] = [
        Entry(name: "LISTEN",
              meaning: "Waiting for incoming connections. Something on your Mac is acting as a server on this port.",
              color: .green),
        Entry(name: "ESTABLISHED",
              meaning: "An open connection, live right now, with data able to flow both ways.",
              color: .cyan),
        Entry(name: "SYN_SENT",
              meaning: "Dialling out and waiting for an answer. Stuck here usually means the other end is unreachable or blocked.",
              color: .gray),
        Entry(name: "SYN_RCVD",
              meaning: "A connection is arriving and the handshake is half finished.",
              color: .gray),
        Entry(name: "CLOSE_WAIT",
              meaning: "The other side hung up and this app has not closed its end yet. A pile of these often means the app is leaking connections.",
              color: .orange),
        Entry(name: "FIN_WAIT_1",
              meaning: "This app started closing the connection and is waiting to be acknowledged.",
              color: .gray),
        Entry(name: "FIN_WAIT_2",
              meaning: "Half closed: this app has finished sending and is waiting for the other side to finish too.",
              color: .gray),
        Entry(name: "CLOSING",
              meaning: "Both ends began closing at the same moment. It clears on its own.",
              color: .gray),
        Entry(name: "LAST_ACK",
              meaning: "Closing, waiting for one final acknowledgement before the connection disappears.",
              color: .gray),
        Entry(name: "TIME_WAIT",
              meaning: "Just closed, held briefly by macOS so stray late packets cannot disturb a new connection. It clears on its own.",
              color: .gray),
        Entry(name: "CLOSED",
              meaning: "Finished. The connection is done and about to drop off the list.",
              color: .gray),
    ]

    /// Non-trapping on purpose: a duplicated state should fail a test, not
    /// crash the app at launch.
    private static let byName: [String: Entry] = glossary.reduce(into: [:]) { $0[$1.name] = $1 }

    static func entry(for raw: String?) -> Entry? {
        guard let key = normalized(raw) else { return nil }
        return byName[key]
    }

    static func description(for raw: String?) -> String? {
        entry(for: raw)?.meaning
    }

    /// Unknown states — and every UDP row, which has no state at all — fall back
    /// to `.secondary`, which stays outside the four-colour palette on purpose:
    /// "I cannot explain this" must not look like "recognised and unremarkable".
    static func color(for raw: String?) -> Color {
        entry(for: raw)?.color ?? .secondary
    }

    private static func normalized(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed.uppercased()
    }
}
