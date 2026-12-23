import AppKit
import Combine
import CRTKit
import ScreenCaptureKit
import ServiceManagement

/// Keeps the session in line with the settings and the connected displays.
@MainActor
final class AppModel: ObservableObject {
    enum Status: Equatable {
        case off
        case waitingForTelevision
        case starting
        case running
        case failed(String)
    }

    @Published private(set) var status = Status.off
    @Published private(set) var displays: [Display] = []
    @Published var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            store.save(settings)
            session?.update(with: settings)
            reconcile()
        }
    }

    /// Whether the test pattern is shown while the calibration window is open.
    @Published var showsTestPattern = true {
        didSet { updateTestPattern() }
    }

    var isCalibrating = false {
        didSet { updateTestPattern() }
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            if newValue {
                try? SMAppService.mainApp.register()
            } else {
                try? SMAppService.mainApp.unregister()
            }
        }
    }

    private static let maximumRetries = 3

    private let store = SettingsStore()
    private var session: Session?
    private var retriesLeft = maximumRetries
    /// Stops a configuration that failed from being tried over and over.
    private var failedConfiguration: Session.Configuration?
    private var reconciliation: Task<Void, Never>?
    private var needsReconciliation = false
    private var observers: Set<AnyCancellable> = []

    init() {
        settings = store.load()

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.displaysChanged() }
            .store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .delay(for: .seconds(2), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.retry() }
            .store(in: &observers)

        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in self?.session?.restoreSound() }
            .store(in: &observers)

        displaysChanged()
    }

    // MARK: - Actions

    /// The display used for the TV: the one chosen earlier, or the only one there is.
    var television: Display? {
        guard let key = settings.televisionKey else {
            return displays.count == 1 ? displays.first : nil
        }
        return displays.first { $0.key == key }
    }

    func setEnabled(_ isEnabled: Bool) {
        var updated = settings
        updated.isEnabled = isEnabled
        if isEnabled, updated.televisionKey == nil {
            updated.televisionKey = television?.key
        }
        settings = updated
        retry()
    }

    func showWinterScene() {
        session?.showWinterScene()
    }

    private func updateTestPattern() {
        session?.setTestPatternVisible(isCalibrating && showsTestPattern)
    }

    func quit() {
        Task {
            await shutDown()
            NSApp.terminate(nil)
        }
    }

    // MARK: - Session

    private func shutDown() async {
        await session?.stop()
        session = nil
    }

    private func displaysChanged() {
        let previous = displays
        displays = Display.external()
        if previous.map(\.id) != displays.map(\.id) {
            retriesLeft = Self.maximumRetries
            failedConfiguration = nil
        }
        session?.refreshLayout()
        reconcile()
    }

    private func retry() {
        retriesLeft = Self.maximumRetries
        failedConfiguration = nil
        reconcile()
    }

    /// Starts, stops or restarts the session as needed. Calls made while a
    /// change is under way are folded into one more pass.
    private func reconcile() {
        needsReconciliation = true
        guard reconciliation == nil else { return }
        reconciliation = Task {
            while needsReconciliation {
                needsReconciliation = false
                await applySettings()
            }
            reconciliation = nil
        }
    }

    private func applySettings() async {
        let wanted = settings.isEnabled
            ? television.map { Session.Configuration(television: $0.id, settings: settings) }
            : nil

        if let session, session.configuration != wanted {
            await session.stop()
            self.session = nil
        }
        guard let wanted else {
            status = settings.isEnabled ? .waitingForTelevision : .off
            return
        }
        guard session == nil, wanted != failedConfiguration else { return }

        status = .starting
        do {
            guard Session.requestScreenRecordingAccess() else { throw SessionError.screenRecordingDenied }
            let session = try Session(configuration: wanted) { [weak self] in self?.sessionStopped($0) }
            self.session = session
            try await session.start(with: settings)
            updateTestPattern()
            status = .running
        } catch {
            await session?.stop()
            session = nil
            failedConfiguration = wanted
            status = .failed(error.localizedDescription)
        }
    }

    private func sessionStopped(_ error: Error) {
        guard status == .running else { return }
        if (error as? SCStreamError)?.code == .userStopped {
            settings.isEnabled = false
            return
        }
        Task {
            await shutDown()
            guard retriesLeft > 0 else {
                status = .failed(error.localizedDescription)
                return
            }
            retriesLeft -= 1
            status = .starting
            try? await Task.sleep(for: .seconds(1))
            reconcile()
        }
    }
}
