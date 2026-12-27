#if os(iOS)
import Foundation
import QuartzCore

public enum ScriptInputValue: Equatable {
    case number(Float)
    case boolean(Bool)
    case color(UInt32)
    case choice(UInt32)
    case text(String)
    case trigger(UInt32)
    case numbers([Float])
}

public struct ScriptDeviceEvent {
    public enum Kind: UInt8 {
        case pointerMove = 1
        case pointerDown = 2
        case pointerUp = 3
        case pointerLeave = 4
        case pointerCancel = 5
        case wheel = 6
        case keyDown = 7
        case keyUp = 8
        case text = 9
        case blur = 10
    }

    public struct Modifiers: OptionSet {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        public static let shift = Modifiers(rawValue: 1)
        public static let control = Modifiers(rawValue: 2)
        public static let alt = Modifiers(rawValue: 4)
        public static let meta = Modifiers(rawValue: 8)
        public static let repeats = Modifiers(rawValue: 16)
    }

    public var kind: Kind
    public var pointer: UInt16
    public var code: UInt32
    public var x: Float
    public var y: Float
    public var dx: Float
    public var dy: Float
    public var pressure: Float
    public var modifiers: Modifiers
    public var timestamp: TimeInterval

    public init(
        kind: Kind,
        pointer: UInt16 = 0,
        code: UInt32 = 0,
        x: Float = 0,
        y: Float = 0,
        dx: Float = 0,
        dy: Float = 0,
        pressure: Float = 0,
        modifiers: Modifiers = [],
        timestamp: TimeInterval = CACurrentMediaTime()
    ) {
        self.kind = kind
        self.pointer = pointer
        self.code = code
        self.x = x
        self.y = y
        self.dx = dx
        self.dy = dy
        self.pressure = pressure
        self.modifiers = modifiers
        self.timestamp = timestamp
    }
}

public protocol ScriptObserver: AnyObject {
    func onInputChange(id: String, value: ScriptInputValue)

    func onError(error: DotLottieError, message: String)

    func onLog(line: String)
}

public extension ScriptObserver {
    func onInputChange(id: String, value: ScriptInputValue) {}
    func onError(error: DotLottieError, message: String) {}
    func onLog(line: String) {}
}

public final class DotLottieScript {
    private struct Weak {
        weak var observer: ScriptObserver?
    }

    private let player: DotLottiePlayer
    private var observers: [Weak] = []
    private var events: [ScriptDeviceEvent] = []

    public private(set) var isRunning = false {
        didSet {
            if isRunning && !oldValue {
                onFirstStart()
                onFirstStart = {}
            }
            if !isRunning && oldValue { needsLastFrame = true }
        }
    }

    public private(set) var error: String?

    public var captureInput = false

    internal var onFirstStart: () -> Void = {}

    internal private(set) var needsLastFrame = false

    internal init(player: DotLottiePlayer) {
        self.player = player
    }

    public func subscribe(observer: ScriptObserver) {
        observers.append(Weak(observer: observer))
    }

    public func unsubscribe(observer: ScriptObserver) {
        observers.removeAll { $0.observer == nil || $0.observer === observer }
    }

    @discardableResult
    public func load(id: String) -> Bool {
        events.removeAll()
        let isLoaded = player.loadScript(id: id)
        error = nil
        poll()
        return isLoaded
    }

    public func unload() {
        player.unloadScript()
        poll()
    }

    @discardableResult
    public func setInput(_ id: String, to value: ScriptInputValue) -> Bool {
        player.setScriptInput(id: id, value: value)
    }

    @discardableResult
    public func fire(_ id: String) -> Bool {
        setInput(id, to: .trigger(1))
    }

    public func input(_ id: String) -> ScriptInputValue? {
        player.scriptInput(id: id)
    }

    public func send(_ event: ScriptDeviceEvent) {
        if isRunning { events.append(event) }
    }

    internal func beforeTick() {
        needsLastFrame = false
        guard !events.isEmpty else { return }
        let now = CACurrentMediaTime()
        for event in events {
            player.scriptDeviceEvent(event, age: max(0, now - event.timestamp))
        }
        events.removeAll(keepingCapacity: true)
    }

    internal func afterTick() {
        if isRunning { poll() }
    }

    internal func poll() {
        var told: [(ScriptObserver) -> Void] = []
        while let line = player.pollScriptLog() {
            told.append { $0.onLog(line: line) }
        }
        while let change = player.pollScriptInput() {
            told.append { $0.onInputChange(id: change.id, value: change.value) }
        }
        isRunning = player.isScriptRunning()
        let reason = isRunning ? nil : player.scriptError()
        if let reason = reason, reason != error {
            let code = player.scriptErrorCode() ?? .unknown
            told.append { $0.onError(error: code, message: reason) }
        }
        error = reason

        guard !told.isEmpty else { return }
        DispatchQueue.main.async { [self] in
            for tell in told {
                observers.compactMap(\.observer).forEach(tell)
            }
        }
    }
}
#endif
