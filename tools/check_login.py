#!/usr/bin/env python3
"""Is Star registered to start at login? (ST1, 23.12.2026). Reads only; exit 0 = yes."""
import os, plistlib, subprocess, sys

LABEL, APP = "com.mantra.star", "/Applications/Star (Mantra).app"
domain = f"gui/{os.getuid()}"
path = os.path.expanduser(f"~/Library/LaunchAgents/{LABEL}.plist")
def sh(*a): return subprocess.run(a, capture_output=True, text=True)

bad = []
if not os.path.exists(path):
    bad.append(f"no {path}")
else:
    with open(path, "rb") as f: p = plistlib.load(f)
    if not p.get("RunAtLoad"): bad.append("RunAtLoad is off")
    if APP not in p.get("ProgramArguments", []): bad.append("does not open " + APP)
if f'"{LABEL}" => disabled' in sh("launchctl", "print-disabled", domain).stdout: bad.append("switched off (launchctl disable)")
if sh("launchctl", "print", f"{domain}/{LABEL}").returncode: bad.append("not loaded in launchd")
print("RED: " + "; ".join(bad) if bad else "GREEN: registered, on, loaded")
sys.exit(1 if bad else 0)
