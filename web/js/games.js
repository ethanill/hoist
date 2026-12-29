// The way in to the games. Each has a panel with its embroidered patch, and under them is a passport to fill. Flaggle and Orienteering lead, as equals.
// The Gauntlet comes last, as it opens only to those who have come far enough in both.
import { atlas, today } from './atlas.js';
import { h, patch } from './dom.js';
import { design } from './generator.js';
import { nameOf } from './mixer.js';
import { anyFlag } from './passage.js';
import { passportPanel } from './passport.js';
import { progress, total } from './progress.js';
import { clock, levels } from './round.js';
import { Stage } from './stage.js';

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
  // Still locked, a game is only an outline, like a stamp that has not been earned, and a sign, not a link.
  const entry = (hash, title, text, now, id, over) => h(`${over === 'padlock' ? 'div.locked' : 'a'}.entry${['flaggle', 'orienteering', 'gauntlet'].includes(id) ? '.lead' : ''}`, over === 'padlock' ? null : { href: hash },
    h('span.what', null, h('b', null, title), h('span', null, text), h('span.now', null, now)), patch(id, over));

  return { el, title: 'Games', shown() {
    const c = today(), r = design(), done = levels.filter(l => progress.best(l.id)), routes = atlas.regions.filter(g => progress.route(g.id)).length;
    games.replaceChildren(
      h('div.leads', null,
        entry('#/flaggle', 'Flaggle', 'Jumbled flags, a list of names and a ticking clock. Match them all.', done.length ? `Best: ${done.map(l => `${l.name.toLowerCase()} ${clock(total(progress.best(l.id)))}`).join(', ')}` : 'Easy, medium or hard', 'flaggle'),
        entry('#/orienteering', 'Orienteering', 'Ten flags, one map. Plant each flag where it belongs.', routes ? `${routes} of ${atlas.regions.length} maps finished` : `${atlas.regions.length} maps to explore`, 'orienteering')),
      entry('#/learn', 'True Colours', "Colour a flag from memory. There's a new one every day.", progress.painted(c.code) ? `Today's flag is done: ${c.spokenName}` : `Today's flag: ${c.spokenName}`, 'learn'),
      entry('#/learn/cards', 'Name That Flag', 'One flag at a time. Say whose it is, then turn the card.', `${progress.known} of ${atlas.countries.length} known`, 'cards'),
      entry('#/learn/pairs', 'False Flag', "Two flags that could be twins. Don't pick the impostor.", `${atlas.pairs.length} pairs`, 'pairs'),
      entry('#/generator', 'New Nation', 'Mash up real flags and invent your own country.', `Latest: ${nameOf(r)}`, 'generator'),
      entry('#/gauntlet', 'The Gauntlet', 'Ten chances, no mercy and something that bites.', progress.locked ?? (progress.gauntlet ? `Best: ${clock(total(progress.gauntlet))}` : "It's open. Good luck."), 'gauntlet', progress.badge));
    pass.replaceChildren(passportPanel());
    stage.show(stage.wanted ?? anyFlag());
    stage.wake();
  } };
}
