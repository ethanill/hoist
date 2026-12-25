// Checks that the web version gives the same answers as the iPhone app. Run Tools/build_web.sh first, then: node --test web/test
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { atlas, load, today } from '../js/atlas.js';
import { name } from '../js/color.js';
import { deal, dye, meanings, nameOf, realFlag, shuffle } from '../js/mixer.js';
import { Seeded } from '../js/random.js';
import { boardFrames, aToZ, clock, groups, levels, Round } from '../js/round.js';
import { find } from '../js/search.js';

const read = p => JSON.parse(readFileSync(new URL(p, import.meta.url)));
const app = read('answers.json');
await load(async p => read(`../../build/web/data/${p}.json`));

test('all 197 countries, in the order the app has them', () => {
  assert.equal(atlas.countries.length, 197);
  assert.ok(atlas.countries.every(c => c && c.parts.length && c.elements.length && c.letter));
});

for (const s of app.searches) test(`search “${s.text}”`, () => {
  const r = find(s.text);
  assert.deepEqual({ named: r.named.map(c => c.code), showing: r.showing.map(h => [h.country.code, h.why]), insteadOf: r.insteadOf },
    { named: s.named, showing: s.showing, insteadOf: s.insteadOf });
});

test('every country is found by its name and capital', () => {
  for (const c of atlas.countries) for (const t of [c.name, c.spokenName, c.capital]) assert.ok(find(t).named.includes(c), `${t} should find ${c.name}`);
});

test('invented flags have the same colours, names and meanings', () => {
  const rng = new Seeded(2026);
  for (const [i, d] of app.designs.entries()) {
    const { layout, colours, emblem, turn } = d, r = { layout, colours, emblem, turn };
    if (i < 60) assert.deepEqual(deal(null, new Set(), rng), r, 'the same cards are dealt');
    assert.deepEqual({ dye: dye(r).map(x => x.to), name: nameOf(r), real: realFlag(r), meanings: meanings(r).map(m => [m.source, m.title]) },
      { dye: d.dye, name: d.name, real: d.real, meanings: d.meanings }, JSON.stringify(r));
  }
});

test('a shuffle never lands on a real flag, and keeps what is locked', () => {
  let r = deal(null);
  for (let i = 0; i < 200; i++) {
    const locked = new Set(i % 2 ? ['layout'] : ['colours', 'emblem']), n = shuffle(r, locked);
    for (const k of locked) assert.equal(n[k], r[k]);
    assert.equal(realFlag(n), null);
    r = i % 10 ? n : deal(null);
  }
});

test('the flag of the day matches the app and lasts from midnight to midnight', () => {
  assert.deepEqual(app.days.map((_, i) => today(new Date(2026, 11, i + 1, 12)).code), app.days);
  assert.equal(today(new Date(2026, 5, 3, 0, 1)), today(new Date(2026, 5, 3, 23, 59)));
  assert.notEqual(today(new Date(2026, 5, 3)), today(new Date(2026, 5, 4)));
});

test('colours have the same names', () => {
  for (const [c, n] of Object.entries(app.colours)) assert.equal(name(c), n, c);
});

test('the levels have the same flags, sizes and words as the app', () => {
  assert.deepEqual(levels.map(l => ({ name: l.name, count: l.count, limit: l.limit, note: l.note, groups: groups(l) })), app.levels);
});

test('a round of Flaggle', () => {
  for (const level of levels) for (let k = 0; k < 40; k++) {
    const r = new Round(level), from = groups(level);
    assert.equal(new Set(r.flags).size, level.count);
    for (const g of from) assert.equal(r.flags.filter(c => g.includes(c)).length, level.count / from.length, 'the same number from each group');
    if (level.id === 'medium') assert.notDeepEqual(r.flags, from.map(g => g.find(c => r.flags.includes(c))), 'the board does not give away the order');
    assert.deepEqual([...r.names].sort(), [...r.flags].sort());
    assert.deepEqual(r.names, app.aToZ.filter(c => r.flags.includes(c)), 'names run from A to Z, as in the app');
    assert.notDeepEqual(r.flags, r.names, 'the flags are jumbled');
    for (const t of atlas.twins) assert.ok(!t.every(c => r.flags.includes(c)), 'twins are never dealt together');
  }
  const r = new Round(levels[0]), [a, b] = r.flags;
  assert.equal(r.place(a, b), false);
  assert.equal(r.mixups.length, 1);
  assert.equal(r.place(a, a), true);
  assert.equal(r.place(b, a), false);
  assert.equal(r.mixups.length, 1, 'a finished flag cannot be got wrong');
  assert.deepEqual(r.names, aToZ(r.flags.slice(1)), 'what is left stays in order');
  for (const c of r.flags) r.place(c, c);
  assert.ok(r.isOver);
  assert.equal(clock(83.4), '1:23');
});

test('every flag fits on the board of a wide window, and none is small', () => {
  for (const { count } of levels) for (const [w, h] of [[860, 330], [984, 440], [1240, 500], [1400, 700], [1460, 900]]) {
    const f = boardFrames(count, w, h);
    assert.equal(f.length, count);
    for (const a of f) {
      assert.ok(a.w >= 100, `${a.w} wide at ${w} by ${h}`);
      assert.ok(a.x >= -0.01 && a.y >= -0.01 && a.x + a.w <= w + 0.01 && a.y + a.h <= h + 0.01);
      assert.ok(f.every(b => a === b || a.x + a.w <= b.x + 0.01 || b.x + b.w <= a.x + 0.01 || a.y + a.h <= b.y + 0.01 || b.y + b.h <= a.y + 0.01));
    }
  }
});

test('too many mistakes end a round', () => {
  for (const level of levels) {
    const r = new Round(level), [a, b, c] = r.flags;
    assert.ok(r.place(c, c));
    for (let k = 0; k < level.limit; k++) { assert.ok(!r.isLost); assert.equal(r.place(a, b), false); }
    assert.ok(r.isLost && !r.isOver);
    assert.equal(r.place(a, a), false, 'nothing more can be matched');
    assert.equal(r.matched.size, 1);
    r.place(a, b);
    assert.equal(r.mixups.length, level.limit);
  }
});

test('the sheet at the end marks every flag once, in the order it was laid out', () => {
  const r = new Round(levels[0]), [a, b, c, d] = r.flags;
  r.place(a, a);
  r.place(c, b); r.place(d, b); r.place(c, b); r.place(b, b);
  r.place(d, c);
  const marks = r.sheet;
  assert.deepEqual(marks.map(m => m.flag), r.flags);
  assert.deepEqual(marks[0], { flag: a, said: [], mark: 'right' });
  assert.deepEqual(marks[1], { flag: b, said: [c, d], mark: 'mixed' }, 'still marked once it is matched, and each wrong name shown once');
  assert.deepEqual(marks[2], { flag: c, said: [d], mark: 'mixed' });
  assert.ok(marks.slice(3).every(m => m.mark === 'missed' && !m.said.length));
});

test('the About page has its words, and sources for every flag', () => {
  const s = read('../../build/web/data/sources.json'), link = l => l.title && new URL(l.url).protocol === 'https:';
  assert.ok(s.about.length && s.about.every(a => a.title && a.text && (!a.link || link(a.link))));
  assert.ok(s.main.length && s.main.every(m => m.about && link(m)));
  assert.deepEqual(Object.keys(s.flags).sort(), atlas.countries.map(c => c.code).sort());
  assert.ok(Object.values(s.flags).every(ls => ls.length && ls.every(link)));
});
