// True Colours: the flag of the day, and any other to colour. Name That Flag: cards to turn. False Flag: pairs that are easy to mix up.
import { atlas, country, tell, today } from './atlas.js';
import { cloth, describe, drawing, PaintSheet } from './art.js';
import { name } from './color.js';
import { uncoloured } from './colour.js';
import { h, icon, iconButton, named, vector } from './dom.js';
import { go, leave } from './app.js';
import { flagCanvas } from './flags.js';
import { progress } from './progress.js';
import { pick, shuffled } from './random.js';
import { Stage } from './stage.js';

export function learnPage() {
  const body = h('div.column'), stage = new Stage({ className: 'header' });
  const el = h('main.page.learn', { tabindex: '-1' }, h('header.bar', null, iconButton('back', 'Back', () => leave('#/games')), h('h1.title', null, 'True Colours'), h('span')), h('div.scroll', null, body));
  const row = (title, detail, i, onclick) => h('button.row', { onclick }, icon(i), h('span', null, h('b', null, title), h('span', null, detail)));

  function render() {
    const c = today(), done = progress.painted(c.code), total = atlas.countries.length, flag = h('span.today');
    if (done) flag.append(stage.el); else {
      flag.append(h('span.canvas', { style: { 'aspect-ratio': String(c.aspect), 'max-width': `calc(16rem * ${c.aspect})` } }));
      drawing(c.code).then(d => { const sheet = new PaintSheet(d), v = vector(sheet.w, sheet.h, ctx => sheet.draw(ctx)); flag.firstChild.append(v); v.redraw(); }, () => {});
    }
    body.replaceChildren(
      h('button.daily', { onclick: () => go(`#/learn/colour/${c.code}`, { flag: cloth.blank }) },
        h('span.ask', null, done ? `${c.spokenName}, from memory. Nice work.` : `Can you colour ${c.spokenName} from memory?`), flag,
        h('span.quiet', null, done ? 'Come back tomorrow for a new one.' : "Today's flag. Give it a go.")),
      h('div.rows', null,
        row('Colour a surprise flag', `${progress.paintedCount} of ${total} in your collection`, 'brush', () => go(`#/learn/colour/${uncoloured()}`, { flag: cloth.blank }))));
    if (done) { stage.show(cloth.country(c.code)); stage.wake(); }
  }
  return { el, title: 'True Colours', shown: render, leave: () => leave('#/games') };
}

/** See the flag, name it to yourself, turn the card, say whether you knew it. */
export function cardsPage() {
  const body = h('div.card'), tally = h('span.quiet'), recent = [today().code];
  const el = h('main.page.cards', { tabindex: '-1' }, h('header.bar', null, h('button.text', { onclick: () => leave('#/games') }, 'Done'), named('Name That Flag', tally), h('span')), body);

  /** Cards that were missed are far more likely, and nothing repeats within ten cards. */
  function deal() {
    const pool = atlas.countries.filter(c => !recent.includes(c.code)).flatMap(c => Array(([8, 5, 3, 1])[progress.box(c.code)]).fill(c)), c = pick(pool);
    recent.push(c.code);
    if (recent.length > 10) recent.shift();
    tally.textContent = `${progress.learning} learning, ${progress.known} known`;
    const flag = flagCanvas(c.code, { 'aria-label': describe(c.code, name) }), words = h('div.words', { 'aria-live': 'polite' }, h('p.ask', null, 'Whose flag is this?'));
    const answer = knew => { progress.answer(c.code, knew); deal(); };
    const show = h('button.filled', { onclick() {
      flag.setAttribute('aria-label', `Flag of ${c.spokenName}`);
      const p = c.parts[0];
      words.replaceChildren(h('h1', null, c.spokenName), h('p', null, `${p.title}. ${p.text}`));
      foot.replaceChildren(h('button.soft', { onclick: () => answer(false) }, 'Not yet'), h('button.filled', { onclick: () => answer(true) }, 'I knew it'));
      foot.lastChild.focus({ preventScroll: true });
    } }, 'Show the answer'), foot = h('div.foot', null, show);
    body.replaceChildren(h('div.room', null, h('div.fit', { style: { '--aspect': String(c.aspect) } }, flag)), words, foot);
  }
  deal();
  return { el, title: 'Name That Flag', leave: () => leave('#/games') };
}

/** Two flags and one name. Once one of them is picked, it says how to tell them apart. `answer` may return what to call the way on. */
export function suspects(flags, asked, answer, next) {
  const words = h('p.tell', { role: 'status' }), on = h('button.filled', { disabled: true, onclick: next }, 'Next pair');
  let picked = null;
  const choices = flags.map(code => {
    const label = h('span.label'), b = h('button.choice', { 'aria-label': describe(code, name), onclick() {
      if (picked) return;
      picked = code;
      on.textContent = answer(code) ?? on.textContent;
      for (const c of choices) {
        const yes = c.code === asked;
        c.b.classList.add(yes ? 'yes' : 'no');
        c.b.setAttribute('aria-label', country(c.code).spokenName);
        c.label.append(icon(yes ? 'check' : 'cross'), country(c.code).spokenName);
      }
      words.textContent = (picked === asked ? 'Yes! ' : 'Caught out. ') + tell(...flags);
      on.disabled = false;
    } }, h('span.fit', { style: { '--aspect': String(country(code).aspect) } }, flagCanvas(code, { 'aria-hidden': 'true' })), label);
    return { code, b, label };
  });
  return [h('h1', null, `Which one is ${country(asked).spokenName}?`), h('div.choices', null, choices.map(c => c.b)), words, h('div.foot', null, on)];
}

/** Two flags that look alike, one name. The answer always comes with the way to tell them apart. */
export function pairsPage() {
  const body = h('div.quiz'), tally = h('span.quiet'), deck = shuffled(atlas.pairs);
  const el = h('main.page.pairs', { tabindex: '-1' }, h('header.bar', null, h('button.text', { onclick: () => leave('#/games') }, 'Done'), named('False Flag', tally), h('span')), body);
  let i = 0, right = 0, run = 0;
  const count = () => { tally.textContent = `${right} right, pair ${i + 1} of ${deck.length}`; };

  function ask() {
    const pair = deck[i], flags = shuffled([pair.a, pair.b]), asked = pick(flags);
    count();
    body.replaceChildren(...suspects(flags, asked, code => {
      if (code === asked) { right++; progress.ran(++run); } else run = 0;
      count();
    }, () => { i = (i + 1) % deck.length; ask(); }));
  }
  ask();
  return { el, title: 'False Flag', leave: () => leave('#/games') };
}
