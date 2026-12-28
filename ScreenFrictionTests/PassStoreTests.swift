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

    func testCooldownActivatesAfterPassExpiryPrunesAtBoundaryAndHandlesEarlyCloseReopenAndRevoke() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        // 5 min pass + 15 min cooldown => pass ends at +300s, cooldown ends at +1200s
        store.grantPass(for: "Binance", minutes: 5, cooldownMinutes: 15, at: t0)

        // While pass is active, cooldown is not yet active
        XCTAssertTrue(store.hasActivePass(for: "Binance", at: t0.addingTimeInterval(120)))
        XCTAssertNil(store.activeCooldownEnd(for: "Binance", at: t0.addingTimeInterval(120)))
        XCTAssertTrue(store.activeCooldowns(at: t0.addingTimeInterval(120)).isEmpty)

        // Immediately after pass expires (+300s), cooldown is active until +1200s
        let expectedEnd = t0.addingTimeInterval(1200)
        XCTAssertFalse(store.hasActivePass(for: "Binance", at: t0.addingTimeInterval(300)))
        XCTAssertEqual(store.activeCooldownEnd(for: "Binance", at: t0.addingTimeInterval(300)), expectedEnd)
        XCTAssertEqual(store.activeCooldowns(at: t0.addingTimeInterval(600)).map(\.passKey), ["binance"])

        // Strictly expires at +1200s and prunes backing storage
        XCTAssertNil(store.activeCooldownEnd(for: "Binance", at: expectedEnd))
        XCTAssertTrue(store.activeCooldowns(at: expectedEnd).isEmpty)

        // Early close adjusts cooldown to closeTime + 15m; silent reopen restores passExpiry + 15m
        store.grantPass(for: "Lemon Cash", minutes: 5, cooldownMinutes: 15, at: t0)
        store.adjustCooldownOnEarlyClose(for: "Lemon Cash", at: t0.addingTimeInterval(60))
        // After pass expires at +300s, cooldown ends at +60 + 900 = +960s
        XCTAssertEqual(
            store.activeCooldownEnd(for: "Lemon Cash", at: t0.addingTimeInterval(300)),
            t0.addingTimeInterval(960)
        )

        // Reopen silently before pass expires (+120s) restores full end (+300 + 900 = +1200s)
        store.restoreCooldownOnSilentReopen(for: "Lemon Cash", at: t0.addingTimeInterval(120))
        XCTAssertEqual(
            store.activeCooldownEnd(for: "Lemon Cash", at: t0.addingTimeInterval(300)),
            t0.addingTimeInterval(1200)
        )

        // Revoking an active pass early at +60s transitions into immediate cooldown (+60 + 900 = +960s)
        store.grantPass(for: "Instagram", minutes: 5, cooldownMinutes: 15, at: t0)
        store.revokePass(for: "Instagram", at: t0.addingTimeInterval(60))
        XCTAssertFalse(store.hasActivePass(for: "Instagram", at: t0.addingTimeInterval(61)))
        XCTAssertEqual(
            store.activeCooldownEnd(for: "Instagram", at: t0.addingTimeInterval(61)),
            t0.addingTimeInterval(960)
        )

        // Clear single & clear all
        store.clearCooldown(key: "instagram")
        XCTAssertNil(store.activeCooldownEnd(for: "Instagram", at: t0.addingTimeInterval(61)))
        store.clearAllCooldowns()
        XCTAssertTrue(store.activeCooldowns(at: t0.addingTimeInterval(300)).isEmpty)
    }

    func testLegacyStoredPassWithoutCooldownMinutesDecodesCleanly() throws {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let legacyJSON = """
        {"binance":{"displayName":"Binance","expiresAt":\(t0.addingTimeInterval(300).timeIntervalSince1970)}}
        """
        defaults.set(Data(legacyJSON.utf8), forKey: "test.passes")

        XCTAssertTrue(store.hasActivePass(for: "Binance", at: t0.addingTimeInterval(60)))
        XCTAssertNil(store.activeCooldownEnd(for: "Binance", at: t0.addingTimeInterval(301)))
    }

    func testClearCooldownZeroesStoredPassCooldownAndRevokeAfterEarlyCloseDoesNotExtend() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        // 1. Disabling/clearing cooldown while pass is active must NOT resurrect cooldown on close/reopen/revoke
        store.grantPass(for: "Binance", minutes: 5, cooldownMinutes: 15, at: t0)
        store.clearCooldown(key: "binance")
        store.adjustCooldownOnEarlyClose(for: "Binance", at: t0.addingTimeInterval(60))
        store.restoreCooldownOnSilentReopen(for: "Binance", at: t0.addingTimeInterval(90))
        store.revokePass(for: "Binance", at: t0.addingTimeInterval(120))
        XCTAssertNil(store.activeCooldownEnd(for: "Binance", at: t0.addingTimeInterval(121)))

        // 2. Revoking an active pass after an early close keeps the shorter early-close cooldown (does not extend)
        store.grantPass(for: "Lemon Cash", minutes: 10, cooldownMinutes: 15, at: t0)
        store.adjustCooldownOnEarlyClose(for: "Lemon Cash", at: t0.addingTimeInterval(60)) // ends at +960s
        store.revokePass(for: "Lemon Cash", at: t0.addingTimeInterval(300)) // naive revoke would set +1200s
        XCTAssertEqual(
            store.activeCooldownEnd(for: "Lemon Cash", at: t0.addingTimeInterval(301)),
            t0.addingTimeInterval(960)
        )

        // 3. startCooldown creates standalone cooldown cleanly
        store.startCooldown(for: "Instagram", minutes: 20, at: t0)
        XCTAssertEqual(
            store.activeCooldownEnd(for: "Instagram", at: t0.addingTimeInterval(60)),
            t0.addingTimeInterval(1200)
        )
    }
}
