// The Gauntlet: Flaggle on Hard, a map of Orienteering and ten False Flags, one after another, with one clock and one lot of chances.
import { atlas } from './atlas.js';
import { count, h, iconButton, patch, pips } from './dom.js';
import { go, leave } from './app.js';
import { gamePage } from './flaggle.js';
import { suspects } from './learn.js';
import { finishedMap, routePage } from './orienteering.js';
import { anyFlag, clears, turn } from './passage.js';
import { progress, total } from './progress.js';
import { made, mark, resultsPage } from './results.js';
import { clock, gauntlet, PairRound, Run } from './round.js';

/** One thing to be done, with the patch of its game. `state` is done, now or later. */
const row = (tag, props, name, title, text, state) => h(`${tag}.leg.is-${state}`, props, h('span.sewn', null, patch(name), state === 'done' && mark('right')), h('span', null, h('b', null, title), h('span', null, text)));

const games = [['flaggle', 'Flaggle', '25 flags, on Hard', 'matched'], ['orienteering', 'Orienteering', 'Ten flags, on any map it likes', 'planted'], ['pairs', 'False Flag', 'Ten pairs, the closest we have', 'right']];
/** The three rounds, joined by a running stitch. During a run it shows how far that has got. */
const legs = run => h('ol.legs', null, games.map(([id, title, text, done], i) => {
  const r = run?.rounds[i];
  return row('li', null, id, title, r ? `${r.got} ${done}, ${r.mistakes ? count(r.mistakes, 'mistake') : 'no mistakes'}` : run && i === 1 ? `Your map: ${run.region.name}` : text, r ? 'done' : !run || i === run.next ? 'now' : 'later');
}));

/** The way in. Until it is open, this says what has to be done first. */
export function gauntletHome() {
  const body = h('div.column');
  const el = h('main.page.gauntlet', { tabindex: '-1' }, h('header.bar', null, iconButton('back', 'Back', () => leave('#/games')), h('span'), h('span')), h('div.scroll', null, body));
  return { el, title: 'The Gauntlet', leave: () => leave('#/games'), shown() {
    const { locked, gauntlet: best } = progress, maps = atlas.regions.filter(g => progress.route(g.id)).length, hard = !!progress.best('hard'), enough = maps >= gauntlet.maps;
    body.replaceChildren(...[patch('gauntlet', progress.badge), h('h1', null, 'The Gauntlet'),
      h('p', null, locked ? "Three rounds, one clock and ten chances for the lot. It won't let you in until you've done both of these." : "Three rounds, one clock and ten chances for the lot. Run out, and it's back to the start."),
      best && h('p.quiet', null, `Best ${clock(total(best))}`),
      ...locked
        ? [h('div.legs.keys', null, row('a', { href: '#/flaggle' }, 'flaggle', 'Flaggle on Hard', hard ? 'Finished' : 'Not finished yet', hard ? 'done' : 'now'),
          row('a', { href: '#/orienteering' }, 'orienteering', `${gauntlet.maps} maps`, maps ? `${maps} finished${enough ? '' : `, ${gauntlet.maps - maps} to go`}` : 'None finished yet', enough ? 'done' : 'now'))]
        : [h('button.filled', { onclick: () => go('#/gauntlet/play') }, 'Enter The Gauntlet'), legs()]].filter(Boolean));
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
    const ask = h('dialog', { 'aria-labelledby': 'leaving', onclose: () => ask.remove() }, h('h2', { id: 'leaving' }, 'Leave The Gauntlet?'), h('p', null, "You'll have to start again from round one."),
      h('div', null, h('button.soft', { onclick() { ask.close(); leave('#/gauntlet'); } }, 'Leave'), h('button.filled', { onclick: () => ask.close(), autofocus: true }, 'Keep going')));
    el.append(ask);
    ask.showModal();
  }

  function show(look, ...content) {
    el.className = `page game ${look}`;
    el.replaceChildren(...content);
    el.focus({ preventScroll: true });
  }

  function play() {
    const n = run.next, relay = { el, seconds: run.seconds, left: run.left, of: gauntlet.chances, leave: out,
      end: (round, seconds, flag, chart) => end({ sheet: round.sheet, got: round.matched.size, mistakes: round.mixups.length }, seconds, flag, chart) };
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
    const before = progress.gauntlet, isBest = !!run.score && progress.recordGauntlet(run.score), swap = () => { if (run.next === null) result(isBest, before); else pause(); };
    if (flag && el.isConnected && !el.hidden) turn({ flag, swap }); else swap();
  }

  function pause() {
    const n = run.rounds.length, dots = pips(gauntlet.chances);
    dots.left(run.left);
    show('run', h('header.play', null, iconButton('close', 'Leave the game', out), h('span.time', { role: 'timer', 'aria-label': 'Time so far' }, clock(run.seconds))),
      h('div.scroll', null, h('div.column.breather', null, h('h1', null, n === 1 ? 'One down, two to go' : 'Two down, one to go'), h('p', null, 'The clock has stopped. Take a breath.'),
        h('p.chances', null, dots, h(`b${run.left <= 2 ? '.near' : ''}`, null, run.left === 1 ? '1 chance left' : `${run.left} left`)), legs(run))),
      h('div.foot', null, h('button.filled', { onclick: () => turn({ flag: anyFlag(), swap: () => { if (!away) play(); } }) }, `Start round ${n === 1 ? 'two' : 'three'}`)));
  }

  /** Ten pairs, with the clock stopped while the reader is told how to tell them apart. */
  function pairs({ seconds, left, of }) {
    const round = new PairRound(left), body = h('div.quiz'), dots = pips(of);
    const time = h('span.time', { role: 'timer', 'aria-label': 'Time' }, clock(seconds)), done = h('span.done-count'), chances = h('b', { 'aria-live': 'polite' });
    let since = Math.max(performance.now(), clears), finished = false;
    const now = () => seconds + (since === null ? 0 : Math.max(0, performance.now() - since) / 1000), ticker = setInterval(() => { time.textContent = clock(now()); }, 200);
    function score() {
      const n = round.limit - round.mistakes;
      chances.textContent = `${n ? count(n, 'chance') : 'No chances'} left`;
      chances.classList.toggle('near', n <= 2);
      dots.left(n);
    }
    function ask() {
      const i = round.picked.length, { flags, asked } = round.questions[i];
      done.textContent = `${i + 1} of ${round.questions.length}`;
      done.setAttribute('aria-label', `Pair ${i + 1} of ${round.questions.length}`);
      body.replaceChildren(...suspects(flags, asked, code => {
        seconds = now();
        since = null;
        round.pick(code);
        score();
        return round.isLost ? 'See how it went' : round.isOver ? 'Finish' : 'Next pair';
      }, () => {
        if (finished) return;
        if (!round.isLost && !round.isOver) { since = performance.now(); return ask(); }
        finished = true;
        end({ sheet: round.sheet, got: round.got, mistakes: round.mistakes }, seconds, round.isLost ? null : anyFlag());
      }));
    }
    return { shown() {
      el.replaceChildren(h('header.play', null, iconButton('close', 'Leave the game', out), h('span.clock', null, time, done), h('span.note'), h('span.chances', null, chances, dots)), body);
      score();
      ask();
    }, gone: () => clearInterval(ticker) };
  }

  function result(isBest, before) {
    over = true;
    const { score } = run, fastest = isBest && before, picture = map && finishedMap(run.region, map, run.rounds[1].sheet);
    show('run', ...resultsPage({ title: !score ? 'Out of chances' : fastest ? 'New best time!' : 'You survived!',
      how: score ? made(score, fastest && 'Your fastest run yet.') : `Round ${['one', 'two', 'three'][run.rounds.length - 1]} got you, with ${run.got} of ${gauntlet.flags} flags done. Go again?`,
      sheets: run.rounds.map((r, i) => ({ marks: r.sheet, tried: ['You said', 'You tried', 'You picked'][i] })), news, picture, out,
      again() { [run, map, news, over] = [new Run(), null, [], false]; play(); } }));
    picture?.lay();
  }

  let begun = false;
  return { el, news: ids => { news = ids; }, title: 'The Gauntlet', leave: out, shown() { if (!begun) { begun = true; play(); } }, gone() { away = true; leg?.gone(); } };
}
