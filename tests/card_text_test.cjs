// The ID card text of rows.json (ST20e): every row has 'what' and 'why', or its key is on tests/not_yet_written.json.
//   node tests/card_text_test.cjs
const path = require('path');
const rows = require(path.join(__dirname, '..', 'rows.json')).rows, later = require('./not_yet_written.json').keys;
let bad = 0;
const want = (name, list) => { console.log((list.length ? 'FAIL  ' : 'ok    ') + name + (list.length ? '  ' + list.join(' ') : '')); if (list.length) bad++; };
const full = v => typeof v === 'string' && v.trim() !== '';
want('both fields, or on the list not yet written', rows.filter(r => !later.includes(r.key) && !(full(r.what) && full(r.why))).map(r => r.key));
want('a row on that list has no text yet', rows.filter(r => later.includes(r.key) && (full(r.what) || full(r.why))).map(r => r.key));
want('the list names only rows that exist, once', later.filter((k, i) => later.indexOf(k) !== i || !rows.some(r => r.key === k)));
const texts = rows.flatMap(r => ['what', 'why'].filter(f => full(r[f])).map(f => [r.key + '.' + f, r[f]]));
want('no text over 300 characters', texts.filter(([, t]) => t.length > 300).map(([k]) => k));
want("no 'TODO' and no path under /Users", texts.filter(([, t]) => /TODO|\/Users/.test(t)).map(([k]) => k));
console.log(rows.length + ' rows, ' + rows.filter(r => full(r.what) && full(r.why)).length + ' with text, ' + later.length + ' not yet written');
process.exit(bad ? 1 : 0);
