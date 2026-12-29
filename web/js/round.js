// The rules of one round of Flaggle or Orienteering, and of The Gauntlet, with no drawing in them.
import { atlas, country, plain } from './atlas.js';
import { chance, pick, shuffled } from './random.js';

/** `limit` is how many mistakes end a round early, so that guessing at everything gets nowhere. */
export const levels = [
  {
    id: 'easy', count: 10, limit: 5, name: 'Easy', pool: 'the 99 most populous countries',
    note: 'Picked at random from the 99 most populous countries',
  },
  {
    id: 'medium', count: 25, limit: 10, name: 'Medium', pool: 'the 148 most populous countries',
    note: 'Spread evenly across the 148 most populous countries',
  },
  {
    id: 'hard', count: 25, limit: 10, name: 'Hard', pool: 'the 50 least populous countries',
    note: 'Picked at random from the 50 least populous countries',
  }];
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

/** In the order a reader would look for them: by the name as it is shown, accents aside. */
export const aToZ = codes => codes.map(c => [plain(country(c).spokenName).toLowerCase(), c]).sort((a, b) => (a[0] < b[0] ? -1 : 1)).map(x => x[1]);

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

/**
 * The Gauntlet: Flaggle on Hard, a map of Orienteering and ten False Flags, one after another, with one clock and one lot of chances.
 * `chances` is how many mistakes end it, `flags` how many there are to get right in all of it, and `maps` how many have to be finished before
 * it opens: half of them. Flaggle on Hard has to be finished as well.
 */
export const gauntlet = { chances: 10, pairs: 10, flags: 45, get maps() { return Math.ceil(atlas.regions.length / 2); } };

/** What is still to be done before The Gauntlet opens, or null once it is open. */
export function locked(hard, done) {
  const left = Math.max(0, gauntlet.maps - done);
  const some = done === 0 ? `${left} Orienteering maps` : left === 1 ? '1 more Orienteering map' : `${left} more Orienteering maps`;
  if (hard) return left ? `Locked. Finish ${some} to open it.` : null;
  return left ? `Locked. Finish Flaggle on Hard and ${some}.` : 'Locked. Finish Flaggle on Hard to open it.';
}

/** One run through it. A round ends with { sheet, got, mistakes }: how each flag went, how many were got in the end, and how many mistakes that took. */
export class Run {
  rounds = [];
  /** What the clock says. It runs on from round to round, and stops between them. */
  seconds = 0;
  /** Any map, whether or not it has been finished before. */
  constructor(region = pick(atlas.regions)) { this.region = region; }
  get mistakes() { return this.rounds.reduce((n, r) => n + r.mistakes, 0); }
  get got() { return this.rounds.reduce((n, r) => n + r.got, 0); }
  get left() { return Math.max(0, gauntlet.chances - this.mistakes); }
  get isLost() { return !this.left; }
  /** The round to play next, 0 to 2. There is none after the last, or once the chances have run out. */
  get next() { return this.isLost || this.rounds.length === 3 ? null : this.rounds.length; }
  /** Only for all three rounds. */
  get score() { return !this.isLost && this.rounds.length === 3 ? { seconds: this.seconds, mistakes: this.mistakes } : null; }
  end(round, seconds) {
    if (this.next === null) return;
    this.rounds.push(round);
    this.seconds = seconds;
  }
}

/** Ten of the closest look-alikes, one pair at a time: two flags and one name. */
export class PairRound {
  constructor(limit, rng = chance) {
    this.limit = limit;
    this.picked = [];
    /** { flags, asked }: the two in the order they are shown, and whose is asked for. */
    this.questions = [];
    // Some flags are in more than one pair, but nobody's is asked for twice.
    for (const { a, b } of shuffled(atlas.pairs.filter(p => p.close), rng)) {
      const fresh = [a, b].filter(c => !this.questions.some(q => q.asked === c));
      if (this.questions.length < gauntlet.pairs && fresh.length) this.questions.push({ asked: pick(fresh, rng), flags: shuffled([a, b], rng) });
    }
  }
  get mistakes() { return this.picked.filter((c, i) => c !== this.questions[i].asked).length; }
  get got() { return this.picked.length - this.mistakes; }
  get isLost() { return this.mistakes >= this.limit; }
  get isOver() { return this.picked.length === this.questions.length; }
  /** Answers the next question. */
  pick(flag) { if (!this.isLost && !this.isOver && this.questions[this.picked.length].flags.includes(flag)) this.picked.push(flag); }
  /** How each question went, marked against the flag that was asked for. */
  get sheet() {
    return this.questions.map(({ asked }, i) => {
      const said = i < this.picked.length && this.picked[i] !== asked ? [this.picked[i]] : [];
      return { flag: asked, said, mark: said.length ? 'mixed' : i < this.picked.length ? 'right' : 'missed' };
    });
  }
}

const GAP = 8;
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
/** What a score comes to. Each mistake costs ten seconds, so guessing is never the fast way through. */
export const total = s => s.seconds + s.mistakes * 10;
/** And how that is shown. */
export const timed = s => clock(total(s));
