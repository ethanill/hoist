// The rules of one round of Flaggle or Orienteering, with no drawing in it.
import { atlas } from './atlas.js';
import { chance, shuffled } from './random.js';

/** `limit` is how many mistakes end a round early, so that guessing at everything gets nowhere. */
export const levels = [
  { id: 'easy', count: 10, limit: 5, name: 'Easy', pool: 'the 99 most populous countries', note: 'Picked at random from the 99 most populous countries' },
  { id: 'medium', count: 25, limit: 10, name: 'Medium', pool: 'the 148 most populous countries', note: 'Spread evenly across the 148 most populous countries' },
  { id: 'hard', count: 25, limit: 10, name: 'Hard', pool: 'the 50 least populous countries', note: 'Picked at random from the 50 least populous countries' }];
/** A round of Orienteering, on one of its maps. It plays by the rules of an easy round of Flaggle. */
export const route = region => ({ ...region, count: 10, limit: 5 });

/**
 * The flags a round is dealt from, most populous first. It takes the same number from each group, so the 25 small
 * groups of the medium level spread a round over the whole range.
 */
export function groups({ id, count, codes }) {
  if (codes) return [codes]; // a map of Orienteering
  const ranked = [...atlas.countries].sort((a, b) => b.population - a.population || (a.code < b.code ? -1 : 1)).map(c => c.code), n = ranked.length;
  if (id === 'easy') return [ranked.slice(0, Math.ceil(n / 2))];
  if (id === 'hard') return [ranked.slice(-50)];
  const most = Math.ceil(n * 3 / 4), at = i => Math.floor(i * most / count);
  return Array.from({ length: count }, (_, i) => ranked.slice(at(i), at(i + 1)));
}

const plain = code => atlas.byCode.get(code).spokenName.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
/** In the order a reader would look for them: by the name as it is shown, accents aside. */
export const aToZ = codes => codes.map(c => [plain(c), c]).sort((a, b) => (a[0] < b[0] ? -1 : 1)).map(x => x[1]);

export class Round {
  constructor(level, rng = chance) {
    const from = groups(level), picked = [];
    from.forEach((group, i) => {
      for (const code of shuffled(group, rng)) {
        if (picked.length === Math.floor(level.count * (i + 1) / from.length)) break;
        // So close that no round ever has both.
        if (!atlas.twins.some(t => t.includes(code) && t.some(x => picked.includes(x)))) picked.push(code);
      }
    });
    this.flags = shuffled(picked, rng);
    this.names = aToZ(this.flags);
    this.matched = new Set();
    this.mixups = [];
    this.limit = level.limit;
  }
  get isOver() { return !this.names.length; }
  get isLost() { return this.mixups.length >= this.limit; }

  /** Tries a name on a flag. A wrong try is remembered so it can be shown at the end. */
  place(name, flag) {
    if (this.isLost || !this.names.includes(name) || this.matched.has(flag)) return false;
    if (name !== flag) { this.mixups.push({ name, flag }); return false; }
    this.matched.add(flag);
    this.names = this.names.filter(n => n !== name);
    return true;
  }

  /** How each flag went, in the order they were laid out, with the wrong names that were tried on it. */
  get sheet() {
    return this.flags.map(flag => {
      const said = [...new Set(this.mixups.filter(m => m.flag === flag).map(m => m.name))];
      return { flag, said, mark: said.length ? 'mixed' : this.matched.has(flag) ? 'right' : 'missed' };
    });
  }
}

export const GAP = 8;
/** Finds the biggest flag size at which every flag fits on screen at once. */
export function boardFrames(count, W, H) {
  if (W <= 0 || H <= 0) return Array.from({ length: count }, () => ({ x: 0, y: 0, w: 0, h: 0 }));
  let c = 1, w = 0;
  for (let n = 1; n <= Math.max(1, Math.min(count, 12)); n++) {
    const rows = Math.ceil(count / n), fits = Math.min((W - GAP * (n - 1)) / n, (H - GAP * (rows - 1)) / rows * 1.5);
    if (fits > w) { c = n; w = fits; }
  }
  const h = w / 1.5, rows = Math.ceil(count / c);
  // Spread the slack out rather than leaving it all at one edge.
  const gx = c > 1 ? Math.min((W - w * c) / (c - 1), GAP * 3) : 0, gy = rows > 1 ? Math.min((H - h * rows) / (rows - 1), GAP * 3) : 0;
  const x0 = (W - w * c - gx * (c - 1)) / 2, y0 = (H - h * rows - gy * (rows - 1)) / 2;
  return Array.from({ length: count }, (_, i) => ({ x: x0 + i % c * (w + gx), y: y0 + Math.floor(i / c) * (h + gy), w, h }));
}

/** 83.4 becomes "1:23". */
export const clock = s => `${Math.floor(s / 60)}:${String(Math.floor(s) % 60).padStart(2, '0')}`;
