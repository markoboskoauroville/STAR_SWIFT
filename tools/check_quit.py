#!/usr/bin/env python3
"""The last menu row is 'Quit Star' and it stops only the Star (SQ1, 23.12.2026). Reads only; exit 0 = yes.
The Mac never compiles, so: the row's action is read from the source, its title from the installed app's --print-menu.
`--source` checks the source alone."""
import os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = "/Applications/Star (Mantra).app/Contents/MacOS/Star"
src = open(os.path.join(ROOT, "app/main.swift")).read()

bad = []
rows = re.findall(r"^\s*add\(m, (.*)$", src, re.M)
last = rows[-1].strip() if rows else ""
if last != '"Quit Star") { NSApp.terminate(nil) }':
    bad.append("source: the last row is " + last)
if "quitEverything" in src or "quitAll" in src:
    bad.append("source: the quit-everything code is still there")
if "--source" not in sys.argv:
    out = subprocess.run([BIN, "--print-menu"], capture_output=True, text=True, timeout=30).stdout.strip().splitlines()
    if not out or out[-1].strip() != "Quit Star":
        bad.append("installed app: the last row is " + repr(out[-1] if out else ""))
print("RED: " + "; ".join(bad) if bad else "GREEN: the last row is 'Quit Star' and it quits the Star alone")
sys.exit(1 if bad else 0)
