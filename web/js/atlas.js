// All the flag data except the artwork itself, which is fetched one flag at a time (see art.js).
export const atlas = { countries: [], kit: {}, pairs: [], twins: [], fields: {}, stamps: [], passport: null, regions: [], byCode: new Map() };

export async function load(read = p => fetch(`data/${p}.json`).then(r => { if (!r.ok) throw Error(`${p}: ${r.status}`); return r.json(); })) {
  const [flags, kit, extra, regions] = await Promise.all(['flags', 'kit', 'extra', 'maps/regions'].map(read));
  atlas.byCode = new Map(flags.map(c => [c.code, c]));
  for (const c of flags) {
    c.spokenName = spoken(c.name);
    c.letter = plain(c.name)[0].toUpperCase();
  }
  Object.assign(atlas, { kit, regions, pairs: extra.pairs, twins: extra.twins, fields: extra.fields, stamps: extra.stamps, passport: extra.passport, countries: extra.order.map(c => atlas.byCode.get(c)) });
}

export const country = code => atlas.byCode.get(code);
export const plain = s => s.normalize('NFD').replace(/\p{M}/gu, '');

/** "Congo, DR" reads as "DR Congo" everywhere except the index. */
function spoken(name) {
  const bits = name.split(', ');
  if (bits.length !== 2) return name;
  return bits[1] === 'Republic' ? `Republic of the ${bits[0]}` : `${bits[1]} ${bits[0]}`;
}

/** The flag for today: the same all day, different tomorrow, every flag once per cycle. */
export function today(now = new Date()) {
  const day = Math.round((Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) - Date.UTC(2001, 0, 1)) / 864e5), n = atlas.countries.length;
  return atlas.countries[(day * 83 % n + n) % n];
}

export const lookAlikes = code => atlas.pairs.filter(p => p.a === code || p.b === code);
/** How to tell two flags apart, if they are a pair that people mix up. */
export const tell = (a, b) => lookAlikes(a).find(p => p.a === b || p.b === b)?.tell;
export const thumb = code => `data/thumbs/${code}.png`;
