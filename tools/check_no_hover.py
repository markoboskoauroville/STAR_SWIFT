#!/usr/bin/env python3
"""Hovering over the star shows nothing (ST20f, 26.12.2026, Marko: "I don't want pop-up"). Exit 0 = yes.
1. the sources: no tooltip on the star's item, no hover card attached, nothing that follows the pointer;
2. the built Star runs 4 s with --hovercard-shot (the old way to show the card without a mouse), STAR_TEST=1 and a config
   of its own: it puts no window on the screen above the menu bar's own layer."""
import glob, os, re, shutil, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "build/Star (Mantra).app/Contents/MacOS/Star")
bad = []
# HoverCard.swift is the shared kit file, copied unchanged for its grey pipes; what counts is that nobody attaches its card
for f in sorted(glob.glob(os.path.join(ROOT, "app/*.swift"))):
    if f.endswith("HoverCard.swift"): continue
    for n, line in enumerate(open(f), 1):
        code = re.sub(r"(^|\s)//.*", "", line)
        for g in (r"HoverCard\.attach", r"\bitem\.(button\?\.)?toolTip", r"\bit\.(button\?\.)?toolTip", r"NSTrackingArea", r"mouseEntered", r"NSPopover", r"NSEvent\.mouseLocation"):
            if re.search(g, code): bad.append("%s:%d %s" % (os.path.basename(f), n, g.replace("\\", "")))

if not bad and "--source" not in sys.argv:
    LIST = ("import CoreGraphics\nlet l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]\n"
            "for w in l where (w[kCGWindowOwnerPID as String] as? Int) == Int(CommandLine.arguments[1]) { print(w[kCGWindowLayer as String] as? Int ?? -1) }")
    home = tempfile.mkdtemp(prefix="star-no-hover-"); os.makedirs(home + "/.config")
    shutil.copy(ROOT + "/rows.json", home + "/.config/star-rows.json")
    open(home + "/l.swift", "w").write(LIST)
    star = None
    try:
        subprocess.run(["swiftc", "-o", home + "/l", home + "/l.swift"], check=True)
        star = subprocess.Popen([BIN, "--hovercard-shot"], env=dict(os.environ, CFFIXED_USER_HOME=home, STAR_TEST="1"),
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(4)
        if star.poll() is not None: bad.append("the built Star ended by itself")
        layers = subprocess.run([home + "/l", str(star.pid)], capture_output=True, text=True).stdout.split()
        over = [l for l in layers if int(l) > 25]      # 25 = the menu bar items; the card stands above them
        if over: bad.append("a window above the menu bar, layers " + repr(over))
        print("live: windows of the built Star, by layer:", layers)
    finally:
        if star and star.poll() is None: star.terminate(); star.wait(10)
        shutil.rmtree(home, ignore_errors=True)
print("RED: " + "; ".join(bad) if bad else "GREEN: hovering over the star shows nothing")
sys.exit(1 if bad else 0)
