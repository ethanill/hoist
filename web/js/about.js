// What Hoist is, how its text was checked, and where each flag's history and meanings come from.
import { atlas } from './atlas.js';
import { h, iconButton } from './dom.js';
import { leave } from './app.js';
import { hung } from './flags.js';
import { anyFlag } from './passage.js';
import { Stage } from './stage.js';

const outside = (s, props) => h('a', { href: s.url, target: '_blank', rel: 'noopener', ...props }, s.title);

export function aboutPage() {
  const stage = new Stage({ className: 'header' }), words = h('div.column');
  const el = h('main.page.colophon', { tabindex: '-1' }, h('header.bar', null, iconButton('back', 'Back', () => leave('#/flags')), h('span'), h('span')), h('div.scroll', null, words));

  async function fill() {
    let s;
    try {
      const r = await fetch('data/sources.json');
      if (!r.ok) throw Error(r.status);
      s = await r.json();
    } catch {
      return words.replaceChildren(h('div.empty', { role: 'status' }, h('h2', null, 'This page could not be loaded'), h('p', null, 'Check your connection, then try again.'), h('button.filled', { onclick: fill }, 'Try again')));
    }
    words.replaceChildren(stage.el,
      ...s.about.map((a, i) => h('section', null, h(i ? 'h2' : 'h1', null, a.title), h('p', null, a.text), a.link && h('p', null, outside(a.link)))),
      h('section', null, h('h2', null, 'Main sources'),
        h('ul.main-sources', null, s.main.map(m => h('li', null, outside(m), h('p.quiet', null, m.about))))),
      h('section', null, h('h2', null, 'Flag by flag'), h('p', null, 'What was read for each flag, besides the World Factbook.'),
        h('ul.by-flag', null, atlas.countries.map(c => h('li', null, hung(c.code, { loading: 'lazy', width: 540, height: 360 }),
          h('div', null, h('b', null, c.name), s.flags[c.code].map(l => h('div', null, outside(l, { 'aria-label': `${l.title}, ${c.spokenName}` })))))))));
    stage.wake();
  }
  fill();
  return { el, title: 'About', tab: 'flags', leave: () => leave('#/flags'), shown() { stage.show(stage.wanted ?? anyFlag()); stage.wake(); } };
}
