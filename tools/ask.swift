// tools/ask.swift: tells the running Star (Mantra) to open | close, without the mouse.
//   swift tools/ask.swift open
import Foundation
let a = CommandLine.arguments
guard a.count > 1 else { print("open | close"); exit(1) }
DistributedNotificationCenter.default().postNotificationName(.init("community.auroville.star." + a[1]),
    object: a.count > 2 ? a[2] : nil, userInfo: nil, deliverImmediately: true)
