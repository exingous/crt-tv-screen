import CoreGraphics
import Testing
@testable import CRTKit

@Suite struct GeometryTests {
    @Test func fullPictureWithoutInsets() {
        let rect = Geometry.visibleRect(width: 720, height: 480, insets: Insets(all: 0))
        #expect(rect == CGRect(x: 0, y: 0, width: 720, height: 480))
    }

    @Test func eachEdgeMovesIndependently() {
        let insets = Insets(left: 0.05, right: 0.1, top: 0.025, bottom: 0.2)
        let rect = Geometry.visibleRect(width: 720, height: 480, insets: insets)
        #expect(rect == CGRect(x: 36, y: 12, width: 612, height: 372))
    }

    @Test func insetsAreClamped() {
        let rect = Geometry.visibleRect(width: 100, height: 100, insets: Insets(all: 0.9))
        #expect(rect == CGRect(x: 20, y: 20, width: 60, height: 60))
    }

    @Test func secludedDisplayTouchesOthersOnlyAtACorner() {
        let arrangements = [
            [CGRect(x: 0, y: 0, width: 1512, height: 982)],
            [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 1512, y: 0, width: 640, height: 480)],
            [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 400, y: 982, width: 640, height: 480)],
            [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: -640, y: 502, width: 640, height: 480)],
        ]
        for others in arrangements {
            let origin = Geometry.secludedOrigin(besides: others)
            let television = CGRect(origin: origin, size: CGSize(width: 720, height: 480))
            #expect(others.contains { $0.maxX == television.minX && $0.maxY == television.minY })
            for other in others {
                // Sharing an edge would give the intersection a length.
                let shared = other.intersection(television)
                #expect(shared.isNull || (shared.width == 0 && shared.height == 0))
            }
        }
    }
}
