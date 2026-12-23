// Login.swift: Star starts with the Mac, and sees to that itself (ST1, 23.12.2026).
//
// Until v17 nothing in the app registered it: the LaunchAgent was copied by hand, and on 5.12.2026 it was found later
// in ~/Library/LaunchAgents.disabled and switched off, so after a logout Star and its companions stayed away.
// The label stays com.mantra.star (launchd/com.mantra.star.plist, Clean Start and Swift Matrix know it).
//
// At every start: a missing agent file is written and loaded. A switch-off with `launchctl disable` (Swift Matrix,
// Clean Start) is respected; only the first start of v18 lifts the one found on 23.12.2026.
import Foundation

enum Login {
    static let LABEL = "com.mantra.star"
    static let REPAIRED = "loginRepaired18"
    static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(LABEL).plist")
    }

    static func applyAtStart() {
        let app = Bundle.main.bundlePath
        guard app.hasPrefix("/Applications/") else { return }      // a build or a test copy never registers itself
        DispatchQueue.global(qos: .utility).async { register(app) }
    }

    static func register(_ app: String) {
        let domain = "gui/\(getuid())"
        if !FileManager.default.fileExists(atPath: plist.path) {
            let d: [String: Any] = ["Label": LABEL, "ProgramArguments": ["/usr/bin/open", "-g", "-a", app],
                                    "RunAtLoad": true, "KeepAlive": false, "ProcessType": "Interactive"]
            do {
                try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
                try PropertyListSerialization.data(fromPropertyList: d, format: .xml, options: 0).write(to: plist, options: .atomic)
            } catch { NSLog("[Login] could not write %@: %@", plist.path, String(describing: error)); return }
        }
        if !UserDefaults.standard.bool(forKey: REPAIRED) && launchctl(["enable", "\(domain)/\(LABEL)"]) == 0 {
            UserDefaults.standard.set(true, forKey: REPAIRED)
        }
        if launchctl(["print", "\(domain)/\(LABEL)"]) != 0 {
            let s = launchctl(["bootstrap", domain, plist.path])
            NSLog("[Login] bootstrap %@ -> %d", LABEL, s)
        }
    }

    static func launchctl(_ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
