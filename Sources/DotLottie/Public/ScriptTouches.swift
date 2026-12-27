#if os(iOS)
import UIKit
import UIKit.UIGestureRecognizerSubclass

final class ScriptTouches: UIGestureRecognizer {
    private let script: DotLottieScript
    private let toCanvas: (CGPoint) -> CGPoint

    private struct Pointer {
        let number: UInt16
        var button: UInt32
        var place: CGPoint
    }

    private var pointers: [ObjectIdentifier: Pointer] = [:]

    init(script: DotLottieScript, toCanvas: @escaping (CGPoint) -> CGPoint) {
        self.script = script
        self.toCanvas = toCanvas
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { script.captureInput }

    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { !script.captureInput }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard script.isRunning else {
            if pointers.isEmpty { state = .failed }
            return
        }
        for touch in touches {
            let pointer = Pointer(
                number: number(for: touch),
                button: Self.button(of: event),
                place: toCanvas(touch.location(in: view)))
            pointers[ObjectIdentifier(touch)] = pointer
            send(.pointerDown, pointer, from: pointer.place, touch, event)
        }
        if script.captureInput && state == .possible { state = .began }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            guard var pointer = pointers[ObjectIdentifier(touch)] else { continue }
            for past in event.coalescedTouches(for: touch) ?? [touch] {
                let last = pointer.place
                pointer.place = toCanvas(past.location(in: view))
                if pointer.place != last { send(.pointerMove, pointer, from: last, past, event) }
            }
            pointers[ObjectIdentifier(touch)] = pointer
        }
        if state == .began || state == .changed { state = .changed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        end(touches, with: event, as: .pointerUp)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        end(touches, with: event, as: .pointerCancel)
    }

    override func reset() {
        super.reset()
        for pointer in pointers.values {
            script.send(ScriptDeviceEvent(
                kind: .pointerCancel, pointer: pointer.number,
                x: Float(pointer.place.x), y: Float(pointer.place.y)))
        }
        pointers.removeAll()
    }

    private func end(_ touches: Set<UITouch>, with event: UIEvent, as kind: ScriptDeviceEvent.Kind) {
        for touch in touches {
            guard var pointer = pointers.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            let last = pointer.place
            pointer.place = toCanvas(touch.location(in: view))
            send(kind, pointer, from: last, touch, event)
        }
        guard pointers.isEmpty else { return }
        state = state == .possible ? .failed : .ended
    }

    private func send(
        _ kind: ScriptDeviceEvent.Kind, _ pointer: Pointer, from last: CGPoint,
        _ touch: UITouch, _ event: UIEvent
    ) {
        let isDown = kind == .pointerDown || kind == .pointerMove
        let force = touch.maximumPossibleForce > 0 ? touch.force / touch.maximumPossibleForce : 1
        script.send(ScriptDeviceEvent(
            kind: kind,
            pointer: pointer.number,
            code: kind == .pointerDown || kind == .pointerUp ? pointer.button : 0,
            x: Float(pointer.place.x),
            y: Float(pointer.place.y),
            dx: Float(pointer.place.x - last.x),
            dy: Float(pointer.place.y - last.y),
            pressure: isDown ? Float(min(max(force, 0), 1)) : 0,
            modifiers: Self.modifiers(of: event),
            timestamp: touch.timestamp))
    }

    private func number(for touch: UITouch) -> UInt16 {
        if touch.type == .pencil { return 0 }
        if #available(iOS 13.4, *), touch.type == .indirectPointer { return 0 }
        var number: UInt16 = 1
        while pointers.values.contains(where: { $0.number == number }) { number += 1 }
        return number
    }

    private static func button(of event: UIEvent) -> UInt32 {
        if #available(iOS 13.4, *), event.buttonMask.contains(.secondary) { return 2 }
        return 0
    }

    private static func modifiers(of event: UIEvent) -> ScriptDeviceEvent.Modifiers {
        guard #available(iOS 13.4, *) else { return [] }
        var modifiers: ScriptDeviceEvent.Modifiers = []
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if event.modifierFlags.contains(.alternate) { modifiers.insert(.alt) }
        if event.modifierFlags.contains(.command) { modifiers.insert(.meta) }
        return modifiers
    }
}
#endif
