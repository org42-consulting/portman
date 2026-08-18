import XCTest
import AppKit
@testable import Portman

@MainActor
final class AppIconCacheTests: XCTestCase {

    /// A pid that is guaranteed to be gone: spawn a trivial process and reap it.
    private func exitedPid() throws -> Int {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try p.run()
        let pid = Int(p.processIdentifier)
        p.waitUntilExit()
        return pid
    }

    func testLiveProcessResolvesAnIcon() {
        XCTAssertNotNil(
            AppIconCache.icon(for: "portman-test-live", pid: Int(getpid())),
            "the running test binary has a real executable path, so an icon must resolve"
        )
    }

    /// The cache is keyed per executable, so a lookup that fails only because
    /// *this* pid had already exited must not deny an icon to every future
    /// process sharing the same command name.
    func testFailedLookupForExitedPidDoesNotPoisonTheName() throws {
        let dead = try exitedPid()
        let name = "portman-test-poison"

        XCTAssertNil(
            AppIconCache.icon(for: name, pid: dead),
            "an exited pid has no resolvable executable, so no icon is expected"
        )

        XCTAssertNotNil(
            AppIconCache.icon(for: name, pid: Int(getpid())),
            "the earlier failure for a dead pid poisoned the cache for this name"
        )
    }

    /// Repeated lookups for the same live process stay consistent (the memo is
    /// returning the same image rather than re-resolving to something else).
    func testRepeatedLookupsAreStable() {
        let first = AppIconCache.icon(for: "portman-test-stable", pid: Int(getpid()))
        let second = AppIconCache.icon(for: "portman-test-stable", pid: Int(getpid()))
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second, "second lookup did not hit the memo")
    }
}
