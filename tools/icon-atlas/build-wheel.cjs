// Builds the Emote Wheel's two pictures (UI/Screens/EmoteWheel):
//   assets/icons/emote-wheel.png  the wheel itself: gold rim, slices and hub
//   assets/icons/emote-art.png    the emotes, the lit slice and the pointer on the hub
// Usage: cd tools/icon-atlas && npm install && npm run build:wheel
// Upload each as an Image and put its id in src/shared/Config/Assets.luau. A different number
// of emotes needs SLICES changed here, an emote drawn for each, and both uploaded again.
const path = require('path');
const fs = require('fs');
const { Resvg } = require(path.join(__dirname, 'node_modules', '@resvg/resvg-js'));
const {
  DARK, GOLD, GOLD_HI, GOLD_LO, PURPLE, PURPLE_HI, PURPLE_LO, WHITE, RED, RED_LO,
  rect, circle, shape, line, both,
} = require('./shapes.cjs');

const SIZE = 1024, MID = SIZE / 2;
const SLICES = 8;
const STEP = 360 / SLICES;
const RIM = 500, FACE = 462; // the gold rim's outer and inner radius
const FROM = 156, TO = 444; // a slice
const HUB = 138;

const at = (angle, r) => {
  const a = (angle * Math.PI) / 180;
  return [r * Math.sin(a), -r * Math.cos(a)];
};
const n = (v) => v.toFixed(2);
// A slice pointing straight up from 0,0. Its sides run `gap` away from its neighbours' middle
// line all the way in, so the gap between two slices is the same width everywhere.
function slice(from, to, gap) {
  const edge = (r) => STEP / 2 - (Math.asin(gap / r) * 180) / Math.PI;
  const [ax, ay] = at(-edge(to), to), [bx, by] = at(edge(to), to);
  const [cx, cy] = at(edge(from), from), [dx, dy] = at(-edge(from), from);
  return `M${n(ax)} ${n(ay)}A${to} ${to} 0 0 1 ${n(bx)} ${n(by)}L${n(cx)} ${n(cy)}A${from} ${from} 0 0 0 ${n(dx)} ${n(dy)}Z`;
}
const fade = (id, stops) => `<linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1">${stops
  .map(([o, c]) => `<stop offset="${o}" stop-color="${c}"/>`).join('')}</linearGradient>`;
const round = (r, fill, extra = '') => `<circle r="${r}" fill="${fill}" ${extra}/>`;
const save = (name, defs, body) => {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${SIZE}" height="${SIZE}" viewBox="0 0 ${SIZE} ${SIZE}"><defs>${defs}</defs>${body}</svg>`;
  const out = path.join(__dirname, '..', '..', 'assets', 'icons', name);
  fs.writeFileSync(out, new Resvg(svg, { fitTo: { mode: 'original' } }).render().asPng());
  console.log('Wrote', out);
};

// The wheel. Light comes from above: every piece has a dark lip along its bottom.
const slices = Array.from({ length: SLICES }, (_, i) => {
  const turned = `transform="rotate(${i * STEP})"`;
  const d = slice(FROM, TO, 9);
  return `<g transform="translate(0 7)"><path ${turned} d="${d}" fill="#120B22" stroke="#120B22" stroke-width="12" stroke-linejoin="round"/></g>
    <path ${turned} d="${d}" fill="#3A2470" stroke="#3A2470" stroke-width="12" stroke-linejoin="round"/>
    <path ${turned} d="${slice(FROM + 3, TO - 3, 12)}" fill="url(#slice)" stroke="url(#slice)" stroke-width="8" stroke-linejoin="round"/>`;
}).join('');
save('emote-wheel.png',
  fade('rim', [[0, GOLD_HI], [0.3, GOLD], [0.7, GOLD], [1, GOLD_LO]])
  + fade('hub', [[0, '#2A2038'], [1, '#121016']])
  + `<radialGradient id="slice" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="${TO}"><stop offset="0.35" stop-color="#17112A"/><stop offset="1" stop-color="#2C1B57"/></radialGradient>`,
  `<g transform="translate(${MID} ${MID})">
    ${round(RIM + 11, DARK)}${round(RIM, GOLD_LO)}
    <g transform="translate(0 -5)">${round(RIM - 5, 'url(#rim)')}</g>
    ${round(RIM - 13, 'none', `stroke="${GOLD_HI}" stroke-width="5" opacity="0.75"`)}
    ${round(FACE, DARK)}
    ${slices}
    ${round(HUB + 10, DARK)}${round(HUB, GOLD_LO)}
    <g transform="translate(0 -3)">${round(HUB - 3, 'url(#rim)')}</g>
    ${round(HUB - 20, DARK)}${round(HUB - 26, 'url(#hub)')}
  </g>`);

// The emotes, in the same 128x128 boxes as the HUD icons, drawn at twice the size.
const SKY = '#6FC3FF', SKY_HI = '#C9EBFF', ORANGE = '#FF7A2E', AMBER = '#FFB52E', GREEN = '#8BD450';
const face = (color, light) => [circle(64, 64, 48, color), shape('M22 52 A44 44 0 0 1 106 52 A50 40 0 0 0 22 52Z', light)];
const tilt = (a, x, y) => `transform="rotate(${a} ${x} ${y})"`;
const palm = (color, light, low, extra) => [
  rect(32, 40, 15, 46, 7.5, color, extra), rect(48, 26, 15, 60, 7.5, color, extra), rect(64, 24, 15, 60, 7.5, color, extra), rect(80, 34, 15, 52, 7.5, color, extra),
  rect(32, 66, 63, 44, 20, color, extra), line('M92 88 L106 70', color, 14, extra),
  shape('M40 98 Q63 116 87 98 Q83 110 63 110 Q44 110 40 98Z', low, extra),
  rect(52, 31, 5, 24, 2.5, light, extra), rect(68, 29, 5, 24, 2.5, light, extra),
];
const emotes = {
  reaction_confetti: [
    shape('M44 46 L82 84 L20 110 Q14 112 16 106Z', GOLD), shape('M44 46 L54 56 L18 108 Q14 111 16 106Z', GOLD_HI),
    shape('M33 71 L38 59 L70 89 L58 94Z', PURPLE), shape('M24 91 L28 81 L47 99 L36 103Z', PURPLE),
    shape('M44 46 Q56 42 72 57 Q87 72 82 84 Q70 84 57 71 Q44 58 44 46Z', PURPLE_LO),
    line('M70 56 Q66 38 78 30 Q86 24 82 14', RED, 7), line('M78 64 Q90 68 96 58 Q102 50 114 56', PURPLE_HI, 7),
    rect(94, 24, 13, 13, 2, GOLD_HI, tilt(24, 100, 30)), rect(96, 80, 12, 12, 2, GREEN, tilt(40, 102, 86)), rect(50, 14, 12, 12, 2, SKY, tilt(-20, 56, 20)),
    circle(114, 82, 5, GOLD), circle(114, 14, 5, WHITE), circle(34, 30, 5, GOLD),
  ],
  reaction_applause: [
    ...palm(GOLD_LO, GOLD, GOLD_LO, 'transform="translate(18 10) rotate(24 64 64) scale(0.82)"'),
    ...palm(GOLD, GOLD_HI, GOLD_LO, 'transform="translate(-4 22) rotate(-14 64 64) scale(0.82)"'),
    line('M26 24 L33 35', WHITE, 7), line('M48 10 L50 22', WHITE, 7), line('M10 44 L21 49', WHITE, 7),
  ],
  reaction_hearts: [
    shape('M64 112 C44 92 14 74 14 46 C14 18 50 12 64 38 C78 12 114 18 114 46 C114 74 84 92 64 112Z', RED),
    shape('M64 112 C84 92 114 74 114 46 C114 40 112 34 109 30 C108 62 84 82 50 99 C55 104 60 108 64 112Z', RED_LO),
    line('M28 48 Q28 34 40 32', '#FFB3B5', 9),
  ],
  reaction_sick: [
    circle(64, 58, 44, GREEN), shape('M26 46 A42 42 0 0 1 102 46 A50 38 0 0 0 26 46Z', '#C4F39A'),
    line('M42 46 L54 54 L42 60', DARK, 6), line('M86 46 L74 54 L86 60', DARK, 6),
    shape('M46 74 Q64 64 82 74 L82 104 Q82 114 73 112 Q66 118 60 111 Q46 116 46 104Z', '#4FA324'),
  ],
  reaction_laugh: [
    ...face(GOLD, GOLD_HI),
    line('M36 56 Q46 42 55 56', DARK, 6), line('M73 56 Q82 42 92 56', DARK, 6),
    shape('M36 68 Q64 73 92 68 Q90 100 64 100 Q38 100 36 68Z', DARK), shape('M40 71 Q64 76 88 71 L87 78 Q64 82 41 78Z', WHITE), shape('M49 93 Q64 82 79 93 Q73 98 64 98 Q55 98 49 93Z', RED),
    shape('M30 58 Q36 78 24 86 Q10 90 9 77 Q10 66 30 58Z', SKY), shape('M98 58 Q92 78 104 86 Q118 90 119 77 Q118 66 98 58Z', SKY),
  ],
  reaction_shock: [
    ...face(SKY, SKY_HI), shape('M17 76 Q22 112 64 112 Q106 112 111 76 Q64 96 17 76Z', GOLD),
    shape('M18 72 Q40 82 64 82 Q88 82 110 72 L111 78 Q88 92 64 92 Q40 92 17 78Z', GOLD_HI),
    circle(46, 50, 12, WHITE), circle(82, 50, 12, WHITE), circle(46, 51, 5, DARK), circle(82, 51, 5, DARK),
    shape('M64 68 Q80 68 80 86 Q80 104 64 104 Q48 104 48 86 Q48 68 64 68Z', DARK),
    ...[1, -1].flatMap((s) => {
      const flip = s === 1 ? '' : 'transform="translate(128 0) scale(-1 1)"';
      return [rect(10, 62, 11, 34, 5.5, GOLD, flip), rect(20, 58, 11, 38, 5.5, GOLD, flip), rect(30, 64, 10, 32, 5, GOLD, flip), rect(10, 82, 30, 32, 12, GOLD, flip)];
    }),
  ],
  reaction_fire: [
    shape('M66 10 C72 34 106 46 106 80 C106 104 88 118 64 118 C40 118 22 104 22 80 C22 62 32 54 36 40 C44 46 46 52 47 58 C58 48 66 30 66 10Z', ORANGE),
    shape('M68 44 C70 60 92 66 92 88 C92 106 80 114 64 114 C48 114 36 104 36 90 C36 80 42 74 45 66 C52 70 54 74 55 78 C64 70 68 58 68 44Z', AMBER),
    shape('M65 76 C68 86 78 88 78 99 C78 108 72 113 64 113 C56 113 50 108 50 100 C50 90 62 88 65 76Z', '#FFF0A8'),
  ],
  reaction_crown: [
    shape('M18 94 L12 40 L40 60 L64 22 L88 60 L116 40 L110 94Z', GOLD), shape('M64 22 L88 60 L80 66 L64 40 L48 66 L40 60Z', GOLD_HI),
    rect(17, 88, 94, 20, 6, GOLD_LO), circle(64, 74, 9, PURPLE), circle(38, 77, 6, WHITE), circle(90, 77, 6, WHITE),
  ],
};
const CELL = 256;
const cells = Object.values(emotes).map((art, i) =>
  `<svg x="${(i % 4) * CELL}" y="${Math.floor(i / 4) * CELL}" width="${CELL}" height="${CELL}" viewBox="0 0 128 128">${both(art)}</svg>`).join('');

// The lit slice covers one of the wheel's slices and reaches a little further out. Its box is
// 512x512 with the wheel's middle at the bottom centre; it is turned in code, so it is shaded
// the same all round.
const lit = `<svg x="0" y="512" width="512" height="512" viewBox="-256 -512 512 512">
  <path d="${slice(FROM - 4, TO + 12, 4)}" fill="${DARK}" stroke="${DARK}" stroke-width="22" stroke-linejoin="round"/>
  <path d="${slice(FROM - 2, TO + 10, 7)}" fill="${GOLD}" stroke="${GOLD}" stroke-width="12" stroke-linejoin="round"/>
  <path d="${slice(FROM + 9, TO - 1, 16)}" fill="url(#lit)" stroke="url(#lit)" stroke-width="10" stroke-linejoin="round"/>
</svg>`;
// The pointer: 128x128, pointing up.
const pointer = `<svg x="512" y="512" width="128" height="128" viewBox="0 0 128 128">${both([
  shape('M64 26 L104 88 Q64 70 24 88Z', PURPLE), shape('M64 26 L64 77 Q44 79 24 88Z', PURPLE_HI),
])}</svg>`;
save('emote-art.png',
  `<radialGradient id="lit" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="${TO}"><stop offset="0.35" stop-color="${PURPLE_LO}"/><stop offset="0.8" stop-color="${PURPLE}"/><stop offset="1" stop-color="#A585FF"/></radialGradient>`,
  cells + lit + pointer);
