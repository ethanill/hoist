// Flaggle: flags down one side, names down the other. Match them against the clock.
import { atlas, country } from './atlas.js';
import { cloth, describe } from './art.js';
import { name as colourName } from './color.js';
import { count, h, icon, iconButton, wait } from './dom.js';
import { go, leave } from './app.js';
import { flagImage, hung } from './flags.js';
import { anyFlag, clears, turn } from './passage.js';
import { progress, total } from './progress.js';
import { clock, levels, Round } from './round.js';
import { Stage } from './stage.js';

export function flaggleHome() {
  const stage = new Stage({ className: 'header' }), cards = h('div.levels');
  const samples = levels.map(l => new Round(l).flags);
  const el = h('main.page.flaggle', { tabindex: '-1' }, h('div.scroll', null, h('div.column', null, stage.el, h('h1', null, 'Flaggle'),
    h('p', null, 'The flags are jumbled up and the names run from A to Z. Scroll through the flags, and drag each name across to its flag. The clock is running, and every mistake adds ten seconds. Five mistakes end an easy round, and ten end the others.'), cards)));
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

export function gamePage(id) {
  const el = h('main.page.game', { tabindex: '-1' });
  const level = levels.find(l => l.id === id), out = () => leave('#/flaggle');
  let stop = () => {};

  function play() {
    const round = new Round(level);
    let start = Math.max(performance.now(), clears), held = null, finished = false;
    const time = h('span.time', { role: 'timer', 'aria-label': 'Time' }, '0:00'), note = h('span.note', { role: 'status' }), done = h('b'), slips = h('span');
    const flags = h('div.side.flags', { role: 'group', 'aria-label': 'Flags' }), names = h('div.side.names', { role: 'group', 'aria-label': 'Names, A to Z' });
    const ticker = setInterval(() => { time.textContent = clock(Math.max(0, performance.now() - start) / 1000); }, 200);
    stop = () => clearInterval(ticker);

    function score() {
      done.textContent = `${round.matched.size} of ${round.flags.length}`;
      slips.textContent = `${round.mixups.length} of ${count(round.limit, 'mistake')}`;
      slips.classList.toggle('near', round.limit - round.mixups.length <= 2);
    }
    function hold(b) {
      held?.setAttribute('aria-pressed', 'false');
      held = b;
      held?.setAttribute('aria-pressed', 'true');
    }
    const live = b => !b.matches('.done, .leaving');

    /** A flag or a name. It can be dragged to the other side, or tapped and then its partner tapped. */
    function piece(isFlag, code) {
      const label = country(code).spokenName;
      const b = isFlag ? h('button.spot', { 'aria-label': describe(code, colourName), 'aria-pressed': 'false' }, flagImage(code)) : h('button.tag', { 'aria-pressed': 'false' }, label);
      const other = isFlag ? names : flags;
      let from = null, at = null, way = null, ghost = null, over = null, moved = false, press = 0, edge = 0, last = 0;

      const target = () => {
        const r = other.getBoundingClientRect();
        if (at[0] < r.left || at[0] > r.right || at[1] < r.top || at[1] > r.bottom) return null;
        return [...other.children].find(x => { const q = x.getBoundingClientRect(); return live(x) && at[0] >= q.left - 2.5 && at[0] <= q.right + 2.5 && at[1] >= q.top - 2.5 && at[1] <= q.bottom + 2.5; }) ?? null;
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
      // On a flag, a finger heading for the names drags, even at a steep slant, and one going up or down scrolls. Names do not scroll.
      const steer = (x, y) => {
        const across = x - from[0], along = Math.abs(y - from[1]);
        if (!way && Math.hypot(across, along) > 5) way = !isFlag || across > along * 0.55 ? 'drag' : 'scroll';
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

    /** Takes a piece away and passes the keyboard on to its neighbour. Flags close up. Names stay where they are, so that none moves under a finger. */
    function close(b) {
      if (b.matches(':focus-visible')) {
        const all = [...b.parentNode.children], i = all.indexOf(b);
        (all.slice(i + 1).find(live) ?? all.slice(0, i).findLast(live))?.focus({ preventScroll: !b.isFlag });
      }
      if (b.isFlag) {
        b.style.height = `${b.offsetHeight}px`;
        b.getBoundingClientRect();
        setTimeout(() => { b.remove(); cue(); }, 240);
      }
      b.classList.add('leaving');
    }
    /** Shows that there are more flags below. */
    const cue = () => flags.classList.toggle('more', flags.scrollHeight - flags.scrollTop - flags.clientHeight > 20);
    /** Finds the largest text, and then the tallest boxes, that let every name be seen at once. Before the text gets small, the flags give up some width. */
    function fit() {
      const room = names.getBoundingClientRect().bottom - parseFloat(getComputedStyle(names).paddingBottom);
      if (!names.clientHeight) return;
      const fits = (share, size, tall) => {
        el.style.setProperty('--share', `${share}%`);
        el.style.setProperty('--size', `${size}px`);
        el.style.setProperty('--tall', `${tall}px`);
        return names.lastChild.getBoundingClientRect().bottom <= room + 0.5;
      };
      const most = Math.min(parseFloat(getComputedStyle(document.documentElement).fontSize), 20), snug = size => Math.round(size * 1.15 + 10);
      let share = 52, size = most, tall = 46;
      while (!fits(share, size, snug(size)) && size > 9) {
        if (size > 14 || share <= 43) size -= 0.5; else { share -= 3; size = Math.min(most, size + 1); }
      }
      while (!fits(share, size, tall) && tall > snug(size)) tall--;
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
        note.textContent = round.limit - round.mixups.length === 1 ? 'One more mistake ends the round.' : `That isn't ${label}.`;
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
    el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out), time, note, h('span.score', null, done, slips)), h('div.sides', null, flags, h('span.cue', { 'aria-hidden': 'true' }, arrow), names));
    flags.addEventListener('scroll', cue, { passive: true });
    const sizes = new ResizeObserver(() => { fit(); cue(); });
    sizes.observe(names);
    stop = () => { clearInterval(ticker); sizes.disconnect(); };
    score();
  }

  /** The whole round as a marked sheet. `s` is missing when too many mistakes ended it. */
  function result(round, s, best) {
    const sheet = round.sheet, words = { right: 'Right first try', mixed: 'Mixed up', missed: 'Not reached' };
    const mark = (kind, props) => h('span.mark', { 'data-mark': kind, ...props }, h('i', null, kind !== 'missed' && icon(kind === 'right' ? 'check' : 'cross')));
    const key = [['right', 'first try'], ['mixed', 'mixed up'], ['missed', 'not reached']].map(([kind, text]) => [kind, sheet.filter(m => m.mark === kind).length, text]).filter(k => k[1]);
    const how = s
      ? ['Your time is ', h('b', null, clock(total(s))), s.mistakes ? `. That is ${clock(s.seconds)} on the clock, plus ${s.mistakes * 10} seconds for ${count(s.mistakes, 'mistake')}.` : ', with no mistakes.', best && ` It is your best ${level.name.toLowerCase()} round.`]
      : `You matched ${round.matched.size} of ${round.flags.length}. The ${{ 5: 'fifth', 10: 'tenth' }[round.limit]} mistake ended the round.`;
    el.replaceChildren(h('div.scroll', null, h('div.column.result', null,
      h('h1', null, s ? `All ${round.flags.length} matched` : 'Round over'), h('p', null, how),
      key.length > 1 && h('p.key', null, key.map(([kind, n, text]) => h('span', null, mark(kind, { 'aria-hidden': 'true' }), `${n} ${text}`))),
      h('div.marked', null, sheet.map(({ flag, said, mark: kind }) => h('a', { href: `#/flags/${flag}` },
        h('span.corner', { style: { '--wide': String(Math.min(1, country(flag).aspect / 1.5)) } }, hung(flag), mark(kind, { role: 'img', 'aria-label': `${words[kind]}: ` })),
        h('b', null, country(flag).spokenName),
        said.length > 0 && h('span.said', null, 'You said', said.map(name => h('em', null, country(name).spokenName)))))))),
    h('div.foot', null, h('button.soft', { onclick: out }, 'Done'), h('button.filled', { onclick: () => turn({ flag: anyFlag(), swap: play }) }, 'Play again')));
  }

  let begun = false;
  return { el, title: `Flaggle, ${level.name.toLowerCase()}`, leave: out, shown() { if (!begun) { begun = true; play(); } }, gone: () => stop() };
}
