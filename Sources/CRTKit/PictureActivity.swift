import Foundation

/// Carries word of changes in the picture from the capture queue to the session.
final class PictureActivity: @unchecked Sendable {
    /// Smaller changes, such as the menu bar clock or a blinking cursor, leave
    /// the rest of the picture as still as before.
    private static let threshold = 0.01

    private let lock = NSLock()
    private var hasChanged = false

    func note(changedShare: Double) {
        guard changedShare >= Self.threshold else { return }
        lock.withLock { hasChanged = true }
    }

    /// Returns whether the picture has changed since the last call.
    func takeChange() -> Bool {
        lock.withLock {
            defer { hasChanged = false }
            return hasChanged
        }
    }
}
