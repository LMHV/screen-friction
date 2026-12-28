import XCTest
@testable import ScreenFriction

final class PassStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: PassStore!

    override func setUp() {
        super.setUp()
        suiteName = "com.lmhv.screenfriction.tests.passstore.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        store = PassStore(defaults: defaults, storageKey: "test.passes")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        store = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testEmptyStoreHasNoActivePass() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertFalse(store.hasActivePass(for: "Binance", at: t0))
        XCTAssertTrue(store.activePasses(at: t0).isEmpty)
    }

    func testGrantPassNormalizesNameAndExpiresStrictlyAtBoundary() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        store.grantPass(for: "Binance", minutes: 5, at: t0)

        let justBeforeExpiry = t0.addingTimeInterval(299)
        let exactExpiry = t0.addingTimeInterval(300)
        let afterExpiry = t0.addingTimeInterval(301)

        XCTAssertTrue(store.hasActivePass(for: "Binance", at: justBeforeExpiry))
        XCTAssertTrue(store.hasActivePass(for: "binance", at: justBeforeExpiry))
        XCTAssertTrue(store.hasActivePass(for: "  BINANCE!! ", at: justBeforeExpiry))

        XCTAssertFalse(store.hasActivePass(for: "Binance", at: exactExpiry))
        XCTAssertFalse(store.hasActivePass(for: "Binance", at: afterExpiry))
    }

    func testGrantPassClampsMinutesBetween1And60() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        store.grantPass(for: "ZeroApp", minutes: 0, at: t0)
        XCTAssertTrue(store.hasActivePass(for: "ZeroApp", at: t0.addingTimeInterval(59)))
        XCTAssertFalse(store.hasActivePass(for: "ZeroApp", at: t0.addingTimeInterval(60)))

        store.grantPass(for: "NegativeApp", minutes: -5, at: t0)
        XCTAssertTrue(store.hasActivePass(for: "NegativeApp", at: t0.addingTimeInterval(59)))
        XCTAssertFalse(store.hasActivePass(for: "NegativeApp", at: t0.addingTimeInterval(60)))

        store.grantPass(for: "HugeApp", minutes: 999, at: t0)
        XCTAssertTrue(store.hasActivePass(for: "HugeApp", at: t0.addingTimeInterval(60 * 60 - 1)))
        XCTAssertFalse(store.hasActivePass(for: "HugeApp", at: t0.addingTimeInterval(60 * 60)))
    }

    func testRevokePassByNameAndKeyRemovesImmediately() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        store.grantPass(for: "Binance", minutes: 5, at: t0)
        store.grantPass(for: "Instagram", minutes: 5, at: t0)

        store.revokePass(for: "binance")
        XCTAssertFalse(store.hasActivePass(for: "Binance", at: t0.addingTimeInterval(10)))
        XCTAssertTrue(store.hasActivePass(for: "Instagram", at: t0.addingTimeInterval(10)))

        store.revokePass(key: "instagram")
        XCTAssertFalse(store.hasActivePass(for: "Instagram", at: t0.addingTimeInterval(10)))
    }

    func testActivePassesPrunesExpiredAndSortsBySoonestExpiry() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        store.grantPass(for: "ShortApp", minutes: 1, at: t0)
        store.grantPass(for: "LongApp", minutes: 10, at: t0)
        store.grantPass(for: "MidApp", minutes: 5, at: t0)

        let checkAt = t0.addingTimeInterval(90) // ShortApp expired, MidApp & LongApp remain
        let passes = store.activePasses(at: checkAt)

        XCTAssertEqual(passes.map(\.passKey), ["midapp", "longapp"])
        XCTAssertEqual(passes.map(\.displayName), ["MidApp", "LongApp"])

        // Confirm expired pass was pruned from backing UserDefaults
        let rawData = defaults.data(forKey: "test.passes")
        XCTAssertNotNil(rawData)
        if let rawData, let json = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any] {
            XCTAssertNil(json["shortapp"])
            XCTAssertEqual(json.count, 2)
        } else {
            XCTFail("Expected serialized dictionary in UserDefaults")
        }
    }

    func testRevokeAllPassesClearsEverythingAndReturnsKeys() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        store.grantPass(for: "Binance", minutes: 5, at: t0)
        store.grantPass(for: "Lemon Cash", minutes: 10, at: t0)

        let revoked = Set(store.revokeAllPasses())
        XCTAssertEqual(revoked, Set(["binance", "lemon-cash"]))
        XCTAssertTrue(store.activePasses(at: t0.addingTimeInterval(10)).isEmpty)
        XCTAssertNil(defaults.data(forKey: "test.passes"))
        XCTAssertTrue(store.revokeAllPasses().isEmpty)
    }
}
