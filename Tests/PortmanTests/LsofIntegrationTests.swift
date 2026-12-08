import XCTest
@testable import Portman

/// Exercises the parser against the *live* `lsof` binary rather than a fixture.
/// This is the check that would have caught the field-order bug regardless of
/// what a hand-written fixture assumed.
final class LsofIntegrationTests: XCTestCase {

    private func runLsof() throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-i", "-n", "-P", "-F", "pPcLnT"]
        let pipe = Pipe()
        process.standardOutput = pipe
        // nullDevice, not a Pipe: nobody drains stderr here either, and a full
        // pipe buffer would block the child.
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    func testLiveLsofOutputYieldsStatefulTcpRows() throws {
        guard FileManager.default.isExecutableFile(atPath: "/usr/sbin/lsof") else {
            throw XCTSkip("lsof unavailable")
        }
        let raw = try runLsof()
        try XCTSkipIf(raw.isEmpty, "lsof returned no output")

        let ports = NetworkScanner.parseLsofOutput(raw)
        try XCTSkipIf(ports.isEmpty, "no active ports on this host")

        // Every row must have a sane port and a known protocol.
        for p in ports {
            XCTAssertGreaterThan(p.port, 0)
            XCTAssertTrue(["TCP", "UDP"].contains(p.protocol_), "unexpected protocol \(p.protocol_)")
            XCTAssertFalse(p.processName.isEmpty)
        }

        // `lsof` reported at least one TST= line, so at least one parsed row
        // must carry a state. A regression that drops state fails here.
        if raw.contains("TST=") {
            let stateful = ports.filter { $0.state != nil }
            XCTAssertFalse(
                stateful.isEmpty,
                "lsof reported TCP states but no parsed row carries one"
            )
        }

        // Row identity must be unique — SwiftUI's ForEach relies on it.
        let ids = ports.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count, "duplicate PortInfo.id in live output")
    }
}
