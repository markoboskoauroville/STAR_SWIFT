// Page.swift (v21, 26.12.2026, Marko: "update my start menu to show all the apps in the web view in mini web page as we
// have with other apps ... It is just a display of app I am starting."): the star's one page, on 127.0.0.1 only.
// Rule: MANTRA_MANIFEST modules/mini-web-pages.md. web/index.html, the shared panel module (ui/panels.js, ui/panels.css)
// and the COPPER kit (ui/mantra.css) are copied unchanged into the app by build.sh.
//
//   GET  /                    the page
//   GET  /api/apps            {version, folders, tags, apps: [the row of star-rows.json as it stands + folder, on, usable]}
//   GET  /icon/<key>          the app's own icon, 128 px
//   POST /api/open {key}      starts the app or brings its window
//   POST /api/quit {key}      quits that one app, its own quit; only the ID card's Stop asks for it (v26)
//   POST /api/update          looks for a newer star now
//   GET|POST /api/layout      where the panels stand (~/.config/star-page-layout.json)
import AppKit
import Network
import WebKit

final class PageServer {
    static let LAYOUT = CONF + "/star-page-layout.json"
    let star: Star
    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private var icons: [String: Data] = [:]          // main thread only
    var url: URL { URL(string: "http://127.0.0.1:\(port)/")! }
    init(star: Star) { self.star = star }

    func start(tries: Int = 5) {
        port = Ports.claim("star", 8969)
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        guard let l = try? NWListener(using: params) else { NSLog("star: the page could not listen on %d", Int(port)); return }
        l.stateUpdateHandler = { [weak self] st in
            guard case .failed(let e) = st else { return }
            NSLog("star: the page's port failed: %@", String(describing: e))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if tries > 0 { self?.start(tries: tries - 1) } }
        }
        l.newConnectionHandler = { [weak self] c in c.start(queue: .global(qos: .userInitiated)); self?.receive(c, Data()) }
        l.start(queue: .global(qos: .userInitiated))
        listener = l
    }

    private func receive(_ c: NWConnection, _ acc: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [weak self] data, _, done, err in
            guard let self = self else { c.cancel(); return }
            let buf = acc + (data ?? Data())
            if buf.count > 1 << 18 { self.send(c, 413); return }
            guard let end = buf.range(of: Data("\r\n\r\n".utf8)) else {
                if done || err != nil { c.cancel() } else { self.receive(c, buf) }
                return
            }
            let lines = String(decoding: buf[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
            var head: [String: String] = [:]
            for l in lines.dropFirst() { if let i = l.firstIndex(of: ":") { head[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) } }
            let length = Int(head["content-length"] ?? "0") ?? -1
            guard length >= 0, length <= 1 << 18 else { self.send(c, 413); return }
            if buf.count - end.upperBound < length {
                if done || err != nil { c.cancel() } else { self.receive(c, buf) }
                return
            }
            let first = lines[0].split(separator: " ")
            guard first.count >= 2 else { self.send(c, 400); return }
            // only this page may talk to the star: its own address, and no call from a page of another site
            let own = ["127.0.0.1:\(self.port)", "localhost:\(self.port)"]
            guard own.contains(head["host"] ?? ""), head["origin"].map({ o in own.contains { "http://" + $0 == o } }) ?? true
            else { self.send(c, 403); return }
            let body = Data(buf[end.upperBound...].prefix(length))
            let path = String(first[1].split(separator: "?")[0]).removingPercentEncoding ?? "/"
            DispatchQueue.main.async { self.route(c, String(first[0]), path, body) }
        }
    }

    private func route(_ c: NWConnection, _ method: String, _ path: String, _ body: Data) {
        let ask = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        switch (method, path) {
        case ("GET", "/"): file(c, "index.html", "text/html; charset=utf-8")
        case ("GET", "/ui/panels.js"): file(c, "ui/panels.js", "text/javascript; charset=utf-8")
        case ("GET", "/ui/panels.css"), ("GET", "/ui/mantra.css"): file(c, String(path.dropFirst()), "text/css; charset=utf-8")
        case ("GET", "/health"): json(c, ["ok": true, "app": APP_NAME, "version": VERSION])
        case ("GET", "/api/apps"): json(c, apps())
        case ("GET", _) where path.hasPrefix("/icon/"):
            guard let r = star.rows.first(where: { $0.key == path.dropFirst(6) }), let d = icon(r) else { send(c, 404); return }
            send(c, 200, d, "image/png", cache: true)
        case ("GET", "/api/layout"): json(c, readJSON(PageServer.LAYOUT) ?? [:])
        case ("POST", "/api/layout"):
            guard let ask = ask else { send(c, 400); return }
            // the panels and the tag chips each send their own keys into one file; {} (Reset layout) empties it
            let old = readJSON(PageServer.LAYOUT) as? [String: Any] ?? [:]
            writeJSON(ask.isEmpty ? [:] : old.merging(ask) { $1 }, PageServer.LAYOUT); json(c, ["ok": true])
        case ("POST", "/api/open"):
            guard let r = star.rows.first(where: { $0.key == ask?["key"] as? String }) else { send(c, 404); return }
            guard star.usable(r) else { send(c, 409); return }
            if r.kind == "app" { star.open(r) } else { star.openLua(r) {} }
            json(c, ["ok": true])
        case ("POST", "/api/quit"):
            guard let r = star.rows.first(where: { $0.key == ask?["key"] as? String }) else { send(c, 404); return }
            guard r.kind == "app", star.isOn(r) else { send(c, 409); return }
            star.quitApp(r); json(c, ["ok": true])
        case ("POST", "/api/update"):
            json(c, ["ok": true])
            NSApp.activate(ignoringOtherApps: true)
            Updater.checkAtStart(delay: 0, manual: true)
        default: send(c, 404)
        }
    }

    // each row as it stands in the rows file (a new field, such as tags, reaches the page by itself) and what is true now
    private func apps() -> [String: Any] {
        star.refresh()
        let list: [[String: Any]] = star.rows.map { r in
            var a = star.raw[r.key] ?? [:]
            a["key"] = r.key; a["name"] = r.name
            a["folder"] = star.group(r); a["on"] = star.isOn(r); a["usable"] = star.usable(r)
            return a
        }
        return ["version": VERSION, "folders": star.folders, "tags": star.tags, "apps": list]
    }

    private func icon(_ r: Row) -> Data? {
        guard let p = r.path, FileManager.default.fileExists(atPath: p) else { return nil }
        if let d = icons[r.key] { return d }
        let n = 128
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let g = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g
        NSWorkspace.shared.icon(forFile: p).draw(in: NSRect(x: 0, y: 0, width: n, height: n))
        NSGraphicsContext.restoreGraphicsState()
        icons[r.key] = rep.representation(using: .png, properties: [:])
        return icons[r.key]
    }
    func forgetIcons() { icons = [:] }

    private func file(_ c: NWConnection, _ name: String, _ type: String) {
        guard let d = FileManager.default.contents(atPath: Bundle.main.resourcePath! + "/web/" + name) else { send(c, 404); return }
        send(c, 200, d, type)
    }
    private func json(_ c: NWConnection, _ o: Any) {
        // sorted: without it the fields come in a new order at every call and the page took each poll for a new list (v21)
        send(c, 200, (try? JSONSerialization.data(withJSONObject: o, options: .sortedKeys)) ?? Data("{}".utf8), "application/json")
    }
    private func send(_ c: NWConnection, _ code: Int, _ body: Data = Data(), _ type: String = "text/plain", cache: Bool = false) {
        let h = "HTTP/1.1 \(code) \(code == 200 ? "OK" : "No")\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n"
            + "Cache-Control: \(cache ? "max-age=3600" : "no-store")\r\nX-Frame-Options: DENY\r\nConnection: close\r\n\r\n"
        c.send(content: Data(h.utf8) + body, completion: .contentProcessed { _ in c.cancel() })
    }
}

// The page's own window, only when Mantra Browser is not on this Mac (the way of Coordinator (Mantra) BoardWindow.swift)
final class PageWindow: NSObject, WKNavigationDelegate {
    static let shared = PageWindow()
    private var win: NSWindow?, web: WKWebView?

    static func open(_ url: URL) {
        var q = URLComponents(string: "mantrabrowser://open")!
        let safe = CharacterSet.alphanumerics.union(.init(charactersIn: "-._~"))
        q.percentEncodedQuery = "address=" + url.absoluteString.addingPercentEncoding(withAllowedCharacters: safe)! + "&title=Star"
        guard let call = q.url, NSWorkspace.shared.urlForApplication(toOpen: call) != nil else { shared.show(url); return }
        NSWorkspace.shared.open(call, configuration: NSWorkspace.OpenConfiguration()) { _, err in
            if err != nil { DispatchQueue.main.async { shared.show(url) } }
        }
    }
    private func show(_ url: URL) {
        if win == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            w.title = "Star"; w.isReleasedWhenClosed = false; w.minSize = NSSize(width: 380, height: 360)
            w.backgroundColor = NSColor(srgbRed: 0x17 / 255, green: 0x14 / 255, blue: 0x11 / 255, alpha: 1)
            w.center(); w.setFrameAutosaveName("StarPage")
            let v = WKWebView(frame: w.contentView!.bounds)
            v.autoresizingMask = [.width, .height]; v.navigationDelegate = self; v.setValue(false, forKey: "drawsBackground")
            w.contentView?.addSubview(v)
            win = w; web = v
        }
        NSApp.activate(ignoringOtherApps: true)
        win?.makeKeyAndOrderFront(nil)
        web?.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
    }
}
