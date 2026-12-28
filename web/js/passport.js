// The passport: a spread of two pages with a stamp for each thing achieved in the games. What the stamps look like and
// where they go comes from the iPhone app (Hoist/Model/Stamps.swift).
import { atlas } from './atlas.js';
import { leave } from './app.js';
import { h, iconButton, vector } from './dom.js';
import { progress, total } from './progress.js';
import { Seeded } from './random.js';
import { clock } from './round.js';
import { soFar } from './stamps.js';
import { still } from './stage.js';

const FONT = '"Avenir Next Condensed", "Roboto Condensed", "Arial Narrow", "Helvetica Neue", Arial, sans-serif';
/** The cover shows this far past the pages, in the units they are measured in. */
const RIM = 5;
/** On a phone: the space beside the passport, and how much shows from the fold on. */
const EDGE = 12, PEEK = 26;
const find = id => atlas.stamps.find(s => s.id === id);
const day = (text, month) => { const [y, m, d] = text.split('-').map(Number); return new Date(y, m - 1, d).toLocaleDateString('en-GB', { day: 'numeric', month, year: 'numeric' }); };

/** The small gaps in the ink of a rubber stamp. */
function wear(ctx, s) {
  const rng = new Seeded(atlas.stamps.indexOf(s) + 1);
  ctx.globalCompositeOperation = 'destination-out';
  for (let i = 0; i < 90; i++) {
    ctx.globalAlpha = 0.25 + rng.float() * 0.6;
    ctx.beginPath();
    ctx.arc(rng.float() * s.w, rng.float() * s.h, 0.25 + rng.float() ** 3 * 1.5, 0, 7);
    ctx.fill();
  }
}

/** The top prize is foil, which does not wear like ink. It catches the light. */
function shine(ctx, s) {
  const light = ctx.createLinearGradient(0, 0, s.w, s.h * 0.8);
  for (const [at, a] of [[0, 0.02], [0.22, 0.34], [0.36, 0.04], [0.55, 0], [0.7, 0.4], [0.82, 0.06], [1, 0.16]]) light.addColorStop(at, `rgb(255 255 255 / ${a})`);
  ctx.globalCompositeOperation = 'source-atop';
  ctx.fillStyle = light;
  ctx.fillRect(0, 0, s.w, s.h);
}

/** Draws a stamp in the colour of its canvas. One that has not been earned is only an outline of where it will go. */
function drawStamp(ctx, s, colour, earned) {
  const best = progress.best(s.id), date = progress.stamps[s.id];
  const fill = t => t.replace('{time}', earned && best ? clock(total(best)) : '').replace('{date}', earned && date ? day(date, 'short').toUpperCase() : '');
  ctx.fillStyle = ctx.strokeStyle = colour;
  ctx.textAlign = 'center';
  ctx.lineCap = ctx.lineJoin = 'round';
  for (const m of s.marks) {
    ctx.globalCompositeOperation = 'source-over';
    if (m.d) {
      if (m.out && !earned) continue;
      if (m.out) ctx.globalCompositeOperation = 'destination-out';
      const path = new Path2D(m.d);
      if (earned && !m.w) { ctx.fill(path); continue; }
      ctx.lineWidth = earned ? m.w : 1;
      ctx.setLineDash(earned ? [] : [2.5, 3]);
      ctx.stroke(path);
      continue;
    }
    const text = fill(m.t);
    if (!text) continue;
    ctx.font = `600 ${m.size}px ${FONT}`;
    if (m.out && earned) ctx.globalCompositeOperation = 'destination-out';
    if (m.r) {
      // Letters one at a time, each turned to stand on the curve.
      const wide = [...text].map(c => ctx.measureText(c).width + m.size * 0.1), all = wide.reduce((a, b) => a + b, 0), k = Math.min(1, m.wide * 1.06 / all);
      let along = 0;
      [...text].forEach((c, i) => {
        const a = (along + wide[i] / 2 - all / 2) * k / m.r;
        along += wide[i];
        ctx.save();
        ctx.translate(s.w / 2, s.w / 2);
        ctx.rotate(m.top ? a : -a);
        ctx.scale(k, 1);
        ctx.fillText(c, 0, m.top ? -m.r : m.r);
        ctx.restore();
      });
    } else ctx.fillText(text, m.x, m.y, m.wide * 1.06);
  }
  if (earned) (s.ink === 'gold' ? shine : wear)(ctx, s);
}

/** A picture of a stamp. */
export function stampPicture(s, earned = s.id in progress.stamps) {
  const el = vector(s.w, s.h, ctx => drawStamp(ctx, s, getComputedStyle(el).color, earned), { class: `stamp ${earned ? s.ink : 'todo'}`, 'aria-hidden': 'true' });
  return el;
}
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => requestAnimationFrame(() => document.querySelectorAll('canvas.stamp, canvas.print').forEach(c => c.redraw())));

/** The emblem on the cover. */
function crest() {
  const el = h('span.crest', { 'aria-hidden': 'true' });
  el.innerHTML = `<svg viewBox="0 0 120 120" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">${atlas.passport.crest.map(m => m.w ? `<path d="${m.d}" stroke-width="${m.w}"/>` : `<path d="${m.d}" fill="currentColor" stroke="none"/>`).join('')}</svg>`;
  return el;
}

/** The front of the passport, closed. */
const cover = () => h('span.cover', { 'aria-hidden': 'true' }, h('b', null, 'Passport'), crest(), h('span', null, 'Hoist'));

/** What to call stamps that have just been earned. */
const heading = ids => ids.includes('prize') ? 'Top prize' : ids.length > 1 ? `${ids.length} new stamps` : 'New stamp';

/** Tells the reader about new stamps, and leads to them. */
export const stampNews = ids => h('a.news', { href: '#/passport' }, h('span.seals', null, ids.slice(0, 3).map(id => stampPicture(find(id)))),
  h('span', null, h('b', null, heading(ids)), h('span', null, ids.map(id => find(id).title).join(', '))));

/** The way in from the Games page. It is the passport itself, so as not to be taken for another game: the cover, and past
    its edge a page with the top prize once it is won, the latest stamps, and outlines of those to come. */
export function passportPanel() {
  const all = atlas.stamps, dates = progress.stamps, got = all.filter(s => s.id in dates), fresh = progress.fresh.length;
  const when = s => s.id === 'prize' ? '9' : dates[s.id];
  const shown = [...got.sort((a, b) => (when(a) < when(b) ? 1 : when(a) > when(b) ? -1 : 0)), ...all.filter(s => !(s.id in dates))].slice(0, 4);
  return h('a.booklet', { href: '#/passport' },
    h('span.front', null, crest(), h('span.what', null, h('b', null, 'Passport'), h('span', null, 'Earn stamps for fast times, clean rounds and flags you know by heart.'), h('span.now', null, `${got.length} of ${all.length} stamps${fresh ? `, ${fresh} new` : ''}`))),
    h('span.peek', { 'aria-hidden': 'true' }, print(180, 560), h('span.seals', null, shown.map(s => { const el = stampPicture(s); el.style.setProperty('--r', String(s.w / s.h)); return el; }))));
}

/** The fine lines printed across a page, there to make it hard to copy. */
function print(H, W = atlas.passport.width) {
  const el = vector(W, H, ctx => {
    ctx.strokeStyle = getComputedStyle(el).color;
    ctx.lineWidth = 0.6;
    for (let y = -8; y < H + 8; y += 9) {
      ctx.beginPath();
      for (let x = 0; x <= W; x += 5) ctx.lineTo(x, y + Math.sin(x / 26 + y / 40) * 5);
      ctx.stroke();
    }
    for (let k = 0; k < 9; k++) {
      ctx.beginPath();
      for (let i = 0; i <= 240; i++) {
        const a = i / 120 * Math.PI, r = Math.min(W, H) * 0.4 * (0.74 + 0.26 * Math.cos(a * 8 + k / 9 * Math.PI * 2));
        ctx.lineTo(W / 2 + r * Math.cos(a), H / 2 + r * Math.sin(a));
      }
      ctx.stroke();
    }
  }, { class: 'print', 'aria-hidden': 'true' });
  return el;
}

export function passportPage() {
  // It opens with a flourish, so it closes with one.
  const out = () => leave('#/games', true);
  const slip = h('div.slip', { role: 'status' }), spread = h('div.spread');
  const arrow = h('button.turn', { onclick: () => go(1 - at) }), book = h('div.book', null, spread, arrow, h('i'), h('i')), scroll = h('div.scroll', null, book);
  const el = h('main.page.passport', { tabindex: '-1' }, h('header.bar', null, iconButton('back', 'Back', out), h('h1.title', null, 'Passport'), h('span')), scroll, slip);
  /** The page in view, where there is only room for one. */
  let at = 0;
  let shape = '', seen = '', room = 0, opening = false, fresh = [];

  function say(s) {
    for (const b of book.querySelectorAll('.place')) b.setAttribute('aria-pressed', String(b.dataset.id === s?.id));
    const got = Object.keys(progress.stamps).length;
    if (!s) return slip.replaceChildren(...(fresh.length
      ? [h('b', null, heading(fresh)), h('p', null, `${fresh.map(id => find(id).title).join(', ')}.`)]
      : [h('b', null, `${got} of ${atlas.stamps.length} stamps`), h('p', null, got === atlas.stamps.length ? "Passport full. You've earned every stamp." : 'Every outline is a stamp waiting to be earned. Tap one to see how.')]));
    const date = progress.stamps[s.id], best = date !== undefined && progress.best(s.id);
    slip.replaceChildren(h('b', null, s.title), h('p', null, [s.task, best && `Your best time is ${clock(total(best))}.`,
      date === undefined ? soFar(s.id, progress.done) : date ? `Stamped on ${day(date, 'long')}.` : 'You earned this before the stamp existed.'].filter(Boolean).join(' ')));
  }

  /** Both pages as large as they go. A phone has room for one at a time, and the edge of the other past the fold. */
  function fit() {
    const W = scroll.clientWidth, H = scroll.clientHeight, { width, low, tall, scale } = atlas.passport;
    if (!W || !H) return;
    const one = W < 640 && innerHeight > innerWidth, size = high => Math.min((W - 32) / (2 * width + 2 * RIM), (H - 20) / (high + 2 * RIM), 1.9);
    const way = !one && size(low) > size(tall) * scale * 1.25 ? 'low' : 'tall';
    // A longer text below must not make the page smaller.
    if (seen !== `${W} ${innerHeight}`) { seen = `${W} ${innerHeight}`; room = H; }
    const across = Math.min(W - EDGE - PEEK, 460) / (width + RIM), u = one ? Math.max(across * 0.7, Math.min(across, (room - 20) / (tall + 2 * RIM))) : size(atlas.passport[way]);
    const page = at;
    book.style.setProperty('--u', `${u}px`);
    if (shape !== `${way}${one}`) { shape = `${way}${one}`; lay(way, one); }
    go(page, true);
  }
  function lay(way, one) {
    const { width, pages, scale } = atlas.passport, H = atlas.passport[way], k = way === 'tall' ? scale : 1;
    const pressed = book.querySelector('[aria-pressed=true]')?.dataset.id;
    book.className = `book ${way}`;
    scroll.classList.toggle('one', one);
    book.style.setProperty('--w', width);
    book.style.setProperty('--h', H);
    spread.replaceChildren(...pages.map((title, p) => h('section.leaf', { 'aria-label': title }, h('div.side', null, print(H), h('h2', null, title),
      atlas.stamps.filter(s => s.page === p).map(s => {
        const [x, y, turn] = s[way], got = s.id in progress.stamps;
        return h('button.place', { 'data-id': s.id, 'aria-pressed': String(s.id === pressed), 'aria-label': `${s.title}, ${got ? 'stamped' : 'not stamped yet'}`,
          style: { '--x': String(x), '--y': String(y), '--wide': String(s.w * s.fit * k), '--high': String(s.h * s.fit * k), rotate: `${turn}deg` },
          onclick: e => { say(e.currentTarget.getAttribute('aria-pressed') === 'true' ? null : s); go(p); } }, stampPicture(s));
      })))));
  }

  /** Turns to a page, where only one fits. */
  function go(page, now) {
    if (!scroll.classList.contains('one')) return;
    scroll.scrollTo({ left: page ? scroll.scrollWidth : 0, behavior: now || still() ? 'instant' : 'smooth' });
    turned();
  }
  function turned() {
    at = scroll.classList.contains('one') && scroll.scrollLeft > (scroll.scrollWidth - scroll.clientWidth) / 2 ? 1 : 0;
    arrow.classList.toggle('back', at === 1);
    arrow.setAttribute('aria-label', `Turn to ${atlas.passport.pages[1 - at]}`);
  }
  scroll.addEventListener('scroll', turned, { passive: true });

  /** The cover swings open like that of a book, and new stamps come down one after another. */
  function open() {
    const [first, second] = spread.children, front = cover(), wide = second.offsetWidth, view = scroll.getBoundingClientRect();
    const swing = (a, b) => [a, b].map(d => ({ transform: `perspective(${scroll.classList.contains('one') ? 1400 : 2400}px) rotateY(${d}deg)` }));
    // Shut, it lies in the middle. Its cover is on the page to the right of the fold.
    const shut = (view.width - wide) / 2 - (second.getBoundingClientRect().left - view.left);
    second.append(front);
    front.animate(swing(0, -90), { duration: 420, delay: 180, easing: 'cubic-bezier(.5,0,.9,.6)', fill: 'both' }).finished.then(() => front.remove(), () => front.remove());
    first.animate(swing(90, 0), { duration: 460, delay: 600, easing: 'cubic-bezier(.2,.6,.3,1)', fill: 'backwards' });
    // The view follows once the cover is well on its way.
    spread.animate([{ translate: `${shut}px 0` }, { translate: '0 0' }], { duration: 660, delay: 420, easing: 'cubic-bezier(.45,0,.2,1)', fill: 'backwards' });
    arrow.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260, delay: 1050, fill: 'backwards' });
    // The top prize comes down last.
    [...fresh].sort((a, b) => (a === 'prize') - (b === 'prize')).forEach((id, i) => spread.querySelector(`[data-id=${id}]`)?.animate([{ scale: '1.9', opacity: 0 }, { opacity: 1, offset: 0.6 }, { scale: '.96', offset: 0.8 }, { scale: '1' }],
      { duration: 280, delay: 1150 + i * 170, easing: 'ease-in', fill: 'backwards' }));
  }

  new ResizeObserver(fit).observe(scroll);
  return { el, title: 'Passport', arriving() { opening = true; }, leave: out, shown() {
    fresh = [...progress.fresh];
    progress.sawPassport();
    shape = seen = '';
    // It opens at the page with the new stamps.
    if (opening) at = fresh.length && fresh.every(id => find(id).page === 1) ? 1 : 0;
    fit();
    say(null);
    if (opening) scroll.scrollTop = 0;
    if (opening && !still()) open();
    opening = false;
  } };
}
