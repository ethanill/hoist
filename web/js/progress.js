// Everything the site remembers between visits, kept on this device only.
import { atlas } from './atlas.js';
import { levels, locked } from './round.js';
import { due } from './stamps.js';

const KEY = 'progress';
// stamps: each stamp in the passport, with the day it was earned as 2026-12-26. Empty for one earned before days were kept.
// fresh: stamps that have not been seen in the passport yet.
// flawless: the levels that have been finished without a mistake, whether or not that was the best time.
// routes: the best score on each map of Orienteering. cleanRoutes: the maps that have been finished without a mistake.
// gauntlet: the best score in The Gauntlet.
// came: a fingerprint of the progress last brought from the old address, which may be handed over again and again.
let saved = { painted: [], boxes: {}, best: {}, designs: [], stamps: null, fresh: [], flawless: [], routes: {}, cleanRoutes: [], gauntlet: null };
try { saved = { ...saved, ...JSON.parse(localStorage.getItem(KEY) ?? '{}') }; } catch { /* no storage, or damaged */ }

function keep() {
  try { localStorage.setItem(KEY, JSON.stringify(saved)); } catch { /* private browsing: lasts until the tab closes */ }
}
const same = (a, b) => a.layout === b.layout && a.colours === b.colours && a.emblem === b.emblem && a.turn === b.turn;

/** Three right in a row counts as known. */
const KNOWN = 3;
/** Each mistake costs ten seconds, so guessing is never the fast way through. */
export const total = s => s.seconds + s.mistakes * 10;

export const progress = {
  painted: code => saved.painted.includes(code),
  get paintedCount() { return saved.painted.length; },
  markPainted(code) { if (!saved.painted.includes(code)) { saved.painted.push(code); keep(); stampWhatIsDue(); } },

  box: code => saved.boxes[code] ?? 0,
  get learning() { return Object.values(saved.boxes).filter(b => b > 0 && b < KNOWN).length; },
  get known() { return Object.values(saved.boxes).filter(b => b >= KNOWN).length; },
  answer(code, knew) { saved.boxes[code] = knew ? Math.min(KNOWN, this.box(code) + 1) : 0; keep(); stampWhatIsDue(); },

  // Best scores are saved under the name of the level. 6, 15 and 50 belonged to levels with other rules.
  best: level => saved.best[level] ?? null,
  /** A best time without a mistake counts too, as only that was saved at first. */
  flawless: level => saved.flawless.includes(level) || saved.best[level]?.mistakes === 0,
  /** True when this is a new best. */
  record(score, level) {
    keepFlawless(level, score);
    const old = saved.best[level], isBest = !old || total(score) < total(old);
    if (isBest) { saved.best[level] = score; keep(); }
    // The stamp of a level shows the best time, so a better one is stamped again, for the reader to see.
    stampWhatIsDue({ round: { level, score } }, isBest && old ? [level] : []);
    return isBest;
  },

  // Orienteering, by the name of the map.
  route: id => saved.routes[id] ?? null,
  flawlessRoute: id => saved.cleanRoutes.includes(id),
  /** True when this is a new best. */
  recordRoute(score, id) {
    const old = saved.routes[id], isBest = !old || total(score) < total(old);
    if (score.mistakes === 0 && !this.flawlessRoute(id)) saved.cleanRoutes.push(id);
    if (isBest) saved.routes[id] = score;
    keep();
    // The stamp of a map shows the best time, as that of a level does.
    stampWhatIsDue({}, isBest && old ? [id] : []);
    return isBest;
  },

  // The Gauntlet
  get gauntlet() { return saved.gauntlet; },
  /** What is still to be done before it opens, or null once it is open. */
  get locked() { return locked(!!saved.best.hard, Object.keys(saved.routes).length); },
  /** What goes over its patch: a padlock until it is open, and a ribbon once it has been finished. */
  get badge() { return this.locked ? 'padlock' : saved.gauntlet && 'cleared'; },
  /** True when this is a new best. */
  recordGauntlet(score) {
    const old = saved.gauntlet, isBest = !old || total(score) < total(old);
    if (isBest) { saved.gauntlet = score; keep(); }
    // Its stamp shows the best time, as that of a level does.
    stampWhatIsDue({}, isBest && old ? ['prize'] : []);
    return isBest;
  },

  get designs() { return saved.designs; },
  hasDesign: r => saved.designs.some(d => same(d, r)),
  toggleDesign(r) {
    saved.designs = this.hasDesign(r) ? saved.designs.filter(d => !same(d, r)) : [r, ...saved.designs];
    keep();
    stampWhatIsDue();
  },

  // The passport
  get done() { return { painted: saved.painted, known: this.known, designs: saved.designs.length, best: saved.best, routes: Object.keys(saved.routes), cleanRoutes: saved.cleanRoutes, gauntlet: !!saved.gauntlet }; },
  get stamps() { return saved.stamps ?? {}; },
  /** The time to go on a stamp, if it is one that shows a best time. */
  stamped: id => (id === 'prize' ? saved.gauntlet : saved.best[id] ?? saved.routes[id]) ?? null,
  get fresh() { return saved.fresh; },
  sawPassport() { if (saved.fresh.length) { saved.fresh = []; keep(); } },
  /** Look-alikes told apart since the last miss. */
  ran(run) { stampWhatIsDue({ run }); },
  /**
   * Adds progress brought from the site's old address, keeping the better of the two. Call once the flags are loaded, and
   * before `openPassport`. It comes by way of a link, so nothing is taken from it that this site could not have saved itself.
   */
  receive(more) {
    const text = JSON.stringify(more), came = [...text].reduce((n, c) => Math.imul(n ^ c.codePointAt(0), 16777619) >>> 0, 2166136261);
    if (!more || typeof more !== 'object' || saved.came === came) return;
    const entries = o => (o && typeof o === 'object' ? Object.entries(o) : []), list = l => (Array.isArray(l) ? l : []);
    const whole = (n, most) => Number.isInteger(n) && n >= 0 && n <= most, flag = c => atlas.byCode.has(c), stamp = id => atlas.stamps.some(s => s.id === id);
    const was = this.stamps, won = new Set();

    saved.painted = [...new Set([...saved.painted, ...list(more.painted).filter(flag)])];
    for (const [c, b] of entries(more.boxes)) if (flag(c) && whole(b, KNOWN)) saved.boxes[c] = Math.max(this.box(c), b);
    for (const [id, s] of entries(more.best)) {
      const level = levels.find(l => l.id === id);
      if (!level || !Number.isFinite(s?.seconds) || s.seconds <= 0 || !whole(s.mistakes, level.limit - 1)) continue;
      keepFlawless(id, s);
      if (!saved.best[id] || total(s) < total(saved.best[id])) { saved.best[id] = { seconds: s.seconds, mistakes: s.mistakes }; won.add(id); }
    }
    // A level cannot have been finished without a mistake if it has not been finished.
    for (const { id } of levels) if (list(more.flawless).includes(id) && saved.best[id] && !saved.flawless.includes(id)) saved.flawless.push(id);
    for (const r of list(more.designs)) {
      if (!r || !(r.layout in atlas.kit) || !(r.colours in atlas.kit) || !(r.emblem === null || atlas.kit[r.emblem]?.motif > 0) || !whole(r.turn, 2 ** 32)) continue;
      if (!this.hasDesign(r)) saved.designs.push({ layout: r.layout, colours: r.colours, emblem: r.emblem, turn: r.turn });
    }
    const theirs = entries(more.stamps).filter(([id, day]) => stamp(id) && /^(\d{4}-\d\d-\d\d)?$/.test(day));
    if (theirs.length) {
      // The stamp of a level has the day of the best time.
      saved.stamps = { ...was, ...Object.fromEntries(theirs.map(([id, day]) => [id, (won.has(id) ? day || was[id] : was[id] || day) || ''])) };
      saved.fresh = [...new Set([...saved.fresh, ...list(more.fresh).filter(id => id in saved.stamps && !(id in was))])];
    }
    saved.came = came;
    keep();
  },
  /** Call once the flags are loaded. What was done before there was a passport, or a stamp for it, counts too, but nobody knows the day. */
  openPassport() {
    // The top prize was once for finishing Flaggle on Hard. It is for The Gauntlet now, and has to be won there.
    if (!saved.gauntlet && (saved.fresh.includes('prize') || 'prize' in this.stamps)) {
      delete saved.stamps?.prize;
      saved.fresh = saved.fresh.filter(id => id !== 'prize');
      keep();
    }
    const ids = due(this.done).filter(id => !(id in this.stamps));
    if (saved.stamps && !ids.length) return;
    Object.assign(saved, { stamps: { ...saved.stamps, ...Object.fromEntries(ids.map(id => [id, ''])) }, fresh: [...saved.fresh, ...ids] });
    keep();
  },
};

/** Call before a new best takes the place of the old one, which may have been the flawless round. */
function keepFlawless(level, score) {
  if ((score.mistakes === 0 || progress.flawless(level)) && !saved.flawless.includes(level)) { saved.flawless.push(level); keep(); }
}

/** Hears about stamps as they are earned. */
let tell = () => {};
export const onStamps = f => { tell = f; };

function put(ids, day = new Date()) {
  const text = [day.getFullYear(), day.getMonth() + 1, day.getDate()].map(n => String(n).padStart(2, '0')).join('-');
  for (const id of ids) { saved.stamps[id] = text; if (!saved.fresh.includes(id)) saved.fresh.push(id); }
  keep();
}
/** `again` are stamps the reader has already, which are stamped anew. */
function stampWhatIsDue(more, again = []) {
  if (!saved.stamps) progress.openPassport();
  const ids = [...again, ...due({ ...progress.done, ...more }).filter(id => !(id in saved.stamps))];
  if (!ids.length) return;
  put(ids);
  tell(ids);
}
