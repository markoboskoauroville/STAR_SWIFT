// name_icon.swift: the icons of all Marko's apps since 12.12.2026 (Marko: "It should not be the bold text, and it should
// write actually the name of the app ... non-bold font, and the complete name is written in as large as possible format.
// But everything must be there in two lines. You can break the word in two lines, but write without abbreviation, full name.")
//   swift name_icon.swift icons.json <outdir> [key]
// -> <outdir>/<key>/icon_1024.png, AppIcon.icns, and <outdir>/sheet_names.png. The tile keeps its category colour and its
// symbol, faint, behind the name. The name = the app's file name without "(Mantra)" (icons.json "names" overrides it).
import AppKit
let a = CommandLine.arguments
let table = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: a[1]))) as! [String: Any]
let out = a[2], only = a.count > 3 ? a[3] : nil
let cats = table["categories"] as! [String: [String: Any]]
var colourOf: [String: String] = [:]
for (_, c) in cats { for k in c["apps"] as! [String] { colourOf[k] = c["colour"] as? String } }
let names = table["names"] as? [String: String] ?? [:]
let rows = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: NSString(string: "~/.config/star-rows.json").expandingTildeInPath))) as! [String: Any]
var appOf: [String: String] = [:]
for r in rows["rows"] as! [[String: Any]] { if let k = r["key"] as? String, let p = r["app"] as? String { appOf[k] = p } }
func hex(_ h: String) -> NSColor {
    let v = Int(h.dropFirst(), radix: 16)!
    return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
func nameOf(_ key: String) -> String {
    if let n = names[key] { return n }
    var n = ((appOf[key] ?? key) as NSString).lastPathComponent
    if n.hasSuffix(".app") { n = String(n.dropLast(4)) }
    // Marko, 12.12.2026: "remove mantra from the name of the app on the icon. Only the name without mantra."
    n = n.replacingOccurrences(of: "(Mantra)", with: "")
    if n.hasPrefix("Mantra ") { n = String(n.dropFirst(7)) }
    return n.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
}
func font(_ size: CGFloat) -> NSFont { NSFont.systemFont(ofSize: size, weight: .regular) }
/// the two lines: the split (at a space when that costs under 12 % of the size, else inside a word) with the narrowest wider line
func split(_ n: String) -> (String, String) {
    let ch = Array(n); if ch.count < 2 { return (n, "") }
    func w(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: font(100)]).width }
    var best: (CGFloat, String, String) = (.infinity, n, ""), bestSpace: (CGFloat, String, String) = (.infinity, n, "")
    for i in 1..<ch.count {
        let l = String(ch[..<i]).trimmingCharacters(in: .whitespaces), r = String(ch[i...]).trimmingCharacters(in: .whitespaces)
        if l.isEmpty || r.isEmpty { continue }
        let m = max(w(l), w(r))
        if m < best.0 { best = (m, l, r) }
        if (ch[i] == " " || ch[i - 1] == " " || ch[i - 1] == "-") && m < bestSpace.0 { bestSpace = (m, l, r) }
    }
    let c = bestSpace.0 <= best.0 * 1.12 ? bestSpace : best
    return (c.1, c.2)
}
func draw(_ px: Int, name: String, symbol: String, color: NSColor) -> NSBitmapImageRep {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.imageInterpolation = .high
    let m = s * 100 / 1024, box = NSRect(x: m, y: m, width: s - 2 * m, height: s - 2 * m)
    let tile = NSBezierPath(roundedRect: box, xRadius: s * 185 / 1024, yRadius: s * 185 / 1024)
    NSGradient(starting: color.blended(withFraction: 0.14, of: .white)!, ending: color.blended(withFraction: 0.45, of: .black)!)!.draw(in: tile, angle: -90)
    tile.addClip()
    func centred(_ img: NSImage, _ frac: CGFloat, _ alpha: CGFloat) {
        let k = min(box.width * frac / img.size.width, box.height * frac / img.size.height)
        let w = img.size.width * k, h = img.size.height * k
        img.draw(in: NSRect(x: (s - w) / 2, y: (s - h) / 2, width: w, height: h), from: .zero, operation: .sourceOver, fraction: alpha)
    }
    if symbol.hasPrefix("app:") {
        centred(NSWorkspace.shared.icon(forFile: String(symbol.dropFirst(4))), 0.95, 0.22)
    } else if symbol.hasPrefix("sf:") {
        let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.62, weight: .regular)
        if let img = NSImage(systemSymbolName: String(symbol.dropFirst(3)), accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            centred(NSImage(size: img.size, flipped: false) { r in img.draw(in: r); NSColor.white.set(); r.fill(using: .sourceAtop); return true }, 0.92, 0.16)
        }
    }
    let (l1, l2) = split(name)
    func attrs(_ f: CGFloat) -> [NSAttributedString.Key: Any] { [.font: font(f), .foregroundColor: NSColor.white] }
    var fs: CGFloat = 100
    let wmax = max((l1 as NSString).size(withAttributes: attrs(fs)).width, (l2 as NSString).size(withAttributes: attrs(fs)).width)
    fs *= box.width * 0.90 / wmax
    fs = min(fs, box.height * (l2.isEmpty ? 0.62 : 0.40))
    let f = font(fs), lineH = f.ascender - f.descender, gap = lineH * 0.04
    let lines = l2.isEmpty ? [l1] : [l2, l1]
    let total = CGFloat(lines.count) * lineH + CGFloat(lines.count - 1) * gap
    var y = (s - total) / 2
    for str in lines {
        let w = (str as NSString).size(withAttributes: attrs(fs)).width
        (str as NSString).draw(at: NSPoint(x: (s - w) / 2, y: y), withAttributes: attrs(fs))
        y += lineH + gap
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}
func png(_ r: NSBitmapImageRep) -> Data { r.representation(using: .png, properties: [:])! }
var made: [(String, NSBitmapImageRep)] = []
for e in table["icons"] as! [[String]] {
    let key = e[0]; if let o = only, o != key { continue }
    let col = hex(colourOf[key] ?? "#3A4150"), nm = nameOf(key)
    let dir = "\(out)/\(key)", set = "\(dir)/AppIcon.iconset"
    try? FileManager.default.removeItem(atPath: set)
    try! FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
    for (n, p) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                   ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
        try! png(draw(p, name: nm, symbol: e[3], color: col)).write(to: URL(fileURLWithPath: "\(set)/icon_\(n).png"))
    }
    let big = draw(1024, name: nm, symbol: e[3], color: col)
    try! png(big).write(to: URL(fileURLWithPath: "\(dir)/icon_1024.png"))
    let p = Process(); p.launchPath = "/usr/bin/iconutil"; p.arguments = ["-c", "icns", set, "-o", "\(dir)/AppIcon.icns"]; p.launch(); p.waitUntilExit()
    try? FileManager.default.removeItem(atPath: set)
    made.append((key, draw(160, name: nm, symbol: e[3], color: col)))
}
// the sheet: every icon at 160 px, ten in a row
let cols = 10, rowsN = (made.count + cols - 1) / cols
let sheet = NSImage(size: NSSize(width: cols * 170, height: rowsN * 170))
sheet.lockFocus(); NSColor(white: 0.12, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: cols * 170, height: rowsN * 170).fill()
for (i, m) in made.enumerated() { m.1.draw(in: NSRect(x: (i % cols) * 170 + 5, y: (rowsN - 1 - i / cols) * 170 + 5, width: 160, height: 160)) }
sheet.unlockFocus()
if only == nil, let t = sheet.tiffRepresentation, let r = NSBitmapImageRep(data: t) { try! png(r).write(to: URL(fileURLWithPath: "\(out)/sheet_names.png")) }
print("made", made.count)
