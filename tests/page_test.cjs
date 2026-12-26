// The star's page (v21) in Chrome off-screen, on the built star of build/ with a config of its own (CFFIXED_USER_HOME: his
// files, his layout and the installed star are not touched). Starts and stops everything itself; about half a minute.
//   NO_INSTALL=1 ./build.sh && node tests/page_test.cjs
// It runs beside Marko and waits for nobody (v22): STAR_TEST=1 gives the test star no width in the menu bar and opens an app
// without bringing it to the front. The one app it starts has no window at all; the test quits it at the end.
const { chromium } = require('/Users/markobosko/Developer/arkod_web/node_modules/playwright');
const { spawn, execFileSync } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const ROOT = path.dirname(__dirname), BIN = path.join(ROOT, 'build/Star (Mantra).app/Contents/MacOS/Star');
const SMALL = ['keyboardlight'];
const sleep = ms => new Promise(r => setTimeout(r, ms));
const sh = (c, ...a) => { try { return execFileSync(c, a, { encoding: 'utf8' }); } catch (e) { return ''; } };
const until = async (f, ms) => { const t = Date.now(); for (;;) { const v = await f(); if (v || Date.now() - t > ms) return v; await sleep(200); } };
const front = () => (sh('/usr/bin/lsappinfo', 'info', '-only', 'bundlepath', sh('/usr/bin/lsappinfo', 'front').trim()).match(/="(.*)"/) || [])[1];
// the open applications: pid -> .app (children of launchd, as tools/check_no_auto.py counts them)
const apps = () => new Map(sh('/bin/ps', '-axo', 'pid=,ppid=,comm=').split('\n').map(l => l.match(/^\s*(\d+)\s+1\s+(\/Applications\/.*?\.app)\/Contents\/MacOS\/[^/]+$/)).filter(Boolean).map(m => [+m[1], m[2]]));
const pids = a => [...apps()].filter(([, p]) => p === a).map(([i]) => i);
let bad = 0;
const want = (k, got, exp) => { const ok = JSON.stringify(got) === JSON.stringify(exp); console.log((ok ? 'ok    ' : 'FAIL  ') + k + (ok ? '' : '  got ' + JSON.stringify(got) + ' want ' + JSON.stringify(exp))); if (!ok) bad++; };

(async () => {
  const file = JSON.parse(fs.readFileSync(path.join(ROOT, 'rows.json'))), rows = file.rows;
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'star-page-')), conf = path.join(home, '.config');
  fs.mkdirSync(conf); fs.copyFileSync(path.join(ROOT, 'rows.json'), path.join(conf, 'star-rows.json'));
  let star, b, mine = [];
  try {
    star = spawn(BIN, [], { env: { ...process.env, CFFIXED_USER_HOME: home, STAR_TEST: '1' }, stdio: 'ignore' });
    const url = await until(() => { try { return JSON.parse(fs.readFileSync(path.join(conf, 'mantra-ports.json'))).star.url; } catch (e) { return null; } }, 10000);
    if (!url) { want('the built star serves a page', false, true); return; }
    const post = (p, body, h) => fetch(url + p, { method: 'POST', headers: { 'Content-Type': 'application/json', ...h }, body: JSON.stringify(body || {}) }).then(r => r.status);
    await until(() => fetch(url + '/health').then(r => r.ok, () => false), 5000);
    b = await chromium.launch({ channel: 'chrome' });
    const open = async size => { const p = await (await b.newContext({ viewport: size || { width: 1300, height: 900 } })).newPage(); p.on('pageerror', e => want('page error', e.message, '')); await p.goto(url); await p.waitForSelector('[data-key]'); await p.evaluate(() => window.P.ready); return p; };
    const p = await open();

    // every row, in its folder, with its picture
    const shown = await p.evaluate(() => Object.fromEntries([...document.querySelectorAll('[data-key]')].map(e => [e.dataset.key, e.closest('[data-panel]').dataset.title])));
    want('every row is on the page (' + rows.length + '), in its folder', rows.filter(r => shown[r.key] !== (r.group || 'Other')).map(r => r.key), []);
    want('and nothing else', Object.keys(shown).length, rows.length);
    want('every installed app has its icon', await p.evaluate(async () => { const i = [...document.querySelectorAll('[data-key] img')]; await Promise.all(i.map(x => { x.loading = 'eager'; return x.decode().catch(() => {}); })); return i.filter(x => !x.naturalWidth).map(x => x.closest('[data-key]').dataset.key); }), []);
    want('no app hangs over the side', await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    const V = (fs.readFileSync(path.join(ROOT, 'app/main.swift'), 'utf8').match(/^let VERSION = (\d+)/m) || [])[1];
    want('the version at the top', (await p.textContent('#version')).trim(), 'v' + V);
    want('one search field', await p.locator('input').count(), 1);

    // search, also inside a folded panel; the X; nothing found
    const visible = () => p.evaluate(() => [...document.querySelectorAll('[data-key]')].filter(e => e.offsetHeight).map(e => e.dataset.key));
    const g = rows.find(r => r.key === 'taskviewer').group, panel = p.locator(`[data-panel][data-title="${g}"]`);
    await panel.locator('.pn-fold').click();
    want('a folded panel hides its apps', (await visible()).includes('taskviewer'), false);
    await p.fill('#search', 'task view'); want('search finds one in the folded panel', (await visible()).includes('taskviewer'), true);
    want('and leaves the others out', (await visible()).length < 5, true);
    await p.fill('#search', 'qqxzz'); want('nothing found', [await visible(), await p.textContent('.pn-none')], [[], 'nothing found']);
    await p.hover('#search'); const f = await p.locator('#search').boundingBox(); await p.mouse.click(f.x + f.width - 13, f.y + f.height / 2);
    want('the X empties it', [await p.inputValue('#search'), (await visible()).length > 20], ['', true]);

    // the layout is the star's: another browser sees the same fold
    await until(() => fetch(url + '/api/layout?page=star').then(r => r.json()).then(j => (j.folded || []).length), 3000);
    const q = await open({ width: 420, height: 800 });
    want('another window: the same fold', await q.locator(`[data-panel][data-title="${g}"]`).evaluate(e => e.classList.contains('pn-folded')), true);
    want('narrow window: nothing over the side', await q.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    await panel.locator('.pn-fold').click();

    // no way to close an app
    want('no words that close', /\bQUIT\b|AUTO-START|ALL OFF|CLOSE APP/.test(await p.evaluate(() => [...document.querySelectorAll('button,a,[role=button]')].filter(e => !e.dataset.key).map(e => e.textContent + ' ' + e.title).join(' ').toUpperCase())), false);
    for (const c of ['quit', 'close', 'stop', 'off', 'toggle', 'kill']) want('no call /api/' + c, await post('/api/' + c, { key: 'monitor' }), 404);
    want('a foreign page is refused', await post('/api/open', { key: 'nothing' }, { Origin: 'http://example.com' }), 403);
    want('an unknown app is refused', await post('/api/open', { key: 'nothing' }), 404);

    // the list stands still (v22, Marko: "the list is not static. It's blinking"): v21 loaded the whole page again at each poll
    await p.evaluate(() => {
      const all = [...document.querySelectorAll('[data-key]')], w = window.STILL = { all, moved: 0, touched: [] };
      const has = n => n.nodeType === 1 && (n.matches('[data-key]') || n.querySelector('[data-key]'));
      new MutationObserver(l => { for (const m of l) {
        if (m.type === 'childList') w.moved += [...m.addedNodes, ...m.removedNodes].filter(has).length;
        const r = m.target.nodeType === 1 && m.target.closest('[data-key]'); if (r && !w.touched.includes(r.dataset.key)) w.touched.push(r.dataset.key);
      } }).observe(document.body, { subtree: true, childList: true, attributes: true });
    });
    const still = () => p.evaluate(() => window.STILL ? { same: STILL.all.length > 0 && STILL.all.every((e, i) => e.isConnected && e === document.querySelectorAll('[data-key]')[i]), moved: STILL.moved, touched: STILL.touched } : 'the page was loaded again').catch(() => 'the page was loaded again');
    let polls = 0; p.on('request', q => { if (q.url().endsWith('/api/apps')) polls++; });
    // a command-line call of an app (Tailscale status, every few seconds) is not the app: its mark must not flicker
    const ts = rows.find(x => x.key === 'tailscale'), tsBin = ts.app + '/Contents/MacOS/Tailscale', seen = new Set();
    const call = fs.existsSync(tsBin) ? spawn(tsBin, ['status', '--json'], { stdio: 'ignore' }) : null;
    await until(async () => {
      seen.add((await fetch(url + '/api/apps').then(r => r.json())).apps.find(a => a.key === 'tailscale').on === !!pids(ts.app).length);
      return polls >= 4;
    }, 12000);
    if (call) call.kill();
    want('Tailscale is on only when the app runs', [...seen].filter(x => !x), []);
    want('four polls later: the same rows, none replaced, none touched', await still(), { same: true, moved: 0, touched: [] });

    // the click: opens it, the mark turns green
    const r = SMALL.map(k => rows.find(x => x.key === k)).find(x => x && fs.existsSync(x.app) && !pids(x.app).length);
    if (!r) { want('a small app of ours that is not running', null, SMALL); return; }
    const mark = () => p.evaluate(k => { const e = document.querySelector(`[data-key="${k}"]`); return [e.classList.contains('on'), getComputedStyle(e.querySelector('.mark')).backgroundColor]; }, r.key);
    want(r.name.slice(0, 20) + ': off, white', await mark(), [false, 'rgb(255, 255, 255)']);
    const before = apps();
    await p.click(`[data-key="${r.key}"]`);
    mine = await until(() => { const x = pids(r.app); return x.length ? x : null; }, 10000) || [];
    want('a click starts it (pid ' + mine + ')', mine.length, 1);
    want('it did not take his front window', front() === r.app, false);
    await until(async () => (await mark())[0], 6000);
    want('the page shows it on, green', await mark(), [true, 'rgb(51, 209, 122)']);
    want('and only its row was touched', await still(), { same: true, moved: 0, touched: [r.key] });
    await p.click(`[data-key="${r.key}"]`); await sleep(1500);
    want('a second click leaves it running', pids(r.app), mine);
    const after = apps();
    want('no other app started or ended', [[...after.keys()].filter(i => !before.has(i) && !mine.includes(i)).map(i => after.get(i)), [...before.keys()].filter(i => !after.has(i)).map(i => before.get(i))], [[], []]);
    mine.forEach(i => process.kill(i)); await until(async () => !(await mark())[0], 8000);
    want('it ended: the mark is white again', await mark(), [false, 'rgb(255, 255, 255)']); mine = [];
  } finally {
    mine.forEach(i => { try { process.kill(i); } catch (e) {} });
    if (b) await b.close();
    if (star) { star.kill(); await sleep(500); }
    fs.rmSync(home, { recursive: true, force: true });
    console.log(bad ? 'RED: ' + bad + ' failed' : 'GREEN: the star\'s page'); process.exitCode = bad ? 1 : 0;
  }
})();
