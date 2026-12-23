import Testing
@testable import CRTKit

@Suite struct SignalModeTests {
    private let sd = SignalMode(width: 720, height: 480, refreshRate: 59.94)
    private let vga = SignalMode(width: 640, height: 480, refreshRate: 60)
    private let palSD = SignalMode(width: 720, height: 576, refreshRate: 50)
    private let hd = SignalMode(width: 1280, height: 720, refreshRate: 60)
    private let fullHD = SignalMode(width: 1920, height: 1080, refreshRate: 60)

    @Test func prefersNativeLineCount() {
        #expect(SignalMode.ranked([fullHD, hd, palSD, vga, sd], for: .ntsc).first == sd)
        #expect(SignalMode.ranked([fullHD, hd, vga, sd, palSD], for: .pal).first == palSD)
    }

    @Test func fallsBackToTheSmallestModeWithEnoughLines() {
        #expect(SignalMode.ranked([fullHD, hd], for: .ntsc) == [hd, fullHD])
        let tooSmall = SignalMode(width: 640, height: 400, refreshRate: 60)
        #expect(SignalMode.ranked([tooSmall, fullHD], for: .ntsc).first == fullHD)
    }

    @Test func prefersVideoFormatsOverScaledSizes() {
        let scaled = [
            SignalMode(width: 1024, height: 576, refreshRate: 60),
            SignalMode(width: 800, height: 600, refreshRate: 60),
        ]
        #expect(SignalMode.ranked(scaled + [fullHD, hd], for: .ntsc).first == hd)
    }

    @Test func avoidsInterlacedAndMismatchedModes() {
        let interlaced = SignalMode(width: 720, height: 480, refreshRate: 59.94, isInterlaced: true)
        let wrongRate = SignalMode(width: 720, height: 480, refreshRate: 75)
        #expect(SignalMode.ranked([interlaced, wrongRate, fullHD], for: .ntsc) == [fullHD, wrongRate, interlaced])
    }
}
