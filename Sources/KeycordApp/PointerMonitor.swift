import AppKit
import KeycordCore

/// Clicks, scrolling, cursor travel and trackpad gestures, read from screen events.
/// A global monitor sees other apps; a local one sees Keycord's own windows. Gestures go to the
/// app under the cursor only, so they are read with a listen-only event tap, which needs the
/// same Input Monitoring permission as counting keys.
/// Distances are converted to millimetres of the display the cursor is on.
@MainActor
final class PointerMonitor {
    /// The action, the monotonic time it happened, and what the event says about its source.
    var onAction: ((PointerAction, TimeInterval, PointerOrigin) -> Void)?
    var onDebug: ((String) -> Void)?
    private var monitors: [Any] = []
    private var screens: [(frame: CGRect, name: String, mmPerPoint: Double)] = []
    private var screenObserver: Any?
    private var gestureTap: CFMachPort?
    private var gestureSource: CFRunLoopSource?

    var isRunning: Bool { !monitors.isEmpty }

    static let pointerMask: NSEvent.EventTypeMask = [
        .leftMouseDown, .rightMouseDown, .otherMouseDown,
        .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
        .scrollWheel,
    ]
    static let gestureTypes: [NSEvent.EventType] = [.magnify, .rotate, .swipe, .smartMagnify]

    func start() {
        guard monitors.isEmpty else { return }
        refreshScreens()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshScreens() }
        }
        // Without the tap (no permission yet), the monitors still see gestures in Keycord's window.
        var mask = Self.pointerMask
        if !startGestureTap() { for t in Self.gestureTypes { mask.insert(NSEvent.EventTypeMask(type: t)) } }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
            return e
        }) { monitors.append(l) }
    }

    private func startGestureTap() -> Bool {
        let mask = Self.gestureTypes.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<PointerMonitor>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated {
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = monitor.gestureTap { CGEvent.tapEnable(tap: tap, enable: true) }
                } else if let e = NSEvent(cgEvent: event) {
                    monitor.handle(e)
                }
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        gestureTap = tap
        gestureSource = source
        return true
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let tap = gestureTap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source = gestureSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        gestureTap = nil
        gestureSource = nil
        if let o = screenObserver { NotificationCenter.default.removeObserver(o) }
        screenObserver = nil
    }

    private func refreshScreens() {
        screens = NSScreen.screens.map { s in
            let id = (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            let mm = CGDisplayScreenSize(id).width
            // Unknown physical size (some projectors, virtual displays): assume about 110 points per inch.
            let perPoint = mm > 0 && s.frame.width > 0 ? Double(mm) / Double(s.frame.width) : 25.4 / 110
            return (s.frame, s.localizedName, perPoint)
        }
    }

    private func screen(at p: CGPoint) -> (frame: CGRect, name: String, mmPerPoint: Double)? {
        screens.first { $0.frame.contains(p) } ?? screens.first
    }

    private func handle(_ e: NSEvent) {
        let t = ProcessInfo.processInfo.systemUptime
        let loc = NSEvent.mouseLocation
        var origin = PointerOrigin()
        if let cg = e.cgEvent {
            // Hardware events come from the system (source PID 0); a utility's own events carry its PID.
            origin.synthesized = cg.getIntegerValueField(.eventSourceUnixProcessID) != 0
            // Field 87: registry ID of the HID event service that sent it. Not in the public enum.
            if let field = CGEventField(rawValue: 87) {
                let sender = cg.getIntegerValueField(field)
                if sender > 0 { origin.sender = UInt64(sender) }
            }
        }
        if e.type == .scrollWheel { origin.momentum = e.momentumPhase != [] }
        let emit: (PointerAction) -> Void = { [weak self] in self?.onAction?($0, t, origin) }
        switch e.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            var spot: ScreenSpot?
            if let s = screen(at: loc), s.frame.width > 0, s.frame.height > 0 {
                spot = ScreenSpot(name: s.name, width: Int(s.frame.width), height: Int(s.frame.height),
                                  x: (loc.x - s.frame.minX) / s.frame.width, y: (s.frame.maxY - loc.y) / s.frame.height)
            }
            emit(.click(button: e.buttonNumber, clickCount: e.clickCount, spot: spot))
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            let d = hypot(Double(e.deltaX), Double(e.deltaY))
            if d > 0, let s = screen(at: loc) { emit(.move(mm: d * s.mmPerPoint)) }
        case .scrollWheel:
            let points: Double
            if e.hasPreciseScrollingDeltas {
                points = hypot(Double(e.scrollingDeltaX), Double(e.scrollingDeltaY))
            } else if let cg = e.cgEvent {
                // Line-based wheels: macOS also reports the distance in points.
                points = hypot(cg.getDoubleValueField(.scrollWheelEventPointDeltaAxis1),
                               cg.getDoubleValueField(.scrollWheelEventPointDeltaAxis2))
            } else {
                points = hypot(Double(e.deltaX), Double(e.deltaY)) * 10
            }
            if let onDebug, let cg = e.cgEvent {
                onDebug("scroll precise=\(e.hasPreciseScrollingDeltas) phase=\(e.phase.rawValue) momentum=\(e.momentumPhase.rawValue) pid=\(cg.getIntegerValueField(.eventSourceUnixProcessID)) state=\(cg.getIntegerValueField(.eventSourceStateID)) continuous=\(cg.getIntegerValueField(.scrollWheelEventIsContinuous))")
            }
            if points > 0, let s = screen(at: loc) { emit(.scroll(mm: points * s.mmPerPoint)) }
        case .magnify, .rotate, .swipe, .smartMagnify:
            onDebug?("gesture type=\(e.type.rawValue) phase=\(e.phase.rawValue) sender=\(origin.sender.map { String($0, radix: 16) } ?? "-")")
            switch e.type {
            case .magnify where e.phase == .began: emit(.gesture(.pinch))
            case .rotate where e.phase == .began: emit(.gesture(.rotate))
            case .swipe: emit(.gesture(.swipe))
            case .smartMagnify: emit(.gesture(.smartZoom))
            default: break
            }
        default: break
        }
    }
}
