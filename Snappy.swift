import Cocoa
import ApplicationServices

// MARK: - Shortcut model

struct Shortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt  // NSEvent.ModifierFlags rawValue (device-independent)

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    func matches(_ event: NSEvent) -> Bool {
        let evFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        return event.keyCode == keyCode && evFlags == flags
    }

    var display: String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option)  { s += "⌥" }
        if flags.contains(.shift)   { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        s += Shortcut.keyName(keyCode)
        return s
    }

    static func keyName(_ code: UInt16) -> String {
        let special: [UInt16: String] = [
            123: "←", 124: "→", 125: "↓", 126: "↑", 49: "Space", 36: "Return",
            48: "Tab", 51: "Delete", 53: "Esc", 116: "PgUp", 121: "PgDn",
            115: "Home", 119: "End"
        ]
        if let name = special[code] { return name }
        let letters: [UInt16: String] = [
            0:"A",1:"S",2:"D",3:"F",4:"H",5:"G",6:"Z",7:"X",8:"C",9:"V",11:"B",
            12:"Q",13:"W",14:"E",15:"R",16:"Y",17:"T",31:"O",32:"U",34:"I",
            35:"P",37:"L",38:"J",40:"K",45:"N",46:"M",
            18:"1",19:"2",20:"3",21:"4",22:"5",23:"6",26:"7",28:"8",25:"9",29:"0"
        ]
        return letters[code] ?? "key\(code)"
    }
}

// MARK: - Actions

enum SnapAction: String, CaseIterable, Codable {
    case openPanel, openGrid
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case fullScreen, center

    var title: String {
        switch self {
        case .openPanel: return "Open Panel"
        case .openGrid: return "Open Grid Picker"
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeft: return "Top Left Quarter"
        case .topRight: return "Top Right Quarter"
        case .bottomLeft: return "Bottom Left Quarter"
        case .bottomRight: return "Bottom Right Quarter"
        case .fullScreen: return "Full Screen"
        case .center: return "Center"
        }
    }

    // (xFrac, yFrac, wFrac, hFrac) from top-left; nil for non-snap actions
    var rect: (CGFloat, CGFloat, CGFloat, CGFloat)? {
        switch self {
        case .leftHalf:    return (0,    0,   0.5, 1.0)
        case .rightHalf:   return (0.5,  0,   0.5, 1.0)
        case .topHalf:     return (0,    0,   1.0, 0.5)
        case .bottomHalf:  return (0,    0.5, 1.0, 0.5)
        case .topLeft:     return (0,    0,   0.5, 0.5)
        case .topRight:    return (0.5,  0,   0.5, 0.5)
        case .bottomLeft:  return (0,    0.5, 0.5, 0.5)
        case .bottomRight: return (0.5,  0.5, 0.5, 0.5)
        case .fullScreen:  return (0,    0,   1.0, 1.0)
        case .center:      return (0.15, 0.1, 0.7, 0.8)
        case .openPanel, .openGrid: return nil
        }
    }

    static var defaults: [SnapAction: Shortcut] {
        let co = (NSEvent.ModifierFlags.control.rawValue | NSEvent.ModifierFlags.option.rawValue)
        return [
            .openPanel:   Shortcut(keyCode: 49,  modifiers: co), // ⌃⌥Space
            .openGrid:    Shortcut(keyCode: 5,   modifiers: co), // ⌃⌥G
            .leftHalf:    Shortcut(keyCode: 123, modifiers: co), // ⌃⌥←
            .rightHalf:   Shortcut(keyCode: 124, modifiers: co), // ⌃⌥→
            .topHalf:     Shortcut(keyCode: 126, modifiers: co), // ⌃⌥↑
            .bottomHalf:  Shortcut(keyCode: 125, modifiers: co), // ⌃⌥↓
            .topLeft:     Shortcut(keyCode: 32,  modifiers: co), // ⌃⌥U
            .topRight:    Shortcut(keyCode: 34,  modifiers: co), // ⌃⌥I
            .bottomLeft:  Shortcut(keyCode: 38,  modifiers: co), // ⌃⌥J
            .bottomRight: Shortcut(keyCode: 40,  modifiers: co), // ⌃⌥K
            .fullScreen:  Shortcut(keyCode: 3,   modifiers: co), // ⌃⌥F
            .center:      Shortcut(keyCode: 8,   modifiers: co)  // ⌃⌥C
        ]
    }
}

// MARK: - Shortcut storage

class ShortcutStore {
    static let shared = ShortcutStore()
    private let key = "windowsnap.shortcuts"
    private(set) var map: [SnapAction: Shortcut]

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            var m: [SnapAction: Shortcut] = [:]
            for (k, v) in decoded {
                if let action = SnapAction(rawValue: k) { m[action] = v }
            }
            // Fill in any actions missing from an older saved config
            for (a, s) in SnapAction.defaults where m[a] == nil { m[a] = s }
            map = m
        } else {
            map = SnapAction.defaults
        }
    }

    func set(_ shortcut: Shortcut, for action: SnapAction) {
        map[action] = shortcut
        save()
    }

    func resetToDefaults() {
        map = SnapAction.defaults
        save()
    }

    private func save() {
        var encodable: [String: Shortcut] = [:]
        for (a, s) in map { encodable[a.rawValue] = s }
        if let data = try? JSONEncoder().encode(encodable) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Custom grid presets

struct CustomPreset: Codable {
    var minCol: Int
    var minRow: Int
    var wCells: Int
    var hCells: Int
    var cols: Int
    var rows: Int
    var shortcut: Shortcut

    var regionDescription: String {
        "\(wCells)×\(hCells) cells at column \(minCol + 1), row \(minRow + 1)"
    }

    var fractions: (x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) {
        (CGFloat(minCol) / CGFloat(cols),
         CGFloat(minRow) / CGFloat(rows),
         CGFloat(wCells) / CGFloat(cols),
         CGFloat(hCells) / CGFloat(rows))
    }
}

class PresetStore {
    static let shared = PresetStore()
    private let key = "windowsnap.presets"
    private(set) var presets: [CustomPreset] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([CustomPreset].self, from: data) {
            presets = decoded
        }
    }

    func add(_ preset: CustomPreset) {
        presets.append(preset)
        save()
    }

    func remove(at index: Int) {
        guard presets.indices.contains(index) else { return }
        presets.remove(at: index)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Keyable borderless window
// Borderless NSWindows refuse key status by default, which silently breaks
// keyboard handling (like Esc) inside them. This subclass opts back in.
class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

// MARK: - Grid picker view (Divvy-style drag-to-select)

class GridPickerView: NSView {
    let cols = 6
    let rows = 6
    var dragStart: (col: Int, row: Int)?
    var dragCurrent: (col: Int, row: Int)?
    var onSelect: ((_ xFrac: CGFloat, _ yFrac: CGFloat, _ wFrac: CGFloat, _ hFrac: CGFloat) -> Void)?
    // Define mode: reports the selected region in grid cells instead of snapping
    var onSelectCells: ((_ minCol: Int, _ minRow: Int, _ wCells: Int, _ hCells: Int) -> Void)?
    var onCancel: (() -> Void)?
    var hintText = "Drag to choose area  •  Esc to cancel"

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() } // Esc
    }

    func cellAt(_ point: NSPoint) -> (col: Int, row: Int) {
        let cw = bounds.width / CGFloat(cols)
        let ch = bounds.height / CGFloat(rows)
        let col = max(0, min(cols - 1, Int(point.x / cw)))
        // Flip: view origin is bottom-left; we want row 0 at the top
        let rowFromBottom = max(0, min(rows - 1, Int(point.y / ch)))
        let row = rows - 1 - rowFromBottom
        return (col, row)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        dragStart = cellAt(p)
        dragCurrent = dragStart
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        dragCurrent = cellAt(p)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStart, let end = dragCurrent else { return }
        let minCol = min(start.col, end.col)
        let maxCol = max(start.col, end.col)
        let minRow = min(start.row, end.row)
        let maxRow = max(start.row, end.row)

        dragStart = nil
        dragCurrent = nil

        if let cellsCallback = onSelectCells {
            cellsCallback(minCol, minRow, maxCol - minCol + 1, maxRow - minRow + 1)
            return
        }

        let xFrac = CGFloat(minCol) / CGFloat(cols)
        let yFrac = CGFloat(minRow) / CGFloat(rows)
        let wFrac = CGFloat(maxCol - minCol + 1) / CGFloat(cols)
        let hFrac = CGFloat(maxRow - minRow + 1) / CGFloat(rows)
        onSelect?(xFrac, yFrac, wFrac, hFrac)
    }

    override func draw(_ dirtyRect: NSRect) {
        // Solid dark panel background (this is a small floating picker now, not a screen overlay)
        NSColor(calibratedWhite: 0.12, alpha: 0.95).setFill()
        bounds.fill()

        let cw = bounds.width / CGFloat(cols)
        let ch = bounds.height / CGFloat(rows)

        // Selection highlight
        if let start = dragStart, let cur = dragCurrent {
            let minCol = min(start.col, cur.col)
            let maxCol = max(start.col, cur.col)
            let minRow = min(start.row, cur.row)
            let maxRow = max(start.row, cur.row)
            // Convert top-based rows back to bottom-based for drawing
            let yBottom = CGFloat(rows - 1 - maxRow) * ch
            let rect = NSRect(x: CGFloat(minCol) * cw,
                              y: yBottom,
                              width: CGFloat(maxCol - minCol + 1) * cw,
                              height: CGFloat(maxRow - minRow + 1) * ch)
            NSColor.controlAccentColor.withAlphaComponent(0.45).setFill()
            rect.fill()
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: rect)
            outline.lineWidth = 2
            outline.stroke()
        }

        // Grid lines
        NSColor.white.withAlphaComponent(0.35).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1
        for c in 0...cols {
            path.move(to: NSPoint(x: CGFloat(c) * cw, y: 0))
            path.line(to: NSPoint(x: CGFloat(c) * cw, y: bounds.height))
        }
        for r in 0...rows {
            path.move(to: NSPoint(x: 0, y: CGFloat(r) * ch))
            path.line(to: NSPoint(x: bounds.width, y: CGFloat(r) * ch))
        }
        path.stroke()

        // Hint text (small, bottom edge)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.7)
        ]
        let size = hintText.size(withAttributes: attrs)
        hintText.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: 6), withAttributes: attrs)
    }
}

// MARK: - App delegate

class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var statusItem: NSStatusItem!
    var globalMonitor: Any?
    var localMonitor: Any?
    var panel: NSPanel?
    var gridWindow: NSWindow?
    var settingsWindow: NSWindow?
    var capturedWindow: AXUIElement?

    // Shortcut recording state
    var recordingAction: SnapAction?
    var recordButtons: [SnapAction: NSButton] = [:]

    // Custom preset creation state
    var pendingPresetCells: (minCol: Int, minRow: Int, wCells: Int, hCells: Int)?
    var recordingPresetShortcut = false
    weak var presetStatusLabel: NSTextField?

    // PID of the last app the user was actually working in (never ourselves).
    // Needed because clicking our menu bar icon / panel can steal focus.
    var lastAppPid: pid_t?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // .regular = shows in the Dock, Cmd+Tab, and the Force Quit dialog (Cmd+Opt+Esc),
        // so the app can be controlled and force-quit like any normal app.
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()
        requestAccessibilityPermission()
        setupStatusItem()
        registerHotkeyMonitors()
        trackActiveApplication()
    }

    // Minimal main menu so standard shortcuts (Cmd+Q, Cmd+,) work when the app is focused.
    func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()

        let settingsItem = NSMenuItem(title: "Shortcut Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: "Quit Snappy", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)

        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        NSApp.mainMenu = mainMenu
    }

    // Clicking the Dock icon opens the settings window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    func trackActiveApplication() {
        // Seed with whatever is frontmost at launch
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastAppPid = front.processIdentifier
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                self?.lastAppPid = app.processIdentifier
            }
        }
    }

    // MARK: Menu bar icon

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "⊞"

        let menu = NSMenu()

        // Live status line: shows whether shortcuts are working, and opens
        // the Accessibility settings pane when clicked.
        let status = NSMenuItem(title: "…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        status.target = self
        menu.addItem(status)
        statusMenuItem = status
        menu.addItem(NSMenuItem.separator())

        func item(_ title: String, _ action: Selector, symbol: String? = nil) -> NSMenuItem {
            let m = NSMenuItem(title: title, action: action, keyEquivalent: "")
            m.target = self
            if let symbol = symbol {
                m.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            }
            return m
        }

        // All snap layouts live in one compact submenu instead of flooding the main menu
        let snapParent = NSMenuItem(title: "Snap Window", action: nil, keyEquivalent: "")
        snapParent.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "Snap Window")
        let snapMenu = NSMenu()
        let snapActions: [SnapAction] = [.leftHalf, .rightHalf, .topHalf, .bottomHalf,
                                         .topLeft, .topRight, .bottomLeft, .bottomRight,
                                         .fullScreen, .center]
        for a in snapActions {
            let m = NSMenuItem(title: a.title, action: #selector(menuSnapPressed(_:)), keyEquivalent: "")
            m.target = self
            m.identifier = NSUserInterfaceItemIdentifier(a.rawValue)
            snapMenu.addItem(m)
        }
        snapParent.submenu = snapMenu
        menu.addItem(snapParent)

        menu.addItem(item("Grid Picker", #selector(menuOpenGrid), symbol: "square.grid.3x3"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(item("Shortcut Settings…", #selector(openSettings), symbol: "keyboard"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(item("Quit Snappy", #selector(quitApp)))

        statusItem.menu = menu
    }

    @objc func menuSnapPressed(_ sender: NSMenuItem) {
        guard let id = sender.identifier?.rawValue,
              let action = SnapAction(rawValue: id),
              let r = action.rect else { return }
        // The menu click steals focus briefly; snap the app that was frontmost.
        moveFrontmostWindow(xFrac: r.0, yFrac: r.1, wFrac: r.2, hFrac: r.3)
    }

    @objc func menuOpenGrid() {
        openGrid(reusingCapture: false)
    }

    // MARK: Permission

    func requestAccessibilityPermission() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @objc func quitApp() { NSApp.terminate(nil) }

    // MARK: Hotkey monitors

    // MARK: Hotkey listening (CGEvent tap with NSEvent-monitor fallback)

    var eventTap: CFMachPort?
    var eventTapRunLoopSource: CFRunLoopSource?
    var tapRetryTimer: Timer?
    weak var statusMenuItem: NSMenuItem?

    func registerHotkeyMonitors() {
        if setupEventTap() {
            updateShortcutStatus()
            return
        }

        // Fallback: passive monitors (can't consume events, and some apps
        // swallow keys before these fire — the tap above is preferred).
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            _ = self?.processKeyEvent(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            return self.processKeyEvent(event) ? nil : event
        }

        // The tap usually fails because Accessibility permission isn't granted yet
        // (fresh install, or stale after a rebuild). Keep retrying so shortcuts
        // come alive the moment permission is granted — no relaunch needed.
        tapRetryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.eventTap == nil, self.setupEventTap() {
                self.tapRetryTimer?.invalidate()
                self.tapRetryTimer = nil
            }
            self.updateShortcutStatus()
        }
        updateShortcutStatus()
    }

    func updateShortcutStatus() {
        let trusted = AXIsProcessTrusted()
        if eventTap != nil && trusted {
            statusMenuItem?.title = "✓ Shortcuts active"
        } else if !trusted {
            statusMenuItem?.title = "⚠️ Click to grant Accessibility access"
        } else {
            statusMenuItem?.title = "Shortcuts: limited mode"
        }
    }

    @objc func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Active event tap: sees keystrokes before the frontmost app does, in every app,
    /// and consumes the ones that match our shortcuts. Requires Accessibility access.
    func setupEventTap() -> Bool {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, cgEvent, refcon in
            guard let refcon = refcon else { return Unmanaged.passUnretained(cgEvent) }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                delegate.reenableEventTap()
                return Unmanaged.passUnretained(cgEvent)
            }
            if type == .keyDown, let nsEvent = NSEvent(cgEvent: cgEvent) {
                if delegate.processKeyEvent(nsEvent) {
                    return nil // consume: the app you're in never sees this keystroke
                }
            }
            return Unmanaged.passUnretained(cgEvent)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false // usually means Accessibility permission is missing
        }

        eventTap = tap
        eventTapRunLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), eventTapRunLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func reenableEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    /// Single entry point for every keystroke. Returns true if we handled it
    /// (and the event should be swallowed).
    func processKeyEvent(_ event: NSEvent) -> Bool {
        // Esc always cancels an open grid, regardless of which view has focus.
        if event.keyCode == 53, let g = gridWindow, g.isVisible {
            pendingPresetCells = nil
            closeGrid()
            return true
        }
        if let action = recordingAction {
            finishRecording(action: action, with: event)
            return true
        }
        if recordingPresetShortcut {
            finishPresetRecording(with: event)
            return true
        }
        return handleHotkey(event)
    }

    /// Returns true if the event matched a shortcut and was handled.
    @discardableResult
    func handleHotkey(_ event: NSEvent) -> Bool {
        // Fixed quit shortcut: ⌃⌥⌘Q (kept non-customizable as a reliable escape hatch)
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.control) && flags.contains(.option) && flags.contains(.command) && event.keyCode == 12 {
            quitApp()
            return true
        }

        for (action, shortcut) in ShortcutStore.shared.map where shortcut.matches(event) {
            perform(action)
            return true
        }

        for preset in PresetStore.shared.presets where preset.shortcut.matches(event) {
            let f = preset.fractions
            moveFrontmostWindow(xFrac: f.x, yFrac: f.y, wFrac: f.w, hFrac: f.h)
            return true
        }
        return false
    }

    func perform(_ action: SnapAction) {
        switch action {
        case .openPanel:
            togglePanel()
        case .openGrid:
            toggleGrid()
        default:
            if let r = action.rect {
                moveFrontmostWindow(xFrac: r.0, yFrac: r.1, wFrac: r.2, hFrac: r.3)
            }
        }
    }

    // MARK: Panel

    @objc func togglePanel() {
        if let panel = panel, panel.isVisible { closePanel() } else { openPanel() }
    }

    func openPanel() {
        capturedWindow = frontmostWindowElement()
        if panel == nil { panel = buildPanel() }
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
    }

    func closePanel() {
        panel?.orderOut(nil)
        capturedWindow = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        if let w = notification.object as? NSPanel, w == panel { closePanel() }
    }

    func buildPanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 20),
            styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow],
            backing: .buffered, defer: false
        )
        p.title = "Snappy"
        p.level = .floating
        p.isReleasedWhenClosed = false
        p.delegate = self

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        func makeButton(_ title: String, _ action: Selector) -> NSButton {
            let b = NSButton(title: title, target: self, action: action)
            b.bezelStyle = .rounded
            b.translatesAutoresizingMaskIntoConstraints = false
            b.widthAnchor.constraint(equalToConstant: 220).isActive = true
            return b
        }

        let snapActions: [SnapAction] = [.leftHalf, .rightHalf, .topHalf, .bottomHalf,
                                         .topLeft, .topRight, .bottomLeft, .bottomRight,
                                         .fullScreen, .center]
        for a in snapActions {
            let b = makeButton(a.title, #selector(panelSnapPressed(_:)))
            b.identifier = NSUserInterfaceItemIdentifier(a.rawValue)
            stack.addArrangedSubview(b)
        }

        let sep1 = NSBox(); sep1.boxType = .separator
        sep1.translatesAutoresizingMaskIntoConstraints = false
        sep1.widthAnchor.constraint(equalToConstant: 220).isActive = true
        stack.addArrangedSubview(sep1)

        stack.addArrangedSubview(makeButton("Grid Picker…", #selector(panelOpenGrid)))
        stack.addArrangedSubview(makeButton("Shortcut Settings…", #selector(openSettings)))

        let sep2 = NSBox(); sep2.boxType = .separator
        sep2.translatesAutoresizingMaskIntoConstraints = false
        sep2.widthAnchor.constraint(equalToConstant: 220).isActive = true
        stack.addArrangedSubview(sep2)

        stack.addArrangedSubview(makeButton("Quit Snappy", #selector(quitApp)))

        let hint = NSTextField(labelWithString: "Click elsewhere to close")
        hint.font = NSFont.systemFont(ofSize: 10)
        hint.textColor = .secondaryLabelColor
        stack.addArrangedSubview(hint)

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        p.contentView = container
        container.layoutSubtreeIfNeeded()
        p.setContentSize(container.fittingSize)
        return p
    }

    @objc func panelSnapPressed(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue,
              let action = SnapAction(rawValue: id),
              let r = action.rect else { return }
        if let target = capturedWindow {
            applySnap(xFrac: r.0, yFrac: r.1, wFrac: r.2, hFrac: r.3, to: target)
        }
        closePanel()
    }

    @objc func panelOpenGrid() {
        let target = capturedWindow
        closePanel()
        capturedWindow = target // keep the captured window for the grid
        openGrid(reusingCapture: true)
    }

    // MARK: Grid picker

    func toggleGrid() {
        if let g = gridWindow, g.isVisible { closeGrid() } else { openGrid(reusingCapture: false) }
    }

    func openGrid(reusingCapture: Bool) {
        if !reusingCapture || capturedWindow == nil {
            capturedWindow = frontmostWindowElement()
        }
        guard capturedWindow != nil else {
            showAlert(title: "No window found",
                      text: "Focus a window first, then open the grid picker.")
            return
        }
        guard let screen = NSScreen.main else { return }

        // Compact picker window: a miniature of the screen, matching its aspect ratio.
        let pickerWidth: CGFloat = 440
        let pickerHeight = pickerWidth * (screen.visibleFrame.height / screen.visibleFrame.width)
        let rect = NSRect(
            x: screen.frame.midX - pickerWidth / 2,
            y: screen.frame.midY - pickerHeight / 2,
            width: pickerWidth,
            height: pickerHeight
        )

        let w = KeyableWindow(contentRect: rect,
                         styleMask: [.borderless],
                         backing: .buffered, defer: false)
        w.level = .floating
        w.isOpaque = false
        w.backgroundColor = .clear
        w.isReleasedWhenClosed = false
        w.hasShadow = true

        let grid = GridPickerView(frame: NSRect(origin: .zero, size: rect.size))
        grid.wantsLayer = true
        grid.layer?.cornerRadius = 10
        grid.layer?.masksToBounds = true
        grid.onSelect = { [weak self] x, y, wf, hf in
            guard let self = self else { return }
            if let target = self.capturedWindow {
                self.applySnap(xFrac: x, yFrac: y, wFrac: wf, hFrac: hf, to: target)
            }
            self.closeGrid()
        }
        grid.onCancel = { [weak self] in self?.closeGrid() }

        w.contentView = grid
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(grid)
        NSApp.activate(ignoringOtherApps: true)
        gridWindow = w
    }

    func closeGrid() {
        gridWindow?.orderOut(nil)
        gridWindow = nil
        capturedWindow = nil
    }

    // MARK: Settings window (customize shortcuts)

    @objc func openSettings() {
        closePanel()
        if settingsWindow == nil { settingsWindow = buildSettingsWindow() }
        refreshRecordButtons()
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func buildSettingsWindow() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 20),
                         styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = "Snappy Shortcuts"
        w.isReleasedWhenClosed = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let info = NSTextField(labelWithString: "Click a button, then press your new key combination.")
        info.font = NSFont.systemFont(ofSize: 11)
        info.textColor = .secondaryLabelColor
        stack.addArrangedSubview(info)

        for action in SnapAction.allCases {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 8
            row.translatesAutoresizingMaskIntoConstraints = false

            let label = NSTextField(labelWithString: action.title)
            label.translatesAutoresizingMaskIntoConstraints = false
            label.widthAnchor.constraint(equalToConstant: 180).isActive = true
            row.addArrangedSubview(label)

            let button = NSButton(title: "", target: self, action: #selector(recordPressed(_:)))
            button.bezelStyle = .rounded
            button.identifier = NSUserInterfaceItemIdentifier(action.rawValue)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: 140).isActive = true
            recordButtons[action] = button
            row.addArrangedSubview(button)

            stack.addArrangedSubview(row)
        }

        let sep = NSBox(); sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.widthAnchor.constraint(equalToConstant: 340).isActive = true
        stack.addArrangedSubview(sep)

        // --- Custom grid presets section ---
        let presetsHeader = NSTextField(labelWithString: "Custom Grid Presets (6×6 grid)")
        presetsHeader.font = NSFont.boldSystemFont(ofSize: 12)
        stack.addArrangedSubview(presetsHeader)

        for (index, preset) in PresetStore.shared.presets.enumerated() {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 8
            row.translatesAutoresizingMaskIntoConstraints = false

            let label = NSTextField(labelWithString: preset.regionDescription)
            label.font = NSFont.systemFont(ofSize: 11)
            label.translatesAutoresizingMaskIntoConstraints = false
            label.widthAnchor.constraint(equalToConstant: 200).isActive = true
            row.addArrangedSubview(label)

            let combo = NSTextField(labelWithString: preset.shortcut.display)
            combo.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
            combo.translatesAutoresizingMaskIntoConstraints = false
            combo.widthAnchor.constraint(equalToConstant: 70).isActive = true
            row.addArrangedSubview(combo)

            let del = NSButton(title: "Delete", target: self, action: #selector(deletePresetPressed(_:)))
            del.bezelStyle = .rounded
            del.controlSize = .small
            del.tag = index
            row.addArrangedSubview(del)

            stack.addArrangedSubview(row)
        }

        let addPresetBtn = NSButton(title: "Add Custom Preset…", target: self, action: #selector(addPresetPressed))
        addPresetBtn.bezelStyle = .rounded
        stack.addArrangedSubview(addPresetBtn)

        let status = NSTextField(labelWithString: " ")
        status.font = NSFont.systemFont(ofSize: 11)
        status.textColor = .controlAccentColor
        stack.addArrangedSubview(status)
        presetStatusLabel = status

        let sep3 = NSBox(); sep3.boxType = .separator
        sep3.translatesAutoresizingMaskIntoConstraints = false
        sep3.widthAnchor.constraint(equalToConstant: 340).isActive = true
        stack.addArrangedSubview(sep3)

        let bottomRow = NSStackView()
        bottomRow.orientation = .horizontal
        bottomRow.spacing = 8
        let resetBtn = NSButton(title: "Reset to Defaults", target: self, action: #selector(resetShortcuts))
        resetBtn.bezelStyle = .rounded
        bottomRow.addArrangedSubview(resetBtn)
        let quitNote = NSTextField(labelWithString: "Quit is always ⌃⌥⌘Q")
        quitNote.font = NSFont.systemFont(ofSize: 11)
        quitNote.textColor = .secondaryLabelColor
        bottomRow.addArrangedSubview(quitNote)
        stack.addArrangedSubview(bottomRow)

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        w.contentView = container
        container.layoutSubtreeIfNeeded()
        w.setContentSize(container.fittingSize)
        return w
    }

    func refreshRecordButtons() {
        for (action, button) in recordButtons {
            if recordingAction == action {
                button.title = "Press keys…"
            } else {
                button.title = ShortcutStore.shared.map[action]?.display ?? "—"
            }
        }
    }

    @objc func recordPressed(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue,
              let action = SnapAction(rawValue: id) else { return }
        recordingAction = action
        refreshRecordButtons()
    }

    func finishRecording(action: SnapAction, with event: NSEvent) {
        // Esc cancels recording
        if event.keyCode == 53 {
            recordingAction = nil
            refreshRecordButtons()
            return
        }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        guard !flags.isEmpty else {
            // Require at least one modifier so plain typing can't trigger snaps
            NSSound.beep()
            return
        }
        let newShortcut = Shortcut(keyCode: event.keyCode, modifiers: flags.rawValue)

        // If another action already uses this combo, refuse and explain.
        for (other, s) in ShortcutStore.shared.map where other != action && s == newShortcut {
            NSSound.beep()
            recordingAction = nil
            refreshRecordButtons()
            showAlert(title: "Shortcut already in use",
                      text: "\(newShortcut.display) is already assigned to \"\(other.title)\". Choose a different combination.")
            return
        }
        for p in PresetStore.shared.presets where p.shortcut == newShortcut {
            NSSound.beep()
            recordingAction = nil
            refreshRecordButtons()
            showAlert(title: "Shortcut already in use",
                      text: "\(newShortcut.display) is already assigned to the preset \"\(p.regionDescription)\". Choose a different combination.")
            return
        }

        ShortcutStore.shared.set(newShortcut, for: action)
        recordingAction = nil
        refreshRecordButtons()
    }

    @objc func resetShortcuts() {
        ShortcutStore.shared.resetToDefaults()
        recordingAction = nil
        refreshRecordButtons()
    }

    // MARK: Custom preset creation

    @objc func addPresetPressed() {
        // Step 1: show the grid in define mode so the user drags out the region.
        guard let screen = NSScreen.main else { return }

        let pickerWidth: CGFloat = 440
        let pickerHeight = pickerWidth * (screen.visibleFrame.height / screen.visibleFrame.width)
        let rect = NSRect(
            x: screen.frame.midX - pickerWidth / 2,
            y: screen.frame.midY - pickerHeight / 2,
            width: pickerWidth,
            height: pickerHeight
        )

        let w = KeyableWindow(contentRect: rect,
                         styleMask: [.borderless],
                         backing: .buffered, defer: false)
        w.level = .floating
        w.isOpaque = false
        w.backgroundColor = .clear
        w.isReleasedWhenClosed = false
        w.hasShadow = true

        let grid = GridPickerView(frame: NSRect(origin: .zero, size: rect.size))
        grid.wantsLayer = true
        grid.layer?.cornerRadius = 10
        grid.layer?.masksToBounds = true
        grid.hintText = "Drag the region for this preset  •  Esc to cancel"
        grid.onSelectCells = { [weak self] minCol, minRow, wCells, hCells in
            guard let self = self else { return }
            self.pendingPresetCells = (minCol, minRow, wCells, hCells)
            self.closeGrid()
            // Step 2: record the shortcut in the settings window.
            self.recordingPresetShortcut = true
            self.presetStatusLabel?.stringValue = "Now press the shortcut for this preset… (Esc cancels)"
            self.settingsWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        grid.onCancel = { [weak self] in
            self?.pendingPresetCells = nil
            self?.closeGrid()
        }

        w.contentView = grid
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(grid)
        NSApp.activate(ignoringOtherApps: true)
        gridWindow = w
    }

    func finishPresetRecording(with event: NSEvent) {
        if event.keyCode == 53 { // Esc cancels
            recordingPresetShortcut = false
            pendingPresetCells = nil
            presetStatusLabel?.stringValue = " "
            return
        }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .intersection([.command, .option, .control, .shift])
        guard !flags.isEmpty else {
            NSSound.beep()
            return
        }
        let newShortcut = Shortcut(keyCode: event.keyCode, modifiers: flags.rawValue)

        // Conflict check against built-in actions and existing presets
        for (other, s) in ShortcutStore.shared.map where s == newShortcut {
            NSSound.beep()
            recordingPresetShortcut = false
            pendingPresetCells = nil
            presetStatusLabel?.stringValue = " "
            showAlert(title: "Shortcut already in use",
                      text: "\(newShortcut.display) is already assigned to \"\(other.title)\".")
            return
        }
        for p in PresetStore.shared.presets where p.shortcut == newShortcut {
            NSSound.beep()
            recordingPresetShortcut = false
            pendingPresetCells = nil
            presetStatusLabel?.stringValue = " "
            showAlert(title: "Shortcut already in use",
                      text: "\(newShortcut.display) is already assigned to the preset \"\(p.regionDescription)\".")
            return
        }

        guard let cells = pendingPresetCells else {
            recordingPresetShortcut = false
            return
        }
        let preset = CustomPreset(minCol: cells.minCol, minRow: cells.minRow,
                                  wCells: cells.wCells, hCells: cells.hCells,
                                  cols: 6, rows: 6, shortcut: newShortcut)
        PresetStore.shared.add(preset)
        recordingPresetShortcut = false
        pendingPresetCells = nil
        rebuildSettingsWindow()
    }

    @objc func deletePresetPressed(_ sender: NSButton) {
        PresetStore.shared.remove(at: sender.tag)
        rebuildSettingsWindow()
    }

    func rebuildSettingsWindow() {
        let oldFrame = settingsWindow?.frame
        settingsWindow?.orderOut(nil)
        settingsWindow = nil
        recordButtons.removeAll()
        settingsWindow = buildSettingsWindow()
        refreshRecordButtons()
        if let f = oldFrame {
            settingsWindow?.setFrameTopLeftPoint(NSPoint(x: f.minX, y: f.maxY))
        } else {
            settingsWindow?.center()
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Core window manipulation

    func moveFrontmostWindow(xFrac: CGFloat, yFrac: CGFloat, wFrac: CGFloat, hFrac: CGFloat) {
        guard let window = frontmostWindowElement() else {
            showAlert(title: "No window found",
                      text: "Make sure Accessibility access is granted (System Settings > Privacy & Security > Accessibility) and that a window is focused.")
            return
        }
        applySnap(xFrac: xFrac, yFrac: yFrac, wFrac: wFrac, hFrac: hFrac, to: window)
    }

    func applySnap(xFrac: CGFloat, yFrac: CGFloat, wFrac: CGFloat, hFrac: CGFloat, to window: AXUIElement) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let full = screen.frame

        let newWidth = visible.width * wFrac
        let newHeight = visible.height * hFrac
        let newX = visible.minX + visible.width * xFrac
        let topInset = full.maxY - visible.maxY
        let newY = topInset + visible.height * yFrac

        let position = CGPoint(x: newX, y: newY)
        let size = CGSize(width: newWidth, height: newHeight)

        // --- Firefox (and some Electron apps) workaround ---
        // When an app's AXEnhancedUserInterface flag is on, AX move/resize commands
        // get intercepted: the window moves but the resize silently fails.
        // Temporarily disable the flag, do the work, then restore it.
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        let appElement = AXUIElementCreateApplication(pid)
        let enhancedKey = "AXEnhancedUserInterface" as CFString

        var enhancedRef: CFTypeRef?
        var wasEnhanced = false
        if AXUIElementCopyAttributeValue(appElement, enhancedKey, &enhancedRef) == .success,
           let num = enhancedRef as? NSNumber, num.boolValue {
            wasEnhanced = true
            AXUIElementSetAttributeValue(appElement, enhancedKey, kCFBooleanFalse)
        }

        setFrame(of: window, position: position, size: size)

        // Verify the window actually landed where we asked; retry a couple of
        // times for apps that fight back or apply changes asynchronously.
        for _ in 0..<2 {
            if frameMatches(window: window, position: position, size: size) { break }
            usleep(20_000) // 20ms breather
            setFrame(of: window, position: position, size: size)
        }

        if wasEnhanced {
            AXUIElementSetAttributeValue(appElement, enhancedKey, kCFBooleanTrue)
        }
    }

    private func setFrame(of window: AXUIElement, position: CGPoint, size: CGSize) {
        var pos = position
        var sz = size
        // Order matters for some apps: size, then position, then size again,
        // because resizing can nudge position and vice versa.
        if let sizeValue = AXValueCreate(.cgSize, &sz) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        }
        if let positionValue = AXValueCreate(.cgPoint, &pos) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, positionValue)
        }
        if let sizeValue = AXValueCreate(.cgSize, &sz) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        }
    }

    private func frameMatches(window: AXUIElement, position: CGPoint, size: CGSize, tolerance: CGFloat = 4.0) -> Bool {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success else {
            return true // can't verify — don't retry blindly
        }
        var actualPos = CGPoint.zero
        var actualSize = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &actualPos)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &actualSize)

        return abs(actualPos.x - position.x) <= tolerance
            && abs(actualPos.y - position.y) <= tolerance
            && abs(actualSize.width - size.width) <= tolerance
            && abs(actualSize.height - size.height) <= tolerance
    }

    func frontmostWindowElement() -> AXUIElement? {
        let myPid = ProcessInfo.processInfo.processIdentifier

        // Prefer the truly frontmost app — unless it's us (menu/panel/grid has focus),
        // in which case fall back to the last app the user was working in.
        var targetPid: pid_t?
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != myPid {
            targetPid = front.processIdentifier
        } else {
            targetPid = lastAppPid
        }
        guard let pid = targetPid else { return nil }

        let appElement = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        var result = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef)

        // Some apps report no "focused" window when they're not frontmost —
        // fall back to their main window, then to their first window.
        if result != .success || windowRef == nil {
            result = AXUIElementCopyAttributeValue(appElement, kAXMainWindowAttribute as CFString, &windowRef)
        }
        if result != .success || windowRef == nil {
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement], !windows.isEmpty {
                return windows[0]
            }
            return nil
        }
        return (windowRef as! AXUIElement)
    }

    func showAlert(title: String, text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
