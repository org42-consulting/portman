import XCTest
@testable import Portman

/// Fixtures below are verbatim `lsof -i -n -P -F pPcLnT` output captured on
/// macOS (Darwin 25.6). Note the field order: `TST=` arrives *after* `n`.
final class LsofParsingTests: XCTestCase {

    func testListenStateIsParsed() {
        let raw = """
        p36037
        crapportd
        Lorg42
        f10
        PTCP
        n*:62905
        TST=LISTEN
        TQR=0
        TQS=0
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(ports.first?.port, 62905)
        XCTAssertEqual(ports.first?.protocol_, "TCP")
        XCTAssertEqual(ports.first?.processName, "rapportd")
        XCTAssertEqual(ports.first?.user, "org42")
        XCTAssertEqual(ports.first?.state, "LISTEN")
    }

    func testEstablishedStateAndRemoteAddressAreParsed() {
        let raw = """
        p500
        cSafari
        Lorg42
        f22
        PTCP
        n192.168.1.10:53512->140.82.113.25:443
        TST=ESTABLISHED
        TQR=0
        TQS=0
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(ports.first?.port, 53512)
        XCTAssertEqual(ports.first?.localAddress, "192.168.1.10")
        XCTAssertEqual(ports.first?.remoteAddress, "140.82.113.25:443")
        XCTAssertEqual(ports.first?.state, "ESTABLISHED")
    }

    /// The state of the final descriptor in the stream has no following `f`/`p`
    /// line to trigger a flush, so it is the easiest one to drop.
    func testStateOfFinalDescriptorIsNotLost() {
        let raw = """
        p1
        claunchd
        Lroot
        f5
        PTCP
        n*:22
        TST=LISTEN
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(ports.first?.state, "LISTEN")
    }

    /// UDP rows carry no `TST=` line at all — they must still be emitted.
    func testUdpRowWithoutStateIsStillParsed() {
        let raw = """
        p36103
        creplicatord
        Lorg42
        f8
        PUDP
        n*:58234
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(ports.first?.port, 58234)
        XCTAssertEqual(ports.first?.protocol_, "UDP")
        XCTAssertNil(ports.first?.state)
    }

    /// A TCP descriptor's state must not bleed onto a later stateless UDP one.
    func testStateDoesNotLeakToNextDescriptor() {
        let raw = """
        p700
        cmixed
        Lorg42
        f3
        PTCP
        n*:8080
        TST=LISTEN
        f4
        PUDP
        n*:9090
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 2)
        let tcp = ports.first { $0.port == 8080 }
        let udp = ports.first { $0.port == 9090 }
        XCTAssertEqual(tcp?.state, "LISTEN")
        XCTAssertNil(udp?.state, "UDP descriptor picked up the previous fd's state")
    }

    /// State must not bleed across a process boundary either.
    func testStateDoesNotLeakToNextProcess() {
        let raw = """
        p800
        cfirst
        Lorg42
        f3
        PTCP
        n*:8080
        TST=LISTEN
        p801
        csecond
        Lorg42
        f3
        PUDP
        n*:9090
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 2)
        XCTAssertEqual(ports.first { $0.port == 8080 }?.processName, "first")
        let second = ports.first { $0.port == 9090 }
        XCTAssertEqual(second?.processName, "second")
        XCTAssertNil(second?.state)
    }

    /// `TQR=`/`TQS=` also begin with `T` and must not be mistaken for state.
    func testQueueFieldsAreNotTreatedAsState() {
        let raw = """
        p900
        cqueues
        Lorg42
        f3
        PTCP
        n*:7070
        TQR=0
        TQS=0
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertNil(ports.first?.state)
    }

    /// A command name containing a newline is split across two lines. The
    /// stray line starts with neither a known key nor a valid address; it
    /// must not corrupt the surrounding rows.
    func testCommandNameContainingANewlineDoesNotBreakNeighbouringRows() {
        let raw = """
        p700
        cweird\nname
        Lorg42
        f3
        PTCP
        n*:8080
        TST=LISTEN
        p701
        cnormal
        Lorg42
        f3
        PUDP
        n*:9090
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        let normal = ports.first { $0.port == 9090 }
        XCTAssertEqual(normal?.processName, "normal")
        // The 8080 row's address still parses; only its process name is split.
        let odd = ports.first { $0.port == 8080 }
        XCTAssertEqual(odd?.state, "LISTEN")
    }

    /// An IPv6 address with a zone id (link-local `fe80::1%en0`) keeps the
    /// zone inside the host string; the port must still parse.
    func testIPv6AddressWithZoneIdParsesPort() {
        let raw = """
        p800
        cmixed
        Lorg42
        f3
        PTCP
        n[fe80::1%en0]:8080
        TST=LISTEN
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(ports.first?.port, 8080)
        // The zone id rides along in the host string; display/filter only.
        XCTAssertEqual(ports.first?.localAddress, "[fe80::1%en0]")
    }

    /// Wildcard UDP rows (`*:*`) have no numeric port and should be skipped.
    func testWildcardAddressIsSkipped() {
        let raw = """
        p36087
        cidentityservicesd
        Lorg42
        f10
        PUDP
        n*:*
        """

        XCTAssertTrue(NetworkScanner.parseLsofOutput(raw).isEmpty)
    }

    /// A listening socket and the connections accepted on it share pid+port+
    /// protocol and therefore collapse into one row. Which state that row shows
    /// must not depend on the order lsof happens to walk the descriptors, so
    /// LISTEN wins — it is the fact the user is looking for.
    func testListenIsPreferredWhenDescriptorsCollapse() {
        let raw = """
        p400
        cserver
        Lorg42
        f20
        PTCP
        n127.0.0.1:8080->127.0.0.1:54321
        TST=ESTABLISHED
        f3
        PTCP
        n*:8080
        TST=LISTEN
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(
            ports.first?.state, "LISTEN",
            "the collapsed row kept whichever descriptor lsof emitted first"
        )
    }

    /// Rows that tie on the sort key must land in the same order regardless of
    /// emission order, otherwise the list reshuffles between refreshes.
    func testEqualPortsAreOrderedIndependentlyOfEmissionOrder() {
        func fixture(firstPid: Int, secondPid: Int) -> String {
            """
            p\(firstPid)
            cfirst
            Lorg42
            f3
            PTCP
            n*:8080
            TST=LISTEN
            p\(secondPid)
            csecond
            Lorg42
            f3
            PTCP
            n*:8080
            TST=LISTEN
            """
        }

        let forward = NetworkScanner.parseLsofOutput(fixture(firstPid: 200, secondPid: 100))
        let reversed = NetworkScanner.parseLsofOutput(fixture(firstPid: 100, secondPid: 200))

        XCTAssertEqual(forward.count, 2)
        XCTAssertEqual(
            forward.map(\.id), reversed.map(\.id),
            "row order depends on lsof emission order"
        )
    }

    /// Two descriptors on the same pid/port/protocol collapse to one row.
    func testDuplicateDescriptorsAreDeduplicated() {
        let raw = """
        p36037
        crapportd
        Lorg42
        f10
        PTCP
        n*:62905
        TST=LISTEN
        f11
        PTCP
        n*:62905
        TST=LISTEN
        """

        let ports = NetworkScanner.parseLsofOutput(raw)

        XCTAssertEqual(ports.count, 1)
        XCTAssertEqual(ports.first?.state, "LISTEN")
    }
}
