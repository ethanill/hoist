// The maps of Orienteering: how one fits the space it has, which country is being pointed at, and where the flags and names go once they are
// planted. No drawing in it. A copy of Hoist/Model/Chart.swift, which the tests compare it with.
import { clamp } from './maths.js';

/** Kept clear round the countries, so that one that goes on past the edge can be told from one that ends just inside it. */
const EDGE = 18;
/** A country smaller than this, in points across, has a ring round it to aim for. */
const SMALL = 24;

/** The outlines in the letters of a path, each a list of points. */
export const outlines = d => d.split('Z').filter(Boolean).map(r => {
  const n = r.match(/-?\d+/g).map(Number);
  return Array.from({ length: n.length / 2 }, (_, i) => [n[2 * i], n[2 * i + 1]]);
});

/** How large a map is drawn, and where its corner goes, so that all of it is in view. `u` is the size of flags and names. */
export function fitted(map, W, H) {
  const k = Math.max(Math.min((W - 2 * EDGE) / map.w, (H - 2 * EDGE) / map.h), 0.001);
  return { k, x: (W - map.w * k) / 2, y: (H - map.h * k) / 2, u: clamp(Math.min(W, H) / 400, 0.86, 1.5) };
}

/** Where each country is on the screen, and the ring round it if it is small. Rings never overlap. */
export function placed(map, codes, fit) {
  const spots = codes.map(code => {
    const { at, size } = map.lands[code];
    return { code, x: fit.x + at[0] * fit.k, y: fit.y + at[1] * fit.k, r: size * fit.k < SMALL ? 14 * fit.u : 0 };
  });
  for (const a of spots.filter(s => s.r)) {
    const halfway = spots.filter(b => b !== a && b.r).map(b => Math.hypot(a.x - b.x, a.y - b.y) / 2 - 1);
    a.r = Math.max(6, Math.min(a.r, ...halfway));
  }
  return spots;
}

const within = (x, y, rings) => {
  let hit = false;
  for (const r of rings) for (let i = 0, j = r.length - 1; i < r.length; j = i++) {
    const [ax, ay] = r[i], [bx, by] = r[j];
    if ((ay > y) !== (by > y) && x < (bx - ax) * (y - ay) / (by - ay) + ax) hit = !hit;
  }
  return hit;
};
function away(x, y, rings) {
  let near = Infinity;
  for (const r of rings) for (let i = 0, j = r.length - 1; i < r.length; j = i++) {
    const [ax, ay] = r[i], dx = r[j][0] - ax, dy = r[j][1] - ay, l = dx * dx + dy * dy, t = l ? clamp(((x - ax) * dx + (y - ay) * dy) / l) : 0;
    near = Math.min(near, (x - ax - dx * t) ** 2 + (y - ay - dy * t) ** 2);
  }
  return Math.sqrt(near);
}
/**
 * The country a flag held over a point would be planted in, or null. A ring comes before the land it is on, and just missing a coast counts.
 * One that has its flag already is never the answer, and nor is anything under it. `lands` has the outlines of each country, `done` those planted.
 */
export function aimed(spots, lands, done, fit, px, py) {
  const left = spots.filter(s => !done.has(s.code)), off = s => Math.hypot(s.x - px, s.y - py);
  const ring = left.filter(s => s.r && off(s) <= s.r).sort((a, b) => off(a) - off(b))[0];
  if (ring) return ring.code;
  const x = (px - fit.x) / fit.k, y = (py - fit.y) / fit.k, on = spots.find(s => within(x, y, lands[s.code]));
  if (on) return done.has(on.code) ? null : on.code;
  let best = null, near = 12;
  for (const s of left) {
    const d = Math.min(away(x, y, lands[s.code]) * fit.k, s.r ? off(s) - s.r : Infinity);
    if (d < near) [best, near] = [s.code, d];
  }
  return best;
}

/** A name on as many lines as it needs to be no wider than `most`, broken where the lines come out most alike. */
export function lines(name, wide, most) {
  const words = name.split(' ');
  for (let n = 1; ; n++) {
    let best = null, least = Infinity;
    const cut = (from, left, sofar) => {
      if (left === 1) {
        const all = [...sofar, words.slice(from).join(' ')], w = Math.max(...all.map(wide));
        if (w < least - 0.01) [best, least] = [all, w];
      } else for (let i = from + 1; i <= words.length - left + 1; i++) {
        cut(i, left - 1, [...sofar, words.slice(from, i).join(' ')]);
      }
    };
    if (n <= words.length) cut(0, n, []);
    if (least <= most || n >= Math.min(words.length, 3)) return best;
  }
}

/** How much of two boxes, each x, y, width and height, is the same ground. */
const over = (a, b) => {
  const shared = i => Math.max(0, Math.min(a[i] + a[i + 2], b[i] + b[i + 2]) - Math.max(a[i], b[i]));
  return shared(0) * shared(1);
};
/** How tall a pole may be, and how much less it is liked. */
const poles = [[1, 0], [1.65, 5], [0.76, 4], [2.3, 9]];
/**
 * Where the flags and the names go, so that they keep out of each other's way and on the map. It is settled for the whole round at the start,
 * so nothing moves as more are planted. Each pin has the foot of its pole at x, y, the ring round it, a flag of fw by fh, and a name of w by h.
 */
export function arranged(pins, W, H, u) {
  const tall = 32 * u;
  const ways = pins.map(p => poles.flatMap(([k, less]) => {
    const { x, y, fw, fh, w, h } = p, up = tall * k, top = y - up, flag = [x + u, top, fw, fh], pole = [x - u, top, 2 * u, up];
    // Below the pin, beside it, or above or beside its flag, and how much less each is liked.
    const places = [
      [x - w / 2, y + 4, 0], [x - 8, y + 4, 2], [x - w + 8, y + 4, 2],
      [x + 7, y - h * 0.6, 4], [x - w - 7, y - h * 0.6, 4],
      [x + (fw - w) / 2, top - h - 3, 6], [x + fw + 6, top + (fh - h) / 2, 5], [x - w - 5, top + (fh - h) / 2, 5]];
    return places.map(([lx, ly, l]) => {
      const name = [lx, ly, w, h];
      let cost = less + l;
      for (const b of [flag, name]) {
        const out = b[2] * b[3] - over(b, [3, 3, W - 6, H - 6]);
        if (out > 0.5) cost += 40 + out;
      }
      cost += over(name, flag) + over(name, pole);
      return { up, name, flag, pole, cost };
    });
  }));
  const spot = p => { const r = Math.max(p.r, 7 * u); return [p.x - r, p.y - r, 2 * r, 2 * r]; };
  const clash = (a, b) => {
    let c = 0;
    const pairs = [
      [a.flag, b.flag, 0.5], [a.name, b.name, 0.8], [a.name, b.flag, 0.6],
      [a.flag, b.name, 0.6], [a.name, b.pole, 1.5], [a.pole, b.name, 1.5]];
    for (const [p, q, k] of pairs) {
      const o = over(p, q);
      if (o > 0) c += 12 + o * k;
    }
    return c;
  };
  // Nor should one cover the spot where another is still to go.
  ways.forEach((all, i) => {
    for (const w of all) pins.forEach((p, j) => { if (i !== j) w.cost += 0.2 * (over(w.flag, spot(p)) + over(w.name, spot(p))); });
  });
  const now = ways.map(all => all[0]);
  /** What a way costs beside everything but its own pin, i, and one other, j. */
  const cost = (w, i, j = -1) => now.reduce((c, o, n) => (n === i || n === j ? c : c + clash(w, o)), w.cost);
  for (let turn = 0, moved = true; moved && turn < 12; turn++) {
    moved = false;
    ways.forEach((all, i) => {
      let best = now[i], least = cost(best, i);
      for (const w of all) { const c = cost(w, i); if (c < least - 0.001) [best, least, moved] = [w, c, true]; }
      now[i] = best;
    });
    // Two that are still in each other's way may both have to give.
    for (let i = 0; !moved && i < now.length; i++) for (let j = i + 1; !moved && j < now.length; j++) {
      const both = clash(now[i], now[j]);
      if (!both) continue;
      const costs = [i, j].map((n, k) => ways[n].map(w => cost(w, n, k ? i : j)));
      let least = cost(now[i], i, j) + cost(now[j], j, i) + both, best = null;
      ways[i].forEach((v, m) => ways[j].forEach((w, n) => {
        const c = costs[0][m] + costs[1][n];
        if (c < least - 0.001 && c + clash(v, w) < least - 0.001) [best, least] = [[v, w], c + clash(v, w)];
      }));
      if (best) { [now[i], now[j]] = best; moved = true; }
    }
  }
  return now;
}
