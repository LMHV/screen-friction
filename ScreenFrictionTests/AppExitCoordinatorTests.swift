import UIKit
import XCTest
@testable import ScreenFriction

@MainActor
private final class MockURLOpener: URLOpening {
    struct Call {
        let url: URL
        let universalLinksOnly: Bool
    }

    var results: [Bool] = []
    private(set) var calls: [Call] = []

    func open(
        _ url: URL,
        options: [UIApplication.OpenExternalURLOptionsKey: Any]
    ) async -> Bool {
        let universalOnly = (options[.universalLinksOnly] as? Bool) ?? false
        calls.append(Call(url: url, universalLinksOnly: universalOnly))
        if !results.isEmpty {
            return results.removeFirst()
        }
        return true
    }
}

@MainActor
private final class MockAppSuspender: AppSuspending {
    private(set) var suspendCallCount = 0

    func suspend() {
        suspendCallCount += 1
    }
}

final class AppExitCoordinatorTests: XCTestCase {
    @MainActor
    func testExitOnCancelSuspendsAppWithoutOpeningURLs() {
        let opener = MockURLOpener()
        let suspender = MockAppSuspender()
        let coordinator = AppExitCoordinator(urlOpener: opener, suspender: suspender)

        coordinator.exitOnCancel()

        XCTAssertEqual(suspender.suspendCallCount, 1)
        XCTAssertTrue(opener.calls.isEmpty)
    }

    @MainActor
    func testExitOnEnterWithHTTPSURLUsesUniversalLinksOnlyAndSkipsFallbackOnSuccess() async {
        let opener = MockURLOpener()
        opener.results = [true]
        let suspender = MockAppSuspender()
        let coordinator = AppExitCoordinator(urlOpener: opener, suspender: suspender)

        await coordinator.exitOnEnter(appName: "Binance", launchURLString: "https://app.binance.com/")

        XCTAssertEqual(opener.calls.count, 1)
        XCTAssertEqual(opener.calls[0].url.absoluteString, "https://app.binance.com/")
        XCTAssertTrue(opener.calls[0].universalLinksOnly)
        XCTAssertEqual(suspender.suspendCallCount, 0)
    }

    @MainActor
    func testExitOnEnterWithHTTPSURLFallsBackToReturnShortcutWhenUniversalLinkFails() async {
        let opener = MockURLOpener()
        opener.results = [false, true]
        let suspender = MockAppSuspender()
        let coordinator = AppExitCoordinator(urlOpener: opener, suspender: suspender)

        await coordinator.exitOnEnter(appName: "Binance", launchURLString: "https://app.binance.com/")

        XCTAssertEqual(opener.calls.count, 2)
        XCTAssertEqual(opener.calls[0].url.absoluteString, "https://app.binance.com/")
        XCTAssertTrue(opener.calls[0].universalLinksOnly)

        let fallback = opener.calls[1]
        XCTAssertFalse(fallback.universalLinksOnly)
        let components = URLComponents(url: fallback.url, resolvingAgainstBaseURL: false)
        XCTAssertEqual(components?.scheme, "shortcuts")
        XCTAssertEqual(components?.host, "run-shortcut")
        XCTAssertEqual(Self.queryValue("name", in: components), "ScreenFrictionReturn")
        XCTAssertEqual(Self.queryValue("input", in: components), "text")
        XCTAssertEqual(Self.queryValue("text", in: components), "enter:Binance")
    }

    @MainActor
    func testExitOnEnterWithCustomSchemeOpensWithoutUniversalLinksOnlyAndFallsBackOnFailure() async {
        let opener = MockURLOpener()
        opener.results = [false, true]
        let suspender = MockAppSuspender()
        let coordinator = AppExitCoordinator(urlOpener: opener, suspender: suspender)

        await coordinator.exitOnEnter(appName: "Instagram", launchURLString: "instagram://app")

        XCTAssertEqual(opener.calls.count, 2)
        XCTAssertEqual(opener.calls[0].url.absoluteString, "instagram://app")
        XCTAssertFalse(opener.calls[0].universalLinksOnly)

        let fallback = opener.calls[1]
        let components = URLComponents(url: fallback.url, resolvingAgainstBaseURL: false)
        XCTAssertEqual(components?.scheme, "shortcuts")
        XCTAssertEqual(Self.queryValue("text", in: components), "enter:Instagram")
    }

    @MainActor
    func testExitOnEnterWithNilLaunchURLFallsBackWithPercentEncodedAppName() async {
        let opener = MockURLOpener()
        opener.results = [true]
        let suspender = MockAppSuspender()
        let coordinator = AppExitCoordinator(urlOpener: opener, suspender: suspender)

        await coordinator.exitOnEnter(appName: "Mercado Libre", launchURLString: nil)

        XCTAssertEqual(opener.calls.count, 1)
        let call = opener.calls[0]
        XCTAssertFalse(call.universalLinksOnly)
        XCTAssertTrue(call.url.absoluteString.contains("Mercado%20Libre"))

        let components = URLComponents(url: call.url, resolvingAgainstBaseURL: false)
        XCTAssertEqual(Self.queryValue("text", in: components), "enter:Mercado Libre")
    }

    private static func queryValue(_ name: String, in components: URLComponents?) -> String? {
        components?.queryItems?.first(where: { $0.name == name })?.value
    }
}
