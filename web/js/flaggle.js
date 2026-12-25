// Flaggle: the flags and the names are jumbled up. Drag each name onto its flag, against the clock.
import { atlas, country } from './atlas.js';
import { cloth, describe } from './art.js';
import { name as colourName } from './color.js';
import { count, h, icon, iconButton, wait } from './dom.js';
import { go, leave } from './app.js';
import { flagImage, hung } from './flags.js';
import { anyFlag, clears, turn } from './passage.js';
import { progress, total } from './progress.js';
import { boardFrames, clock, GAP, levels, Round } from './round.js';
import { Stage } from './stage.js';

export function flaggleHome() {
  const stage = new Stage({ className: 'header' }), cards = h('div.levels');
  const samples = levels.map(l => new Round(l).flags);
  const el = h('main.page.flaggle', { tabindex: '-1' }, h('div.scroll', null, h('div.column', null, stage.el, h('h1', null, 'Flaggle'),
    h('p', null, 'The flags and the names are jumbled up. Drag each name onto its flag. The clock is running, and every mistake adds ten seconds.'), cards)));
  return { el, title: 'Flaggle', shown() {
    // Each level is shown as what it is: that many flags, from the countries it uses.
    cards.replaceChildren(...levels.map((l, i) => {
      const best = progress.best(l.id), text = best && `Best ${clock(total(best))}`;
      return h('button.level', { 'aria-label': [`${l.name}, ${l.count} flags. ${l.note}`, text].filter(Boolean).join(', '), onclick: () => go(`#/flaggle/${l.id}`) },
        h('span.head', null, h('b', null, l.name), h('span', null, `${l.count} flags`), text && h('span.best', null, text)),
        h('span.pool', null, l.note),
        h('span.sample', { style: { '--n': i ? '9' : '5' } }, samples[i].map(code => hung(code, { loading: 'lazy' }))));
    }));
    stage.show(stage.wanted ?? anyFlag());
    stage.wake();
  } };
}

const CHIP = 34, SPACE = 6;
const widths = new Map();
/** Measured on a real chip, since a small error in each adds up along a row. */
function chipWidth(code) {
  if (!widths.has(code)) {
    const c = h('span.chip', { 'aria-hidden': 'true', style: { position: 'absolute', visibility: 'hidden' } }, country(code).spokenName);
    document.body.append(c);
    widths.set(code, c.getBoundingClientRect().width + 0.05);
    c.remove();
  }
  return widths.get(code);
}
/** As many names from the front of the queue as fit in the tray. */
function fitting(names, width, rows) {
  let row = 1, x = 0;
  const out = [];
  for (const code of names) {
    const w = chipWidth(code);
    if (x > 0 && x + w > width) { row++; x = 0; }
    if (row > rows) break;
    x += w + SPACE;
    out.push(code);
  }
  return out;
}
const rowsFor = (names, width) => { let r = 1; while (r < 12 && fitting(names, width, r).length < names.length) r++; return r; };

export function gamePage(id) {
  const el = h('main.page.game', { tabindex: '-1' });
  const level = levels.find(l => l.id === id), out = () => leave('#/flaggle');
  let stop = () => {};

  function play() {
    const round = new Round(level);
    let start = Math.max(performance.now(), clears), held = null, frames = [], over = null, finished = false;
    const time = h('span.time', { role: 'timer', 'aria-label': 'Time' }, '0:00'), note = h('span.note', { role: 'status' }), done = h('b'), slips = h('span');
    const board = h('div.field'), tray = h('div.tray'), more = h('button.more'), hand = h('div.hand', null, tray, more);
    const flags = round.flags.map(code => {
      const b = h('button.spot', { 'aria-label': describe(code, colourName), onclick() { if (held) place(held, code); } }, flagImage(code));
      board.append(b);
      return { code, b };
    });
    const ticker = setInterval(() => { time.textContent = clock(Math.max(0, performance.now() - start) / 1000); }, 200);

    const layout = () => {
      frames = boardFrames(flags.length, board.clientWidth, board.clientHeight);
      flags.forEach(({ b }, i) => { const f = frames[i]; Object.assign(b.style, { left: `${f.x}px`, top: `${f.y}px`, width: `${f.w}px`, height: `${f.h}px` }); b.classList.toggle('roomy', f.w > 84); });
    };
    const watch = new ResizeObserver(() => { deal(); layout(); });
    stop = () => { clearInterval(ticker); watch.disconnect(); };

    function score() {
      done.textContent = `${round.matched.size} of ${round.flags.length}`;
      slips.textContent = count(round.mixups.length, 'mistake');
    }
    /** Room for every name, up to a little under half the screen. On a small phone the rest are dealt a tray at a time. */
    function deal() {
      const width = hand.clientWidth;
      if (!width) return;
      const most = Math.max(3, Math.floor(el.clientHeight * 0.45 / (CHIP + SPACE))), all = rowsFor(round.dealt, width);
      // The button for the rest is as tall as a row, so one more row of names can have its place.
      const rows = all <= most + 1 ? all : most, shown = fitting(round.names, width, rows);
      tray.style.minHeight = `${rows * (CHIP + SPACE)}px`;
      tray.replaceChildren(...shown.map(chip));
      const rest = round.names.length - shown.length;
      more.hidden = !rest;
      more.replaceChildren(icon('turn'), `Show other names (${rest} more)`);
      more.onclick = () => { held = null; round.cycle(shown.length); deal(); };
    }
    function hold(code) {
      held = code;
      for (const c of tray.children) c.setAttribute('aria-pressed', String(c.dataset.code === held));
      board.classList.toggle('ready', !!held);
    }

    function chip(code) {
      const c = h('button.chip', { 'data-code': code, 'aria-pressed': String(held === code) }, country(code).spokenName);
      let from = null, ghost = null, dragged = false;
      // The name rides above the finger so it can be read, and it is the name that is aimed. A name would hide a small
      // flag completely, so there it hangs below and points up at its target.
      const small = () => (frames[0]?.h ?? 0) < 64;
      const aim = e => [e.clientX, e.clientY - (e.pointerType === 'mouse' ? 0 : small() ? 72 : 38)];
      const follow = e => {
        const [x, y] = aim(e);
        ghost.style.transform = `translate(${x}px, ${y + (small() ? 34 : 0)}px) translate(-50%, -50%) scale(1.08)`;
        mark(target(x, y));
      };
      const end = (e, drop) => {
        from = null;
        if (!ghost) return;
        ghost.remove();
        ghost = null;
        c.classList.remove('gone');
        mark(null);
        const t = drop && target(...aim(e));
        if (t) place(code, t);
      };
      c.addEventListener('pointerdown', e => { if (e.button) return; from = [e.clientX, e.clientY]; dragged = false; c.setPointerCapture(e.pointerId); });
      c.addEventListener('pointermove', e => {
        if (!from) return;
        if (!ghost && Math.hypot(e.clientX - from[0], e.clientY - from[1]) > 4) {
          dragged = true;
          hold(null);
          ghost = h(`span.chip.lifted${small() ? '.pointing' : ''}`, { 'aria-hidden': 'true' }, country(code).spokenName);
          el.append(ghost);
          c.classList.add('gone');
        }
        if (ghost) follow(e);
      });
      c.addEventListener('pointerup', e => end(e, true));
      c.addEventListener('pointercancel', e => end(e, false));
      c.addEventListener('click', () => { if (dragged) { dragged = false; return; } hold(held === code ? null : code); });
      return c;
    }

    function target(x, y) {
      const b = board.getBoundingClientRect(), px = x - b.left, py = y - b.top;
      let best = null, near = Infinity;
      frames.forEach((f, i) => {
        if (round.matched.has(round.flags[i]) || px < f.x - GAP || py < f.y - GAP || px > f.x + f.w + GAP || py > f.y + f.h + GAP) return;
        const d = Math.hypot(f.x + f.w / 2 - px, f.y + f.h / 2 - py);
        if (d < near) { near = d; best = round.flags[i]; }
      });
      return best;
    }
    function mark(code) {
      if (code === over) return;
      over = code;
      for (const f of flags) f.b.classList.toggle('over', f.code === code);
    }
    function place(name, code) {
      if (round.matched.has(code) || finished) return;
      hold(null);
      const { b } = flags.find(f => f.code === code);
      if (round.place(name, code)) {
        note.textContent = '';
        b.classList.add('done');
        b.setAttribute('aria-label', `${country(code).spokenName}, matched`);
        b.append(h('span.tick', null, icon('check'), h('span', null, country(code).spokenName)));
        deal();
        if (round.isOver) finish(code);
      } else {
        note.textContent = `That isn't ${country(name).spokenName}.`;
        b.classList.remove('shake');
        b.getBoundingClientRect();
        b.classList.add('shake');
      }
      score();
    }
    async function finish(code) {
      finished = true;
      const s = { seconds: (performance.now() - start) / 1000, mistakes: round.mixups.length }, best = progress.record(s, id);
      stop();
      await wait(0.6);
      if (el.isConnected && !el.hidden) turn({ flag: cloth.country(code), swap: () => result(round, s, best) }); else result(round, s, best);
    }

    el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out), time, note, h('span.score', null, done, slips)), board, hand);
    score();
    watch.observe(board);
    watch.observe(hand);
    deal();
    layout();
  }

  function result(round, s, best) {
    const half = code => h('a.half', { href: `#/flags/${code}` }, hung(code), h('span.name', null, country(code).spokenName));
    const mixed = [...new Map(round.mixups.map(m => [m.name + m.flag, m])).values()];
    const slips = s.mistakes ? `${clock(s.seconds)} on the clock, plus ${s.mistakes * 10} seconds for ${count(s.mistakes, 'mistake')}.` : 'No mistakes.';
    el.replaceChildren(h('div.scroll', null, h('div.column.result', null,
      h('div', null, h('h1', null, `All ${round.flags.length} matched`), h('p.big', null, clock(total(s))), h('p', null, slips + (best ? ` Your best ${level.name.toLowerCase()} round.` : ''))),
      mixed.length > 0 && h('section', null, h('h2', null, 'What you mixed up'), mixed.map(m => h('div.mix', null, half(m.name), half(m.flag)))),
      h('section', null, h('h2', null, 'Flags in this round'), h('div.grid', null, round.flags.map(country).sort((a, b) => atlas.countries.indexOf(a) - atlas.countries.indexOf(b)).map(c => half(c.code)))))),
    h('div.foot', null, h('button.soft', { onclick: out }, 'Done'), h('button.filled', { onclick: () => turn({ flag: anyFlag(), swap: play }) }, 'Play again')));
  }

  let begun = false;
  return { el, title: `Flaggle, ${level.name.toLowerCase()}`, leave: out, shown() { if (!begun) { begun = true; play(); } }, gone: () => stop() };
}
