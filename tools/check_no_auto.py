#!/usr/bin/env python3
"""The Star starts nothing and closes nothing by itself (ST20a, 26.12.2026). Exit 0 = yes.
1. the sources: none of the removed paths is left, and the only app the code can end is the Star itself;
2. the built Star (build/) runs 20 s on a copy of the config (CFFIXED_USER_HOME, his own files are not touched) that
   asks for everything v19 did by itself: Star Monitor is remembered as open and ALWAYS and is not running; Swift Matrix,
   started here, lives with an application that is not running. By the pid list: the first stays away, the second stays.
What the test (or a red Star) started is quit at the end; an app that ran before is never touched.
`--source` checks the source alone."""
import glob, json, os, plistlib, re, shutil, signal, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "build/Star (Mantra).app/Contents/MacOS/Star")
AWAY = ("monitor", "/Applications/Star Monitor (Mantra).app")      # must not be started
STAYS = ("matrix", "/Applications/Swift Matrix (Mantra).app")      # must not be quit
SECONDS = 20
bad = []

# 1. the sources (comments left out: they tell the history)
GONE = ["restore(", "wanted(", "pending.", "remember(", "RUNNING_FILE", "AUTOSTART_FILE", "startSilently", "ompanion",
        "xclusive", "allOff", "All off", "--login", "forceTerminate", "didLaunchApplicationNotification",
        "didTerminateApplicationNotification", "star.toggle", "toggleKey", "'stop'", "func stop(", ".with "]
quits = 0
for f in sorted(glob.glob(os.path.join(ROOT, "app/*.swift"))):
    for n, line in enumerate(open(f), 1):
        code = re.sub(r"(^|\s)//.*", "", line)
        where = "%s:%d" % (os.path.basename(f), n)
        bad += ["%s still has %s" % (where, g) for g in GONE if g in code]
        # terminate() is allowed on the Star itself (NSApp), on its own helper process p (hs, gh) and, since v26, once in
        # Star.quitApp (a), which only the ID card's Stop reaches (tools/check_quit.py)
        for who in re.findall(r"([\w$?!)\]]+)\.terminate\(", code):
            if who == "a" and where.startswith("main.swift"): quits += 1
            elif who not in ("NSApp", "p"): bad.append("%s ends something: %s" % (where, line.strip()))
if quits > 1: bad.append("%d places quit an app, only the card's may" % quits)
rows = json.load(open(os.path.join(ROOT, "rows.json")))
if rows.get("exclusive"): bad.append("rows.json: exclusive")
bad += ["rows.json: %s has with" % r["key"] for r in rows["rows"] if r.get("with")]

# 2. the built Star, live
def apps():
    """pid -> .app path of every open application of /Applications (started by launchd)"""
    out = subprocess.run(["ps", "-axo", "pid=,ppid=,comm="], capture_output=True, text=True).stdout
    found = {}
    for l in out.splitlines():
        pid, ppid, comm = l.strip().split(None, 2)
        if ppid != "1": continue       # a command-line call (`Tailscale status`, every few seconds) is not an open app
        m = re.match(r"(/Applications/(?:[^/]+/)?[^/]+\.app)/Contents/MacOS/[^/]+$", comm)
        if m: found[int(pid)] = m.group(1)
    return found
def pids(path): return {p for p, a in apps().items() if a == path}
def quit_pids(ps):
    for p in ps:
        try: os.kill(p, signal.SIGTERM)
        except ProcessLookupError: pass

def live():
    if not os.path.exists(BIN): bad.append("no built Star: NO_INSTALL=1 ./build.sh"); return
    for _, p in (AWAY, STAYS):
        if not os.path.exists(p): bad.append("not installed: " + p); return
        if pids(p): bad.append("cannot test, he has it open: " + p); return
    v = plistlib.load(open(os.path.join(ROOT, "build/Star (Mantra).app/Contents/Info.plist"), "rb"))["CFBundleVersion"]
    home = tempfile.mkdtemp(prefix="star-no-auto-")
    conf = os.path.join(home, ".config"); os.makedirs(conf)
    def put(name, obj): json.dump(obj, open(os.path.join(conf, name), "w"))
    put("star-running.json", [AWAY[0]])
    put("star-autostart.json", {"always": [AWAY[0]], "never": []})
    put("star-rows.json", {"folders": [], "exclusive": [], "rows": [
        {"key": AWAY[0], "name": "Star Monitor", "kind": "app", "app": AWAY[1]},
        {"key": STAYS[0], "name": "Swift Matrix", "kind": "app", "app": STAYS[1], "with": "test.host.that.never.runs"}]})
    star, mine = None, set()
    try:
        subprocess.run(["open", "-g", "-j", "-a", STAYS[1]], check=True)
        for _ in range(40):
            mine = pids(STAYS[1])
            if mine: break
            time.sleep(0.25)
        if not mine: bad.append("Swift Matrix did not start for the test"); return
        time.sleep(2)
        before = apps()
        star = subprocess.Popen([BIN], env=dict(os.environ, CFFIXED_USER_HOME=home, STAR_TEST="1"),
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(SECONDS)
        if star.poll() is not None: bad.append("the built Star ended by itself, exit %s" % star.returncode)
        # the proof that it read the copy: only then does "nothing happened" mean anything
        if not os.path.exists(os.path.join(conf, "star-time.json")): bad.append("the built Star did not use the copied config")
        after = apps()
        bad.extend("v%s started %s (pid %d)" % (v, a, p) for p, a in after.items() if p not in before)
        bad.extend("v%s run: gone %s (pid %d)" % (v, a, p) for p, a in before.items() if p not in after)
        print("live: v%s ran %d s, %d apps before, %d after" % (v, SECONDS, len(before), len(after)))
    finally:
        if star and star.poll() is None:
            star.terminate()
            try: star.wait(10)
            except subprocess.TimeoutExpired: star.kill()
        quit_pids(pids(AWAY[1]) | (pids(STAYS[1]) & mine))     # neither ran before the test
        shutil.rmtree(home, ignore_errors=True)

if "--source" not in sys.argv: live()
print("RED: " + "; ".join(bad) if bad else "GREEN: the Star starts nothing and closes nothing by itself")
sys.exit(1 if bad else 0)
