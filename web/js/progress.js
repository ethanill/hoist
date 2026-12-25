// Everything the site remembers between visits, kept on this device only.
const KEY = 'progress', fresh = () => ({ painted: [], boxes: {}, best: {}, designs: [] });
let saved = fresh();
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
  markPainted(code) { if (!saved.painted.includes(code)) { saved.painted.push(code); keep(); } },

  box: code => saved.boxes[code] ?? 0,
  get learning() { return Object.values(saved.boxes).filter(b => b > 0 && b < KNOWN).length; },
  get known() { return Object.values(saved.boxes).filter(b => b >= KNOWN).length; },
  answer(code, knew) { saved.boxes[code] = knew ? Math.min(KNOWN, this.box(code) + 1) : 0; keep(); },

  // Best scores are saved under the name of the level. 6, 15 and 50 belonged to levels with other rules.
  best: level => saved.best[level] ?? null,
  /** True when this is a new best. */
  record(score, level) {
    const old = saved.best[level];
    if (old && total(old) <= total(score)) return false;
    saved.best[level] = score;
    keep();
    return true;
  },

  get designs() { return saved.designs; },
  hasDesign: r => saved.designs.some(d => same(d, r)),
  toggleDesign(r) {
    saved.designs = this.hasDesign(r) ? saved.designs.filter(d => !same(d, r)) : [r, ...saved.designs];
    keep();
  },
};
