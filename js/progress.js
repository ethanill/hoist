// Everything the site remembers between visits, kept on this device only.
import { due } from './stamps.js';

const KEY = 'progress';
// stamps: each stamp in the passport, with the day it was earned as 2026-12-26. Empty for one earned before days were kept.
// fresh: stamps that have not been seen in the passport yet.
let saved = { painted: [], boxes: {}, best: {}, designs: [], stamps: null, fresh: [] };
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
  /** True when this is a new best. */
  record(score, level) {
    const old = saved.best[level], isBest = !old || total(score) < total(old);
    if (isBest) { saved.best[level] = score; keep(); }
    stampWhatIsDue({ round: { level, score } });
    // The stamp of a level shows the best time, so a better one is stamped again.
    if (isBest && old) put([level]);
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
  get done() { return { painted: saved.painted, known: this.known, designs: saved.designs.length, best: saved.best }; },
  get stamps() { return saved.stamps ?? {}; },
  get fresh() { return saved.fresh; },
  sawPassport() { if (saved.fresh.length) { saved.fresh = []; keep(); } },
  /** Look-alikes told apart since the last miss. */
  ran(run) { stampWhatIsDue({ run }); },
  /** Call once the flags are loaded. What was done before there was a passport, or a stamp for it, counts too, but nobody knows the day. */
  openPassport() {
    const ids = due(this.done).filter(id => !(id in this.stamps));
    if (saved.stamps && !ids.length) return;
    Object.assign(saved, { stamps: { ...saved.stamps, ...Object.fromEntries(ids.map(id => [id, ''])) }, fresh: [...saved.fresh, ...ids] });
    keep();
  },
};

/** Hears about stamps as they are earned. */
let tell = () => {};
export const onStamps = f => { tell = f; };

function put(ids, day = new Date()) {
  const text = [day.getFullYear(), day.getMonth() + 1, day.getDate()].map(n => String(n).padStart(2, '0')).join('-');
  for (const id of ids) { saved.stamps[id] = text; if (!saved.fresh.includes(id)) saved.fresh.push(id); }
  keep();
}
function stampWhatIsDue(more) {
  if (!saved.stamps) progress.openPassport();
  const ids = due({ ...progress.done, ...more }).filter(id => !(id in saved.stamps));
  if (!ids.length) return;
  put(ids);
  tell(ids);
}
