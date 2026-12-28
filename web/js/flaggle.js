// Flaggle: match the names to the flags, against the clock. In a wide window every flag is on show, with the names below.
// Anywhere smaller the flags would be tiny, so they scroll down one side, with every name on the other.
import { atlas, country } from './atlas.js';
import { cloth, describe } from './art.js';
import { name as colourName } from './color.js';
import { count, h, icon, iconButton, wait } from './dom.js';
import { go, leave } from './app.js';
import { flagImage, hung } from './flags.js';
import { anyFlag, clears, turn } from './passage.js';
import { stampNews } from './passport.js';
import { progress, total } from './progress.js';
import { boardFrames, clock, levels, Round } from './round.js';
import { Stage } from './stage.js';

export function flaggleHome() {
  const stage = new Stage({ className: 'header' }), cards = h('div.levels');
  const el = h('main.page.flaggle', { tabindex: '-1' }, h('header.bar', null, iconButton('back', 'Back', () => leave('#/games')), h('span'), h('span')), h('div.scroll', null, h('div.column', null, stage.el, h('h1', null, 'Flaggle'),
    h('p', null, 'Race the clock to match every name to its flag. Get one wrong and it costs you ten seconds and a chance.'), cards)));
  return { el, title: 'Flaggle', leave: () => leave('#/games'), shown() {
    cards.replaceChildren(...levels.map(l => {
      const best = progress.best(l.id), text = best && `Best ${clock(total(best))}`, facts = `${l.count} flags, ${l.limit} chances`, flawless = progress.flawless(l.id);
      return h('button.level', { 'aria-label': [`${l.name}, ${facts}. ${l.note}`, text, flawless && 'Flawless run'].filter(Boolean).join('. '), onclick: () => go(`#/flaggle/${l.id}`) },
        h('span.patch', null, [l.id, flawless && 'flawless'].filter(Boolean).map(p => h('img', { src: `data/levels/${p}.png`, alt: '', width: 94, height: 94 }))),
        // A phone has less room, so it has one short sentence, and the game itself says how many chances there are.
        h('span.brief', null, h('b', null, l.name), h('span.short', null, `${l.count} flags from ${l.pool}`), h('span.facts', null, facts), h('span.dealt', null, l.note), text && h('span.best', null, text)));
    }));
    stage.show(stage.wanted ?? anyFlag());
    stage.wake();
  } };
}

/** Room to have every flag on show at a good size. */
const roomy = matchMedia('(min-width: 900px) and (min-height: 600px)');

export function gamePage(id) {
  const el = h('main.page.game', { tabindex: '-1' });
  const level = levels.find(l => l.id === id), out = () => leave('#/flaggle');
  let stop = () => {}, news = [];

  function play() {
    const round = new Round(level);
    let start = Math.max(performance.now(), clears), held = null, finished = false;
    news = [];
    const time = h('span.time', { role: 'timer', 'aria-label': 'Time' }, '0:00'), note = h('span.note', { role: 'status' });
    const done = h('span.done-count'), left = h('b', { 'aria-live': 'polite' }), pips = h('span.pips', { 'aria-hidden': 'true' }, Array.from({ length: round.limit }, () => h('i')));
    const wide = () => el.classList.contains('wide');
    const flags = h('div.lane.flags', { role: 'group', 'aria-label': 'Flags' }), names = h('div.lane.names', { role: 'group', 'aria-label': 'Names, A to Z' });
    const ticker = setInterval(() => { time.textContent = clock(Math.max(0, performance.now() - start) / 1000); }, 200);
    stop = () => clearInterval(ticker);

    function score() {
      const chances = round.limit - round.mixups.length;
      done.replaceChildren(`${round.matched.size} of ${round.flags.length}`, h('span', null, ' matched'));
      left.textContent = `${chances ? count(chances, 'chance') : 'No chances'} left`;
      left.classList.toggle('near', chances <= 2);
      [...pips.children].forEach((p, i) => p.classList.toggle('used', i >= chances));
    }
    function hold(b) {
      held?.setAttribute('aria-pressed', 'false');
      held = b;
      held?.setAttribute('aria-pressed', 'true');
    }
    const live = b => !b.matches('.done, .leaving');
    /** How far above or below a name a flag may be let go and still count: halfway to the next, so that there are no dead spots. */
    let reach = 2.5;

    /** A flag or a name. It can be dragged to the other side, or tapped and then its partner tapped. */
    function piece(isFlag, code) {
      const label = country(code).spokenName;
      const b = isFlag ? h('button.spot', { 'aria-label': describe(code, colourName), 'aria-pressed': 'false' }, flagImage(code)) : h('button.tag', { 'aria-pressed': 'false' }, label);
      const other = isFlag ? names : flags;
      let from = null, at = null, way = null, ghost = null, over = null, moved = false, press = 0, edge = 0, last = 0;

      const target = () => {
        const r = other.getBoundingClientRect(), slack = wide() ? 6 : 2.5, tall = !wide() && isFlag ? reach : slack;
        if (!wide() && (at[0] < r.left || at[0] > r.right || at[1] < r.top || at[1] > r.bottom)) return null;
        let best = null, near = Infinity;
        for (const x of other.children) {
          const q = x.getBoundingClientRect(), d = Math.hypot(q.x + q.width / 2 - at[0], q.y + q.height / 2 - at[1]);
          if (d < near && live(x) && at[0] >= q.left - slack && at[0] <= q.right + slack && at[1] >= q.top - tall && at[1] <= q.bottom + tall) [best, near] = [x, d];
        }
        return best;
      };
      const mark = x => { if (x === over) return; over?.classList.remove('over'); over = x; over?.classList.add('over'); };
      // Held near the top or bottom of the flags for a moment, they scroll along.
      const carry = now => {
        if (!ghost || !el.isConnected) return;
        const r = other.getBoundingClientRect(), inside = at[0] >= r.left && at[0] <= r.right, to = !inside ? 0 : at[1] < r.top + 60 ? -1 : at[1] > r.bottom - 60 ? 1 : 0;
        if (!to) edge = 0; else if (!edge) edge = now; else if (now - edge > 300) other.scrollTop += Math.round(to * 420 * Math.min(now - last, 50) / 1000);
        last = now;
        mark(target());
        requestAnimationFrame(carry);
      };
      // The piece rides above a finger so that it can be seen. The finger itself does the aiming.
      const follow = touch => { ghost.style.transform = `translate(${at[0]}px, ${at[1] - (touch ? 46 : 0)}px) translate(-50%, -50%)`; };
      const lift = touch => {
        way = 'drag';
        hold(null);
        note.textContent = '';
        ghost = h(`span.lifted${isFlag ? '' : '.tag'}`, { 'aria-hidden': 'true' }, isFlag ? flagImage(code) : label);
        el.append(ghost);
        b.classList.add('gone');
        edge = 0;
        follow(touch);
        requestAnimationFrame(carry);
      };
      const end = drop => {
        clearTimeout(press);
        from = null;
        if (!ghost) return;
        const t = drop && target();
        ghost.remove();
        ghost = null;
        b.classList.remove('gone');
        mark(null);
        if (t) match(b, t);
      };
      // On a flag in the column, a finger heading for the names drags, even at a steep slant, and one going up or down scrolls. Nothing else scrolls.
      const steer = (x, y) => {
        const across = x - from[0], along = Math.abs(y - from[1]);
        if (!way && Math.hypot(across, along) > 5) way = !isFlag || wide() || across > along * 0.55 ? 'drag' : 'scroll';
        return way;
      };
      b.addEventListener('pointerdown', e => {
        if (e.button || !e.isPrimary || !live(b)) return;
        from = at = [e.clientX, e.clientY];
        way = null;
        moved = false;
        clearTimeout(press);
        // A short press picks it up whichever way it then goes.
        if (e.pointerType === 'mouse') b.setPointerCapture(e.pointerId); else press = setTimeout(() => { if (from && !way && live(b)) lift(true); }, 220);
      });
      b.addEventListener('pointermove', e => {
        if (!from || !e.isPrimary) return;
        const touch = e.pointerType !== 'mouse';
        at = [e.clientX, e.clientY];
        if (Math.hypot(at[0] - from[0], at[1] - from[1]) > 5) {
          if (!ghost && (!touch || steer(...at) === 'drag')) lift(touch);
          if (ghost) moved = true;
        }
        if (ghost) follow(touch);
      });
      b.addEventListener('touchmove', e => { if (from && e.cancelable && (ghost || steer(e.touches[0].clientX, e.touches[0].clientY) !== 'scroll')) e.preventDefault(); }, { passive: false });
      b.addEventListener('pointerup', () => end(moved));
      b.addEventListener('pointercancel', () => end(false));
      b.addEventListener('click', () => {
        if (moved) { moved = false; return; }
        if (!live(b)) return;
        if (held && held.classList.contains('spot') !== isFlag) match(held, b); else hold(held === b ? null : b);
      });
      Object.assign(b, { code, isFlag });
      return b;
    }

    /** Takes a piece away and passes the keyboard on to its neighbour. Flags in the column close up. Nothing else moves, so that no other piece slips under a finger. */
    function close(b) {
      if (b.matches(':focus-visible')) {
        const all = [...b.parentNode.children], i = all.indexOf(b);
        (all.slice(i + 1).find(live) ?? all.slice(0, i).findLast(live))?.focus({ preventScroll: !b.isFlag });
      }
      if (!b.isFlag) return b.classList.add('leaving');
      if (wide()) return b.classList.add('left');
      b.style.height = `${b.offsetHeight}px`;
      b.getBoundingClientRect();
      b.classList.add('leaving');
      setTimeout(() => { b.classList.replace('leaving', 'left'); if (!wide()) b.style.height = ''; cue(); }, 240);
    }
    /** Shows that there are more flags below. */
    const cue = () => flags.classList.toggle('more', flags.scrollHeight - flags.scrollTop - flags.clientHeight > 20);
    /** Every flag at once, as large as they go, over as many rows of names as it takes. */
    function spread() {
      let size = Math.min(parseFloat(getComputedStyle(document.documentElement).fontSize), 20), gap = 7;
      const part = by => el.style.setProperty('--gap', `${by}px`);
      names.classList.remove('alone');
      part(gap);
      do {
        el.style.setProperty('--size', `${size}px`);
        el.style.setProperty('--tall', `${Math.round(size * 2.2)}px`);
      } while (names.offsetHeight > sides.clientHeight * 0.4 && (size -= 0.5) > 12);
      // Room left over on the rows goes between the names.
      const deep = names.offsetHeight;
      while (gap < 24 && (part(gap + 1), names.offsetHeight === deep)) gap++;
      part(gap);
      const box = getComputedStyle(flags), x = parseFloat(box.paddingLeft), y = parseFloat(box.paddingTop);
      const frames = boardFrames(round.flags.length, flags.clientWidth - x * 2, flags.clientHeight - y * 2);
      [...flags.children].forEach((b, i) => { const f = frames[i]; Object.assign(b.style, { left: `${x + f.x}px`, top: `${y + f.y}px`, width: `${f.w}px`, height: `${f.h}px` }); });
    }
    /** Lays the round out for the size of the window, which may change halfway through. */
    function arrange() {
      const now = roomy.matches;
      if (now !== wide()) {
        el.classList.toggle('wide', now);
        for (const b of flags.children) b.removeAttribute('style');
      }
      if (now) spread(); else { fit(); cue(); }
    }
    /** Finds the largest text, and then the tallest boxes, that let every name be seen at once. Before the text gets small, the flags give up some width. Room left over goes between the names. */
    function fit() {
      const room = names.getBoundingClientRect().bottom - parseFloat(getComputedStyle(names).paddingBottom);
      if (!names.clientHeight) return;
      const fits = (share, size, tall, gap = 5) => {
        el.style.setProperty('--gap', `${gap}px`);
        el.style.setProperty('--share', `${share}%`);
        el.style.setProperty('--size', `${size}px`);
        el.style.setProperty('--tall', `${tall}px`);
        return names.lastChild.getBoundingClientRect().bottom <= room + 0.5;
      };
      const most = Math.min(parseFloat(getComputedStyle(document.documentElement).fontSize), 20), snug = size => Math.round(size * 1.15 + 10);
      let share = 52, size = most, tall = 46;
      names.classList.remove('alone');
      while (!fits(share, size, snug(size)) && size > 9) {
        if (size > 14 || share <= 43) size -= 0.5; else { share -= 3; size = Math.min(most, size + 1); }
      }
      while (!fits(share, size, tall) && tall > snug(size)) tall--;
      names.classList.add('alone');
      for (let t = 46; t >= Math.max(40, snug(size)); t--) if (fits(share, size, t, 8)) {
        const [a, b] = [...names.children].map(x => x.getBoundingClientRect());
        reach = Math.min((b.top - a.bottom) / 2, 20);
        return;
      }
      names.classList.remove('alone');
      let gap = 5;
      if (tall === 46) while (gap < 16 && fits(share, size, tall, gap + 1)) gap++;
      fits(share, size, tall, gap);
      reach = gap / 2;
    }
    function match(a, b) {
      if (finished) return;
      hold(null);
      const [flag, name] = a.isFlag ? [a, b] : [b, a], label = country(name.code).spokenName;
      if (round.place(name.code, flag.code)) {
        note.textContent = '';
        flag.classList.add('done');
        flag.setAttribute('aria-label', `${label}, matched`);
        flag.append(h('span.tick', null, icon('check'), h('span', null, label)));
        close(name);
        if (round.isOver) finish(flag.code); else setTimeout(() => close(flag), 650);
      } else {
        const left = round.limit - round.mixups.length;
        note.textContent = left === 1 ? 'Last chance, the next mistake ends the round.' : `Not ${label}.${left ? ' +10 seconds' : ''}`;
        // The longest names leave no room for the whole word.
        if (note.scrollHeight > note.clientHeight + 1) note.textContent = note.textContent.replace(' seconds', 's');
        flag.classList.remove('shake');
        flag.getBoundingClientRect();
        flag.classList.add('shake');
        if (round.isLost) lose();
      }
      score();
    }
    /** No score, and no painting either: that is for a round that was won. */
    async function lose() {
      finished = true;
      stop();
      await wait(0.9);
      result(round);
    }
    async function finish(code) {
      finished = true;
      const s = { seconds: (performance.now() - start) / 1000, mistakes: round.mixups.length }, best = progress.record(s, id);
      stop();
      await wait(0.6);
      if (el.isConnected && !el.hidden) turn({ flag: cloth.country(code), swap: () => result(round, s, best) }); else result(round, s, best);
    }

    flags.append(...round.flags.map(c => piece(true, c)));
    names.append(...round.names.map(c => piece(false, c)));
    const arrow = h('i', { style: `animation-delay: ${Math.round(Math.max(0, start - performance.now()) + 300)}ms` });
    const sides = h('div.sides', null, flags, h('span.cue', { 'aria-hidden': 'true' }, arrow), names);
    el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out), h('span.clock', null, time, done), note, h('span.chances', null, left, pips)), sides);
    flags.addEventListener('scroll', cue, { passive: true });
    const sizes = new ResizeObserver(arrange);
    sizes.observe(sides);
    stop = () => { clearInterval(ticker); sizes.disconnect(); };
    score();
  }

  /** The whole round as a marked sheet. `s` is missing when too many mistakes ended it. */
  function result(round, s, best) {
    const sheet = round.sheet, words = { right: 'Right first try', mixed: 'Mixed up', missed: 'Not reached' };
    const mark = (kind, props) => h('span.mark', { 'data-mark': kind, ...props }, h('i', null, kind !== 'missed' && icon(kind === 'right' ? 'check' : 'cross')));
    const key = [['right', 'first try'], ['mixed', 'mixed up'], ['missed', 'not reached']].map(([kind, text]) => [kind, sheet.filter(m => m.mark === kind).length, text]).filter(k => k[1]);
    const how = s
      ? [s.mistakes > 0 && 'Your time: ', h('b', null, clock(total(s))), s.mistakes ? `. That's ${clock(s.seconds)} on the clock, plus ${s.mistakes * 10} seconds for ${count(s.mistakes, 'mistake')}.` : ' without a single mistake. Flawless.', best && ` Your fastest ${level.name.toLowerCase()} round yet.`]
      : `You matched ${round.matched.size} of ${round.flags.length} before your chances ran out. Go again?`;
    el.replaceChildren(h('div.scroll', null, h('div.column.result', null,
      h('h1', null, !s ? 'Out of chances' : best ? 'New best time!' : `All ${round.flags.length} matched!`), h('p', null, how),
      key.length > 1 && h('p.key', null, key.map(([kind, n, text]) => h('span', null, mark(kind, { 'aria-hidden': 'true' }), `${n} ${text}`))),
      news.length > 0 && stampNews(news),
      h('div.onward', null, h('p', null, 'Pick any flag to learn more about it and improve your skills.'), h('a.soft', { href: '#/flags' }, icon('flag'), 'Browse all flags')),
      h('div.marked', null, sheet.map(({ flag, said, mark: kind }) => h('a', { href: `#/flags/${flag}` },
        h('span.corner', { style: { '--wide': String(Math.min(1, country(flag).aspect / 1.5)) } }, hung(flag), mark(kind, { role: 'img', 'aria-label': `${words[kind]}: ` })),
        h('b', null, country(flag).spokenName),
        said.length > 0 && h('span.said', null, 'You said', said.map(name => h('em', null, country(name).spokenName)))))))),
    h('div.foot', null, h('button.soft', { onclick: out }, 'Done'), h('button.filled', { onclick: () => turn({ flag: anyFlag(), swap: play }) }, 'Play again')));
  }

  let begun = false;
  return { el, news: ids => { news = ids; }, title: `Flaggle, ${level.name.toLowerCase()}`, leave: out, shown() { if (!begun) { begun = true; play(); } }, gone: () => stop() };
}
