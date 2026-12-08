import XCTest
@testable import Portman

/// Numbers parsed out of subprocess output must not depend on the user's
/// locale. On a comma-decimal locale (nl_NL, de_DE, fr_FR, …) `ps` prints
/// `%cpu` as "0,0", and `Double("0,0")` is nil — so every CPU reading silently
/// came back as 0.0.
final class SubprocessLocaleTests: XCTestCase {

    func testPsCpuOutputParsesAsDouble() {
        let raw = ProcessManager.run("/bin/ps", args: ["-p", "\(getpid())", "-o", "%cpu="])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        XCTAssertFalse(raw.isEmpty, "ps produced no output for our own pid")
        XCTAssertNotNil(
            Double(raw),
            "ps printed %cpu as \"\(raw)\", which Double() cannot parse — the child inherited a locale with a comma decimal separator"
        )
    }

    func testPsCpuOutputUsesADotDecimalSeparator() {
        let raw = ProcessManager.run("/bin/ps", args: ["-p", "\(getpid())", "-o", "%cpu="])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        XCTAssertFalse(raw.contains(","), "ps printed a comma decimal separator: \"\(raw)\"")
    }

    /// The end-to-end path the detail sheet uses: memory is an integer and so
    /// was never locale-sensitive, but it must keep working.
    func testDetailReportsNonZeroMemoryForOurOwnProcess() async throws {
        let port = PortInfo(
            port: 1, protocol_: "TCP", localAddress: "127.0.0.1",
            remoteAddress: nil, state: "LISTEN", pid: Int(getpid()),
            processName: "xctest", user: NSUserName()
        )

        let detail = try await ProcessManager.detail(for: port)

        XCTAssertGreaterThan(detail.memoryMB, 0, "RSS should be non-zero for a live process")
        XCTAssertFalse(detail.path.isEmpty)
        XCTAssertNotEqual(detail.path, "—", "our own executable path should resolve")
    }
}
