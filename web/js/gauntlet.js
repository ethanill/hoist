// The Gauntlet: Flaggle on Hard, a map of Orienteering and ten False Flags, one after another, with one clock and one lot of chances.
import { backButton, bar, chancesLeft, count, h, patch, pips } from './dom.js';
import { go, leave } from './app.js';
import { beast } from './beast.js';
import { gamePage } from './flaggle.js';
import { suspects } from './learn.js';
import { finishedMap, routePage } from './orienteering.js';
import { anyFlag, turn } from './passage.js';
import { playBar, stopwatch } from './playing.js';
import { progress } from './progress.js';
import { made, mark, resultsPage } from './results.js';
import { clock, gauntlet, PairRound, Run, timed } from './round.js';

/** The three rounds: the game, what it brings, what is done to its flags and what goes before its wrong answers. */
const games = [
  { id: 'flaggle', title: 'Flaggle', text: () => '25 flags, on Hard', done: 'matched', tried: 'You said' },
  { id: 'orienteering', title: 'Orienteering', text: run => `Your map: ${run.region.name}`, done: 'planted', tried: 'You tried' },
  { id: 'pairs', title: 'False Flag', text: () => 'Ten pairs, the closest we have', done: 'right', tried: 'You picked' }];
const numbers = ['one', 'two', 'three'];

/** How far a run has got: its rounds, each with the patch of its game, joined by a running stitch. */
const legs = run => h('ol.legs', null, games.map(({ id, title, text, done }, i) => {
  const r = run.rounds[i], state = r ? 'done' : i === run.next ? 'now' : 'later';
  const score = r && `${r.got} ${done}, ${r.mistakes ? count(r.mistakes, 'mistake') : 'no mistakes'}`;
  return h(`li.leg.is-${state}`, null, h('span.sewn', null, patch(id), r && mark('right')),
    h('span', null, h('b', null, title), h('span', null, score ?? text(run))));
}));

/** The way in, once it is open: the beast itself. Until then its panel on the Games page says what has to be done first, and leads nowhere. */
export function gauntletHome() {
  const lair = h('div.lair'), el = h('main.page.gauntlet', { tabindex: '-1' }, bar(backButton(() => leave('#/games'))), h('div.scroll', null, lair));
  const enter = () => go('#/gauntlet/play', { bitten: true });
  const { back, face, maw, wake } = beast({ page: el, lair, label: 'Enter', says: 'Enter The Gauntlet', onclick: enter });
  const last = h('span'), ribbon = h('img.ribbon', { src: 'data/gauntlet/cleared.webp', alt: 'Cleared', draggable: 'false' });
  lair.append(
    back, face, h('h1', null, 'The Gauntlet'), h('p', null, 'Three rounds, one clock, ten chances. ', last),
    h('div.bitten', null, maw, ribbon),
    h('ol.trio', { 'aria-label': 'The rounds' }, games.map(({ id, title }) => h('li', null, patch(id), title))));
  return { el, title: 'The Gauntlet', night: true, leave: () => leave('#/games'), shown() {
    const best = progress.gauntlet;
    last.textContent = best ? `Best ${timed(best)}` : 'Make them last.';
    ribbon.hidden = !best;
    wake();
  } };
}

/** One run through it: the rounds, the pauses between them and the results. */
export function gauntletPage() {
  const el = h('main.page.game', { tabindex: '-1' });
  let run = new Run(), leg = null, map = null, news = [], over = false, away = false;

  /** Nobody loses a whole round to a slip of the thumb. */
  function out() {
    if (!run.rounds.length || over) return leave('#/gauntlet');
    if (el.querySelector('dialog')) return;
    const ask = h('dialog', { 'aria-labelledby': 'leaving', onclose: () => ask.remove() },
      h('h2', { id: 'leaving' }, 'Leave The Gauntlet?'), h('p', null, "You'll have to start again from round one."),
      h('div', null, h('button.soft', { onclick() { ask.close(); leave('#/gauntlet'); } }, 'Leave'),
        h('button.filled', { onclick: () => ask.close(), autofocus: true }, 'Keep going')));
    el.append(ask);
    ask.showModal();
  }

  function show(look, ...content) {
    el.className = `page game ${look}`;
    el.replaceChildren(...content);
    el.focus({ preventScroll: true });
  }

  function play() {
    const n = run.next, relay = {
      el, seconds: run.seconds, left: run.left, of: gauntlet.chances, leave: out,
      end: (round, ...rest) => end({ sheet: round.sheet, got: round.matched.size, mistakes: round.mixups.length }, ...rest),
    };
    show(n === 1 ? 'run route' : 'run');
    leg = n === 0 ? gamePage('hard', relay) : n === 1 ? routePage(run.region.id, relay) : pairs(relay);
    leg.shown();
  }

  /** A round is over. One that was won is painted over, with `flag`, and one that was lost is not. */
  function end(round, seconds, flag, chart) {
    if (away) return;
    leg.gone();
    map = chart ?? map;
    run.end(round, seconds);
    const before = progress.gauntlet, fastest = !!run.score && progress.recordGauntlet(run.score) && !!before;
    const swap = () => { if (run.next === null) result(fastest); else pause(); };
    if (flag && el.isConnected && !el.hidden) turn({ flag, swap }); else swap();
  }

  function pause() {
    const n = run.rounds.length, dots = pips(gauntlet.chances), onward = () => turn({ flag: anyFlag(), swap() { if (!away) play(); } });
    dots.left(run.left);
    show('run', playBar(out, h('span.time', { role: 'timer', 'aria-label': 'Time so far' }, clock(run.seconds))),
      h('div.scroll', null, h('div.column.breather', null,
        h('h1', null, n === 1 ? 'One down, two to go' : 'Two down, one to go'), h('p', null, 'The clock has stopped. Take a breath.'),
        h('p.chances', null, dots, h(`b${run.left <= 2 ? '.near' : ''}`, null, run.left === 1 ? '1 chance left' : `${run.left} left`)), legs(run))),
      h('div.foot', null, h('button.filled', { onclick: onward }, `Start round ${numbers[n]}`)));
  }

  /** Ten pairs, with the clock stopped while the reader is told how to tell them apart. */
  function pairs({ seconds, left, of }) {
    const round = new PairRound(left), body = h('div.quiz'), dots = pips(of), watch = stopwatch(seconds);
    const done = h('span.done-count'), chances = h('b', { 'aria-live': 'polite' });
    let finished = false;
    function score() {
      const n = round.limit - round.mistakes;
      chances.textContent = chancesLeft(n);
      chances.classList.toggle('near', n <= 2);
      dots.left(n);
    }
    function ask() {
      const i = round.picked.length, { flags, asked } = round.questions[i];
      done.textContent = `${i + 1} of ${round.questions.length}`;
      done.setAttribute('aria-label', `Pair ${i + 1} of ${round.questions.length}`);
      body.replaceChildren(...suspects(flags, asked, code => {
        watch.pause();
        round.pick(code);
        score();
        return round.isLost ? 'See how it went' : round.isOver ? 'Finish' : 'Next pair';
      }, () => {
        if (finished) return;
        if (!round.isLost && !round.isOver) { watch.resume(); return ask(); }
        finished = true;
        end({ sheet: round.sheet, got: round.got, mistakes: round.mistakes }, watch.seconds, round.isLost ? null : anyFlag());
      }));
    }
    return { shown() {
      el.replaceChildren(playBar(out, h('span.clock', null, watch.el, done), h('span.note'), h('span.chances', null, chances, dots)), body);
      score();
      ask();
    }, gone: () => watch.stop() };
  }

  /** `fastest`: it took less than the best run before it. */
  function result(fastest) {
    over = true;
    const { score } = run, picture = map && finishedMap(run.region, map, run.rounds[1].sheet);
    show('run', ...resultsPage({
      title: !score ? 'Out of chances' : fastest ? 'New best time!' : 'You survived!',
      how: score ? made(score, fastest && 'Your fastest run yet.')
        : `Round ${numbers[run.rounds.length - 1]} got you, with ${run.got} of ${gauntlet.flags} flags done. Go again?`,
      sheets: run.rounds.map((r, i) => ({ marks: r.sheet, tried: games[i].tried })),
      news, picture, out,
      again() { [run, map, news, over] = [new Run(), null, [], false]; play(); },
    }));
    picture?.lay();
  }

  let begun = false;
  return {
    el, title: 'The Gauntlet', leave: out,
    news(ids) { news = ids; },
    shown() { if (!begun) { begun = true; play(); } },
    gone() { away = true; leg?.gone(); },
  };
}
