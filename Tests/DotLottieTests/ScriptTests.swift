#if os(iOS) && !targetEnvironment(macCatalyst)
import MetalKit
import UIKit
import XCTest

@testable import DotLottie

final class ScriptTests: XCTestCase {
    private final class Heard: ScriptObserver {
        var inputs: [(id: String, value: ScriptInputValue)] = []
        var errors: [String] = []
        var codes: [DotLottieError] = []

        func onInputChange(id: String, value: ScriptInputValue) { inputs.append((id, value)) }
        func onError(error: DotLottieError, message: String) {
            codes.append(error)
            errors.append(message)
        }
    }

    private func animation(
        _ name: String, size: Int = 600, change: (inout AnimationConfig) -> Void = { _ in }
    ) -> DotLottieAnimation {
        var config = AnimationConfig(autoplay: true, width: size, height: size)
        change(&config)
        return DotLottieAnimation(dotLottieData: Fixtures.data(name, "lottie"), config: config)
    }

    private func settle() {
        let isTold = expectation(description: "told")
        DispatchQueue.main.async { isTold.fulfill() }
        wait(for: [isTold], timeout: 5)
    }

    func testTheScriptOfAFileWithoutAnAnimationIsDrawn() throws {
        let animation = animation("dial")
        XCTAssertFalse(animation.error())
        XCTAssertTrue(animation.script.isRunning)
        XCTAssertTrue(animation.isLoaded())
        XCTAssertNil(animation.script.error)
        XCTAssertEqual(animation.framerate, 60)

        let image = try XCTUnwrap(animation.tick(milliseconds: 16))
        XCTAssertTrue(isDrawn(image))
    }

    func testWhatAnEndedScriptDrewIsCleared() throws {
        let animation = animation("dial")
        XCTAssertNotNil(animation.tick(milliseconds: 16))
        animation.script.unload()
        XCTAssertFalse(animation.script.isRunning)
        let image = try XCTUnwrap(animation.tick(milliseconds: 16))
        XCTAssertFalse(isDrawn(image))
        XCTAssertNil(animation.tick(milliseconds: 16))
    }

    func testAnInputOfTheConfigIsThereAsTheScriptStarts() {
        let animation = animation("dial") { $0.scriptInputs = ["value": .number(250)] }
        XCTAssertEqual(animation.script.input("value"), .number(100))

        let heard = Heard()
        animation.script.subscribe(observer: heard)
        settle()
        XCTAssertEqual(heard.inputs.map(\.id), ["value"])
        XCTAssertEqual(heard.inputs.first?.value, .number(100))
    }

    func testEveryKindOfInputCrossesUnchanged() {
        let script = animation("card").script
        XCTAssertTrue(script.isRunning)
        let values: [String: ScriptInputValue] = [
            "name": .text("Ada \u{1F680} \u{e9}"),
            "plan": .choice(2),
            "accent": .color(0xFF553380),
            "bars": .numbers([3, 0.5, -8]),
            "photo": .text(""),
        ]
        for (id, value) in values {
            XCTAssertTrue(script.setInput(id, to: value), id)
            XCTAssertEqual(script.input(id), value)
        }
        XCTAssertTrue(script.setInput("bars", to: .numbers([])))
        XCTAssertEqual(script.input("bars"), .numbers([]))
        XCTAssertFalse(script.setInput("name", to: .number(1)))
        XCTAssertFalse(script.setInput("nothing", to: .number(1)))
        XCTAssertNil(script.input("nothing"))
        XCTAssertNil(script.error)
    }

    func testAScriptWaitsIfItIsToldTo() {
        let animation = animation("dial") { $0.autoplayScripts = false }
        XCTAssertFalse(animation.script.isRunning)
        XCTAssertNil(animation.tick(milliseconds: 16))
        XCTAssertTrue(animation.script.load(id: "dial"))
        XCTAssertTrue(animation.script.isRunning)
        XCTAssertEqual(animation.framerate, 60)
        XCTAssertNotNil(animation.tick(milliseconds: 16))
    }

    func testAScriptThatIsNotThereIsToldOf() {
        let animation = animation("dial") { $0.autoplayScripts = false }
        let heard = Heard()
        animation.script.subscribe(observer: heard)
        XCTAssertFalse(animation.script.load(id: "nothing"))
        XCTAssertFalse(animation.script.isRunning)
        XCTAssertNotNil(animation.script.error)
        XCTAssertFalse(animation.script.load(id: "nothing"))
        settle()
        XCTAssertEqual(heard.errors, [animation.script.error, animation.script.error])
        XCTAssertEqual(heard.codes, [.scriptNotFound, .scriptNotFound])
    }

    func testAScriptThatTakesTooLongIsStopped() {
        let animation = animation("dial") { $0.scriptLimit = 1 }
        let heard = Heard()
        animation.script.subscribe(observer: heard)
        XCTAssertFalse(animation.script.isRunning)
        settle()
        XCTAssertEqual(heard.codes, [.scriptTimeout])

        let endless = self.animation("dial") { $0.scriptLimit = 0 }
        XCTAssertNotNil(endless.tick(milliseconds: 16))
        XCTAssertTrue(endless.script.isRunning)
    }

    func testThePaceThatTheAppSetStays() {
        let animation = animation("dial")
        animation.framerate = 24
        animation.script.unload()
        XCTAssertTrue(animation.script.load(id: "dial"))
        XCTAssertEqual(animation.framerate, 24)
    }

    func testAnObserverCanOwnTheAnimation() {
        final class Model: ScriptObserver {
            let animation: DotLottieAnimation
            init(_ animation: DotLottieAnimation) {
                self.animation = animation
                animation.script.subscribe(observer: self)
            }
        }
        weak var model: Model?
        autoreleasepool {
            let made = Model(animation("dial"))
            model = made
            _ = made.animation.tick(milliseconds: 16)
        }
        settle()
        XCTAssertNil(model)
    }

    private final class Touch: UITouch {
        var place: CGPoint
        init(_ x: CGFloat, _ y: CGFloat) { place = CGPoint(x: x, y: y) }
        override func location(in view: UIView?) -> CGPoint { place }
        override var type: UITouch.TouchType { .direct }
        override var timestamp: TimeInterval { CACurrentMediaTime() }
    }

    private final class TouchEvent: UIEvent {
        override func coalescedTouches(for touch: UITouch) -> [UITouch]? { nil }
    }

    private func show(_ animation: DotLottieAnimation) throws -> ScriptTouches {
        let view = MTKView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let coordinator = Coordinator(animation.view() as DotLottieView, mtkView: view)
        shown = (view, coordinator)
        let touches = view.gestureRecognizers?.compactMap { $0 as? ScriptTouches }
        return try XCTUnwrap(touches?.first)
    }

    private var shown: (view: MTKView, coordinator: Coordinator)?

    override func tearDown() {
        shown = nil
        super.tearDown()
    }

    func testAScriptIsToldOfTouches() throws {
        let animation = animation("dial")
        let heard = Heard()
        animation.script.subscribe(observer: heard)
        let touches = try show(animation)
        _ = animation.tick(milliseconds: 16)

        let finger = Touch(290, 150)
        touches.touchesBegan([finger], with: TouchEvent())
        finger.place = CGPoint(x: 200, y: 55)
        touches.touchesMoved([finger], with: TouchEvent())
        touches.touchesEnded([finger], with: TouchEvent())
        _ = animation.tick(milliseconds: 16)
        settle()

        XCTAssertEqual(animation.script.input("value"), .number(7))
        XCTAssertEqual(heard.inputs.filter { $0.id == "released" }.map(\.value), [.trigger(1)])
    }

    func testAGestureThatTakesATouchOverCancelsIt() throws {
        let animation = animation("dial")
        let heard = Heard()
        animation.script.subscribe(observer: heard)
        let touches = try show(animation)

        let finger = Touch(290, 150)
        touches.touchesBegan([finger], with: TouchEvent())
        _ = animation.tick(milliseconds: 16)
        touches.reset()
        _ = animation.tick(milliseconds: 16)
        finger.place = CGPoint(x: 200, y: 55)
        touches.touchesMoved([finger], with: TouchEvent())
        _ = animation.tick(milliseconds: 16)
        XCTAssertEqual(animation.script.input("value"), .number(40))

        XCTAssertTrue(touches.canBePrevented(by: UIPanGestureRecognizer()))
        XCTAssertFalse(touches.canPrevent(UIPanGestureRecognizer()))
        animation.script.captureInput = true
        XCTAssertFalse(touches.canBePrevented(by: UIPanGestureRecognizer()))
        XCTAssertTrue(touches.canPrevent(UIPanGestureRecognizer()))
    }

    private func isDrawn(_ image: CGImage) -> Bool {
        guard let bytes = image.dataProvider?.data as Data? else { return false }
        return bytes.contains { $0 != 0 }
    }
}
#endif
