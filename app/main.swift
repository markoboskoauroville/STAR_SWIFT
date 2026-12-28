// Star (Mantra): the star menu as a Swift app, a launcher and nothing else.
//
// Marko, 13.10.2026: "We are quitting the Lua, no more Lua, only Swift ... We don't use Lua, we just use
// this start menu as a launcher. This launcher can also be a Swift application."
//
// It owns no engine. Each row is an app: kind "app" is a Swift .app the star opens; kind "lua" is an app still living in
// Hammerspoon, started through `hs` until it is converted. The rows are ~/.config/star-rows.json (rows.json in the
// repo), so converting an app changes one row and no code.
//
// v20 (26.12.2026, Marko: "remove all its functionality which after starts or after close anything. It is just a display
// of app I am starting."): the star opens an app only when he clicks its row, and closes nothing. Gone: the remembered
// apps at login, Swift Matrix's ALWAYS / NEVER, the companions of a host application, the exclusive groups, All off, the
// toggle from outside, and the quit-and-reopen of REORDER (MenuBar.swift). Test: tools/check_no_auto.py.
//
// v21 (26.12.2026): the menu is gone. A click on the star opens ONE mini web page with every app in its folder's panel
// (Page.swift, web/index.html, test tests/page_test.cjs); a right click has Quit Star and nothing else.
//
// THE FILES ARE SHARED, EACH STAR WRITES ITS OWN KEYS (v2, 13.10.2026: "make a replacement for Luastar with
// Swiftstar"). This app is the only star in the menu bar and starts at login (LaunchAgent com.mantra.star, Login.swift).
// star-time.json (how long each runs) keeps the Lua star's format: this app writes its kind-"app" rows, keeping the
// other keys as they are.
// v24 (26.12.2026, Marko: "give them different tags so I can filter them with the tags"): every row has tags, the page has a chip
// for each; search finds by name, about and tag (rows.json, web/index.html)

import AppKit

// v11 (31.10.2026, Marko: "Each needs to have the same user interface elements. On, off and top. Please build it in
// every application"): the star's one window, MENU BAR ORDER, gets the first row ON OFF … Star … TOP ✕ (TopRow.swift).
// The star itself still only opens: OFF quits the star alone, the rows' clicks are unchanged.
// v13 (4.11.2026): Launcher (Mantra) is the first row, above Swift Matrix
// v19 (23.12.2026, Marko: "It should only quit the Start menu, not close every application"): the last row is Quit Star
// v18 (23.12.2026): the star registers itself to start at login (Login.swift) and asks to update at start
// v22 (26.12.2026, Marko: "When I hover over star, I have some annoying pop-up coming up. I don't want pop-up ... the list is
// not static. It's blinking."): nothing on hover, no card and no tooltip; the page's list stands still (Page.swift json)
// v26 (26.12.2026, Marko: "It opens each ID card with a start button and a stop button. If the application is running, start
// becomes stop."): a click on a row opens the app's ID card in the page; its button starts the app or quits it
// v27 (28.12.2026, ST20e): the ID card text (what, why) of ten more rows; rows.json ships inside the app
let VERSION = 27
// a test star beside his (tests/page_test.cjs): no width in the menu bar, and it opens an app without bringing it to the front
let TEST = ProcessInfo.processInfo.environment["STAR_TEST"] != nil
let APP_NAME = "Star (Mantra)"
let HOME = NSHomeDirectory()
let CONF = HOME + "/.config"
let ROWS_FILE = CONF + "/star-rows.json"
let ORDER_FILE = CONF + "/star-order.json"
let TIME_FILE = CONF + "/star-time.json"
let GROUPS_FILE = CONF + "/star-groups.json"
let HS = "/opt/homebrew/bin/hs"
let HS_BUNDLE = "org.hammerspoon.Hammerspoon"

struct Row: Codable {
    var key: String
    var name: String
    var group: String?
    var kind: String          // "app" | "lua"
    var app: String?          // the .app's path, for kind "app"
    var url: String?
    var about: String?
    // v15 (9.11.2026): "pin": "top" puts the row above everything, whatever pickedOrder or the folders say
    var pin: String?
    var path: String? { app.map { NSString(string: $0).expandingTildeInPath } }
}
struct RowsFile: Codable { var folders: [String]?; var tags: [String]?; var rows: [Row] }

func readJSON(_ path: String) -> Any? {
    guard let d = FileManager.default.contents(atPath: path) else { return nil }
    return try? JSONSerialization.jsonObject(with: d)
}
func writeJSON(_ obj: Any, _ path: String) {
    try? FileManager.default.createDirectory(atPath: CONF, withIntermediateDirectories: true)
    if let d = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) {
        try? d.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}

// MARK: Hammerspoon, while some apps still live there

// `hs -c` stops at 16 KB of output and hangs (measured 13.10.2026 on STAR.list(), 17.6 KB), so anything
// big comes back through a file the Lua side writes, and only "ok" through the pipe.
func hsAlive() -> Bool {
    NSRunningApplication.runningApplications(withBundleIdentifier: HS_BUNDLE).isEmpty == false
}
@discardableResult
func hs(_ lua: String, timeout: Double = 8) -> String? {
    guard hsAlive(), FileManager.default.isExecutableFile(atPath: HS) else { return nil }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: HS)
    p.arguments = ["-t", String(Int(timeout)), "-c", lua]
    let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
    do { try p.run() } catch { return nil }
    // v8 (31.10.2026): `hs -t` does not always keep its word (STAR.list() hung past 2 minutes with -t 8, measured
    // 31.10.2026): a hard deadline ends it, so the menu never freezes on Hammerspoon
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout + 2) { if p.isRunning { p.terminate() } }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
}
// every Lua app's on/off in one question, through a file
func hsStates() -> [String: Bool]? {
    let tmp = NSTemporaryDirectory() + "star-swift-list.json"
    guard hs("local f=io.open('\(tmp)','w'); f:write(STAR.list()); f:close(); return 'ok'") == "ok",
          let j = readJSON(tmp) as? [String: Any], let apps = j["apps"] as? [[String: Any]] else { return nil }
    var s: [String: Bool] = [:]
    for a in apps { if let k = a["key"] as? String { s[k] = (a["on"] as? Bool) ?? false } }
    return s
}

// MARK: The apps

final class Star {
    var rows: [Row] = []
    var raw: [String: [String: Any]] = [:]      // each row as it stands in the file, with every field (the page shows it)
    var folders: [String] = []
    var tags: [String] = []                      // the page's chips, in their order
    var luaOn: [String: Bool] = [:]
    var hsUp = false

    func load() {
        let path = FileManager.default.fileExists(atPath: ROWS_FILE) ? ROWS_FILE
            : (Bundle.main.path(forResource: "rows", ofType: "json") ?? ROWS_FILE)
        if let d = FileManager.default.contents(atPath: path), let f = try? JSONDecoder().decode(RowsFile.self, from: d) {
            rows = f.rows; folders = f.folders ?? []; tags = f.tags ?? []
            let all = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["rows"] as? [[String: Any]] ?? []
            raw = Dictionary(all.compactMap { a in (a["key"] as? String).map { ($0, a) } }, uniquingKeysWith: { a, _ in a })
        }
        // HIS ORDER (star-order.json, the Lua star's file): the keys he placed first, the rest after, in the table's order
        if let o = readJSON(ORDER_FILE) as? [String: Any], let keys = o["order"] as? [String] {
            var rank: [String: Int] = [:]
            for (i, k) in keys.enumerated() where rank[k] == nil { rank[k] = i }
            let base = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.key, $0) })
            rows.sort { (rank[$0.key] ?? 10000 + base[$0.key]!) < (rank[$1.key] ?? 10000 + base[$1.key]!) }
        }
    }
    // v9 (31.10.2026): the menu never waits on Hammerspoon. The Lua rows' state is a cache, refreshed off the main
    // thread at launch and every 12 s (hs with its hard deadline), and written to LUA_CACHE so `--print-menu` reads the
    // same; refresh(), called by menuNeedsUpdate, only reads it. A Lua row never known shows off.
    static let LUA_CACHE = NSTemporaryDirectory() + "star-swift-lua-states.json"
    private var luaBusy = false
    func refresh() {
        hsUp = hsAlive()
        if !hsUp { luaOn = [:] }
    }
    func loadLuaCache() {
        if let c = readJSON(Star.LUA_CACHE) as? [String: Bool] { luaOn = c }
    }
    func refreshLuaInBackground() {
        guard !luaBusy else { return }
        guard hsAlive() else { luaOn = [:]; return }
        luaBusy = true
        DispatchQueue.global(qos: .utility).async {
            let s = hsStates()
            DispatchQueue.main.async {
                self.luaBusy = false
                if let s = s {
                    self.luaOn = s
                    if let d = try? JSONSerialization.data(withJSONObject: s) { try? d.write(to: URL(fileURLWithPath: Star.LUA_CACHE), options: .atomic) }
                }
            }
        }
    }
    func bundleID(_ r: Row) -> String? {
        guard let p = r.path else { return nil }
        return Bundle(url: URL(fileURLWithPath: p))?.bundleIdentifier
    }
    func running(_ r: Row) -> [NSRunningApplication] {
        guard let id = bundleID(r) else { return [] }
        // an open app is a child of launchd; a command-line call of it (`Tailscale status`, every few seconds) is not
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { a in
            var i = proc_bsdinfo(); let n = Int32(MemoryLayout<proc_bsdinfo>.size)
            return proc_pidinfo(a.processIdentifier, PROC_PIDTBSDINFO, 0, &i, n) != n || i.pbi_ppid == 1
        }
    }
    func isOn(_ r: Row) -> Bool {
        r.kind == "app" ? !running(r).isEmpty : (luaOn[r.key] ?? false)
    }
    func usable(_ r: Row) -> Bool {
        r.kind == "app" ? (r.path.map { FileManager.default.fileExists(atPath: $0) } ?? false) : hsUp
    }

    func start(_ r: Row) {
        guard let p = r.path else { return }
        let c = NSWorkspace.OpenConfiguration(); c.activates = !TEST
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: p), configuration: c) { _, err in
            if let err = err { NSLog("star: %@ did not open: %@", r.key, err.localizedDescription) }
        }
    }
    // v5 (19.10.2026). Marko: "When I select any of the apps, the user interface opens up. In the top of every user
    // interface, there will now be an on/off switch ... When I just switch the check mark, and that's how I activate
    // it. This is gone." A click on a Swift row opens the app, or, running, brings its window (the reopen); it never
    // quits it. OFF is the switch at the top of the app's own window. The tick only shows what runs.
    func open(_ r: Row) {
        picked(r)
        start(r)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.clock() }
    }

    // v26: the ID card's Stop, the one place that quits an app: the app's own quit (it may still ask to save), never a kill
    func quitApp(_ r: Row) {
        running(r).forEach { a in a.terminate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.clock() }
    }

    // a click on a Lua row: Hammerspoon starts it (v20: a click never stops anything)
    func openLua(_ r: Row, done: @escaping () -> Void) {
        picked(r)
        DispatchQueue.global().async {
            hs("STAR.command('\(r.key)','start')", timeout: 20)
            let s = hsStates()
            DispatchQueue.main.async { if let s = s { self.luaOn = s }; done() }
        }
    }
    // v8 (31.10.2026, Marko: "the same logic like in my stream deck ... select any of the applications to see ... their
    // user interface of running applications, it automatically jumps to the top"): RUNNING is ordered by the last pick
    // from the star, newest first. UserDefaults `pickedOrder`: the app paths (a Lua row: "lua:<key>"), newest first, as
    // Stream Deck Control keeps `pressedOrder`. Apps never picked come after, in the star's own order.
    static let PICKED = "pickedOrder"
    func pickID(_ r: Row) -> String { r.path ?? "lua:" + r.key }
    func picked(_ r: Row) {
        var o = UserDefaults.standard.stringArray(forKey: Star.PICKED) ?? []
        o.removeAll { $0 == pickID(r) }
        o.insert(pickID(r), at: 0)
        UserDefaults.standard.set(Array(o.prefix(60)), forKey: Star.PICKED)
    }
    // the time an app runs, the Lua star's ledger: { key: { days: { "YYYY-MM-DD": s }, starts, last_start, last_stop } }
    var lastLook = Date().timeIntervalSince1970
    var wasOn: [String: Bool] = [:]
    func clock() {
        var L = (readJSON(TIME_FILE) as? [String: Any]) ?? [:]
        let now = Date().timeIntervalSince1970
        var dt = now - lastLook; lastLook = now
        if dt < 0 || dt > 180 { dt = 0 }             // the Mac slept or the clock jumped
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: Date())
        for r in rows where r.kind == "app" {
            let on = isOn(r)
            var e = (L[r.key] as? [String: Any]) ?? [:]
            var days = (e["days"] as? [String: Any]) ?? [:]
            var starts = (e["starts"] as? Int) ?? 0
            if on { days[day] = ((days[day] as? Double) ?? Double((days[day] as? Int) ?? 0)) + dt }
            if on && !(wasOn[r.key] ?? false) { starts += 1; e["last_start"] = Int(now) }
            if !on && (wasOn[r.key] ?? false) { e["last_stop"] = Int(now) }
            wasOn[r.key] = on
            e["days"] = days; e["starts"] = starts
            L[r.key] = e
        }
        writeJSON(L, TIME_FILE)
    }
    func group(_ r: Row) -> String {
        if let g = (readJSON(GROUPS_FILE) as? [String: Any])?[r.key] as? String, !g.isEmpty { return g }
        return r.group ?? "Other"
    }
}

// MARK: The star in the menu bar

final class Controller: NSObject {
    let star = Star()
    // lazy: `--print-menu` builds the menu without a second star in the menu bar
    lazy var item: NSStatusItem = {
        // v10 (31.10.2026, Marko: "I have date and time. I have something to connect to my Wi-Fi and Bluetooth. Then
        // there is Star, and after Star I have sound source. This is the fixed positioning on my menu bar."): the star's
        // place is asserted at every launch, before the item exists, so a drag or a new app never moves it for good
        MenuBarOrder.placeStar()
        let it = NSStatusBar.system.statusItem(withLength: TEST ? 0 : NSStatusItem.variableLength)
        it.button?.imagePosition = .imageLeading
        it.button?.attributedTitle = HoverCard.rightPipe()
        it.autosaveName = MenuBarOrder.STAR_NAME
        return it
    }()
    lazy var page = PageServer(star: star)
    // v21: the right click, and the only thing in it
    lazy var quitMenu: NSMenu = {
        let m = NSMenu()
        m.addItem(withTitle: "Quit Star", action: #selector(quitStar), keyEquivalent: "").target = self
        return m
    }()

    func setup() {
        star.load()
        star.loadLuaCache(); star.refreshLuaInBackground()
        let lt = Timer(timeInterval: 12, repeats: true) { _ in self.star.refreshLuaInBackground() }
        RunLoop.main.add(lt, forMode: .common)
        item.button?.image = Controller.starImage()
        watchFiles()
        page.start()
        item.button?.target = self
        item.button?.action = #selector(pressed)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.star.clock() }
        // once a minute: how long each of its apps runs
        let t = Timer(timeInterval: 60, repeats: true) { _ in
            self.star.load(); self.star.clock()
        }
        RunLoop.main.add(t, forMode: .common)
        // asked from outside, without the mouse (a test, the launcher):
        //   open the page; show the menu bar order window
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("community.auroville.star.open"), object: nil, queue: .main) { _ in self.openPage() }
        dnc.addObserver(forName: .init("community.auroville.star.menubar"), object: nil, queue: .main) { _ in MenuBarWindow.show() }
        dnc.addObserver(forName: .init("community.auroville.star.tint"), object: nil, queue: .main) { n in
            self.item.button?.image = Controller.starImage(n.object as? String ?? "")
        }
    }

    @objc func pressed() {
        let e = NSApp.currentEvent
        if let b = item.button, e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true {
            quitMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 5), in: b)
        } else { openPage() }
    }
    @objc func quitStar() { NSApp.terminate(nil) }
    func openPage() { PageWindow.open(page.url) }

    // the David star: two equilateral triangles, one up one down (star.lua's drawing); at rest the kit's orange (v23)
    // THE SIGN (Marko, 13.10.2026): "the logo is David Star or Yogic Star Shiva Shakti Balance Sri Aurobindo Ananda
    // Marko Yoga". Two equal triangles, one pointing up and one down, interlaced: the six-pointed star, never a
    // five-pointed one.
    // v7 (30.10.2026, Marko: "Let it be red"): the star is red while a macro records and green while one plays, as the
    // Lua star was; Macro Recorder (Mantra) posts community.auroville.star.tint with "red", "green" or "" (back to orange)
    static func starImage(_ tint: String = "") -> NSImage { HoverCard.pipedIcon(rawStarImage(tint)) ?? rawStarImage(tint) }
    static func rawStarImage(_ tint: String = "") -> NSImage {
        let ink = tint == "red" ? NSColor(srgbRed: 1, green: 0.23, blue: 0.19, alpha: 1)
                : tint == "green" ? NSColor(srgbRed: 0x33/255.0, green: 0xD1/255.0, blue: 0x7A/255.0, alpha: 1)
                : Ink.orange
        let s: CGFloat = 18
        let img = NSImage(size: NSSize(width: s, height: s), flipped: false) { _ in
            let R = s / 2 - 1.5, cx = s / 2, cy = s / 2, c30: CGFloat = 0.8660254
            func tri(_ pts: [NSPoint]) {
                let p = NSBezierPath(); p.move(to: pts[0]); p.line(to: pts[1]); p.line(to: pts[2]); p.close()
                p.lineWidth = tint.isEmpty ? 1.05 : 1.6; p.lineJoinStyle = .round
                ink.setStroke(); p.stroke()
            }
            tri([NSPoint(x: cx, y: cy + R), NSPoint(x: cx - c30 * R, y: cy - R / 2), NSPoint(x: cx + c30 * R, y: cy - R / 2)])
            tri([NSPoint(x: cx, y: cy - R), NSPoint(x: cx + c30 * R, y: cy + R / 2), NSPoint(x: cx - c30 * R, y: cy + R / 2)])
            return true
        }
        img.isTemplate = false
        return img
    }

    // v15: read again by itself when star-rows.json / star-order.json / star-groups.json change
    func reloadStar() {
        star.load(); star.loadLuaCache(); star.refreshLuaInBackground(); page.forgetIcons()
    }
    private var confWatch: DispatchSourceFileSystemObject?
    private var reloadPending = false
    func watchFiles() {
        let fd = open(CONF, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .extend], queue: .main)
        src.setEventHandler { [weak self] in
            guard let self = self, !self.reloadPending else { return }
            self.reloadPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.reloadPending = false; self.reloadStar() }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        confWatch = src
    }

}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
// `--picked <key>`: a test pick, recorded as a click would record it, without opening anything
if let i = CommandLine.arguments.firstIndex(of: "--picked"), i + 1 < CommandLine.arguments.count {
    controller.star.load()
    if let r = controller.star.rows.first(where: { $0.key == CommandLine.arguments[i + 1] }) { controller.star.picked(r) }
}
if CommandLine.arguments.contains("--print-menubar") { MenuBarOrder.printBar(); exit(0) }
// `--menubar-shot <png>`: the MENU BAR ORDER window drawn off screen into a picture, never shown
if let i = CommandLine.arguments.firstIndex(of: "--menubar-shot"), i + 1 < CommandLine.arguments.count {
    let w = MenuBarWindow(); w.window.appearance = NSAppearance(named: .aqua); w.reload()
    // v11: `--menubar-shot <png> --min` draws it at its minimum width
    if CommandLine.arguments.contains("--min") { w.window.setContentSize(w.window.minSize) }
    let v = w.window.contentView!; v.layoutSubtreeIfNeeded(); w.table.layoutSubtreeIfNeeded()
    func ids(_ x: NSView) -> [String] { [x.accessibilityIdentifier()].filter { !$0.isEmpty } + x.subviews.flatMap(ids) }
    print("menubar-shot \(Int(v.bounds.width))x\(Int(v.bounds.height)) ids:", ids(v).joined(separator: " "))
    if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
    }
    exit(0)
}
controller.setup()
Login.applyAtStart()
Updater.checkAtStart()
app.run()
