// Orienteering: a map of neighbouring countries and ten of their flags. Drag each flag to where it belongs, against the clock.
import { atlas, country } from './atlas.js';
import { cloth, describe } from './art.js';
import { name as colourName } from './color.js';
import { aimed, arranged, fitted, lines, outlines, placed } from './chart.js';
import { count, h, iconButton, pips, wait } from './dom.js';
import { go, leave } from './app.js';
import { flagImage } from './flags.js';
import { anyFlag, clears, turn } from './passage.js';
import { stampPicture } from './passport.js';
import { progress, total } from './progress.js';
import { mark, results } from './results.js';
import { aToZ, clock, Round, route } from './round.js';
import { Stage, still } from './stage.js';

const read = name => fetch(`data/maps/${name}.json`).then(r => { if (!r.ok) throw Error(`${name}: ${r.status}`); return r.json(); });
/** Shapes are made by the browser from the letters of a path, so they go in as text. Only our own maps do. */
function drawing(className, viewBox, inside) {
  const el = h('span');
  el.innerHTML = `<svg class="${className}" viewBox="${viewBox}" aria-hidden="true">${inside}</svg>`;
  return el.firstChild;
}

// MARK: The list of maps

let tiles = null, last = null;

export function orienteeringHome() {
  const stage = new Stage({ className: 'header' }), cards = h('div.regions');
  const surprise = () => {
    const id = atlas.regions[Math.floor(Math.random() * atlas.regions.length)].id;
    if (id === last) surprise(); else go(`#/orienteering/${id}`);
  };
  const el = h('main.page.orienteering', { tabindex: '-1' }, h('header.bar', null, iconButton('back', 'Back', () => leave('#/games')), h('span'), h('span')), h('div.scroll', null, h('div.column', null, stage.el, h('h1', null, 'Orienteering'),
    h('p', null, 'Ten flags, one map and a ticking clock. Plant each flag in its own country. Get one wrong and it costs you ten seconds and a chance.'),
    h('button.filled.surprise', { onclick: surprise }, 'Surprise me'), cards)));

  /** A map that has been finished has its stamp from the passport on it, turned the same way. The stamp says the best time. */
  function sealed(id) {
    const s = atlas.stamps.find(s => s.id === id), el = stampPicture(s, true);
    el.style.setProperty('--w', String(s.w));
    el.style.setProperty('--turn', `${s.tall[2]}deg`);
    return el;
  }

  function fill() {
    cards.replaceChildren(...atlas.regions.map(g => {
      const best = progress.route(g.id), text = best && `Best ${clock(total(best))}`, flawless = progress.flawlessRoute(g.id), t = tiles?.maps[g.id];
      return h(`button.region${best ? '.stamped' : ''}`, { 'aria-label': [g.name, best && 'Finished', text, flawless && 'Flawless run'].filter(Boolean).join('. '), onclick: () => go(`#/orienteering/${g.id}`) },
        h('span.little', null, t && drawing('land', `0 0 ${tiles.w} ${tiles.h}`, `<path class="rest" d="${t.rest}"/>${t.land.map(d => `<path d="${d}"/>`).join('')}${t.dots.map(([x, y]) => `<circle cx="${x}" cy="${y}" r="13"/>`).join('')}`),
          best && sealed(g.id), flawless && h('img', { src: 'data/levels/flawless.png', alt: '' })),
        h('b', null, g.name));
    }));
  }
  return { el, title: 'Orienteering', leave: () => leave('#/games'), shown() {
    fill();
    // The names are enough to play by, so the pictures may come later, or not at all.
    if (!tiles) read('tiles').then(t => { tiles = t; fill(); }, () => {});
    stage.show(stage.wanted ?? anyFlag());
    stage.wake();
  } };
}

// MARK: One map

let made = 0;
/** A map with the flags that have been planted. It fits itself to whatever space it is given. */
class Chart {
  constructor(map, codes) {
    const id = `map${made++}`, path = (d, more = '') => `<path d="${d}"${more}/>`, mine = codes.map(c => map.lands[c].d);
    this.map = map;
    this.codes = codes;
    this.done = new Set();
    this.lands = Object.fromEntries(codes.map(c => [c, outlines(map.lands[c].d)]));
    // A country that goes on past the edge of the map ends in a dashed line, and fades out beyond it.
    this.svg = drawing('land', '0 0 10 10', `<defs><clipPath id="${id}">${mine.map(d => path(d, ' clip-rule="evenodd"')).join('')}</clipPath></defs>
      <g class="to-scale"><g class="rest">${[...map.rest, ...Object.keys(map.lands).filter(c => !codes.includes(c)).map(c => map.lands[c].d)].map(d => path(d)).join('')}</g>
      <g>${codes.map(c => path(map.lands[c].d, ` data-code="${c}"`)).join('')}</g></g>
      <g class="ends" clip-path="url(#${id})"><path class="beyond" fill-rule="evenodd"/><rect/></g>
      <g class="rings">${codes.map(c => `<circle data-code="${c}"/>`).join('')}</g>`);
    // The clip is measured in the map's own units, so it is laid out along with it.
    this.scaled = [...this.svg.querySelectorAll('.to-scale'), ...this.svg.querySelectorAll('clipPath path')];
    this.shape = Object.fromEntries(codes.map(c => [c, this.svg.querySelectorAll(`[data-code="${c}"]`)]));
    this.pins = Object.fromEntries(codes.map(c => [c, h('div.pin', { hidden: true }, h('i'), flagImage(c), h('b'))]));
    this.el = h('div.chart', null, h('span.sea'), this.svg, Object.values(this.pins));
    new ResizeObserver(() => this.lay()).observe(this.el);
  }

  lay() {
    const W = this.el.clientWidth, H = this.el.clientHeight;
    if (!W || !H || W === this.W && H === this.H) return;
    Object.assign(this, { W, H, fit: fitted(this.map, W, H) });
    this.spots = placed(this.map, this.codes, this.fit);
    const { k, x, y, u } = this.fit, e = 11, set = (el, props) => { for (const [n, v] of Object.entries(props)) el.setAttribute(n, v); };
    this.svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
    for (const g of this.scaled) g.setAttribute('transform', `translate(${x} ${y}) scale(${k})`);
    set(this.svg.querySelector('.ends rect'), { x: e, y: e, width: W - 2 * e, height: H - 2 * e });
    this.svg.querySelector('.beyond').setAttribute('d', `M0 0H${W}V${H}H0ZM${e} ${e}H${W - e}V${H - e}H${e}Z`);
    this.spots.forEach(s => set(this.svg.querySelector(`circle[data-code="${s.code}"]`), { cx: s.x, cy: s.y, r: s.r }));
    // Where every flag and name will go is known from the start.
    const pen = document.createElement('canvas').getContext('2d'), type = getComputedStyle(this.el), size = parseFloat(type.fontSize) * u;
    this.el.style.setProperty('--u', u);
    pen.font = `${size}px ${type.fontFamily}`;
    const wide = t => pen.measureText(t).width;
    const pins = this.spots.map(s => {
      const c = country(s.code), text = lines(c.spokenName, wide, 88 * u), fh = Math.min(20 * u, 31 * u / c.aspect);
      return { ...s, text, fw: fh * c.aspect, fh, w: Math.max(...text.map(wide)) + 2, h: text.length * size * 1.02 };
    });
    arranged(pins, W, H, u).forEach((a, i) => {
      const p = pins[i], el = this.pins[p.code], [pole, img, name, cross] = el.children, px = (el, box) => ['left', 'top', 'width', 'height'].forEach((k, n) => { el.style[k] = `${box[n]}px`; });
      Object.assign(el.style, { left: `${p.x}px`, top: `${p.y}px` });
      const from = ([x, y, w, h]) => [x - p.x, y - p.y, w, h];
      px(pole, from(a.pole));
      px(img, from(a.flag));
      px(name, from(a.name));
      if (cross) { cross.style.left = `${a.pole[0] + a.pole[2] / 2 - p.x}px`; cross.style.top = `${a.pole[1] - p.y}px`; }
      name.replaceChildren(...p.text.map(t => h('span', null, t)));
    });
  }

  /** The country at a point of the window, or null. */
  aim(px, py) {
    const r = this.el.getBoundingClientRect();
    if (!this.spots || px < r.left || px > r.right || py < r.top || py > r.bottom) return null;
    return aimed(this.spots, this.lands, this.done, this.fit, px - r.left, py - r.top);
  }
  mark(code) {
    if (code === this.marked) return;
    for (const [c, on] of [[this.marked, false], [code, true]]) this.shape[c]?.forEach(el => el.classList.toggle('over', on));
    this.marked = code;
  }
  plant(code) {
    this.done.add(code);
    this.shape[code].forEach(el => el.classList.add('done'));
    this.pins[code].hidden = false;
  }
}

/** A map after a round, with every flag in its place, those that were never reached as well. The mistakes can be found on it by their crosses. */
export function finishedMap(region, map, sheet) {
  const chart = new Chart(map, sheet.map(m => m.flag));
  for (const m of sheet) {
    chart.plant(m.flag);
    if (m.mark === 'mixed') chart.pins[m.flag].append(mark('mixed'));
  }
  const el = h('div.finished', { role: 'img', 'aria-label': `${region.name}, with every flag in its place`, style: { '--shape': String(Math.min(Math.max(map.w / map.h, 0.9), 1.7)) } }, chart.el);
  return Object.assign(el, { lay: () => chart.lay() });
}

/** One round. For `relay`, see `gamePage`. */
export function routePage(id, relay) {
  const el = relay?.el ?? h('main.page.game.route', { tabindex: '-1' });
  const region = atlas.regions.find(g => g.id === id), level = route(region), out = relay?.leave ?? (() => leave('#/orienteering'));
  let stop = () => {}, map = null, news = [], opens = false;
  if (!relay) last = id;

  function play() {
    news = [];
    const round = new Round(relay ? { ...level, limit: relay.left } : level), chart = new Chart(map, round.flags), before = (relay?.seconds ?? 0) * 1000;
    let start = Math.max(performance.now(), clears) - before, held = null, finished = false, quiet = 0;
    const time = h('span.time', { role: 'timer', 'aria-label': 'Time' }, clock(before / 1000)), tally = h('span.tally'), left = h('span.unseen', { 'aria-live': 'polite' }), dots = pips(relay?.of ?? round.limit);
    const note = h('p.told', { role: 'status' }), tray = h('div.tray', { role: 'group', 'aria-label': 'Flags' }), lands = h('div.lands', { role: 'group', 'aria-label': 'Countries, A to Z' });
    const ticker = setInterval(() => { time.textContent = clock(Math.max(before, performance.now() - start) / 1000); }, 200);
    stop = () => clearInterval(ticker);

    function score() {
      const chances = round.limit - round.mixups.length;
      tally.replaceChildren(`${round.matched.size} of ${round.flags.length}`, h('span', null, ' planted'));
      left.textContent = `${chances ? count(chances, 'chance') : 'No chances'} left`;
      dots.left(chances);
    }
    function say(text) {
      clearTimeout(quiet);
      note.textContent = text;
      note.classList.toggle('shown', !!text);
      if (text) quiet = setTimeout(() => note.classList.remove('shown'), 2600);
    }
    function hold(b) {
      held?.setAttribute('aria-pressed', 'false');
      held = b;
      held?.setAttribute('aria-pressed', 'true');
      chart.el.classList.toggle('ready', !!held);
    }

    /** A flag in the tray. Drag it on to the map, or tap it and then tap the country. */
    function piece(code) {
      const b = h('button.spot', { 'aria-label': describe(code, colourName), 'aria-pressed': 'false' }, flagImage(code));
      let from = null, at = null, ghost = null, moved = false;
      // A finger would hide what it points at, so the flag is on a pole and the foot of the pole does the aiming, a little above the finger.
      const foot = touch => [at[0], at[1] - (touch ? Math.min(46, Math.max(0, innerHeight - at[1]) * 0.9) : 0)];
      const follow = touch => {
        const [x, y] = foot(touch);
        ghost.style.transform = `translate(${x}px, ${y}px)`;
        chart.mark(chart.aim(x, y));
      };
      const end = (drop, touch) => {
        from = null;
        if (!ghost) return;
        const to = drop && chart.aim(...foot(touch)), box = ghost.lastChild.getBoundingClientRect();
        ghost.remove();
        ghost = null;
        chart.mark(null);
        b.classList.remove('gone');
        if (!to || !match(b, to)) spring(b, box);
      };
      b.addEventListener('pointerdown', e => {
        if (e.button || !e.isPrimary || b.disabled || finished) return;
        from = at = [e.clientX, e.clientY];
        moved = false;
        b.setPointerCapture(e.pointerId);
      });
      b.addEventListener('pointermove', e => {
        if (!from || !e.isPrimary) return;
        const touch = e.pointerType !== 'mouse';
        at = [e.clientX, e.clientY];
        if (!ghost && Math.hypot(at[0] - from[0], at[1] - from[1]) > 5) {
          moved = true;
          hold(null);
          say('');
          ghost = h('div.held', { 'aria-hidden': 'true' }, h('i'), flagImage(code));
          el.append(ghost);
          b.classList.add('gone');
        }
        if (ghost) follow(touch);
      });
      b.addEventListener('pointerup', e => end(moved, e.pointerType !== 'mouse'));
      b.addEventListener('pointercancel', () => end(false));
      b.addEventListener('click', () => {
        if (moved) { moved = false; return; }
        if (!b.disabled && !finished) hold(held === b ? null : b);
      });
      b.code = code;
      return b;
    }
    /** Back to its place in the tray, from where it was let go. */
    function spring(b, box) {
      if (still()) return;
      const img = b.firstChild, to = img.getBoundingClientRect();
      img.animate([{ transform: `translate(${box.x + box.width / 2 - to.x - to.width / 2}px, ${box.y + box.height / 2 - to.y - to.height / 2}px) scale(${box.width / to.width})` }, { transform: 'none' }], { duration: 320, easing: 'cubic-bezier(.3, 1.2, .5, 1)' });
    }

    /** True when the flag has been planted. */
    function match(b, code) {
      if (finished) return false;
      const focused = b.matches(':focus-visible'), right = round.place(code, b.code);
      hold(null);
      if (right) {
        say('');
        chart.plant(code);
        b.disabled = true;
        b.setAttribute('aria-label', `${country(code).spokenName}, planted`);
        lands.querySelector(`[data-code="${code}"]`).disabled = true;
        if (focused || lands.contains(document.activeElement)) [...tray.children].find(x => !x.disabled)?.focus();
        if (round.isOver) finish(code);
      } else {
        // It does not say which country that was, or a mistake would give an answer away.
        const chances = round.limit - round.mixups.length;
        say(`Not there.${chances === 1 ? ' One chance left.' : chances ? ' +10 seconds' : ''}`);
        b.classList.remove('shake');
        b.getBoundingClientRect();
        b.classList.add('shake');
        if (round.isLost) lose();
      }
      score();
      return right;
    }
    async function lose() {
      finished = true;
      const seconds = (performance.now() - start) / 1000;
      stop();
      await wait(0.9);
      if (relay) relay.end(round, seconds, null, map); else result(round);
    }
    async function finish(code) {
      finished = true;
      const s = { seconds: (performance.now() - start) / 1000, mistakes: round.mixups.length }, shut = progress.locked, best = !relay && progress.recordRoute(s, id);
      opens = shut && !progress.locked;
      stop();
      await wait(1);
      if (relay) return relay.end(round, s.seconds, cloth.country(code), map);
      if (el.isConnected && !el.hidden) turn({ flag: cloth.country(code), swap: () => result(round, s, best) }); else result(round, s, best);
    }

    // With a flag chosen, a tap on the map plants it.
    chart.el.addEventListener('click', e => { const to = held && chart.aim(e.clientX, e.clientY); if (to) match(held, to); });
    chart.el.addEventListener('pointermove', e => { if (e.pointerType === 'mouse' && held) chart.mark(chart.aim(e.clientX, e.clientY)); });
    chart.el.addEventListener('pointerleave', () => { if (held) chart.mark(null); });
    // The same for the keyboard and for anyone who cannot see the map: every country, by name.
    lands.append(...aToZ(round.flags).map(c => h('button', { 'data-code': c, 'aria-label': country(c).spokenName, onfocus: () => chart.mark(c), onblur: () => chart.mark(null),
      onclick(e) { e.stopPropagation(); if (held) match(held, c); } })));
    chart.el.append(lands);
    tray.append(...round.flags.map(piece));
    el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out), h('div.where', null, h('h1', null, region.name), h('span.score', null, tally, dots, left)), time),
      h('div.field', null, h('div.ground', null, chart.el, note), tray));
    stop = () => { clearInterval(ticker); clearTimeout(quiet); };
    chart.lay();
    score();
  }

  function result(round, s, best) {
    const picture = finishedMap(region, map, round.sheet);
    el.replaceChildren(...results({ round, s, best, news, flawless: s?.mistakes === 0 && region.name, opens, out, again: play, done: 'planted', said: 'You tried', fastest: 'Your fastest on this map yet.', picture }));
    picture.lay();
  }

  async function begin() {
    el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out)));
    try { map = await read(id); } catch {
      return el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out)), h('div.empty', { role: 'status' }, h('h2', null, 'The map could not be loaded'), h('p', null, 'Check your connection, then try again.'), h('button.filled', { onclick: begin }, 'Try again')));
    }
    if (!gone) play();
  }
  let begun = false, gone = false;
  return { el, news: ids => { news = ids; }, title: `Orienteering, ${region.name}`, leave: out, shown() { if (!begun) { begun = true; begin(); } }, gone() { gone = true; stop(); } };
}
