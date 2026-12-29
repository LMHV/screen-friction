import XCTest
@testable import ScreenFriction

final class ConfigStoreTests: XCTestCase {
    private static func makeTempDir() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("screen-friction-config-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testFreshDirectorySeedsBinanceDefaultRule() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ConfigStore(directoryURL: dir)
        let config = store.load()

        XCTAssertEqual(config.apps.count, 1)
        let binance = config.apps[0]
        XCTAssertEqual(binance.displayName, "Binance")
        XCTAssertEqual(binance.passKey, "binance")
        XCTAssertTrue(binance.isEnabled)
        XCTAssertEqual(binance.baseHoldSeconds, 10)
        XCTAssertEqual(binance.progressiveStepSeconds, 5)
        XCTAssertEqual(binance.maxHoldSeconds, 60)
        XCTAssertEqual(binance.passMinutes, 5)
        XCTAssertEqual(binance.dailyEntryLimit, 3)
        XCTAssertEqual(binance.capBehavior, .hardBlock)
        XCTAssertTrue(binance.overtimeAlertEnabled)
        XCTAssertEqual(binance.overtimeAlertMinutes, 5)
        XCTAssertEqual(binance.launchURLString, "https://app.binance.com/")
    }

    func testCorruptConfigJSONRecoversGracefullyToSeed() throws {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let corruptURL = dir.appendingPathComponent("config.json")
        try Data("{not valid json!!!".utf8).write(to: corruptURL)

        let store = ConfigStore(directoryURL: dir)
        let config = store.load()

        XCTAssertEqual(config.apps.count, 1)
        XCTAssertEqual(config.apps[0].passKey, "binance")
    }

    func testEnsureAppRegisteredRespectsAutoRegisterSettingAndCatalogPresets() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ConfigStore(directoryURL: dir)

        let ml = store.ensureAppRegistered(appName: "Mercado Libre")
        XCTAssertEqual(ml.displayName, "Mercado Libre")
        XCTAssertEqual(ml.passKey, "mercado-libre")
        XCTAssertEqual(ml.launchURLString, AppLaunchCatalog.preset(for: "Mercado Libre")?.launchURLString)
        XCTAssertNotNil(store.rule(for: "Mercado Libre"))
        XCTAssertEqual(store.load().apps.count, 2)

        // Calling again does not duplicate
        _ = store.ensureAppRegistered(appName: "  mercado   libre ")
        XCTAssertEqual(store.load().apps.count, 2)

        // Disable auto-registration
        var defaults = store.load().defaults
        defaults.autoRegisterUnknownApps = false
        store.updateDefaults(defaults)

        let tempApp = store.ensureAppRegistered(appName: "Música")
        XCTAssertEqual(tempApp.displayName, "Música")
        XCTAssertEqual(tempApp.passKey, "musica")
        XCTAssertNil(store.rule(for: "Música"))
        XCTAssertEqual(store.load().apps.count, 2)
    }

    func testDeleteGroupClearsMemberAppGroupIDsAndScheduleReferences() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ConfigStore(directoryURL: dir)
        let ig = AppRule(
            displayName: "Instagram",
            baseHoldSeconds: 10,
            progressiveStepSeconds: 5,
            maxHoldSeconds: 60,
            passMinutes: 5,
            dailyEntryLimit: nil,
            capBehavior: .hardBlock,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 5,
            launchURLString: "https://www.instagram.com/"
        )
        store.upsertApp(ig)

        let group = AppGroup(
            name: "Redes",
            isEnabled: true,
            dailyEntryLimit: 5,
            capBehavior: .hardBlock,
            shareProgressiveFriction: true
        )
        store.upsertGroup(group, memberAppIDs: [ig.id])

        let schedule = ProtectedSchedule(
            name: "Trabajo",
            isEnabled: true,
            weekdays: [2, 3, 4, 5, 6],
            startMinuteOfDay: 9 * 60,
            endMinuteOfDay: 18 * 60,
            targetScope: .selection(appIDs: [ig.id], groupIDs: [group.id]),
            enforcement: .hardBlock
        )
        store.upsertSchedule(schedule)

        XCTAssertEqual(store.rule(for: "Instagram")?.groupID, group.id)

        store.deleteGroup(id: group.id)

        let after = store.load()
        XCTAssertTrue(after.groups.isEmpty)
        XCTAssertNil(after.apps.first(where: { $0.id == ig.id })?.groupID)
        if case let .selection(appIDs, groupIDs) = after.schedules.first?.targetScope {
            XCTAssertEqual(appIDs, [ig.id])
            XCTAssertTrue(groupIDs.isEmpty)
        } else {
            XCTFail("Expected selection scope to remain with empty groupIDs")
        }
    }

    func testUpsertAppDeduplicatesByPassKeyAndPreservesAcrossReload() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ConfigStore(directoryURL: dir)
        let replacement = AppRule(
            displayName: "BINANCE",
            baseHoldSeconds: 20,
            progressiveStepSeconds: 10,
            maxHoldSeconds: 90,
            passMinutes: 10,
            dailyEntryLimit: 2,
            capBehavior: .emergencyHold(seconds: 45),
            overtimeAlertEnabled: false,
            overtimeAlertMinutes: 10,
            launchURLString: "https://app.binance.com/"
        )
        store.upsertApp(replacement)

        let reloaded = ConfigStore(directoryURL: dir).load()
        XCTAssertEqual(reloaded.apps.count, 1)
        XCTAssertEqual(reloaded.apps[0].baseHoldSeconds, 20)
        XCTAssertEqual(reloaded.apps[0].dailyEntryLimit, 2)
        XCTAssertEqual(reloaded.apps[0].capBehavior, .emergencyHold(seconds: 45))
    }

    func testUpsertAppOnPassKeyCollisionPreservesScheduleTargetAndDeduplicates() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ConfigStore(directoryURL: dir)
        let originalBinance = store.load().apps[0]
        let instagram = AppRule(displayName: "Instagram", baseHoldSeconds: 10)
        store.upsertApp(instagram)

        let schedule = ProtectedSchedule(
            name: "Trabajo",
            isEnabled: true,
            weekdays: ProtectedSchedule.allWeekdays,
            startMinuteOfDay: 9 * 60,
            endMinuteOfDay: 18 * 60,
            targetScope: .selection(appIDs: [originalBinance.id], groupIDs: []),
            enforcement: .hardBlock
        )
        store.upsertSchedule(schedule)

        // Adding a brand new AppRule with a different UUID but same passKey ("binance") preserves original ID
        let duplicateByKey = AppRule(displayName: "binance", baseHoldSeconds: 30)
        store.upsertApp(duplicateByKey)

        let afterAdd = store.load()
        XCTAssertEqual(afterAdd.apps.count, 2)
        XCTAssertEqual(afterAdd.apps.first(where: { $0.passKey == "binance" })?.id, originalBinance.id)
        if case let .selection(appIDs, _) = afterAdd.schedules.first?.targetScope {
            XCTAssertTrue(appIDs.contains(originalBinance.id))
        } else {
            XCTFail("Expected schedule selection preserved")
        }

        // Renaming Instagram to collide with Binance deduplicates both entries and preserves schedule targeting
        var renamed = instagram
        renamed.displayName = "Binance"
        store.upsertApp(renamed)

        let afterRename = store.load()
        XCTAssertEqual(afterRename.apps.count, 1)
        let survivingID = afterRename.apps[0].id
        if case let .selection(appIDs, _) = afterRename.schedules.first?.targetScope {
            XCTAssertEqual(appIDs, [survivingID])
        } else {
            XCTFail("Expected schedule selection rewritten to surviving app ID")
        }
    }

    func testLegacyV201ConfigWithoutSettingsLockDecodesWithoutDataLossAndLemonCashPresetMatches() throws {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let legacyJSON = """
        {
          "apps": [
            {
              "baseHoldSeconds": 20,
              "capBehavior": { "hardBlock": {} },
              "dailyEntryLimit": 10,
              "displayName": "Lemon Cash",
              "id": "11111111-1111-1111-1111-111111111111",
              "isEnabled": true,
              "maxHoldSeconds": 60,
              "overtimeAlertEnabled": true,
              "overtimeAlertMinutes": 5,
              "passKey": "lemon-cash",
              "passMinutes": 10,
              "progressiveStepSeconds": 30
            }
          ],
          "defaults": {
            "autoRegisterUnknownApps": true,
            "baseHoldSeconds": 10,
            "capBehavior": { "hardBlock": {} },
            "maxHoldSeconds": 60,
            "overtimeAlertEnabled": true,
            "overtimeAlertMinutes": 5,
            "passMinutes": 5,
            "progressiveStepSeconds": 5
          },
          "groups": [],
          "schedules": [],
          "schemaVersion": 1
        }
        """
        try Data(legacyJSON.utf8).write(to: dir.appendingPathComponent("config.json"))

        let store = ConfigStore(directoryURL: dir)
        let loaded = store.load()

        XCTAssertEqual(loaded.apps.count, 1)
        XCTAssertEqual(loaded.apps[0].displayName, "Lemon Cash")
        XCTAssertEqual(loaded.apps[0].dailyEntryLimit, 10)
        XCTAssertFalse(loaded.settingsLock.isEnabled)
        XCTAssertEqual(loaded.appearance, .system)
        XCTAssertEqual(AppLaunchCatalog.preset(for: "Lemon Cash")?.launchURLString, "https://lemon.me/app/")
    }

    func testV22LimitsAndLenientAppearanceDecodeAndUpdateAppearance() throws {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        // Unknown appearance string must NOT wipe config.json back to initialSeed!
        let futureJSON = """
        {
          "appearance": "sepia-future",
          "apps": [
            {
              "baseHoldSeconds": 30,
              "capBehavior": { "emergencyHold": { "seconds": 999 } },
              "dailyEntryLimit": 150,
              "displayName": "Lemon Cash",
              "id": "22222222-2222-2222-2222-222222222222",
              "isEnabled": true,
              "maxHoldSeconds": 999,
              "overtimeAlertEnabled": true,
              "overtimeAlertMinutes": 120,
              "passKey": "lemon-cash",
              "passMinutes": 120,
              "progressiveStepSeconds": 500
            }
          ],
          "defaults": {
            "autoRegisterUnknownApps": true,
            "baseHoldSeconds": 10,
            "capBehavior": { "hardBlock": {} },
            "dailyEntryLimit": 120,
            "maxHoldSeconds": 700,
            "overtimeAlertEnabled": true,
            "overtimeAlertMinutes": 120,
            "passMinutes": 120,
            "progressiveStepSeconds": 400
          },
          "groups": [],
          "schedules": [],
          "schemaVersion": 1
        }
        """
        try Data(futureJSON.utf8).write(to: dir.appendingPathComponent("config.json"))

        let store = ConfigStore(directoryURL: dir)
        let loaded = store.load()

        XCTAssertEqual(loaded.appearance, .system)
        XCTAssertEqual(loaded.apps.count, 1)
        XCTAssertEqual(loaded.apps[0].displayName, "Lemon Cash")

        let normApp = loaded.apps[0].normalized()
        XCTAssertEqual(normApp.progressiveStepSeconds, 300)
        XCTAssertEqual(normApp.maxHoldSeconds, 600)
        XCTAssertEqual(normApp.passMinutes, 60)
        XCTAssertEqual(normApp.overtimeAlertMinutes, 60)
        XCTAssertEqual(normApp.dailyEntryLimit, 100)
        XCTAssertEqual(normApp.capBehavior, .emergencyHold(seconds: 600))

        let normDefaults = loaded.defaults.normalized()
        XCTAssertEqual(normDefaults.progressiveStepSeconds, 300)
        XCTAssertEqual(normDefaults.maxHoldSeconds, 600)
        XCTAssertEqual(normDefaults.passMinutes, 60)
        XCTAssertEqual(normDefaults.overtimeAlertMinutes, 60)
        XCTAssertEqual(normDefaults.dailyEntryLimit, 100)

        let normGroup = AppGroup(name: "Redes", dailyEntryLimit: 150, capBehavior: .emergencyHold(seconds: 999)).normalized()
        XCTAssertEqual(normGroup.dailyEntryLimit, 100)
        XCTAssertEqual(normGroup.capBehavior, .emergencyHold(seconds: 600))

        let normSchedule = ProtectedSchedule(name: "Foco", enforcement: .strictHold(seconds: 999)).normalized()
        XCTAssertEqual(normSchedule.enforcement, .strictHold(seconds: 600))

        store.updateAppearance(.light)
        XCTAssertEqual(store.load().appearance, .light)
        XCTAssertEqual(store.load().apps.count, 1)

        // v2.4 / v2.5 / v2.7 backwards-compatible defaults when absent in legacy JSON
        XCTAssertEqual(loaded.apps[0].cooldownMinutes, 0)
        XCTAssertEqual(loaded.defaults.cooldownMinutes, 0)
        XCTAssertTrue(loaded.guidedBreathingEnabled)
        XCTAssertEqual(loaded.breathingStyle, .hoberman)
        XCTAssertEqual(loaded.hapticIntensityPercent, 75)
        XCTAssertTrue(loaded.repeatOvertimeAlerts)

        // Cooldown persistence & normalization + preference updates
        var withCooldown = store.load().apps[0]
        withCooldown.cooldownMinutes = 999
        store.upsertApp(withCooldown)
        XCTAssertEqual(ConfigStore(directoryURL: dir).load().apps[0].cooldownMinutes, 240)

        store.updateGuidedBreathingEnabled(false)
        store.updateBreathingStyle(.fibonacci)
        store.updateHapticIntensityPercent(135)
        XCTAssertEqual(ConfigStore(directoryURL: dir).load().hapticIntensityPercent, 100)
        store.updateHapticIntensityPercent(-20)
        XCTAssertEqual(ConfigStore(directoryURL: dir).load().hapticIntensityPercent, 0)
        store.updateHapticIntensityPercent(90)
        store.updateRepeatOvertimeAlerts(false)
        let reloadedPrefs = ConfigStore(directoryURL: dir).load()
        XCTAssertFalse(reloadedPrefs.guidedBreathingEnabled)
        XCTAssertEqual(reloadedPrefs.breathingStyle, .fibonacci)
        XCTAssertEqual(reloadedPrefs.hapticIntensityPercent, 90)
        XCTAssertFalse(reloadedPrefs.repeatOvertimeAlerts)

        // Decoding out-of-range hapticIntensityPercent JSON clamps cleanly to 0...100
        let highJSON = """
        {"schemaVersion": 1, "hapticIntensityPercent": 150}
        """
        let highDecoded = try JSONDecoder().decode(ScreenFrictionConfig.self, from: Data(highJSON.utf8))
        XCTAssertEqual(highDecoded.hapticIntensityPercent, 100)

        let lowJSON = """
        {"schemaVersion": 1, "hapticIntensityPercent": -5}
        """
        let lowDecoded = try JSONDecoder().decode(ScreenFrictionConfig.self, from: Data(lowJSON.utf8))
        XCTAssertEqual(lowDecoded.hapticIntensityPercent, 0)
    }
}
