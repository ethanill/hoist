// The way in to the games. Each is shown as what it is: names to put on flags, a flag to colour, a pack of cards, a pair that could be twins,
// a flag to make up, and a passport to fill. Flaggle comes first.
import { atlas, country, today } from './atlas.js';
import { compose, drawing, PaintSheet } from './art.js';
import { h, vector } from './dom.js';
import { emblemCrop, flagCanvas, flagImage, hung } from './flags.js';
import { design } from './generator.js';
import { nameOf } from './mixer.js';
import { anyFlag } from './passage.js';
import { passportPanel } from './passport.js';
import { progress, total } from './progress.js';
import { pick, shuffled } from './random.js';
import { clock, levels } from './round.js';
import { Stage } from './stage.js';

/** Draws into a holder once the shapes have arrived, keeping its place until then. */
function drawn(aspect, make) {
  const holder = h('span.fit', { style: { '--aspect': String(aspect) } });
  make().then(({ w, h: tall, draw }) => {
    const v = vector(w, tall, draw);
    holder.style.setProperty('--aspect', String(w / tall));
    holder.append(v);
    v.redraw();
  }, () => {});
  return holder;
}

/** The same every day, so they say nothing about the colours of today's flag. */
const paints = ['#ce1126', '#fcd116', '#009b3a', '#0038a8', '#ffffff', '#000000'];

/** Today's flag, waiting for its colours, or in them once it has been done. */
function toColour(c) {
  const flag = progress.painted(c.code) ? h('span.fit', { style: { '--aspect': String(c.aspect) } }, flagCanvas(c.code))
    : drawn(c.aspect, async () => { const s = new PaintSheet(await drawing(c.code)); return { w: s.w, h: s.h, draw: ctx => s.draw(ctx) }; });
  return h('span.over', null, flag, h('span.under.pots', null, paints.map(p => h('i', { style: { background: p } }))));
}

/** Flags, and a name on its way to the last of them. A narrow page has room for four of the six. */
function toMatch() {
  const never = [today().code, ...atlas.twins.flat()];
  const six = shuffled(atlas.countries.filter(c => c.name.length < 8 && !never.includes(c.code) && Math.abs(c.aspect - 1.6) < 0.2)).slice(0, 6);
  return h('span.few', null, six.map((c, i) => h('span', null, hung(c.code), i === 5 && h('b', null, c.name))));
}

/** The top of a pack of cards. */
function toName() {
  const three = shuffled(atlas.countries.filter(c => c.code !== today().code && Math.abs(c.aspect - 1.5) < 0.12)).slice(0, 3);
  return h('span.pack', null, three.map(c => h('span', null, flagImage(c.code))));
}

/** Two flags that are easy to mix up, and the name of one. */
function toDoubt() {
  const fits = code => code !== today().code && country(code).name.length < 12 && country(code).aspect > 1.4;
  const { a, b } = pick(atlas.pairs.filter(p => fits(p.a) && fits(p.b)));
  return h('span.twins', null, hung(a), hung(b), h('b', null, `${country(pick([a, b])).name}?`));
}

/** The flag the generator is showing, over the parts it was made from. */
function toMake(r) {
  return h('span.over', null, drawn(1.5, () => compose(r)), h('span.under', null, flagImage(r.layout), h('span.swatch.wide', null, atlas.kit[r.colours].palette.map(c => h('i', { style: { background: c } }))), r.emblem && emblemCrop(r.emblem)));
}

export function gamesPage() {
  const title = h('h1', null, 'Games');
  // The flag flies from the end of the title, with room left for the paint that drifts off it.
  const stage = new Stage({ hang(w, tall, aspect) {
    const x = title.offsetLeft + title.offsetWidth + 42, height = Math.min(tall * 0.62, (w - x) * 0.84 / aspect);
    return { x, y: tall * 0.52 - height / 2, width: height * aspect, height };
  } });
  stage.changes(anyFlag);
  const games = h('div.panels'), pass = h('div.pass');
  const el = h('main.page.arcade', { tabindex: '-1' }, h('div.scroll', null, h('div.column', null, h('header.masthead', null, stage.el, title), h('div.games', null, games), pass)));
  const entry = (hash, title, text, now, picture, lead) => h(`a.entry${lead ? '.lead' : ''}`, { href: hash },
    h('span.what', null, h('b', null, title), h('span', null, text), h('span.now', null, now)), h('span.picture', { 'aria-hidden': 'true' }, picture));

  return { el, title: 'Games', shown() {
    const c = today(), r = design(), done = levels.filter(l => progress.best(l.id));
    games.replaceChildren(
      entry('#/flaggle', 'Flaggle', 'Jumbled flags, a list of names and a ticking clock. Match them all.', done.length ? `Best: ${done.map(l => `${l.name.toLowerCase()} ${clock(total(progress.best(l.id)))}`).join(', ')}` : 'Easy, medium or hard', toMatch(), true),
      entry('#/learn', 'True Colours', "Colour a flag from memory. There's a new one every day.", progress.painted(c.code) ? `Today's flag is done: ${c.spokenName}` : `Today's flag: ${c.spokenName}`, toColour(c)),
      entry('#/learn/cards', 'Name That Flag', 'One flag at a time. Say whose it is, then turn the card.', `${progress.known} of ${atlas.countries.length} known`, toName()),
      entry('#/learn/pairs', 'False Flag', "Two flags that could be twins. Don't pick the impostor.", `${atlas.pairs.length} pairs`, toDoubt()),
      entry('#/generator', 'New Nation', 'Mash up real flags and invent your own country.', `Latest: ${nameOf(r)}`, toMake(r)));
    pass.replaceChildren(passportPanel());
    stage.show(stage.wanted ?? anyFlag());
    stage.wake();
  } };
}
