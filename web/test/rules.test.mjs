// Checks that the web version gives the same answers as the iPhone app. Run Tools/build_web.sh first, then: node --test web/test
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { atlas, load, today, tell } from '../js/atlas.js';
import { name } from '../js/color.js';
import { dried, posed, raised, scene, strokes, TRAILS } from '../js/figure.js';
import { deal, dye, meanings, nameOf, realFlag, shuffle } from '../js/mixer.js';
import { Seeded } from '../js/random.js';
import { boardFrames, aToZ, clock, gauntlet, groups, levels, locked, PairRound, pairs as rules, Round, route, Run } from '../js/round.js';
import { aimed, arranged, fitted, holster, lines, outlines, placed } from '../js/chart.js';
import { find } from '../js/search.js';
import { due, soFar } from '../js/stamps.js';
import { CLOSEST, closest, degrees, HOME, latitude, layout, longitude, north, pinch, point, small, south, THERE, WHOLE, World } from '../js/world.js';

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
  assert.deepEqual(levels.map(l => ({ name: l.name, count: l.count, limit: l.limit, note: l.note, pool: l.pool, groups: groups(l) })), app.levels);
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

test('look-alikes are told apart on the results page, whichever way round they were mixed up', () => {
  for (const p of atlas.pairs) assert.deepEqual([tell(p.a, p.b), tell(p.b, p.a)], [p.tell, p.tell]);
  assert.equal(tell('ke', 'jp'), undefined);
});

test('the maps have every country, in regions of ten or more, and a round is ten of one', () => {
  assert.deepEqual([...new Set(atlas.regions.flatMap(g => g.codes))].sort(), [...atlas.byCode.keys()].sort());
  for (const g of atlas.regions) {
    const map = read(`../../build/web/data/maps/${g.id}.json`);
    assert.ok(g.codes.length >= 10 && g.codes.every(c => map.lands[c]?.d && map.lands[c].size >= 0), g.id);
    for (const [x, y] of g.codes.map(c => map.lands[c].at)) assert.ok(x >= 0 && x <= map.w && y >= 0 && y <= map.h, `a flag of ${g.id} is out of view`);
    const r = new Round(route(g), new Seeded(7));
    assert.deepEqual([r.flags.length, r.limit, r.flags.every(c => g.codes.includes(c))], [10, 5, true]);
  }
  assert.deepEqual(Object.keys(read('../../build/web/data/maps/tiles.json').maps).sort(), atlas.regions.map(g => g.id).sort());
});

test('the maps are laid out, and pointed at, as they are in the app', () => {
  const near = (a, b, what) => assert.ok(a.length === b.length && a.every((x, i) => Math.abs(x - b[i]) < 0.01), `${what}: ${a} is not ${b}`);
  for (const c of app.charts) {
    const map = read(`../../build/web/data/maps/${c.id}.json`), fit = fitted(map, c.W, c.H), spots = placed(map, c.codes, fit), { u } = fit;
    near([fit.k, fit.x, fit.y, u], c.fit, c.id);
    near([...spots.map(s => s.r), holster(spots, u)], [...c.reach, c.cup], `holsters of ${c.id}`);
    const lands = Object.fromEntries(c.codes.map(k => [k, outlines(map.lands[k].d)])), wide = t => [...t].length * 7 * u, names = c.codes.map(k => lines(atlas.byCode.get(k).spokenName, wide, 88 * u));
    assert.deepEqual(names, c.names);
    assert.deepEqual(c.aims.map((_, n) => aimed(spots, lands, new Set(c.done), fit, (n % 16 + 0.5) / 16 * c.W, (Math.floor(n / 16) + 0.5) / 15 * c.H) ?? ''), c.aims, c.id);
    const pins = spots.map((s, i) => ({ ...s, fw: 20 * u * Math.min(atlas.byCode.get(s.code).aspect, 1.55), fh: 20 * u, w: Math.max(...names[i].map(wide)), h: names[i].length * 15 * u }));
    arranged(pins, c.W, c.H, u, holster(spots, u)).forEach((w, i) => near([w.name[0], w.name[1], w.flag[0], w.flag[1], w.pole[3]], c.ways[i], `${c.codes[i]} in ${c.id}`));
  }
});

test('any country can be pointed at, however small', () => {
  for (const g of atlas.regions) for (const [W, H] of [[320, 300], [390, 560], [860, 680]]) {
    const map = read(`../../build/web/data/maps/${g.id}.json`), fit = fitted(map, W, H), spots = placed(map, g.codes, fit), lands = Object.fromEntries(g.codes.map(c => [c, outlines(map.lands[c].d)]));
    for (const s of spots) {
      assert.equal(aimed(spots, lands, new Set(), fit, s.x, s.y), s.code, `${s.code} in ${g.id} at ${W}`);
      assert.equal(aimed(spots, lands, new Set([s.code]), fit, s.x, s.y) === s.code, false, 'one with its flag is done');
    }
  }
});

test('a planted flag never hides the holster of another country', () => {
  const over = (a, b) => Math.max(0, Math.min(a[0] + a[2], b[0] + b[2]) - Math.max(a[0], b[0])) * Math.max(0, Math.min(a[1] + a[3], b[1] + b[3]) - Math.max(a[1], b[1]));
  for (const g of atlas.regions) for (const [W, H] of [[320, 330], [390, 520], [860, 680]]) {
    const map = read(`../../build/web/data/maps/${g.id}.json`), codes = g.codes.slice(0, 10), fit = fitted(map, W, H), spots = placed(map, codes, fit), { u } = fit;
    const cup = holster(spots, u), wide = t => t.length * 6.6 * u, holes = spots.map(s => [s.x - cup, s.y - cup / 2, 2 * cup, 1.8 * cup]);
    const pins = spots.map(s => {
      const c = atlas.byCode.get(s.code), text = lines(c.spokenName, wide, 88 * u), fh = Math.min(20 * u, 31 * u / c.aspect);
      return { ...s, fw: fh * c.aspect, fh, w: Math.max(...text.map(wide)), h: text.length * 15.5 * u };
    });
    arranged(pins, W, H, u, cup).forEach((w, i) => holes.forEach((hole, j) => {
      if (i !== j) assert.ok(Math.max(over(w.flag, hole), over(w.name, hole)) < cup * cup, `${codes[i]} hides ${codes[j]} in ${g.id} at ${W}`);
    }));
  }
});

test('a best time and a clean round are kept for each map, and earn its stamp', async () => {
  globalThis.localStorage = { getItem: () => null, setItem(k, v) { this.last = JSON.parse(v); } };
  const { progress: p } = await import('../js/progress.js?maps');
  assert.deepEqual([p.recordRoute({ seconds: 40, mistakes: 1 }, 'levant'), p.recordRoute({ seconds: 60, mistakes: 0 }, 'levant'), p.recordRoute({ seconds: 45, mistakes: 0 }, 'levant')], [true, false, true]);
  assert.deepEqual([p.route('levant').seconds, p.flawlessRoute('levant'), p.route('balkans'), p.flawlessRoute('balkans'), p.fresh], [45, true, null, false, ['levant', 'straight']]);
  assert.deepEqual([p.stamped('levant').seconds, p.stamped('balkans'), p.stamped('straight')], [45, null, null], 'the stamp of a map shows the best time');
  delete globalThis.localStorage;
});

test('stamps are earned for the same things as in the app', () => {
  assert.ok(app.stamps.length > 40);
  for (const { due: ids, soFar: far, ...done } of app.stamps) {
    assert.deepEqual(due(done), ids, JSON.stringify(done));
    assert.deepEqual(atlas.stamps.map(s => soFar(s.id, done)), far);
  }
  assert.deepEqual(new Set(app.stamps.flatMap(s => s.due)), new Set(atlas.stamps.map(s => s.id)), 'every stamp can be earned');
});

test('the games are called the same on the Games page, on their own pages and on the stamps', () => {
  const code = f => readFileSync(new URL(`../js/${f}.js`, import.meta.url), 'utf8'), games = code('games'), said = JSON.stringify(atlas.passport);
  assert.deepEqual(atlas.passport.pages, ['Flaggle', 'False Flag', 'Orienteering: Europe', 'Orienteering: Asia', 'Orienteering: Africa', 'Orienteering: Americas and oceans', 'The other games', 'The Gauntlet']);
  assert.equal(atlas.passport.pages.length % 2, 0, 'pages come in pairs');
  for (const s of atlas.stamps) if (s.task.includes('False Flag')) assert.equal(atlas.passport.pages[s.page], 'False Flag', s.id);
  assert.deepEqual(atlas.stamps.filter(s => atlas.passport.pages[s.page].startsWith('Orienteering')).map(s => s.id).sort(), [...atlas.regions.map(g => g.id), 'straight', 'world'].sort(), 'a stamp for every map');
  for (const [name, hash, page] of [['Flaggle', '#/flaggle', 'flaggle'], ['True Colours', '#/learn', 'learn'], ['Name That Flag', '#/learn/cards', 'learn'], ['False Flag', '#/learn/pairs', 'pairs'], ['New Nation', '#/generator', 'generator'], ['The Gauntlet', '#/gauntlet', 'gauntlet']]) {
    assert.ok(games.includes(`entry('${hash}', '${name}'`), name);
    assert.ok(code(page).includes(`title: '${name}'`), name);
    const id = hash.split('/').pop();
    assert.ok(games.includes(`, '${id}')`) || games.includes(`, '${id}', `), `${name} does not ask for its patch`);
    assert.ok(readFileSync(new URL(`../../FlagData/games/${id}.webp`, import.meta.url)).length > 1e4, `no patch for ${name}`);
  }
  const tasks = JSON.stringify(atlas.stamps ?? atlas.passport.stamps ?? said);
  for (const name of ['Name That Flag', 'False Flag', 'New Nation', 'The Gauntlet']) assert.ok(tasks.includes(name), name);
  assert.ok(!/flashcard|generator|look-alike/i.test(tasks), 'an old name is left on a stamp');
});

test('stamps keep to their page and clear of each other and of its title', () => {
  const { width: W, scale } = atlas.passport;
  // The outline of a stamp: the tightest ring round everything drawn in it.
  const points = d => {
    const out = [];
    for (const [, c, rest] of d.matchAll(/([MLC])([^MLCZ]*)/g)) {
      const n = rest.match(/-?[\d.]+/g).map(Number);
      for (let i = 0; i < n.length; i += c === 'C' ? 6 : 2) {
        const from = out.at(-1), [p, q, to] = [0, 2, 4].map(j => [n[i + j], n[i + j + 1]]);
        if (c !== 'C') out.push(p);
        else for (const t of [0.25, 0.5, 0.75, 1]) out.push([0, 1].map(k => (1 - t) ** 3 * from[k] + 3 * (1 - t) ** 2 * t * p[k] + 3 * (1 - t) * t * t * q[k] + t ** 3 * to[k]));
      }
    }
    return out;
  };
  const ring = all => {
    const sorted = all.sort((a, b) => a[0] - b[0] || a[1] - b[1]);
    const half = ps => ps.reduce((h, c) => {
      while (h.length > 1 && (h.at(-1)[0] - h.at(-2)[0]) * (c[1] - h.at(-2)[1]) <= (h.at(-1)[1] - h.at(-2)[1]) * (c[0] - h.at(-2)[0])) h.pop();
      return [...h, c];
    }, []).slice(0, -1);
    return [...half(sorted), ...half(sorted.reverse())];
  };
  // Words may hang below the outline. Those that are bent round a ring are inside it.
  const words = m => [[-1, -0.7], [1, -0.7], [1, 0], [-1, 0]].map(([x, y]) => [m.x + x * m.wide / 2, m.y + y * m.size]);
  const placed = (s, [x, y, turn], k) => ring([...s.marks.filter(m => m.d).flatMap(m => points(m.d)), ...s.marks.filter(m => m.t && !m.r).flatMap(words)]).map(([a, b]) => {
    const px = (a - s.w / 2) * k, py = (b - s.h / 2) * k, t = turn * Math.PI / 180;
    return [x + px * Math.cos(t) - py * Math.sin(t), y + px * Math.sin(t) + py * Math.cos(t)];
  });
  // How far apart two outlines are along the direction that parts them best. Below zero they overlap.
  const gap = (a, b) => Math.max(...[a, b].flatMap(p => p.map((from, i) => {
    const to = p[(i + 1) % p.length], [dx, dy] = [to[1] - from[1], from[0] - to[0]], n = Math.hypot(dx, dy) || 1, along = q => q.map(c => (c[0] * dx + c[1] * dy) / n);
    const [m, o] = [along(a), along(b)];
    return Math.max(Math.min(...o) - Math.max(...m), Math.min(...m) - Math.max(...o));
  })));
  for (const [way, k] of [['low', 1], ['tall', scale]]) for (const page of atlas.passport.pages.keys()) {
    const H = atlas.passport[way], all = atlas.stamps.filter(s => s.page === page).map(s => ({ id: s.id, at: placed(s, s[way], k * s.fit) }));
    for (const b of all) {
      for (const [x, y] of b.at) assert.ok(x > 3 && x < W - 3 && y > 28 && y < H - 3, `${b.id} is off the ${way} page at ${x.toFixed()}, ${y.toFixed()}`);
      for (const o of all) if (o !== b) assert.ok(gap(b.at, o.at) > 2, `${b.id} is on top of ${o.id} on the ${way} page, by ${-gap(b.at, o.at).toFixed(1)}`);
    }
  }
});

test('a stamp that is new to the passport is there for those who had already earned it', async () => {
  globalThis.localStorage = { getItem: () => JSON.stringify({ best: { hard: { seconds: 300, mistakes: 2 } }, designs: [{ layout: 'fr', colours: 'ie', emblem: null, turn: 0 }], stamps: { hard: '2026-12-20' }, fresh: [] }), setItem() {} };
  const { progress, onStamps } = await import('../js/progress.js'), heard = [];
  onStamps(ids => heard.push(ids));
  progress.openPassport();
  progress.openPassport();
  assert.deepEqual([progress.stamps, progress.fresh, heard], [{ hard: '2026-12-20', maker: '' }, ['maker'], []]);
  progress.record({ seconds: 40, mistakes: 1 }, 'easy');
  assert.deepEqual(heard, [['easy', 'minute']]);
  assert.match(progress.stamps.easy, /^\d{4}-\d\d-\d\d$/, 'one earned now has its day');
  // Beating a best time shows the stamp of that level again, along with anything else the round earned.
  progress.sawPassport();
  progress.record({ seconds: 50, mistakes: 0 }, 'easy');
  assert.deepEqual([heard.at(-1), progress.best('easy').seconds], [['clean'], 40], 'as fast is not faster');
  progress.record({ seconds: 30, mistakes: 0 }, 'easy');
  assert.deepEqual([heard.at(-1), progress.fresh, progress.best('easy').seconds], [['easy'], ['clean', 'easy'], 30]);
  progress.record({ seconds: 99, mistakes: 0 }, 'easy');
  assert.equal(heard.length, 3, 'a slower round shows nothing');
  // A flawless round is remembered for its level, slower than the best or not, and after a faster one with a mistake.
  assert.deepEqual(levels.map(l => progress.flawless(l.id)), [true, false, false]);
  progress.record({ seconds: 5, mistakes: 1 }, 'easy');
  progress.record({ seconds: 900, mistakes: 0 }, 'hard');
  assert.deepEqual([levels.map(l => progress.flawless(l.id)), progress.best('easy').mistakes, progress.best('hard').mistakes], [[true, false, true], 1, 2]);
  delete globalThis.localStorage;
});

test('the patch of The Gauntlet has a padlock until it is open, and a ribbon once it is cleared', async () => {
  const routes = Object.fromEntries(atlas.regions.slice(0, gauntlet.maps).map(g => [g.id, { seconds: 60, mistakes: 0 }])), hard = { seconds: 300, mistakes: 2 };
  const badge = async (here, n) => {
    globalThis.localStorage = { getItem: () => JSON.stringify(here), setItem() {} };
    return (await import(`../js/progress.js?badge${n}`)).progress;
  };
  assert.deepEqual([(await badge({}, 1)).badge, (await badge({ best: { hard } }, 2)).badge, (await badge({ routes }, 3)).badge], ['padlock', 'padlock', 'padlock']);
  const open = await badge({ best: { hard }, routes }, 4);
  assert.equal(open.badge, null);
  open.recordGauntlet({ seconds: 900, mistakes: 3 });
  assert.equal(open.badge, 'cleared');
  delete globalThis.localStorage;
  for (const id of ['padlock', 'cleared']) assert.ok(readFileSync(new URL(`../../FlagData/games/${id}.webp`, import.meta.url)).length > 1e3, id);
});

test('the top prize is for The Gauntlet, and is taken back from those who won it on Hard', async () => {
  const start = async (here, n) => {
    globalThis.localStorage = { getItem: () => JSON.stringify(here), setItem(k, v) { this.last = JSON.parse(v); } };
    return import(`../js/progress.js?prize${n}`);
  };
  const old = { best: { hard: { seconds: 300, mistakes: 2 } }, stamps: { hard: '2026-12-20', prize: '2026-12-20' }, fresh: ['hard', 'prize'] };
  const { progress, onStamps } = await start(old, 1), heard = [];
  onStamps(ids => heard.push(ids));
  progress.openPassport();
  assert.deepEqual([progress.stamps, progress.fresh, progress.best('hard').seconds], [{ hard: '2026-12-20' }, ['hard'], 300], 'all but that one stays');
  assert.deepEqual([localStorage.last.stamps, localStorage.last.fresh], [{ hard: '2026-12-20' }, ['hard']]);
  assert.equal(progress.recordGauntlet({ seconds: 4000, mistakes: 9 }), true);
  assert.deepEqual([heard, progress.stamped('prize')], [[['prize']], { seconds: 4000, mistakes: 9 }]);
  assert.equal(progress.recordGauntlet({ seconds: 4080, mistakes: 1 }), false, 'as fast is not faster');
  assert.equal(heard.length, 1);
  assert.equal(progress.recordGauntlet({ seconds: 900, mistakes: 0 }), true);
  assert.deepEqual([heard.at(-1), progress.best('hard').seconds], [['prize'], 300], 'stamped again, and none of it counts for the games it is made of');
  // Won there, it is there for good.
  const after = (await start(localStorage.last, 2)).progress;
  after.openPassport();
  assert.ok('prize' in after.stamps);
  // One brought along from the old address is no good either.
  const moved = (await start({}, 3)).progress;
  moved.receive({ ...old, gauntlet: { seconds: 1, mistakes: 0 } });
  moved.openPassport();
  assert.deepEqual([moved.stamps, moved.fresh, moved.gauntlet], [{ hard: '2026-12-20' }, ['hard'], null]);
  delete globalThis.localStorage;
});

test('The Gauntlet opens and plays by the same rules as in the app', () => {
  const g = app.gauntlet;
  assert.deepEqual([gauntlet.chances, gauntlet.times, gauntlet.flags, gauntlet.maps, gauntlet.pairs], [g.chances, g.times, g.flags, g.maps, g.pairs]);
  assert.deepEqual([false, true].map(hard => g.locked[0].map((_, n) => locked(hard, n))), g.locked);
  const run = new Run(atlas.regions[0]), ended = (got, mistakes, isLate = false) => ({ sheet: [], got, mistakes, isLate });
  assert.equal(run.next, 0);
  run.end(ended(25, 4), 300);
  run.end(ended(10, 5), 80);
  assert.deepEqual([run.next, run.left, run.score], [2, 1, null]);
  const lost = Object.assign(new Run(atlas.regions[0]), { rounds: [...run.rounds] });
  const late = Object.assign(new Run(atlas.regions[0]), { rounds: [...run.rounds] });
  late.end(ended(7, 0, true), 90);
  assert.deepEqual([late.isLate, late.isLost, late.left, late.next, late.score], [true, true, 1, null, null], 'time runs out even with a chance left');
  lost.end(ended(3, 1), 20);
  assert.deepEqual([lost.isLost, lost.next, lost.score, lost.got], [true, null, null, 38], 'the tenth mistake ends it, even on the last pair');
  run.end(ended(10, 0), 40);
  assert.deepEqual([run.score, run.next], [{ seconds: 420, mistakes: 9 }, null]);
});

test('a round that runs out of time is lost, whatever is left of its chances', () => {
  const round = new Round(route(atlas.regions[0])), pairs = new PairRound({ limit: 9, closest: true }), [flag, other] = round.flags;
  round.place(flag, flag);
  for (const r of [round, pairs]) { assert.equal(r.isLost, false); r.runOut(); assert.ok(r.isLost); }
  assert.equal(round.place(other, other), false, 'it is over');
  pairs.pick(pairs.questions[0].asked);
  assert.deepEqual([round.got, round.mistakes, pairs.got, round.sheet.filter(m => m.mark === 'missed').length], [1, 0, 0, 9]);
});

test('a full round of False Flag has every pair once, in any order', () => {
  const key = fs => [...fs].sort().join(), all = atlas.pairs.map(p => key([p.a, p.b])).sort(), orders = new Set();
  assert.deepEqual([rules.count, rules.limit, rules.rest, rules.glimpse], [app.pairs.count, app.pairs.limit, app.pairs.rest, app.pairs.glimpse]);
  for (let n = 0; n < 100; n++) {
    const r = new PairRound(), wrong = i => i === 3 || i === 20;
    assert.deepEqual([r.size, r.limit, new Set(r.questions.map(q => q.asked)).size], [rules.count, rules.limit, rules.count]);
    assert.deepEqual(r.questions.map(q => key(q.flags)).sort(), all);
    orders.add(r.questions.map(q => key(q.flags)).join());
    r.questions.forEach((q, i) => {
      r.pick(wrong(i) ? q.flags.find(c => c !== q.asked) : q.asked);
      assert.equal(r.streak, i < 3 ? i + 1 : i < 20 ? i - 3 : i - 20);
    });
    assert.deepEqual([r.got, r.mistakes, r.isOver, r.isLost], [rules.count - 2, 2, true, false]);
  }
  assert.ok(orders.size > 95);
});

test('a best time in False Flag is kept and stamped, and stamped again when it is beaten', async () => {
  globalThis.localStorage = { getItem: () => null, setItem(k, v) { this.last = JSON.parse(v); } };
  const { progress, onStamps } = await import('../js/progress.js?pairs'), heard = [];
  progress.openPassport();
  onStamps(ids => heard.push(ids));
  assert.deepEqual([progress.pairs, progress.flawlessPairs, progress.stamped('spotter')], [null, false, null]);
  assert.equal(progress.recordPairs({ seconds: 200, mistakes: 0 }), true);
  assert.equal(progress.recordPairs({ seconds: 200, mistakes: 1 }), false);
  assert.equal(progress.recordPairs({ seconds: 150, mistakes: 1 }), true);
  assert.deepEqual(heard, [['spotter', 'fool'], ['spotter', 'eagle']]);
  assert.deepEqual([progress.stamped('spotter'), progress.flawlessPairs], [{ seconds: 150, mistakes: 1 }, true], 'flawless whether or not that was the best time');
  assert.deepEqual([localStorage.last.pairs, localStorage.last.cleanPairs], [{ seconds: 150, mistakes: 1 }, true]);
});

test('False Flag has stamps for a whole game, and for what happens on the way', async () => {
  const start = async (here, n) => {
    globalThis.localStorage = { getItem: () => JSON.stringify(here), setItem() {} };
    const { progress, onStamps } = await import(`../js/progress.js?spotting${n}`), heard = [];
    onStamps(ids => heard.push(...ids));
    progress.openPassport();
    return { progress, heard };
  };
  /** Plays a round and says when each stamp came. `wrong` says which answers to get wrong. */
  const play = (at, round, wrong) => round.questions.forEach((q, i) => {
    if (round.isLost) return;
    round.pick(wrong(q, i) ? q.flags.find(c => c !== q.asked) : q.asked);
    const n = at.heard.length;
    at.progress.spotted(round);
    for (const id of at.heard.slice(n)) at[id] = i;
  });
  const chad = q => q.flags.includes('td') && q.flags.includes('ro');

  const one = await start({}, 1), first = new PairRound();
  play(one, first, q => chad(q));
  assert.deepEqual([one.heard.includes('chad'), one.heard.includes('pairs')], [false, true], 'not for mixing them up');
  const second = new PairRound(), i = second.questions.findIndex(chad);
  play(one, second, () => false);
  assert.equal(one.chad, i);

  const two = await start({}, 2);
  play(two, new PairRound(), () => true);
  assert.deepEqual([two.heard, two.plank], [['plank'], app.pairs.limit - 1], 'with the last chance, and no sooner');

  const three = await start({}, 3);
  three.progress.recordPairs({ seconds: 200, mistakes: 0 });
  assert.deepEqual(three.heard, ['spotter', 'fool']);
  three.progress.recordPairs({ seconds: 300, mistakes: app.pairs.limit - 1 });
  assert.deepEqual(three.heard.slice(2), ['dove'], 'a game counts even when it is not the best');
  three.progress.recordPairs({ seconds: 169, mistakes: 1 });
  assert.deepEqual(three.heard.slice(3), ['spotter', 'eagle']);

  // What the best score shows is there for those who played before there were stamps for it.
  const four = await start({ pairs: { seconds: 80, mistakes: 9 }, cleanPairs: true, stamps: { spotter: '2026-12-30' }, fresh: [] }, 4);
  assert.deepEqual([four.progress.fresh, four.heard], [['fool', 'eagle', 'dove'], []]);
  delete globalThis.localStorage;
});

test('ten of the closest pairs, and nobody is asked for twice', () => {
  const close = atlas.pairs.filter(p => p.close).map(p => [p.a, p.b].sort().join());
  assert.equal(close.length, 24);
  for (let i = 0; i < 200; i++) {
    const r = new PairRound({ limit: 2, closest: true }), other = n => r.questions[n].flags.find(c => c !== r.questions[n].asked), [a, b, c] = r.questions.map(q => q.asked);
    assert.deepEqual([r.questions.length, new Set(r.questions.map(q => q.asked)).size], [10, 10]);
    for (const q of r.questions) assert.ok(q.flags.includes(q.asked) && close.includes([...q.flags].sort().join()));
    for (const f of [a, 'nowhere', other(1)]) r.pick(f);
    assert.deepEqual([r.got, r.mistakes, r.picked.length], [1, 1, 2]);
    assert.deepEqual(r.sheet.slice(0, 3), [{ flag: a, said: [], mark: 'right' }, { flag: b, said: [other(1)], mark: 'mixed' }, { flag: c, said: [], mark: 'missed' }]);
    r.pick(other(2));
    r.pick(r.questions[3].asked);
    assert.deepEqual([r.isLost, r.isOver, r.picked.length], [true, false, 3], 'it is over');
  }
});

test('progress brought from the old address adds to what is here, and nothing else gets in', async () => {
  const start = async (here, n) => {
    globalThis.localStorage = { getItem: () => JSON.stringify(here), setItem(k, v) { this.last = JSON.parse(v); } };
    return (await import(`../js/progress.js?${n}`)).progress;
  };
  const design = { layout: 'fr', colours: 'ie', emblem: null, turn: 0 };
  const old = { painted: ['fr', 'ke'], boxes: { de: 3, jp: 1 }, best: { easy: { seconds: 34.6, mistakes: 0 }, hard: { seconds: 300, mistakes: 2 } }, designs: [design], stamps: { easy: '2026-12-20', first: '', clean: '2026-12-20' }, fresh: ['clean'] };

  // To a new address where nothing has been done yet, everything goes over as it was.
  const empty = await start({}, 1);
  empty.receive(old);
  const { came, ...rest } = localStorage.last;
  assert.deepEqual(rest, { ...old, flawless: ['easy'], routes: {}, cleanRoutes: [], pairs: null, cleanPairs: false, gauntlet: null });
  empty.openPassport();
  assert.deepEqual([empty.stamps.hard, 'prize' in empty.stamps, empty.stamps.easy], ['', false, '2026-12-20']);

  // Where there is progress already, the better of the two stays, and what has been seen is not new again.
  const some = await start({ painted: ['ke', 'jp'], boxes: { de: 1, jp: 2 }, best: { easy: { seconds: 50, mistakes: 0 }, hard: { seconds: 200, mistakes: 0 } }, designs: [design], stamps: { easy: '2026-12-26', hard: '2026-12-26', clean: '2026-12-26' }, fresh: [] }, 2);
  some.receive(old);
  assert.deepEqual([some.painted('fr'), some.paintedCount, some.box('de'), some.box('jp'), some.best('easy').seconds, some.best('hard').seconds, some.designs.length], [true, 3, 3, 2, 34.6, 200, 1]);
  assert.deepEqual([some.stamps, some.fresh], [{ easy: '2026-12-20', hard: '2026-12-26', clean: '2026-12-26', first: '' }, []]);
  // One that was flawless stays so when a faster round with a mistake is brought along.
  const neat = await start({ best: { easy: { seconds: 60, mistakes: 0 } } }, 4);
  neat.receive({ best: { easy: { seconds: 20, mistakes: 1 } }, flawless: ['easy', 'medium', 'constructor', 7] });
  assert.deepEqual([neat.best('easy').seconds, localStorage.last.flawless], [20, ['easy']]);

  // The same again changes nothing, even for something that has been taken out since.
  some.toggleDesign(design);
  some.receive(old);
  assert.equal(some.designs.length, 0);

  // Damaged or made-up progress.
  const safe = await start({}, 3);
  for (const bad of [null, 7, 'x', [], { painted: 'fr', boxes: 3, best: [], designs: {}, stamps: 'x', fresh: 1 },
    { painted: ['zz', 4, null], boxes: { zz: 3, fr: 99, de: '3' }, best: { easy: { seconds: 0, mistakes: 0 }, hard: { seconds: 9, mistakes: 10 }, medium: null, extreme: { seconds: 1, mistakes: 0 } },
      designs: [null, { layout: 'zz', colours: 'fr', emblem: null, turn: 0 }, { layout: 'fr', colours: 'fr', emblem: 'zz', turn: 0 }], stamps: { nope: '', easy: '<b>', hard: 5 }, fresh: ['nope'] }]) safe.receive(bad);
  assert.deepEqual([safe.paintedCount, safe.known, safe.learning, safe.best('easy'), safe.best('medium'), safe.best('hard'), safe.designs, safe.stamps, safe.fresh], [0, 0, 0, null, null, null, [], {}, []]);
  delete globalThis.localStorage;
});

test('the figure on the globe hauls just as it does in the app', () => {
  for (const f of app.figure) {
    const ours = posed(f.x, f.t);
    assert.ok(Math.abs(raised(f.x) - f.raised) < 1e-9, `a flag ${f.x} pulls up`);
    assert.deepEqual(ours.map(s => s.length), strokes.map(s => s.points.length).map((n, i) => i === 7 || i === 8 ? 5 : n));
    ours.forEach((s, i) => s.forEach((p, j) => p.forEach((v, k) => assert.ok(Math.abs(v - f.points[i][j][k]) < 1e-9, `stroke ${i}, point ${j}, at ${f.x} pulls`))));
  }
});

test('two figures raise a pair of flags just as they do in the app, and leave them where they belong', () => {
  const cell = { x: 20, y: 6, w: 335, h: 288 }, flag = { x: 24, y: 50, w: 320, h: 190 };
  const at = (t, second) => { const s = scene(t, cell, flag, second); return { ...s, flag: ['x', 'y', 'w', 'h'].map(k => s.flag[k]) }; };
  assert.ok([false, true].every((second, i) => Math.abs(dried(second) - app.raisingEnds[i]) < 1e-9));
  assert.deepEqual(TRAILS, app.trails);
  for (const { t, second, ...theirs } of app.raising) {
    const ours = at(t, second);
    for (const k in theirs) [ours[k]].flat().forEach((v, i) => assert.ok(Math.abs(v - [theirs[k]].flat()[i]) < 1e-9, `${k} after ${t} seconds`));
  }
  assert.notEqual(at(0.8, true).x, at(0.8, false).x, 'they are not copies of each other');
  for (const second of [false, true]) {
    const end = at(dried(second), second);
    assert.deepEqual([end.flag, end.dry, end.gone], [[24, 50, 320, 190], 1, 1], 'it ends as the real flag, with nobody left standing');
    assert.ok(at(0, second).flag[1] - at(1, second).flag[1] > 60, 'it goes up a good way');
    // Nothing jumps. From one sixtieth of a second to the next, no edge of the flag moves by more than a few points, or changes its speed abruptly.
    const edges = Array.from({ length: Math.ceil(dried(second) * 60) + 1 }, (_, i) => at(i / 60, second).flag), step = (i, k) => edges[i][k] - edges[i - 1][k];
    for (let i = 2; i < edges.length; i++) for (const k of [0, 1, 2, 3]) {
      assert.ok(Math.abs(step(i, k)) < 8 && Math.abs(step(i, k) - step(i - 1, k)) < 1.6, `edge ${k} jumps at frame ${i}`);
    }
  }
});

test('every country has a place on the globe, and a quarter step aside from far off', () => {
  const places = read('../../build/web/data/globe/places.json'), long = p => Math.hypot(...p);
  assert.deepEqual(places.map(p => p.code).sort(), atlas.countries.map(c => c.code).sort());
  assert.equal(places.filter(p => !p.far).length, 49);
  assert.ok(places.find(p => p.code === 'ki').far, 'the opening ends with the flag it began with');
  for (const p of places) {
    for (const v of [p.home, p.near, p.far ?? p.near]) assert.ok(Math.abs(long(v) - 1) < 1e-3, p.code);
    assert.ok([p.inks, p.night].every(k => k.length === 4 && k.every(h => /^#[0-9a-f]{6}$/.test(h))), p.code);
  }
  // Nobody stands on anyone else.
  const apart = list => Math.min(...list.flatMap((a, i) => list.slice(i + 1).map(b => long(a.map((v, k) => v - b[k])))));
  assert.ok(apart(places.map(p => p.home)) > 0.02);
  assert.ok(apart(places.map(p => p.near)) > 0.08);
  assert.ok(apart(places.flatMap(p => p.far ? [p.far] : [])) > 0.12);
});

test('in the opening the name stands clear of the globe, on any screen', () => {
  for (const [W, H] of [[320, 568], [390, 844], [440, 956], [744, 1133], [844, 390], [1024, 1366], [1280, 800], [2560, 1300]]) {
    const p = layout(W, H), capitals = p.base.y - p.word * 0.33; // the height of the H, for the width of the word
    assert.ok(capitals > p.y + p.across, `${W} × ${H}: the name is below the globe`);
    assert.ok(p.y >= 0 && p.base.y + p.word * 0.08 < H && p.x >= 0 && p.word < W, `${W} × ${H}: all of it is on the page`);
  }
});

test('the globe turns under a finger, and stays where there are flags', () => {
  const p = point(HOME.lat, HOME.lon);
  assert.ok(Math.abs(latitude(p) - HOME.lat) < 1e-9 && Math.abs(longitude(p) - HOME.lon) < 1e-9);
  assert.ok(degrees(0, 390, 760) > degrees(0.5, 390, 760) && degrees(0.5, 390, 760) > degrees(1, 390, 760), 'slower when closer');
  assert.ok(pinch(2, 390, 760) > 0 && pinch(0.5, 390, 760) < 0 && Math.abs(pinch(1, 390, 760)) < 1e-9);
  // Past 1 you go on getting closer, without a jump, and the figures shrink on the ball by just as much.
  const same = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} is not ${b}`);
  for (const [W, H] of [[390, 760], [1280, 740]]) for (const z of [1, 1.2, CLOSEST]) same(degrees(z, W, H), degrees(1, W, H) * small(z));
  same(small(1), 1);
  assert.ok(small(CLOSEST) < 0.4);
  for (const z of [0, 0.5, 1, CLOSEST]) assert.ok(south(z) < HOME.lat && north(z) > HOME.lat && south(z) > -60 && north(z) < 80);
});

test('you can get closest where countries are small', () => {
  const places = read('../../build/web/data/globe/places.json'), near = code => { const p = places.find(p => p.code === code).home; return closest(places, latitude(p), longitude(p)); };
  for (const code of ['si', 'me', 'lu', 'sm', 'ag', 'gm']) assert.equal(near(code), CLOSEST, code);
  for (const code of ['ca', 'ru', 'au', 'br']) assert.ok(near(code) >= 1 && near(code) < 1.15, `${code}: ${near(code)}`);
  assert.equal(closest(places, 35, -40), 1, 'nor is there anything to see in the middle of the Atlantic');
});

test('the coast comes with the page, and the borders with the flags', () => {
  const app = readFileSync(new URL('../../build/web/js/app.js', import.meta.url), 'utf8'), sw = readFileSync(new URL('../../build/web/sw.js', import.meta.url), 'utf8');
  assert.ok(sw.includes("'land'"));
  for (const f of ['border-a', 'border-b']) assert.ok(app.includes(`'${f}'`), f);
  for (const f of ['land', 'border-a', 'border-b']) assert.equal(readFileSync(new URL(`../../build/web/data/globe/${f}.webp`, import.meta.url)).toString('latin1', 8, 12), 'WEBP', f);
});

test('the About page has its words, and sources for every flag', () => {
  const s = read('../../build/web/data/sources.json'), link = l => l.title && new URL(l.url).protocol === 'https:';
  assert.ok(s.about.length && s.about.every(a => a.title && a.text && (!a.link || link(a.link))));
  assert.deepEqual(s.by, { title: 'Ethan Illingworth', url: 'https://github.com/ethanill/hoist', about: 'Built by' });
  assert.ok(s.main.length && s.main.every(m => m.about && link(m)));
  assert.deepEqual(Object.keys(s.flags).sort(), atlas.countries.map(c => c.code).sort());
  assert.ok(Object.values(s.flags).every(ls => ls.length && ls.every(link)));
  // The sections that are not in that file are called the same in both versions, and the long list is inside the references, closed to begin with.
  const [site, own] = ['../js/about.js', '../../Hoist/Views/AboutView.swift'].map(f => readFileSync(new URL(f, import.meta.url), 'utf8'));
  for (const text of ['References', 'Flag by flag', 'What was read for each flag, besides the World Factbook.']) assert.ok(site.includes(`'${text}'`) && own.includes(`"${text}"`), text);
  assert.match(site, /'References'\)[^;]+byFlag\(/);
  assert.ok(site.includes("h('details.by-flag', {") && !/\bopen: true/.test(site));
  assert.ok(own.includes('var open = false'));
});

test('the way in to any country runs into the globe without a jump, and ends at that country', () => {
  const places = read('../../build/web/data/globe/places.json'), long = p => Math.hypot(...p), apart = (a, b) => long(a.map((v, i) => v - b[i]));
  const w = Object.assign(Object.create(World.prototype), { hero: places.findIndex(p => p.code === 'ki'), men: places.map((p, i) => ({ i, code: p.code, home: p.home, near: p.near, far: p.far ?? p.near })), draw(v) { this.seen = v; } });
  for (const [W, H] of [[390, 760], [1280, 740]]) for (const m of w.men) {
    const to = { lat: Math.min(Math.max(latitude(m.home), south(0.66)), north(0.66)), lon: longitude(m.home), zoom: 0.66 }, see = t => { w.raising(m.i, t, to, { time: t, W, H, dark: false }); return w.seen; };
    const a = see(WHOLE - 1e-7), b = see(WHOLE);
    for (const k of ['eye', 'at', 'up']) assert.ok(apart(a[k], b[k]) < 1e-4, `${m.code}: ${k} jumps from ${a[k]} to ${b[k]}`);
    for (const k of ['lift', 'span', 'leave', 'star', 'live', 'big', 'home', 'sink', 'focus', 'lean', 'stature', 'upright', 'loose', 'sparse', 'wash', 'grow', 'thick', 'rope']) assert.ok(Math.abs(a[k] - b[k]) < 1e-4, `${m.code}: ${k} jumps from ${a[k]} to ${b[k]}`);
    for (const o of w.men) { const x = a.act(o), y = b.act(o); for (const k of ['up', 'drawn', 'pole', 'wet', 'strength']) assert.ok(Math.abs(x[k] - y[k]) < 1e-4, `${m.code}: ${k} of ${o.code} jumps from ${x[k]} to ${y[k]}`); }
    for (let t = 0; t < THERE; t += 0.05) assert.ok(long(see(t).eye) > 1.02, `${m.code}: under the ground at ${t}`);
    const last = see(THERE);
    w.held({ ...to, star: m.i, focus: 1 }, { time: 0, W, H });
    assert.ok(apart(last.eye, w.seen.eye) < 1e-6 && last.star === m.i && last.focus === 1, `${m.code}: it ends where a touch would have gone`);
    assert.ok(Math.abs(longitude(last.eye.map(v => v / long(last.eye))) - longitude(m.home)) < 1e-6, `${m.code}: it faces you`);
  }
});

test('leaving a game is warned about in the same words as in the app, with a way to start again', () => {
  const read = f => readFileSync(new URL(`../../${f}`, import.meta.url), 'utf8').replaceAll('\\n', ' ');
  const [app, site] = [['Playing', 'GauntletView', 'FalseFlagGame'].map(f => read(`Hoist/Views/${f}.swift`)).join(''), read('web/js/playing.js') + read('web/js/gauntlet.js') + read('web/js/pairs.js')];
  for (const words of ['Leave this round?', 'This round will be lost. The clock is still ticking.', 'Leave The Gauntlet?',
    'This run will be lost, and the next one starts from round one.', 'Restart', 'Leave', 'Keep playing']) {
    assert.ok(app.includes(`"${words}"`), `the app does not say "${words}"`);
    assert.ok(site.includes(`'${words}'`), `the site does not say "${words}"`);
  }
  // What The Gauntlet says when it is over, and between its rounds.
  for (const words of ['Out of time', 'Out of chances', 'spotted', 'You picked', 'Your fastest round yet.', 'Three rounds, ten chances. Tick tock.']) {
    assert.ok(app.includes(words) && site.includes(words), words);
  }
  for (const [game, script] of [['Flaggle'], ['Orienteering'], ['Gauntlet'], ['FalseFlag', 'pairs']]) {
    const file = readdirSync(new URL('../../Hoist/Views/', import.meta.url)).find(f => f === `${game}Game.swift` || f === `${game}View.swift`);
    assert.match(read(`Hoist/Views/${file}`), /\.warnsBeforeLeaving\(\s*\$asking,.*\s+restart: \w+/, `${game} in the app`);
    assert.match(read(`web/js/${script ?? game.toLowerCase()}.js`), /\bwarn\(\{ el, .*\bagain\b/, `${game} on the site`);
  }
});

test('every script is asked for at once, and all that the games need is kept for use without a connection', () => {
  const site = f => new URL(`../../build/web/${f}`, import.meta.url), all = (dir, end) => readdirSync(site(dir)).filter(f => f.endsWith(end)).map(f => `${dir}/${f}`);
  const scripts = all('js', '.js'), page = readFileSync(site('index.html'), 'utf8');
  assert.deepEqual([...page.matchAll(/rel="modulepreload" href="([^"]+)"/g)].map(m => m[1]).sort(), scripts.sort());
  // Its list, worked out as the browser does.
  const kept = new Function('self', `${readFileSync(site('sw.js'), 'utf8')}\nreturn SHELL;`)({ addEventListener() {} });
  for (const f of [...scripts, ...['games', 'levels', 'gauntlet'].flatMap(d => all(`data/${d}`, '.webp'))]) assert.ok(kept.includes(f), `${f} is not kept`);
  assert.deepEqual(kept.filter((f, i) => !existsSync(site(f)) || kept.indexOf(f) !== i), [], 'each is there, once');
});

test('every name that a script asks another for is there, and is used', () => {
  const code = Object.fromEntries(readdirSync(new URL('../js/', import.meta.url)).map(f => [f, readFileSync(new URL(`../js/${f}`, import.meta.url), 'utf8')]));
  for (const [f, text] of Object.entries(code)) for (const [line, names, from] of text.matchAll(/^import \{ (.+) \} from '\.\/(.+)';.*$/gm)) {
    for (const [name, own = name] of names.split(', ').map(n => n.split(' as '))) {
      assert.match(code[from], new RegExp(`^export (async )?(const|let|function|class) (.*[ ,])?${name}\\b|^export const .*, ${name} = `, 'm'), `${f} asks ${from} for ${name}`);
      assert.ok(new RegExp(`\\b${own}\\b`).test(text.replaceAll(line, '')), `${f} never uses ${own}`);
    }
  }
});

test('the page may only load what is on the site itself', () => {
  const page = readFileSync(new URL('../index.html', import.meta.url), 'utf8'), rules = page.match(/Content-Security-Policy" content="([^"]+)"/)[1];
  assert.match(rules, /default-src 'self'/);
  assert.doesNotMatch(rules, /unsafe|https?:|\*/);
  assert.doesNotMatch(page, /<script(?![^>]* src=)|<style|\sstyle=|\son\w+=/, 'nothing that the policy would block');
});

test('damaged progress costs only what was damaged', async () => {
  const { mend } = await import('../js/progress.js?damaged');
  const empty = mend(null), best = { easy: { seconds: 41.5, mistakes: 1 } };
  for (const bad of ['', 5, [], 'text', undefined, true]) assert.deepEqual(mend(bad), empty);
  const good = { ...empty, painted: ['fr'], boxes: { jp: 2 }, best, stamps: { easy: '2026-12-28', first: '' }, routes: { baltic: { seconds: 34, mistakes: 0 } }, came: 7 };
  assert.deepEqual(mend(good), good, 'nothing is lost from what is as it should be');
  assert.deepEqual(mend({ ...good, painted: null, designs: [null, 5], fresh: {}, gauntlet: 'won' }), { ...good, painted: [] });
  assert.deepEqual(mend({ ...good, best: { ...best, hard: null, medium: { seconds: 'x' } }, boxes: { jp: 2, fr: null }, routes: 3 }), { ...good, routes: {} });
});

/** A worker of the site in a browser that is made up: `stores` is what is kept, and `net` what the server has. */
function worker(version, stores, net) {
  const on = {}, home = 'https://x.test/', full = u => new URL(u.url ?? u, home).href.replace(/\?.*/, '');
  const reply = u => full(u) in net ? { ok: true, type: 'basic', body: net[full(u)], clone() { return this; } } : { ok: false };
  const store = files => ({
    match: async u => files.get(full(u)), put: async (u, r) => void files.set(full(u), r),
    addAll: async us => us.forEach(u => files.set(full(u), reply(u))),
  });
  const caches = {
    open: async k => store(stores.get(k) ?? stores.set(k, new Map()).get(k)), keys: async () => [...stores.keys()], delete: async k => stores.delete(k),
    match: async u => [...stores.values()].map(f => f.get(full(u))).find(Boolean),
  };
  const source = readFileSync(new URL('../sw.js', import.meta.url), 'utf8').replace('hoist-VERSION', `hoist-${version}`).replace("'PARTS'", "'js/app.js'");
  new Function('self', 'caches', 'fetch', 'location', 'Request', source)({ addEventListener: (n, f) => on[n] = f, skipWaiting() {}, clients: { claim() {} } },
    caches, async r => { if (!net) throw Error('offline'); return reply(r); }, new URL(home), class { constructor(u) { this.url = u; } });
  const send = async (name, more) => {
    let answer;
    const waits = [];
    on[name]({ waitUntil: w => waits.push(w), respondWith: r => answer = r, ...more });
    const r = await answer;
    await Promise.all(waits);
    return r;
  };
  return { send, ask: (path, mode = 'no-cors') => send('fetch', { request: { method: 'GET', url: home + path, mode } }), offline() { net = null; } };
}

test('a page that is open while the site is updated keeps its files', async () => {
  const stores = new Map(), at = files => Object.fromEntries(files.map(f => [`https://x.test/${f}`, f]));
  const old = worker('a', stores, at(['', 'js/app.js', 'data/patch.png']));
  await old.send('install');
  await old.send('activate');
  await old.ask('', 'navigate');
  assert.equal((await old.ask('data/patch.png')).body, 'data/patch.png');
  const now = worker('b', stores, at(['', 'js/app.js', 'data/patch.webp']));
  await now.send('install');
  await now.send('activate');
  assert.equal((await now.ask('data/patch.png')).body, 'data/patch.png', 'it is gone from the server, but the open page still needs it');
  assert.equal((await now.ask('data/other.png')).ok, false);
  await now.ask('?again', 'navigate');
  assert.deepEqual([...stores.keys()], ['hoist-b'], 'once there is a page of the new version, the old files are cleared away');
  now.offline();
  assert.equal((await now.ask('js/app.js')).body, 'js/app.js', 'and it works without a connection');
  assert.equal((await now.ask('', 'navigate')).ok, true);
});

test('no two parts of the site style the same class by accident', () => {
  const css = readFileSync(new URL('../style.css', import.meta.url), 'utf8').replace(/\/\*[^]*?\*\//g, '');
  const own = [...css.matchAll(/^\.([a-z-]+) \{/gm)].map(m => m[1]);
  assert.deepEqual(own.filter((c, i) => own.indexOf(c) !== i), [], 'each of these has two rules of its own');
});

test('a chance that is left is a dove, and one that is gone is a Jolly Roger', () => {
  const { left, lost } = atlas.chances, cloth = 'M0 0L48 0 48 32 0 32Z';
  assert.deepEqual([left[0].d, lost[0].d], [cloth, cloth]);
  assert.notEqual(left[0].c, lost[0].c);
  assert.deepEqual([left.length, lost.length], [3, 2], 'the dove has a branch in its beak');
  for (const { c, d } of [...left, ...lost]) {
    assert.match(c, /^#[0-9a-f]{6}$/);
    assert.match(d, /^(M[\d .]+([LC][\d .]+)+Z)+$/, 'only what both versions can read');
    const n = d.match(/[\d.]+/g).map(Number);
    assert.ok(n.length % 2 === 0 && n.every((v, i) => v <= (i % 2 ? 32 : 48)), 'it stays on the cloth');
  }
});
