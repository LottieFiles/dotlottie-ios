#if canImport(Testing) && !os(watchOS)
import QuartzCore
import Testing
@testable import DotLottie

struct PlaybackTimingTests {
    @Test func resumeExcludesTimeWithoutDraws() throws {
        let animation = DotLottieAnimation(
            animationData: Fixtures.minimalLottieJSON,
            config: AnimationConfig(autoplay: true)
        )
        try #require(animation.pause())
        let beforeResume = CACurrentMediaTime()
        try #require(animation.play())
        let resumed = animation.player.lastPlayTime
        #expect(resumed >= beforeResume)

        // The previous draw was two seconds before play. Only 16 ms have elapsed since.
        let delta = Coordinator.elapsedMilliseconds(from: resumed - 2, to: resumed + 0.016, lastPlay: resumed)
        #expect(abs(delta - 16) < 0.001)

        _ = animation.play()
        #expect(animation.player.lastPlayTime == resumed)
    }

    @Test func firstDrawAndUninterruptedPlaybackKeepTheirTiming() {
        #expect(Coordinator.elapsedMilliseconds(from: 0, to: 12, lastPlay: 10) == 0)
        #expect(Coordinator.elapsedMilliseconds(from: 11, to: 11.5, lastPlay: 10) == 500)
    }
}
#endif
