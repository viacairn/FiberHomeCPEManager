import Cocoa
import ApplicationServices

// Drives the real app UI: opens the panel, types the password into the secure field, and
// presses the connect button. The password comes from the environment and is never printed.
func str(_ e: AXUIElement, _ k: String) -> String { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return (v as? String) ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v); return (v as? [AXUIElement]) ?? [] }
func pt(_ e: AXUIElement) -> CGPoint { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &v); var p = CGPoint.zero; if let v, CFGetTypeID(v) == AXValueGetTypeID() { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; return p }
func sz(_ e: AXUIElement) -> CGSize { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &v); var s = CGSize.zero; if let v, CFGetTypeID(v) == AXValueGetTypeID() { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return s }
func click(_ e: AXUIElement) {
    let p = pt(e), s = sz(e)
    let c = CGPoint(x: p.x + s.width/2, y: p.y + s.height/2)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(70_000)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap)
}
func typeTextLegacy(_ text: String) {
    for ch in text {
        var unit = UniChar(String(ch).utf16.first!)
        let d = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)
        let u = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        d?.flags = []
        u?.flags = []
        d?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
        u?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
        d?.post(tap: .cghidEventTap); usleep(30_000)
        u?.post(tap: .cghidEventTap); usleep(30_000)
    }
}
func clearPasteboard() {
    NSPasteboard.general.clearContents()
}
func cleanExit(_ code: Int32) -> Never {
    clearPasteboard()
    exit(code)
}
func sendKey(_ code: CGKeyCode, flags: CGEventFlags = []) {
    let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)
    let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
    down?.flags = flags
    up?.flags = flags
    down?.post(tap: .cghidEventTap)
    usleep(40_000)
    up?.post(tap: .cghidEventTap)
}
func popoverRoot() -> AXUIElement? {
    let system = AXUIElementCreateSystemWide()
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where (w[kCGWindowOwnerName as String] as? String ?? "").contains("FiberHomeCPEManager") {
        guard let b = w[kCGWindowBounds as String] as? [String: Double],
              let x = b["X"], let y = b["Y"],
              let width = b["Width"], let height = b["Height"],
              width > 300, height > 300 else { continue }
        var el: AXUIElement?
        AXUIElementCopyElementAtPosition(system, Float(x + width / 2), Float(y + height / 2), &el)
        var node = el
        for _ in 0..<6 {
            guard let n = node else { return nil }
            if str(n, kAXRoleAttribute) == "AXPopover" { return n }
            var parent: CFTypeRef?
            AXUIElementCopyAttributeValue(n, kAXParentAttribute as CFString, &parent)
            node = parent.flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? unsafeBitCast($0, to: AXUIElement.self) : nil }
        }
    }
    return nil
}
/// Fresh walk of the popover tree. SwiftUI re-renders on every keystroke, so element
/// references captured before typing become stale and report a zero size.
func elements() -> [AXUIElement] {
    guard let root = popoverRoot() else { return [] }
    var out: [AXUIElement] = []
    func walk(_ e: AXUIElement) { out.append(e); for c in kids(e) { walk(c) } }
    walk(root)
    return out
}

guard let app = NSWorkspace.shared.runningApplications.first(where: {
    $0.bundleIdentifier == "local.fhcpem.app" && !$0.isTerminated
}) else { print("app not running"); cleanExit(1) }
let ax = AXUIElementCreateApplication(app.processIdentifier)
var ex: CFTypeRef?
let extrasStatus = AXUIElementCopyAttributeValue(ax, "AXExtrasMenuBar" as CFString, &ex)
guard extrasStatus == .success, let rawExtras = ex, CFGetTypeID(rawExtras) == AXUIElementGetTypeID() else {
    print("no extras menu bar")
    cleanExit(1)
}
let bar = unsafeBitCast(rawExtras, to: AXUIElement.self)
guard let item = kids(bar).first else { print("no status item"); cleanExit(1) }
if popoverRoot() == nil {
    _ = AXUIElementPerformAction(item, kAXPressAction as CFString)
    usleep(900_000)
}
app.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
for _ in 0..<10 where !app.isActive { usleep(100_000) }

func step(_ name: String) {
    print("STEP \(name) terminated=\(app.isTerminated) popover=\(popoverRoot() != nil)"); fflush(stdout)
    if app.isTerminated { cleanExit(2) }
}

let fields = elements().filter { str($0, kAXRoleAttribute) == "AXTextField" }
guard fields.count >= 3 else { print("fields missing: \(fields.count)"); cleanExit(1) }
step("fields")

func typeText(_ text: String) {
    for scalar in text.unicodeScalars {
        var unit = UniChar(scalar.value)
        let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)
        let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        down?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
        up?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
        down?.post(tap: .cghidEventTap)
        usleep(8_000)
        up?.post(tap: .cghidEventTap)
        usleep(8_000)
    }
}

/// A fresh instance always starts at 192.168.8.1; only correct it when something else is
/// there (a previous scenario pressing 导入网关, for example).
let host = ProcessInfo.processInfo.environment["CPE_HOST"] ?? "192.168.8.1"
let password = ProcessInfo.processInfo.environment["CPE_PASS"] ?? ""
if str(fields[0], kAXValueAttribute) != host {
    click(fields[0])
    usleep(200_000)
    sendKey(0, flags: .maskCommand)  // ⌘A select all
    usleep(80_000)
    sendKey(51)                      // Backspace
    usleep(100_000)
    typeText(host)
    usleep(200_000)
    print("address now:", str(fields[0], kAXValueAttribute))
}

// The secure field rejects AX value assignment, so real keystrokes are required.
click(fields[2])
step("clicked-password")
usleep(350_000)
// Paste rather than keystroke every character. A synthetic Unicode "Q" with a stale
// Command modifier is interpreted as ⌘Q and quits the app; paste has no key equivalent.
clearPasteboard()
NSPasteboard.general.setString(password, forType: .string)
sendKey(9, flags: .maskCommand)
usleep(150_000)
// Clear immediately after paste so the password never lingers on the shared pasteboard.
clearPasteboard()
step("typed-password")
usleep(200_000)

let buttonLabels = elements().filter { str($0, kAXRoleAttribute) == "AXButton" }.map { "\(str($0, kAXDescriptionAttribute))#\(Int(sz($0).width))" }
guard let button = elements().first(where: {
    str($0, kAXRoleAttribute) == "AXButton" &&
    ["连接", "Connect"].contains(str($0, kAXDescriptionAttribute)) && sz($0).width > 200
}) else {
    print("connect missing (labels: \(buttonLabels))")
    cleanExit(1)
}
_ = AXUIElementPerformAction(button, kAXPressAction as CFString)

func pageItems() -> [String] {
    elements().flatMap { [str($0, kAXValueAttribute), str($0, kAXDescriptionAttribute)] }
        .filter { !$0.isEmpty }
}
func hasConnectButton() -> Bool {
    elements().contains {
        str($0, kAXRoleAttribute) == "AXButton" &&
        ["连接", "正在连接", "Connect", "Connecting"].contains(str($0, kAXDescriptionAttribute)) &&
        sz($0).width > 200
    }
}
func isConnectedState(_ items: [String]) -> Bool {
    let overviewMarkers = ["蜂窝信息", "实时速率", "网络流量", "Cellular", "Overview"]
    if items.contains(where: { text in overviewMarkers.contains(where: { text.contains($0) }) }) {
        return true
    }
    return !items.isEmpty && !hasConnectButton() &&
        !items.contains(where: { $0.contains("请输入密码") || $0.contains("设备 IP") })
}
let errorMarkers = ["用户名或密码错误", "Could not connect", "请求失败", "密码已清空", "请输入密码", "连接失败"]
var texts = pageItems()
var connected = false
let deadline = Date().addingTimeInterval(20)
while Date() < deadline {
    let t = pageItems()
    texts = t
    if isConnectedState(t) {
        connected = true
        break
    }
    if t.contains(where: { text in errorMarkers.contains(where: { text.contains($0) }) }) {
        break
    }
    usleep(150_000)
}

print(connected ? "LOGIN OK" : "LOGIN FAILED")
print("page texts:", texts.prefix(10))
cleanExit(connected ? 0 : 1)
