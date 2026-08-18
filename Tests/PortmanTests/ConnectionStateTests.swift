import XCTest
import SwiftUI
@testable import Portman

/// The glossary is the single source of truth shared by the row badge and the
/// Help sheet, so these tests pin both the colours the list has always used
/// and the completeness of the explanations Help promises to show.
final class ConnectionStateTests: XCTestCase {

    // MARK: - Colours (must match what the row rendered before the glossary)

    func testListenIsGreen() {
        XCTAssertEqual(ConnectionState.color(for: "LISTEN"), .green)
    }

    func testEstablishedIsCyan() {
        XCTAssertEqual(ConnectionState.color(for: "ESTABLISHED"), .cyan)
    }

    /// The one state that reports a problem rather than routine progress: the
    /// peer hung up and the app never closed its end.
    func testCloseWaitIsOrangeBecauseItSignalsATrappedConnection() {
        XCTAssertEqual(ConnectionState.color(for: "CLOSE_WAIT"), .orange)
    }

    /// Handshake and teardown are housekeeping that clears itself, so they read
    /// as quiet grey — tinting them would cry wolf on every TIME_WAIT.
    func testTransientStatesAreGrey() {
        for state in ["SYN_SENT", "SYN_RCVD", "FIN_WAIT_1", "FIN_WAIT_2",
                      "CLOSING", "LAST_ACK", "TIME_WAIT", "CLOSED"] {
            XCTAssertEqual(ConnectionState.color(for: state), .gray, "\(state) should be grey")
        }
    }

    func testUnknownStateFallsBackToSecondary() {
        XCTAssertEqual(ConnectionState.color(for: "NOT_A_STATE"), .secondary)
    }

    /// A state Portman recognises but considers unremarkable must still look
    /// different from one it cannot explain at all.
    func testRecognisedQuietStateIsNotTheUnknownFallback() {
        XCTAssertNotEqual(ConnectionState.color(for: "TIME_WAIT"),
                          ConnectionState.color(for: "NOT_A_STATE"))
    }

    /// Colour now carries meaning, and Help prints a key for it. Pin the palette
    /// so adding a state in a new colour forces that key to be updated too.
    func testGlossaryUsesOnlyThePaletteHelpExplains() {
        let used = Set(ConnectionState.glossary.map(\.color))
        XCTAssertEqual(used, [.green, .cyan, .orange, .gray])
    }

    /// UDP rows carry no state at all.
    func testMissingStateFallsBackToSecondary() {
        XCTAssertEqual(ConnectionState.color(for: nil), .secondary)
    }

    // MARK: - Descriptions

    func testDescriptionIsFoundForKnownState() {
        XCTAssertNotNil(ConnectionState.description(for: "LISTEN"))
    }

    func testDescriptionIsNilForUnknownState() {
        XCTAssertNil(ConnectionState.description(for: "NOT_A_STATE"))
    }

    func testDescriptionIsNilWhenStateIsMissing() {
        XCTAssertNil(ConnectionState.description(for: nil))
    }

    // MARK: - Case insensitivity

    /// `lsof` reports upper case, but the row already lower-cased defensively
    /// before comparing, so the glossary must not care either.
    func testLookupIsCaseInsensitive() {
        XCTAssertEqual(ConnectionState.color(for: "listen"), ConnectionState.color(for: "LISTEN"))
        XCTAssertEqual(ConnectionState.description(for: "Established"),
                       ConnectionState.description(for: "ESTABLISHED"))
    }

    func testSurroundingWhitespaceIsIgnored() {
        XCTAssertEqual(ConnectionState.description(for: " LISTEN "),
                       ConnectionState.description(for: "LISTEN"))
    }

    // MARK: - Glossary completeness

    /// Every TCP state the macOS `lsof` binary can print (verified against
    /// `strings /usr/sbin/lsof` on Darwin 25.6). If a row can show a badge,
    /// Help must be able to explain it.
    func testGlossaryCoversEveryStateLsofCanReport() {
        let reported = [
            "CLOSED", "CLOSE_WAIT", "CLOSING", "ESTABLISHED",
            "FIN_WAIT_1", "FIN_WAIT_2", "LAST_ACK", "LISTEN",
            "SYN_RCVD", "SYN_SENT", "TIME_WAIT",
        ]
        for state in reported {
            XCTAssertNotNil(ConnectionState.description(for: state),
                            "No Help text for state \(state)")
        }
    }

    func testGlossaryEntriesAreSelfConsistent() {
        for entry in ConnectionState.glossary {
            XCTAssertEqual(ConnectionState.description(for: entry.name), entry.meaning,
                           "Lookup disagrees with glossary entry \(entry.name)")
            XCTAssertEqual(ConnectionState.color(for: entry.name), entry.color,
                           "Colour lookup disagrees with glossary entry \(entry.name)")
        }
    }

    func testGlossaryHasNoDuplicateStates() {
        let names = ConnectionState.glossary.map(\.name)
        XCTAssertEqual(names.count, Set(names).count, "Duplicate state in glossary")
    }

    func testGlossaryLeadsWithTheTwoStatesUsersSeeMost() {
        XCTAssertEqual(ConnectionState.glossary.first?.name, "LISTEN")
        XCTAssertEqual(ConnectionState.glossary.dropFirst().first?.name, "ESTABLISHED")
    }

    func testEveryMeaningIsAPlainSentence() {
        for entry in ConnectionState.glossary {
            XCTAssertFalse(entry.meaning.isEmpty, "\(entry.name) has no meaning")
            XCTAssertFalse(entry.meaning.contains("TST="),
                           "\(entry.name) leaks lsof syntax into user-facing text")
        }
    }
}
