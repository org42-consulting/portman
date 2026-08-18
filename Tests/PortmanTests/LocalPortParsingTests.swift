import XCTest
@testable import Portman

/// `ProcessManager.parseLocalPorts` reads `lsof -a -p PID -i -n -P -F n` output
/// and must yield the *local* ports held by the process, once each.
final class LocalPortParsingTests: XCTestCase {

    func testListeningPortIsParsed() {
        XCTAssertEqual(ProcessManager.parseLocalPorts("n*:62905"), [62905])
    }

    /// The last colon of an established connection's address belongs to the
    /// *remote* endpoint, so `->` has to be split off first.
    func testEstablishedConnectionYieldsLocalPortNotRemotePort() {
        let raw = "n192.168.1.10:53512->140.82.113.25:443"

        XCTAssertEqual(
            ProcessManager.parseLocalPorts(raw), [53512],
            "returned the remote port instead of the local one"
        )
    }

    /// One port held on several descriptors must collapse — the detail view
    /// feeds this straight into `ForEach(id: \\.self)`, which requires unique ids.
    func testPortHeldOnMultipleDescriptorsIsDeduplicated() {
        let raw = """
        n*:62905
        n*:62905
        n*:62905
        """

        XCTAssertEqual(ProcessManager.parseLocalPorts(raw), [62905])
    }

    func testResultIsSortedAscending() {
        let raw = """
        n*:9090
        n*:22
        n*:8080
        """

        XCTAssertEqual(ProcessManager.parseLocalPorts(raw), [22, 8080, 9090])
    }

    func testWildcardPortIsSkipped() {
        XCTAssertEqual(ProcessManager.parseLocalPorts("n*:*"), [])
    }

    func testIPv6AddressIsParsed() {
        XCTAssertEqual(ProcessManager.parseLocalPorts("n[::1]:8080"), [8080])
    }

    func testIPv6EstablishedConnectionYieldsLocalPort() {
        XCTAssertEqual(
            ProcessManager.parseLocalPorts("n[::1]:51000->[::1]:5432"), [51000]
        )
    }

    func testNonAddressLinesAreIgnored() {
        let raw = """
        p1234
        cnode
        f10
        n*:3000
        """

        XCTAssertEqual(ProcessManager.parseLocalPorts(raw), [3000])
    }

    /// A mixed listener + accepted connections, as a real server produces.
    func testListenerWithAcceptedConnectionsYieldsBothLocalPorts() {
        let raw = """
        n*:8080
        n127.0.0.1:8080->127.0.0.1:54321
        n127.0.0.1:8080->127.0.0.1:54322
        n127.0.0.1:53512->140.82.113.25:443
        """

        XCTAssertEqual(ProcessManager.parseLocalPorts(raw), [8080, 53512])
    }
}
