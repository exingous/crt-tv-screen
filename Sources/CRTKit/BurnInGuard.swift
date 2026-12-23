import CoreGraphics
import Foundation

/// Decides when the TV has shown the same picture for too long.
///
/// A tube wears unevenly where a bright image stays in one place, and the ghost
/// it leaves is permanent. Moving pictures spread the wear; a dark screen stops it.
struct BurnInGuard {
    enum Phase: Equatable {
        case desktop
        case winterScene
        case dark
    }

    /// Even a moving scene is worse for the tube than no picture at all.
    static let sceneDuration: TimeInterval = 20 * 60
    /// Keeps the click that requests the scene from ending it.
    static let gracePeriod: TimeInterval = 3

    /// Seconds without activity before the scene starts. Nil turns it off.
    var delay: TimeInterval?
    private var lastActivity: TimeInterval
    private var sceneStart: TimeInterval?
    private var wasRequested = false

    init(delay: TimeInterval?, now: TimeInterval) {
        self.delay = delay
        lastActivity = now
    }

    /// The picture on the TV changed.
    mutating func pictureChanged(at now: TimeInterval) {
        // A scene that was asked for stays, even over a playing video.
        if !wasRequested { userReturned(at: now) }
    }

    /// The user did something on the TV's desktop.
    mutating func userReturned(at now: TimeInterval) {
        if wasRequested, let sceneStart, now - sceneStart < Self.gracePeriod { return }
        lastActivity = now
        sceneStart = nil
        wasRequested = false
    }

    mutating func requestScene(at now: TimeInterval) {
        sceneStart = now
        wasRequested = true
    }

    mutating func phase(at now: TimeInterval) -> Phase {
        if sceneStart == nil, let delay, now - lastActivity >= delay {
            sceneStart = now
        }
        guard let sceneStart else { return .desktop }
        return now - sceneStart < Self.sceneDuration ? .winterScene : .dark
    }

    /// Slowly moves the whole picture by a fraction of a percent, so that edges
    /// such as the menu bar never rest on the same spot of the tube.
    static func drift(at now: TimeInterval) -> CGVector {
        let step = (now / 30).rounded(.down)
        return CGVector(dx: 0.004 * sin(step * 0.7), dy: 0.004 * sin(step * 0.45))
    }
}
