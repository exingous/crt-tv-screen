import Foundation
import Testing
@testable import CRTKit

@Suite struct SettingsTests {
    @Test func settingsSurviveARoundTrip() throws {
        let suite = "CRTKitTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        #expect(store.load() == Settings())

        var settings = Settings()
        settings.televisionKey = "1-2-3"
        settings.desktop = .large
        settings.insets.left = 0.08
        settings.signal = SignalMode(width: 720, height: 480, refreshRate: 59.94)
        store.save(settings)
        #expect(store.load() == settings)
    }

    @Test func missingValuesKeepTheirDefaults() throws {
        let settings = try JSONDecoder().decode(Settings.self, from: Data(#"{"desktop":"large"}"#.utf8))
        #expect(settings.desktop == .large)
        #expect(settings.winterSceneDelay == Settings().winterSceneDelay)
        #expect(settings.dimsStillAreas)
    }

    @Test(arguments: DesktopSize.allCases)
    func desktopsMatchTheShapeOfTheTube(size: DesktopSize) {
        #expect(size.width * 3 == size.height * 4)
    }
}
