// The rules of one round of Flaggle, with no drawing in it.
import { atlas } from './atlas.js';
import { chance, shuffled } from './random.js';

export const levels = [
  { id: 'easy', count: 10, name: 'Easy', note: "From the more populous half of the world's countries" },
  { id: 'medium', count: 25, name: 'Medium', note: 'Spread across the most populous three quarters' },
  { id: 'hard', count: 25, name: 'Hard', note: 'From the 50 least populous countries' }];

/**
 * The flags a round is dealt from, most populous first. It takes the same number from each group, so the 25 small
 * groups of the medium level spread a round over the whole range.
 */
export function groups({ id, count }) {
  const ranked = [...atlas.countries].sort((a, b) => b.population - a.population || (a.code < b.code ? -1 : 1)).map(c => c.code), n = ranked.length;
  if (id === 'easy') return [ranked.slice(0, Math.ceil(n / 2))];
  if (id === 'hard') return [ranked.slice(-50)];
  const most = Math.ceil(n * 3 / 4), at = i => Math.floor(i * most / count);
  return Array.from({ length: count }, (_, i) => ranked.slice(at(i), at(i + 1)));
}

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
    this.dealt = shuffled(this.flags, rng);
    this.names = [...this.dealt];
    this.matched = new Set();
    this.mixups = [];
  }
  get isOver() { return !this.names.length; }

  /** Tries a name on a flag. A wrong try is remembered so it can be shown at the end. */
  place(name, flag) {
    if (!this.names.includes(name) || this.matched.has(flag)) return false;
    if (name !== flag) { this.mixups.push({ name, flag }); return false; }
    this.matched.add(flag);
    this.names = this.names.filter(n => n !== name);
    return true;
  }

  /** Sends the first `n` names to the back so the next ones can be seen. */
  cycle(n) { if (n < this.names.length) this.names = [...this.names.slice(n), ...this.names.slice(0, n)]; }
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
