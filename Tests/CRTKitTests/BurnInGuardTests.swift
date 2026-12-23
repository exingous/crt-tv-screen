import Testing
@testable import CRTKit

@Suite struct BurnInGuardTests {
    @Test func stillPictureLeadsToTheSceneAndThenToDarkness() {
        var guardian = BurnInGuard(delay: 300, now: 0)
        #expect(guardian.phase(at: 299) == .desktop)
        #expect(guardian.phase(at: 300) == .winterScene)
        #expect(guardian.phase(at: 300 + BurnInGuard.sceneDuration) == .dark)
        guardian.userReturned(at: 2000)
        #expect(guardian.phase(at: 2001) == .desktop)
    }

    @Test func movingPictureKeepsTheDesktop() {
        var guardian = BurnInGuard(delay: 60, now: 0)
        for second in stride(from: 0.0, through: 600, by: 30) {
            guardian.pictureChanged(at: second)
            #expect(guardian.phase(at: second) == .desktop)
        }
    }

    @Test func requestedSceneIgnoresThePictureButNotTheUser() {
        var guardian = BurnInGuard(delay: nil, now: 0)
        guardian.requestScene(at: 10)
        guardian.userReturned(at: 11)
        guardian.pictureChanged(at: 20)
        #expect(guardian.phase(at: 20) == .winterScene)
        guardian.userReturned(at: 21)
        #expect(guardian.phase(at: 21) == .desktop)
    }

    @Test func neverStartsWhenTurnedOff() {
        var guardian = BurnInGuard(delay: nil, now: 0)
        #expect(guardian.phase(at: 1_000_000) == .desktop)
    }

    @Test func driftMovesButStaysSmall() {
        let drifts = (0..<200).map { BurnInGuard.drift(at: Double($0) * 30) }
        #expect(drifts.allSatisfy { abs($0.dx) <= 0.004 && abs($0.dy) <= 0.004 })
        #expect(Set(drifts.map { ($0.dx * 1280).rounded() }).count > 5)
        #expect(Set(drifts.map { ($0.dy * 720).rounded() }).count > 3)
    }

    @Test func smallChangesDoNotCountAsActivity() {
        let activity = PictureActivity()
        activity.note(changedShare: 0.002)
        #expect(!activity.takeChange())
        activity.note(changedShare: 0.3)
        #expect(activity.takeChange())
        #expect(!activity.takeChange())
    }
}
