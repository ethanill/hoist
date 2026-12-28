// The way in to the games. Each is shown as what it is: a flag to colour, names to put on flags, a flag to make up, and a passport to fill.
import { atlas, today } from './atlas.js';
import { compose, drawing, PaintSheet } from './art.js';
import { h, vector } from './dom.js';
import { emblemCrop, flagCanvas, flagImage, hung } from './flags.js';
import { design } from './generator.js';
import { nameOf } from './mixer.js';
import { anyFlag } from './passage.js';
import { passportPanel } from './passport.js';
import { progress, total } from './progress.js';
import { shuffled } from './random.js';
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

/** Four flags, and a name on its way to one of them. */
function toMatch() {
  const never = [today().code, ...atlas.twins.flat()];
  const four = shuffled(atlas.countries.filter(c => c.name.length < 8 && !never.includes(c.code) && Math.abs(c.aspect - 1.6) < 0.2)).slice(0, 4);
  return h('span.four', null, four.map((c, i) => h('span', null, hung(c.code), i === 3 && h('b', null, c.name))));
}

/** The flag the generator is showing, over the parts it was made from. */
function toMake(r) {
  return h('span.over', null, drawn(1.5, () => compose(r)), h('span.under', null, flagImage(r.layout), h('span.swatch.wide', null, atlas.kit[r.colours].palette.map(c => h('i', { style: { background: c } }))), r.emblem && emblemCrop(r.emblem)));
}

export function gamesPage() {
  const title = h('h1', null, 'Games');
  // The flag flies from the end of the title, with room left for the paint that drifts off it.
  const stage = new Stage({ hang(w, tall, aspect) {
    const x = title.offsetLeft + title.offsetWidth + 36, height = Math.min(tall * 0.62, (w - x) * 0.84 / aspect);
    return { x, y: tall * 0.52 - height / 2, width: height * aspect, height };
  } });
  stage.changes(anyFlag);
  const games = h('div.games'), pass = h('div.pass');
  const el = h('main.page.arcade', { tabindex: '-1' }, h('div.scroll', null, h('div.column', null, h('header.masthead', null, stage.el, title), games, pass)));
  const entry = (hash, title, text, now, picture) => h('a.entry', { href: hash },
    h('span.what', null, h('b', null, title), h('span', null, text), h('span.now', null, now)), h('span.picture', { 'aria-hidden': 'true' }, picture));

  return { el, title: 'Games', shown() {
    const c = today(), r = design(), done = levels.filter(l => progress.best(l.id));
    games.replaceChildren(
      entry('#/learn', 'Learn', 'Train your eye with colouring, flashcards and look-alikes.', progress.painted(c.code) ? `Today's flag is done: ${c.spokenName}` : `Today's flag: ${c.spokenName}`, toColour(c)),
      entry('#/flaggle', 'Flaggle', 'Jumbled flags, a list of names and a ticking clock. Match them all.', done.length ? `Best: ${done.map(l => `${l.name.toLowerCase()} ${clock(total(progress.best(l.id)))}`).join(', ')}` : 'Easy, medium or hard', toMatch()),
      entry('#/generator', 'Generator', 'Mash up real flags and invent your own country.', `Latest invention: ${nameOf(r)}`, toMake(r)));
    pass.replaceChildren(passportPanel());
    stage.show(stage.wanted ?? anyFlag());
    stage.wake();
  } };
}
