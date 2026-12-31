import Cocoa
import Carbon

// Device-dependent modifier bits in the low 16 bits of CGEventFlags (IOLLEvent.h).
let deviceLctl: UInt64 = 0x01
let deviceLcmd: UInt64 = 0x08
let deviceLalt: UInt64 = 0x20
let triggerMask = deviceLctl | deviceLcmd | deviceLalt

let abcInputSourceID = "com.apple.keylayout.ABC"
let logPath = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Logs/abc-switch.log"
let logSizeLimit = 5_000_000

final class State {
    var port: CFMachPort?
    var lastDD: UInt64 = 0
    var abc: TISInputSource?
    var logHandle: FileHandle?
    var count = 0
    var tapDisabled = false

    func log(_ message: String) {
        guard let data = "\(Date()) \(message)\n".data(using: .utf8) else { return }
        logHandle?.write(data)
    }
}

func stringProp(_ source: TISInputSource, _ key: CFString) -> String? {
    guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
    return Unmanaged<AnyObject>.fromOpaque(raw).takeUnretainedValue() as? String
}

func findABC() -> TISInputSource? {
    guard let list = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] else {
        return nil
    }
    return list.first { source in
        stringProp(source, kTISPropertyInputSourceID) == abcInputSourceID
    }
}

func currentID() -> String {
    guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return "?" }
    return stringProp(cur, kTISPropertyInputSourceID) ?? "?"
}

let callback: CGEventTapCallBack = { _, type, event, userInfo in
    let state = Unmanaged<State>.fromOpaque(userInfo!).takeUnretainedValue()
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let port = state.port {
            CGEvent.tapEnable(tap: port, enable: true)
        }
        state.tapDisabled = true
        state.log("tap disabled (\(type.rawValue)), re-enabled")
    case .flagsChanged:
        let dd = event.flags.rawValue & 0xFFFF
        let pressed = dd & ~state.lastDD
        state.lastDD = dd
        if pressed & triggerMask != 0, let abc = state.abc {
            // Switch synchronously inside the tap, before the frontmost app sees the key.
            let t0 = DispatchTime.now().uptimeNanoseconds
            let status = TISSelectInputSource(abc)
            let us = (DispatchTime.now().uptimeNanoseconds - t0) / 1000
            state.count += 1
            state.log("switch #\(state.count) status=\(status) \(us)us now=\(currentID())")
        }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

func makeTap(_ state: State) -> Bool {
    let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
    guard let port = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .listenOnly,
        eventsOfInterest: mask,
        callback: callback,
        userInfo: Unmanaged.passUnretained(state).toOpaque()
    ) else {
        return false
    }
    state.port = port
    let source = CFMachPortCreateRunLoopSource(nil, port, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    state.log("tap created")
    return true
}

func openLog() -> FileHandle? {
    let fm = FileManager.default
    if let size = (try? fm.attributesOfItem(atPath: logPath)[.size]) as? Int, size > logSizeLimit {
        try? fm.removeItem(atPath: logPath)
    }
    fm.createFile(atPath: logPath, contents: nil)
    guard let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: logPath)) else { return nil }
    _ = try? handle.seekToEnd()
    return handle
}

let state = State()
state.logHandle = openLog()

guard let abc = findABC() else {
    state.log("FATAL: \(abcInputSourceID) not found; add the ABC keyboard layout in System Settings")
    exit(1)
}
state.abc = abc
state.log("started abc=\(stringProp(abc, kTISPropertyInputSourceID) ?? "?")")

if !makeTap(state) {
    state.log("tap create failed, waiting for Input Monitoring permission")
}

// Without Input Monitoring permission the system keeps disabling the tap;
// keep bringing it back so the grant is picked up without a relaunch of the tap itself.
Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
    if let port = state.port {
        if CGEvent.tapIsEnabled(tap: port) {
            state.tapDisabled = false
        } else {
            CGEvent.tapEnable(tap: port, enable: true)
            if !state.tapDisabled {
                state.tapDisabled = true
                state.log("tap was disabled, re-enabled (no Input Monitoring permission yet?)")
            }
        }
    } else {
        _ = makeTap(state)
    }
}

RunLoop.current.run()
