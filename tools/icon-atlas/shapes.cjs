// Shared by build-hud.cjs and build-wheel.cjs: the HUD art's colours and shapes.
// An icon is a list of shapes in a 128x128 box. both() draws them, outline first: every shape
// again in near-black with a fat stroke, so icons only describe their fills.
const OUTLINE = 13;
const DARK = '#0A080D';
const GOLD = '#E8BE3F', GOLD_HI = '#FFE58F', GOLD_LO = '#A87C1C';
const PURPLE = '#8257EC', PURPLE_HI = '#B79BFF', PURPLE_LO = '#4E2EA6';
const WHITE = '#FAF8F2', GREY = '#C6C2D2';
const RED = '#E5484D', RED_LO = '#A82A31';

const s = (tag, attrs, fill, extra = '') => ({ tag, attrs, fill, extra });
const rect = (x, y, w, h, r, fill, extra) => s('rect', `x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}"`, fill, extra);
const circle = (x, y, r, fill, extra) => s('circle', `cx="${x}" cy="${y}" r="${r}"`, fill, extra);
const shape = (d, fill, extra) => s('path', `d="${d}"`, fill, extra);
// A thick stroked line, for handles and limbs.
const line = (d, color, width, extra = '') => ({ tag: 'path', attrs: `d="${d}"`, stroke: color, width, extra });
const turn = (deg) => `transform="rotate(${deg} 64 64)"`;

function starPath(cx, cy, outer, inner, points) {
  let d = '';
  for (let i = 0; i < points * 2; i++) {
    const r = i % 2 ? inner : outer, a = (Math.PI * i) / points - Math.PI / 2;
    d += `${i ? 'L' : 'M'}${(cx + r * Math.cos(a)).toFixed(1)} ${(cy + r * Math.sin(a)).toFixed(1)}`;
  }
  return d + 'Z';
}
function draw(p, outline) {
  if (p.stroke) {
    const color = outline ? DARK : p.stroke, width = outline ? p.width + OUTLINE : p.width;
    return `<${p.tag} ${p.attrs} ${p.extra} fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
  }
  const stroke = outline ? `stroke="${DARK}" stroke-width="${OUTLINE}" stroke-linejoin="round"` : '';
  return `<${p.tag} ${p.attrs} ${p.extra} fill="${outline ? DARK : p.fill}" ${stroke}/>`;
}
const both = (parts) => parts.map((p) => draw(p, true)).join('') + parts.map((p) => draw(p, false)).join('');

module.exports = {
  DARK, GOLD, GOLD_HI, GOLD_LO, PURPLE, PURPLE_HI, PURPLE_LO, WHITE, GREY, RED, RED_LO,
  rect, circle, shape, line, turn, starPath, draw, both,
};
