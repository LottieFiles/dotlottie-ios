import Foundation
import XCTest

@testable import DotLottie

/// Counts the events the bridge delivers.
private final class EventRecorder: Observer, StateMachineObserver {
    var loads = 0
    var frames = 0
    var enteredStates: [String] = []

    func onLoad() { loads += 1 }
    func onLoadError() {}
    func onPlay() {}
    func onPause() {}
    func onStop() {}
    func onFrame(frameNo: Float) { frames += 1 }
    func onRender(frameNo: Float) {}
    func onLoop(loopCount: UInt32) {}
    func onComplete() {}

    func onTransition(previousState: String, newState: String) {}
    func onStateEntered(enteringState: String) { enteredStates.append(enteringState) }
    func onStateExit(leavingState: String) {}
}

/// Covers the parts of the bridge that follow the engine's C API directly: string getters,
/// load errors, the render target stride and the shared thread count.
final class EngineBridgeTests: XCTestCase {
    private let width = 96
    private let height = 64

    private func makePlayer(stride: Int? = nil) -> (DotLottiePlayer, UnsafeMutablePointer<UInt32>) {
        let rowLength = stride ?? width
        let buffer = UnsafeMutablePointer<UInt32>.allocate(capacity: rowLength * height)
        buffer.initialize(repeating: 0, count: rowLength * height)
        let player = DotLottiePlayer(config: Config())
        XCTAssertTrue(player.setSoftwareTarget(
            buffer: buffer,
            width: UInt32(width),
            height: UInt32(height),
            stride: stride.map { UInt32($0) },
            colorSpace: .abgr8888
        ))
        return (player, buffer)
    }

    func testStringsLongerThanTheStackBufferComeBackWhole() {
        let (player, buffer) = makePlayer()
        defer { buffer.deallocate() }
        XCTAssertTrue(player.loadAnimationData(animationData: Fixtures.minimalLottieJSON))
        XCTAssertTrue(player.stateMachineLoadData(stateMachine: Fixtures.minimalStateMachineJSON))
        XCTAssertTrue(player.stateMachineStart())

        // The bridge reads short strings into a 256-byte buffer and retries longer ones.
        for length in [0, 255, 256, 257, 5000] {
            let value = String(repeating: "x", count: length)
            XCTAssertTrue(player.stateMachineSetStringInput(key: "word", value: value))
            XCTAssertEqual(player.stateMachineGetStringInput(key: "word"), value, "length \(length)")
        }
    }

    func testLoadErrorsNameTheCause() {
        let (player, buffer) = makePlayer()
        defer { buffer.deallocate() }
        XCTAssertNil(player.lastLoadError)

        XCTAssertFalse(player.loadAnimationData(animationData: "not a lottie"))
        XCTAssertEqual(player.lastLoadError, .invalidAnimation)

        XCTAssertFalse(player.loadDotlottieData(fileData: Data((0..<64).map { UInt8($0) })))
        XCTAssertEqual(player.lastLoadError, .invalidArchive)

        XCTAssertTrue(player.loadDotlottieData(fileData: Fixtures.coffeeLottie))
        XCTAssertNil(player.lastLoadError)

        XCTAssertFalse(player.loadAnimation(animationId: "missing"))
        XCTAssertEqual(player.lastLoadError, .animationNotFound)
    }

    func testLoadingBeforeARenderTargetIsSetIsRefused() {
        let player = DotLottiePlayer(config: Config())
        XCTAssertFalse(player.loadAnimationData(animationData: Fixtures.minimalLottieJSON))
        XCTAssertEqual(player.lastLoadError, .insufficientCondition)
    }

    func testAFailedLoadReachesTheAnimationAsAReadableMessage() {
        let animation = DotLottieAnimation(animationData: "not a lottie", config: AnimationConfig())
        XCTAssertEqual(animation.errorMessage(), DotLottieError.invalidAnimation.errorDescription)
    }

    func testRenderTargetWiderThanTheFrameKeepsItsPadding() {
        let stride = 128
        let sentinel: UInt32 = 0xDEADBEEF
        let (player, buffer) = makePlayer(stride: stride)
        defer { buffer.deallocate() }
        for row in 0..<height {
            for column in width..<stride { buffer[row * stride + column] = sentinel }
        }

        XCTAssertTrue(player.loadAnimationData(animationData: Fixtures.minimalLottieJSON))
        _ = player.setFrame(no: 30)
        _ = player.render()

        var drawn = 0
        for row in 0..<height {
            for column in 0..<width where buffer[row * stride + column] != 0 { drawn += 1 }
            for column in width..<stride {
                XCTAssertEqual(buffer[row * stride + column], sentinel, "padding at row \(row), column \(column)")
            }
        }
        XCTAssertGreaterThan(drawn, 0, "nothing was drawn inside the frame")

        XCTAssertFalse(player.setSoftwareTarget(
            buffer: buffer, width: UInt32(width), height: UInt32(height), stride: UInt32(width - 1)
        ), "a stride narrower than the frame must be refused")
    }

    func testPlayerEventsArriveWhileAStateMachineRuns() {
        let (player, buffer) = makePlayer()
        defer { buffer.deallocate() }
        let observer = EventRecorder()
        player.subscribe(observer: observer)
        player.stateMachineSubscribe(observer: observer)

        // Started right after the load, before the load event was delivered.
        XCTAssertTrue(player.loadAnimationData(animationData: Fixtures.minimalLottieJSON))
        XCTAssertTrue(player.stateMachineLoadData(stateMachine: Fixtures.minimalStateMachineJSON))
        XCTAssertTrue(player.stateMachineStart())
        // More frames than the engine's event queue holds.
        for _ in 0..<5 {
            for _ in 0..<5 { _ = player.tick(dt: 16) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTAssertEqual(observer.loads, 1)
        XCTAssertGreaterThan(observer.frames, 5)
        XCTAssertEqual(observer.enteredStates, ["playing"])
    }

    func testThreadCountIsSharedByEveryPlayer() {
        let (player, buffer) = makePlayer()
        defer { buffer.deallocate() }
        XCTAssertTrue(player.loadAnimationData(animationData: Fixtures.minimalLottieJSON))

        // No test changes the count, so the engine runs on the default of 0 here.
        XCTAssertFalse(DotLottiePlayer.setThreads(3), "a different count is refused while a player exists")
        XCTAssertTrue(DotLottiePlayer.setThreads(0), "the count already in use is accepted")
    }
}
