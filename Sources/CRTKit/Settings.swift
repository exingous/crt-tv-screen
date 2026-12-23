import Foundation

/// Fractions of the picture hidden behind each edge of the TV's bezel.
public struct Insets: Codable, Equatable, Sendable {
    public static let range = 0.0...0.2

    public var left: Double
    public var right: Double
    public var top: Double
    public var bottom: Double

    public init(left: Double, right: Double, top: Double, bottom: Double) {
        self.left = left
        self.right = right
        self.top = top
        self.bottom = bottom
    }

    public init(all value: Double) {
        self.init(left: value, right: value, top: value, bottom: value)
    }
}

public enum VideoStandard: String, Codable, CaseIterable, Sendable {
    case ntsc
    case pal

    /// Visible scan lines in one full frame.
    public var lines: Int {
        switch self {
        case .ntsc: 480
        case .pal: 576
        }
    }

    public var refreshRate: Double {
        switch self {
        case .ntsc: 60
        case .pal: 50
        }
    }
}

/// Size of the desktop shown on the TV, in points. Always 4:3, like the tube.
public enum DesktopSize: String, Codable, CaseIterable, Sendable {
    case small
    case medium
    case large

    public var width: Int {
        switch self {
        case .small: 640
        case .medium: 800
        case .large: 1024
        }
    }

    public var height: Int { width * 3 / 4 }

    /// Pixels per point. Rendering at twice the size gives smoother text, but
    /// macOS refuses to do it for desktops smaller than 800 by 600.
    var scale: Int { self == .small ? 1 : 2 }

    var pixelWidth: Int { width * scale }
    var pixelHeight: Int { height * scale }
}

public struct Settings: Codable, Equatable, Sendable {
    /// Identifies the display that the TV is connected to.
    public var televisionKey: String?
    public var isEnabled = false
    public var desktop = DesktopSize.small
    public var standard = VideoStandard.ntsc
    /// Signal sent to the converter. Nil selects the best one automatically.
    public var signal: SignalMode?
    public var insets = Insets(all: 0.05)
    /// Strength of the vertical filter that calms interlace flicker, 0 to 1.
    public var flickerReduction = 0.5
    /// 1 leaves colors untouched, 0 is monochrome.
    public var saturation = 1.0
    public var playsSoundOnTelevision = true
    /// Minutes of still picture before the winter scene starts. 0 turns it off.
    public var winterSceneDelay = 5
    /// Slowly dims bright parts of the picture that do not move.
    public var dimsStillAreas = true

    public init() {}
}

extension Settings {
    /// Keeps defaults for missing values, so settings survive app updates.
    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, into value: inout Value) {
            if let stored = try? values.decode(Value.self, forKey: key) { value = stored }
        }
        read(.televisionKey, into: &televisionKey)
        read(.isEnabled, into: &isEnabled)
        read(.desktop, into: &desktop)
        read(.standard, into: &standard)
        read(.signal, into: &signal)
        read(.insets, into: &insets)
        read(.flickerReduction, into: &flickerReduction)
        read(.saturation, into: &saturation)
        read(.playsSoundOnTelevision, into: &playsSoundOnTelevision)
        read(.winterSceneDelay, into: &winterSceneDelay)
        read(.dimsStillAreas, into: &dimsStillAreas)
    }
}

/// Loads and saves `Settings` in the user defaults.
public struct SettingsStore {
    private static let key = "settings"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> Settings {
        guard let data = defaults.data(forKey: Self.key),
              let settings = try? JSONDecoder().decode(Settings.self, from: data)
        else { return Settings() }
        return settings
    }

    public func save(_ settings: Settings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
