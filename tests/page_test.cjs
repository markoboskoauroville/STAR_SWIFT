// The star's page (v21; tags and chips v24; the ID card with Start / Stop v26) in Chrome off-screen, on the built star of build/ with a config of its own (CFFIXED_USER_HOME: his
// files, his layout and the installed star are not touched). Starts and stops everything itself; about half a minute.
//   NO_INSTALL=1 ./build.sh && node tests/page_test.cjs
// It runs beside Marko and waits for nobody (v22): STAR_TEST=1 gives the test star no width in the menu bar and opens an app
// without bringing it to the front. The one app it starts has no window at all; the test quits it at the end.
const { chromium } = require('/Users/markobosko/Developer/arkod_web/node_modules/playwright');
const { spawn, execFileSync } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const ROOT = path.dirname(__dirname), BIN = path.join(ROOT, 'build/Star (Mantra).app/Contents/MacOS/Star');
const SMALL = ['keyboardlight'];
const LATER = require('./not_yet_written.json').keys;                              // rows without a card text yet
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
    const open = async size => { const p = await (await b.newContext({ viewport: size || { width: 1300, height: 900 } })).newPage(); p.on('pageerror', e => want('page error', e.message, '')); await p.goto(url); await p.waitForSelector('[data-key]', { state: 'attached' }); await p.evaluate(() => window.P.ready); return p; };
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

    // no green (ST20g2, his rule of 27.12.2026: on is orange, off is gray), on the page and in the order window's first row
    const ORANGE = 'rgb(233, 133, 59)', GRAY = 'rgb(125, 114, 102)';
    const greens = () => p.evaluate(() => { const bad = new Set(), green = v => { const [r, g, b, a = 1] = (v.match(/[\d.]+/g) || [0, 0, 0, 0]).map(Number), x = Math.max(r, g, b), d = x - Math.min(r, g, b);
      if (!a || !d || d / x < 0.3 || x < 90) return false; const h = 60 * (x === r ? (g - b) / d : x === g ? 2 + (b - r) / d : 4 + (r - g) / d); return h >= 75 && h <= 170; };
      for (const e of document.querySelectorAll('body, body *')) { const c = getComputedStyle(e), seen = [c.color, c.backgroundColor];
        if (c.borderTopStyle !== 'none') seen.push(c.borderTopColor); if (c.outlineStyle !== 'none') seen.push(c.outlineColor);
        if (seen.some(green)) bad.add(e.tagName.toLowerCase() + '.' + e.className); } return [...bad]; });
    const toggles = () => p.evaluate(() => [...new Set([...document.querySelectorAll('.pn-tg')].map(e => (e.classList.contains('on') ? 'on ' : 'off ') + getComputedStyle(e).borderTopColor))]);
    await p.mouse.move(5, 895); await sleep(400);
    want('every folder toggle is on, orange', await toggles(), ['on ' + ORANGE]);
    want('nothing green on the page', await greens(), []);
    const tg = p.locator('.pn-tg').first(); await tg.click(); await p.mouse.move(5, 895); await sleep(400);
    want('a folder toggle that is off: gray', await tg.evaluate(e => [e.classList.contains('on'), getComputedStyle(e).color, getComputedStyle(e).borderTopColor]), [false, GRAY, 'rgb(59, 50, 41)']);
    await tg.click();
    const top = fs.readFileSync(path.join(ROOT, 'app/TopRow.swift'), 'utf8');
    want('the order window: ON and TOP on are orange, never green', [/Ink\.green|static let green/.test(top), /on\.textColor = Ink\.orange/.test(top), /onTop \? Ink\.orange : Ink\.grey/.test(top)], [false, true, true]);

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

    // tags (ST20c, Marko: "give them different tags so I can filter them with the tags")
    const tags = file.tags || [];
    want('every row has 2 to 5 tags from the list', rows.filter(r => !(r.tags && r.tags.length >= 2 && r.tags.length <= 5 && new Set(r.tags).size === r.tags.length && r.tags.every(t => tags.includes(t)))).map(r => r.key), []);
    const tagged = (...t) => rows.filter(r => t.every(x => (r.tags || []).includes(x))).map(r => r.key).sort();
    const seenKeys = async () => (await visible()).sort();
    const chip = t => p.locator(`#chips button[data-tag="${t}"]`);
    const press = t => chip(t).click({ timeout: 2000 }).catch(() => want('the chip ' + (t || 'All') + ' can be pressed', false, true));
    want('one chip for each tag, with its count, and All', await p.evaluate(() => [...document.querySelectorAll('#chips button')].map(b => b.textContent.trim())), ['All', ...tags.map(t => t + ' ' + tagged(t).length)]);
    await press('Ableton Live');
    want('chip Ableton Live: exactly the rows tagged so', await seenKeys(), tagged('Ableton Live'));
    const look = t => chip(t).evaluate(e => [getComputedStyle(e).color, getComputedStyle(e).borderTopColor, getComputedStyle(e).backgroundColor, e.getAttribute('aria-pressed')], null, { timeout: 2000 }).catch(() => null);
    want('a chip that is on: orange words and line, no fill', await look('Ableton Live'), ['rgb(233, 133, 59)', 'rgb(233, 133, 59)', 'rgba(0, 0, 0, 0)', 'true']);
    want('a chip that is off: gray', await look('Claude'), ['rgb(165, 153, 138)', 'rgb(59, 50, 41)', 'rgba(0, 0, 0, 0)', 'false']);
    await press('MIDI and controllers');
    want('two chips: the rows that carry both', await seenKeys(), tagged('Ableton Live', 'MIDI and controllers'));
    await p.fill('#search', 'remote');
    want('chips and a typed word narrow together', await seenKeys(), ['oxi']);
    await p.hover('#search'); const f2 = await p.locator('#search').boundingBox(); await p.mouse.click(f2.x + f2.width - 13, f2.y + f2.height / 2);
    want('the X empties the word, the chips stay', [await p.inputValue('#search'), await seenKeys()], ['', tagged('Ableton Live', 'MIDI and controllers')]);
    await until(() => fetch(url + '/api/layout?page=star').then(r => r.json()).then(j => (j.tags || []).length === 2), 3000);
    const c = await open();
    want('another window: the same chips', await c.evaluate(() => [...document.querySelectorAll('#chips button[aria-pressed=true]')].map(b => b.dataset.tag)), ['Ableton Live', 'MIDI and controllers']);
    want('and the fold is still remembered beside them', await c.locator(`[data-panel][data-title="${g}"]`).evaluate(e => e.classList.contains('pn-folded')), true);
    await press('');
    await panel.locator('.pn-fold').click();
    want('All: every app is back', (await seenKeys()).length, rows.length);
    await panel.locator('.pn-fold').click();
    await p.fill('#search', 'midi and controllers');
    const found = await seenKeys();
    want('a typed tag finds its apps', tagged('MIDI and controllers').filter(k => !found.includes(k)), []);
    await p.fill('#search', '');
    want('no Untagged chip while every row has tags', await chip('Untagged').count(), 0);

    // the layout is the star's: another browser sees the same fold
    await until(() => fetch(url + '/api/layout?page=star').then(r => r.json()).then(j => (j.folded || []).length), 3000);
    const q = await open({ width: 420, height: 800 });
    want('another window: the same fold', await q.locator(`[data-panel][data-title="${g}"]`).evaluate(e => e.classList.contains('pn-folded')), true);
    want('narrow window: nothing over the side', await q.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    await panel.locator('.pn-fold').click();

    // the list has no way to close an app; the one call that quits is the card's (tools/check_quit.py)
    want('no words that close', /\bQUIT\b|AUTO-START|ALL OFF|CLOSE APP/.test(await p.evaluate(() => [...document.querySelectorAll('button,a,[role=button]')].filter(e => !e.dataset.key).map(e => e.textContent + ' ' + e.title).join(' ').toUpperCase())), false);
    for (const c of ['close', 'stop', 'off', 'toggle', 'kill']) want('no call /api/' + c, await post('/api/' + c, { key: 'monitor' }), 404);
    want('a foreign page is refused', await post('/api/open', { key: 'nothing' }, { Origin: 'http://example.com' }), 403);
    want('an unknown app is refused', await post('/api/open', { key: 'nothing' }), 404);
    want('quit: a foreign page, an unknown app, no app, a list of apps are refused', [await post('/api/quit', { key: 'nothing' }, { Origin: 'http://example.com' }), await post('/api/quit', { key: 'nothing' }), await post('/api/quit', {}), await post('/api/quit', { key: SMALL })], [403, 404, 404, 404]);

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

    // the red outline (ST20h, Marko: "a red outline for ones which are running now"): the kit's --er #ff6f5b, the whole row
    const RED = 'solid 1px rgb(255, 111, 91) -1px / none';   // style, width, colour, offset / no shadow
    const outlines = () => p.evaluate(() => Object.fromEntries([...document.querySelectorAll('[data-key]')].map(e => { const c = getComputedStyle(e); return [e.dataset.key, c.outlineStyle === 'none' ? '' : [c.outlineStyle, c.outlineWidth, c.outlineColor, c.outlineOffset].join(' ') + ' / ' + c.boxShadow]; })));
    const lined = o => Object.keys(o).filter(k => o[k]).sort();
    const running = () => p.evaluate(() => [...document.querySelectorAll('[data-key].on')].map(e => e.dataset.key).sort());
    const r = SMALL.map(k => rows.find(x => x.key === k)).find(x => x && fs.existsSync(x.app) && !pids(x.app).length);
    if (!r) { want('a small app of ours that is not running', null, SMALL); return; }
    const mark = () => p.evaluate(k => { const e = document.querySelector(`[data-key="${k}"]`); return [e.classList.contains('on'), getComputedStyle(e.querySelector('.mark')).backgroundColor]; }, r.key);
    want(r.name.slice(0, 20) + ': off, gray', await mark(), [false, GRAY]);
    const before = apps();
    const was = await outlines();
    want('its row has no outline', was[r.key], '');
    want('the outlined rows are the running ones (' + (await running()).length + ')', lined(was), await running());
    want('and each is the thin red line', [...new Set(Object.values(was).filter(Boolean))], [RED]);
    // the ID card (ST20d, Marko: "When I click on any app ... I am opening its ID card"): a click or Enter opens it, nothing starts
    const calls = []; p.on('request', q => { if (q.method() === 'POST' && /\/api\/(open|quit)$/.test(q.url())) calls.push(q.url().split('/').pop() + ' ' + JSON.parse(q.postData()).key); });
    const short = x => x.name.split(' (')[0], row = k => p.locator(`[data-key="${k}"]`);
    const card = () => p.evaluate(() => { const c = document.querySelector('#card'); if (!c || !c.offsetHeight) return null; const t = q => { const e = c.querySelector(q); return e && e.offsetHeight ? e.textContent.trim() : null; }; return { name: t('h1'), what: t('#what'), why: t('#why'), none: t('#nothing') }; });
    const button = () => p.evaluate(() => { const b = document.querySelector('#start'), c = getComputedStyle(b); return [b.textContent.trim(), c.backgroundColor, b.disabled]; });
    const OFF = ['Start', 'rgba(0, 0, 0, 0)', false], ON = ['Stop', 'rgb(233, 133, 59)', false];   // on is orange, off is gray
    const back = () => p.click('#back');
    await press('Keyboard and mouse'); await p.fill('#search', 'keyboard'); const list = await visible();
    await row(r.key).click(); await sleep(2000);
    mine = pids(r.app);                          // a page that still starts it at the click: closed at the end
    want('a click on a row opens its card, not the app', [(await card() || {}).name, mine, calls], [short(r), [], []]);
    if (!await card()) return;
    want('the list steps aside', await visible(), []);
    want('a row without text: the grey line', await card(), { name: short(r), what: null, why: null, none: 'No description yet' });
    want('the line is grey', await p.evaluate(() => getComputedStyle(document.querySelector('#nothing')).color), 'rgb(165, 153, 138)');
    await p.mouse.move(5, 895); await sleep(400);
    want('one button, Start, grey while the app is off', [await p.locator('#card button:visible').allTextContents().then(t => t.filter(x => /start|stop/i.test(x)).length), await button()], [1, OFF]);
    want('the card has the icon', await p.evaluate(async () => { const i = document.querySelector('#card img'); await i.decode().catch(() => {}); return i.naturalWidth > 0; }), true);
    const kept = () => p.evaluate(() => [document.querySelector('#search').value, ...[...document.querySelectorAll('#chips [aria-pressed=true]')].map(b => b.dataset.tag)]);
    await back(); want('Back: the search words and the chip kept', [await card(), await kept(), await visible()], [null, ['keyboard', 'Keyboard and mouse'], list]);
    await row(r.key).focus(); await p.keyboard.down('Enter'); await p.keyboard.down('Enter'); await p.keyboard.down('Enter'); await p.keyboard.up('Enter'); await sleep(500);
    want('Enter, also held, opens the card and starts nothing', [(await card() || {}).name, pids(r.app), calls], [short(r), [], []]);
    await p.keyboard.press('Escape'); want('Esc is Back too', [await card(), await kept()], [null, ['keyboard', 'Keyboard and mouse']]);
    await row(r.key).click(); await p.fill('#search', 'keyboard m');
    want('typing in the search goes back to the list', [await card(), (await visible()).includes('keyboardmonitor')], [null, true]);
    await p.fill('#search', ''); await press('');
    await p.evaluate(() => { STILL.touched = []; });    // the search and the chip hid rows, as they should; from here only the card
    await p.evaluate(() => scrollTo({ top: 500, behavior: 'instant' })); const y = await p.evaluate(() => scrollY);
    const mid = await p.evaluate(() => [...document.querySelectorAll('[data-key]')].find(e => { const b = e.getBoundingClientRect(); return b.top > 200 && b.bottom < 600; }).dataset.key);
    await row(mid).click(); await back(); want('Back: the same scroll place (' + y + ')', [y > 0, await p.evaluate(() => scrollY)], [true, y]);
    for (const k of rows.map(x => x.key).filter(k => !LATER.includes(k))) {
      const x = rows.find(o => o.key === k); await row(k).click();
      want('the text of ' + k, [!!x.what && !!x.why, await card()], [true, { name: short(x), what: x.what, why: x.why, none: null }]); await back();
    }
    await q.reload(); await q.waitForSelector('[data-key]', { state: 'attached' }); await q.evaluate(() => window.P.ready);   // its panel was folded then
    await q.locator(`[data-key="${'taskviewer'}"]`).click();
    want('the narrow window: the card fits', await q.evaluate(() => !!document.querySelector('#card').offsetHeight && document.documentElement.scrollWidth <= innerWidth), true);
    want('until here nothing was started or stopped', [calls, pids(r.app)], [[], []]);
    want('and the list was not touched', await still(), { same: true, moved: 0, touched: [] });

    // Start, the only place that opens the app; while it runs the same button is Stop, the only place that quits it
    await row(r.key).click(); await p.click('#start');
    mine = await until(() => { const x = pids(r.app); return x.length ? x : null; }, 10000) || [];
    const polled = polls;
    want('Start starts it (pid ' + mine + ')', [mine.length, calls], [1, ['open ' + r.key]]);
    want('it did not take his front window', front() === r.app, false);
    await until(async () => (await mark())[0], 6000);
    want('within two polls (' + (polls - polled) + ')', polls - polled <= 2, true);
    want('the page shows it on, orange', await mark(), [true, ORANGE]);
    want('nothing green while it runs', await greens(), []);
    const now = await outlines();
    want('its row has the red outline', now[r.key], RED);
    want('no other row changed its outline', Object.keys(now).filter(k => now[k] !== was[k]), [r.key]);
    want('and only its row was touched', await still(), { same: true, moved: 0, touched: [r.key] });
    await until(async () => (await button())[0] === 'Stop' && !(await button())[2], 6000); await p.mouse.move(5, 895); await sleep(400);
    want('the button is Stop, orange', await button(), ON);
    want('no word Stop outside the card', await p.evaluate(() => [...document.querySelectorAll('button')].filter(e => !e.closest('#card') && /^stop$/i.test(e.textContent.trim())).length), 0);
    await back(); await row(r.key).click(); await sleep(500);
    want('back, and its row again: still running, the card says Stop', [pids(r.app), (await button())[0], calls.length], [mine, 'Stop', 1]);
    const others = () => { const a = apps(); return [[...a.keys()].filter(i => !before.has(i) && !mine.includes(i)).map(i => a.get(i)), [...before.keys()].filter(i => !a.has(i)).map(i => before.get(i))]; };
    want('no other app started or ended', others(), [[], []]);
    // only the pid this test started may be stopped
    if (mine.length !== 1 || String(pids(r.app)) !== String(mine)) { want('Stop is pressed only on the app of this test', pids(r.app), mine); return; }
    await p.click('#start');
    await until(() => !pids(r.app).length, 10000);
    want('Stop ends it', [pids(r.app), calls], [[], ['open ' + r.key, 'quit ' + r.key]]);
    await until(async () => !(await mark())[0], 8000); await p.mouse.move(5, 895); await sleep(400);
    want('the button is Start again', await button(), OFF);
    want('Stop ended no other app', others(), [[], []]);
    want('quit of an app that does not run: refused, nothing starts', [await post('/api/quit', { key: r.key }), pids(r.app)], [409, []]);
    await back();
    want('the mark is gray again', await mark(), [false, GRAY]); mine = [];
    want('and the outline is gone', (await outlines())[r.key], '');

    // a new row without tags shows under its own chip
    fs.writeFileSync(path.join(conf, 'rows.new'), JSON.stringify({ ...file, rows: [...rows, { key: 'newrow', name: 'A new row', group: 'Mac', kind: 'app', app: '/Applications/No Such.app' }] }));
    fs.renameSync(path.join(conf, 'rows.new'), path.join(conf, 'star-rows.json'));   // the star watches the folder
    await until(() => fetch(url + '/api/apps').then(r => r.json()).then(j => j.apps.some(a => a.key === 'newrow')), 8000);
    const u = await open();
    await u.locator('#chips button[data-tag="Untagged"]').click({ timeout: 3000 }).catch(() => {});
    want('Untagged: the row without tags, alone', await u.evaluate(() => [...document.querySelectorAll('[data-key]')].filter(e => e.offsetHeight).map(e => e.dataset.key)), ['newrow']);
  } catch (e) {
    console.log('FAIL  the test broke off: ' + e.message.split('\n')[0]); bad++;
  } finally {
    mine.forEach(i => { try { process.kill(i); } catch (e) {} });
    if (b) await b.close();
    if (star) { star.kill(); await sleep(500); }
    fs.rmSync(home, { recursive: true, force: true });
    console.log(bad ? 'RED: ' + bad + ' failed' : 'GREEN: the star\'s page'); process.exitCode = bad ? 1 : 0;
  }
})();
