// The page at the end of a round against the clock: the time, then the flags in groups, with the mistakes first and together.
import { country, tell } from './atlas.js';
import { count, h, icon } from './dom.js';
import { flagImage, hung } from './flags.js';
import { anyFlag, turn } from './passage.js';
import { stampNews } from './passport.js';
import { total } from './progress.js';
import { clock } from './round.js';

/** The badge for how a flag went: a tick, a cross or an empty circle. */
export const mark = kind => h('span.mark', { 'data-mark': kind, 'aria-hidden': 'true' }, h('i', null, kind !== 'missed' && icon(kind === 'right' ? 'check' : 'cross')));

/**
 * `s` is missing when too many mistakes ended the round. `done` is what the player did to a flag, `said` goes before the wrong answers,
 * `fastest` is for a best time and `picture` is something to show below the mistakes.
 */
export function results({ round, s, best, news = [], done, said: tried, fastest, picture, out, again }) {
  const sheet = round.sheet, of = kind => sheet.filter(m => m.mark === kind), alike = sheet.every(m => m.mark === sheet[0].mark);
  const how = s
    ? [s.mistakes > 0 && 'Your time: ', h('b', null, clock(total(s))), s.mistakes ? `. That's ${clock(s.seconds)} on the clock, plus ${s.mistakes * 10} seconds for ${count(s.mistakes, 'mistake')}.` : ' without a single mistake. Flawless.', best && ` ${fastest}`]
    : `You ${done} ${round.matched.size} of ${round.flags.length} before your chances ran out. Go again?`;
  // The heading is only worth having when there is another group to tell this one from.
  const group = (kind, words, list, look) => list.length > 0 && h('section', null, !alike && h('h2.kind', null, mark(kind), `${list.length} ${words}`), h(look, null, list.map(look === 'div.review' ? mistake : plain)));
  const plain = ({ flag }) => h('a', { href: `#/flags/${flag}` }, hung(flag), h('b', null, country(flag).spokenName));
  // What it was taken for is shown as well, small and named, and how to tell the two apart where that is known.
  const mistake = ({ flag, said }) => h('a', { href: `#/flags/${flag}` }, hung(flag), h('span', null,
    h('b', null, country(flag).spokenName),
    h('span.said', null, tried, said.map(name => h('em', null, flagImage(name), country(name).spokenName))),
    said.map(name => tell(flag, name)).filter(Boolean).map(t => h('span.apart', null, t))));
  return [h('div.scroll', null, h('div.column.result', null,
    h('h1', null, !s ? 'Out of chances' : best ? 'New best time!' : `All ${round.flags.length} ${done}!`), h('p', null, how),
    news.length > 0 && stampNews(news),
    group('mixed', 'mixed up', of('mixed'), 'div.review'),
    picture,
    h('div.onward', null, h('p', null, 'Pick any flag to learn more about it and improve your skills.'), h('a.soft', { href: '#/flags' }, icon('flag'), 'Browse all flags')),
    group('missed', 'not reached', of('missed'), 'div.marked'),
    group('right', 'right first try', of('right'), 'div.marked'))),
  h('div.foot', null, h('button.soft', { onclick: out }, 'Done'), h('button.filled', { onclick: () => turn({ flag: anyFlag(), swap: again }) }, 'Play again'))];
}
