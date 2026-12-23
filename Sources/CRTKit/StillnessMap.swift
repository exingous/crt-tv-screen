import Foundation

/// Finds bright parts of the picture that stay the same while the rest moves,
/// such as a channel logo over a video, and works out how far to dim them.
///
/// The picture is divided into small blocks, each followed on its own. Dimming is
/// too slow to notice and is lifted as soon as a block changes.
struct StillnessMap {
    static let columns = 128
    static let rows = 96

    /// Seconds a block must stay the same before it is dimmed.
    static let delay: TimeInterval = 120
    static let fadeDuration: TimeInterval = 60
    static let recoveryDuration: TimeInterval = 0.5
    /// Signal level of a fully dimmed block. A tube's light rises with roughly
    /// the 2.2nd power of the signal, so this cuts light and wear by half.
    static let dimmedLevel: Float = 0.7
    /// Largest difference, out of 255, that still counts as the same picture.
    /// Leaves room for compression noise in videos.
    static let tolerance = 6

    /// How much of each block's brightness to keep, 255 being all of it.
    private(set) var mask: [UInt8]

    private var levels: [Float]
    private var reference: [UInt8]
    private var unchangedSince: [TimeInterval]
    private var lastUpdate: TimeInterval

    init(blocks: Int = columns * rows, now: TimeInterval) {
        mask = [UInt8](repeating: 255, count: blocks)
        levels = [Float](repeating: 1, count: blocks)
        reference = [UInt8](repeating: 0, count: blocks * 4)
        unchangedSince = [TimeInterval](repeating: now, count: blocks)
        lastUpdate = now
    }

    /// Lifts all dimming and starts timing from the beginning.
    mutating func restore(at now: TimeInterval) {
        for block in unchangedSince.indices { unchangedSince[block] = now }
    }

    /// - Parameter pixels: The picture at one BGRA pixel per block.
    /// - Returns: Whether the mask is different from before.
    mutating func update(with pixels: [UInt8], at now: TimeInterval) -> Bool {
        let elapsed = max(0, now - lastUpdate)
        lastUpdate = now
        let range = 1 - Self.dimmedLevel
        let fade = range * Float(elapsed / Self.fadeDuration)
        let recovery = range * Float(elapsed / Self.recoveryDuration)

        var hasChanged = false
        for block in levels.indices {
            let offset = block * 4
            // Comparing with the last accepted picture, not the previous one,
            // also catches changes that are slow.
            let difference = max(
                abs(Int(pixels[offset]) - Int(reference[offset])),
                abs(Int(pixels[offset + 1]) - Int(reference[offset + 1])),
                abs(Int(pixels[offset + 2]) - Int(reference[offset + 2]))
            )
            if difference > Self.tolerance {
                reference[offset] = pixels[offset]
                reference[offset + 1] = pixels[offset + 1]
                reference[offset + 2] = pixels[offset + 2]
                unchangedSince[block] = now
            }

            var target: Float = 1
            if now - unchangedSince[block] >= Self.delay {
                target = Self.level(forBrightness: Self.brightness(of: pixels, at: offset))
            }
            if levels[block] > target {
                levels[block] = max(target, levels[block] - fade)
            } else {
                levels[block] = min(target, levels[block] + recovery)
            }

            let value = UInt8((levels[block] * 255).rounded())
            if mask[block] != value {
                mask[block] = value
                hasChanged = true
            }
        }
        return hasChanged
    }

    /// Dark blocks hardly wear the tube and are left alone.
    static func level(forBrightness brightness: Float) -> Float {
        let amount = min(max((brightness - 0.25) / 0.35, 0), 1)
        return 1 - (1 - dimmedLevel) * amount
    }

    private static func brightness(of pixels: [UInt8], at offset: Int) -> Float {
        (0.114 * Float(pixels[offset]) + 0.587 * Float(pixels[offset + 1]) + 0.299 * Float(pixels[offset + 2])) / 255
    }
}
