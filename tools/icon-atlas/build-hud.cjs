// Builds assets/icons/hud-icons.png: the full-colour, thick-outlined HUD icons.
// Usage: cd tools/icon-atlas && npm install && npm run build:hud
// Each icon is a list of shapes in a 128x128 box. The outline is drawn first by painting
// every shape again in near-black with a fat stroke, so icons only describe their fills.
// Order matters: a cell's position is its index. Add new icons at the END, then re-upload
// and update HUD_RECTS in src/client/UI/Core/Icons.luau.
const path = require('path');
const fs = require('fs');
const { Resvg } = require(path.join(__dirname, 'node_modules', '@resvg/resvg-js'));

const CELL = 128, COLS = 8, OUTLINE = 13;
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
const gear = Array.from({ length: 4 }, (_, i) => rect(53, 16, 22, 96, 6, GREY, turn(i * 45)));
const chipMarks = Array.from({ length: 6 }, (_, i) => rect(56, 17, 16, 17, 2, WHITE, turn(i * 60)));
const spade = 'M64 42 C70 54 84 60 84 72 C84 82 73 85 67 78 L71 90 L57 90 L61 78 C55 85 44 82 44 72 C44 60 58 54 64 42Z';

const icons = {
  servers: [
    ...[22, 52, 82].flatMap((y, i) => [
      rect(20, y, 88, 25, 7, i === 1 ? PURPLE : GOLD),
      rect(20, y, 88, 9, 5, i === 1 ? PURPLE_HI : GOLD_HI),
      circle(35, y + 14, 5, DARK), rect(48, y + 11, 46, 6, 3, DARK),
    ]),
  ],
  chat: [
    shape('M36 78 L30 108 L62 86Z', GREY),
    rect(16, 24, 96, 64, 22, WHITE), shape('M18 70 Q22 88 38 88 L90 88 Q108 88 110 70 Q104 78 90 78 L38 78 Q24 78 18 70Z', GREY),
    circle(42, 54, 7.5, PURPLE), circle(64, 54, 7.5, PURPLE), circle(86, 54, 7.5, PURPLE),
  ],
  players: [
    circle(86, 42, 17, PURPLE_HI), shape('M58 104 Q58 68 86 68 Q112 68 112 104Z', PURPLE),
    circle(47, 42, 21, GOLD_HI), shape('M14 108 Q14 70 47 70 Q80 70 80 108Z', GOLD), shape('M14 108 Q15 98 18 92 L76 92 Q80 98 80 108Z', GOLD_LO),
  ],
  settings: [...gear, circle(64, 64, 35, WHITE), circle(64, 64, 17, PURPLE), circle(64, 60, 11, PURPLE_HI)],
  shop: [
    line('M44 46 Q44 20 64 20 Q84 20 84 46', PURPLE_HI, 9),
    shape('M26 42 L102 42 L110 108 L18 108Z', GOLD), shape('M26 42 L102 42 L103.500 54 L24.500 54Z', GOLD_HI), shape('M20 94 L108 94 L110 108 L18 108Z', GOLD_LO),
    shape(starPath(64, 75, 17, 7.5, 5), WHITE),
  ],
  create: [
    rect(48, 18, 32, 92, 9, GOLD), rect(18, 48, 92, 32, 9, GOLD), rect(54, 48, 20, 32, 0, GOLD),
    rect(53, 23, 22, 9, 4, GOLD_HI), rect(23, 53, 24, 8, 4, GOLD_HI), rect(81, 53, 24, 8, 4, GOLD_HI), rect(52, 98, 24, 8, 4, GOLD_LO),
  ],
  key: [
    rect(56, 55, 56, 18, 5, GOLD), rect(84, 66, 11, 24, 3, GOLD), rect(100, 66, 11, 20, 3, GOLD), rect(60, 57, 48, 6, 3, GOLD_HI),
    circle(40, 64, 27, GOLD), shape('M16 56 A25 25 0 0 1 62 52 L52 57 A14 14 0 0 0 28 58Z', GOLD_HI), circle(40, 64, 10, DARK),
  ],
  cards: [
    rect(26, 26, 52, 76, 8, PURPLE, 'transform="rotate(-14 52 64)"'), rect(33, 33, 38, 62, 4, PURPLE_LO, 'transform="rotate(-14 52 64)"'),
    rect(48, 24, 54, 80, 8, WHITE, 'transform="rotate(10 75 64)"'), shape(spade, DARK, 'transform="translate(11 -2) rotate(10 64 66)"'),
  ],
  crown: [
    shape('M18 94 L12 40 L40 60 L64 22 L88 60 L116 40 L110 94Z', GOLD), shape('M64 22 L88 60 L80 66 L64 40 L48 66 L40 60Z', GOLD_HI),
    rect(17, 88, 94, 20, 6, GOLD_LO), circle(64, 74, 9, PURPLE), circle(38, 77, 6, WHITE), circle(90, 77, 6, WHITE),
  ],
  chip: [
    circle(64, 64, 49, GOLD), ...chipMarks, circle(64, 64, 32, GOLD_LO), circle(64, 64, 27, GOLD),
    shape(starPath(64, 64, 18, 8, 5), WHITE),
  ],
  credits: [
    shape('M64 12 L110 58 L64 116 L18 58Z', GOLD), shape('M64 12 L18 58 L42 58Z', GOLD_HI), shape('M64 12 L42 58 L86 58Z', WHITE),
    shape('M18 58 L42 58 L64 116Z', GOLD), shape('M42 58 L86 58 L64 116Z', GOLD_HI), shape('M86 58 L110 58 L64 116Z', GOLD_LO),
  ],
  leave: [
    rect(20, 16, 58, 96, 6, GOLD_LO), rect(29, 25, 40, 87, 3, DARK), shape('M29 25 L58 36 L58 112 L29 112Z', GOLD), circle(50, 72, 4.5, DARK),
    shape('M66 56 L88 56 L88 42 L114 66 L88 90 L88 76 L66 76Z', RED),
  ],
  seat: [
    rect(30, 98, 12, 14, 3, GOLD), rect(86, 98, 12, 14, 3, GOLD),
    rect(28, 16, 72, 68, 18, PURPLE), rect(36, 24, 56, 20, 10, PURPLE_HI),
    rect(26, 66, 76, 34, 8, PURPLE_LO), rect(34, 62, 60, 18, 7, PURPLE_HI),
    rect(14, 50, 22, 50, 10, GOLD), rect(92, 50, 22, 50, 10, GOLD),
  ],
  smile: [
    circle(64, 64, 48, GOLD), shape('M22 52 A44 44 0 0 1 106 52 A50 40 0 0 0 22 52Z', GOLD_HI),
    circle(47, 54, 7, DARK), circle(81, 54, 7, DARK), shape('M38 72 Q64 78 90 72 Q86 98 64 98 Q42 98 38 72Z', DARK), shape('M50 89 Q64 80 78 89 Q72 95 64 95 Q56 95 50 89Z', RED),
  ],
  hand: [
    rect(32, 34, 15, 50, 7.5, GOLD), rect(49, 20, 15, 60, 7.5, GOLD), rect(66, 22, 15, 60, 7.5, GOLD), rect(83, 36, 15, 48, 7.5, GOLD),
    line('M24 74 L40 92', GOLD, 15), rect(32, 66, 66, 44, 20, GOLD), shape('M42 98 Q65 116 88 98 Q84 110 65 110 Q46 110 42 98Z', GOLD_LO),
    rect(53, 24, 5, 22, 2.5, GOLD_HI), rect(70, 26, 5, 22, 2.5, GOLD_HI),
  ],
  star: [shape(starPath(64, 68, 54, 25, 5), GOLD), shape(starPath(64, 66, 33, 15, 5), GOLD_HI)],
  sick: [
    circle(64, 58, 44, '#8BD450'), shape('M26 46 A42 42 0 0 1 102 46 A50 38 0 0 0 26 46Z', '#C4F39A'),
    line('M42 46 L54 54 L42 60', DARK, 6), line('M86 46 L74 54 L86 60', DARK, 6),
    shape('M46 74 Q64 64 82 74 L82 104 Q82 114 73 112 Q66 118 60 111 Q46 116 46 104Z', '#4FA324'),
  ],
  vault: [
    rect(26, 98, 18, 14, 3, GREY), rect(84, 98, 18, 14, 3, GREY), rect(16, 18, 96, 86, 12, GOLD), rect(16, 18, 96, 14, 8, GOLD_HI),
    rect(27, 32, 74, 60, 6, PURPLE_LO), ...[0, 60, 120].map((a) => rect(60.5, 38, 7, 48, 3, WHITE, `transform="rotate(${a} 64 62)"`)), circle(64, 62, 14, GOLD), circle(64, 62, 5, DARK),
  ],
  close: [line('M36 36 L92 92 M92 36 L36 92', WHITE, 22)],
  // (new icons go after grid)
  grid: [rect(18, 18, 42, 42, 9, GOLD), rect(68, 18, 42, 42, 9, PURPLE), rect(18, 68, 42, 42, 9, PURPLE), rect(68, 68, 42, 42, 9, GOLD)],
  drink: [
    line('M74 40 L88 12', RED, 9), shape('M26 34 L102 34 L92 112 L36 112Z', WHITE), shape('M31 52 L97 52 L90 106 L38 106Z', PURPLE), shape('M31 52 L97 52 L95.500 64 L32.500 64Z', PURPLE_HI),
    rect(42, 72, 18, 18, 4, WHITE, 'transform="rotate(14 51 81)"'), rect(66, 80, 16, 16, 4, WHITE, 'transform="rotate(-12 74 88)"'),
  ],
  nametag: [
    rect(12, 34, 104, 62, 12, GOLD), rect(12, 34, 104, 16, 8, GOLD_HI), rect(22, 52, 84, 34, 6, PURPLE_LO), circle(39, 64, 8, WHITE), shape('M26 84 Q28 73 39 73 Q50 73 52 84Z', WHITE), rect(60, 59, 38, 7, 3, WHITE), rect(60, 72, 26, 7, 3, PURPLE_HI),
  ],
  aura: [
    shape('M64 10 Q70 50 106 56 Q70 62 64 102 Q58 62 22 56 Q58 50 64 10Z', PURPLE), shape('M64 30 Q67 53 86 56 Q67 59 64 82 Q61 59 42 56 Q61 53 64 30Z', PURPLE_HI),
    shape('M100 78 Q102 93 116 96 Q102 99 100 114 Q98 99 84 96 Q98 93 100 78Z', GOLD), shape('M28 82 Q30 93 41 95 Q30 97 28 108 Q26 97 15 95 Q26 93 28 82Z', GOLD),
  ],
};


// Card art, on the same image: suit pips (no outline, they sit on black cards) and the
// Jack, Queen, King and Joker portraits. SKIN/HAIR tones stay inside the gold family.
const SKIN = '#FFE9BF', SKIN_LO = '#E9C583', HAIR = '#2B2233';
const pips = {
  spade: [shape('M64 10 C74 34 112 50 112 80 C112 104 84 110 70 92 L80 118 L48 118 L58 92 C44 110 16 104 16 80 C16 50 54 34 64 10Z', GOLD)],
  heart: [shape('M64 114 C44 92 12 72 12 42 C12 14 50 8 64 34 C78 8 116 14 116 42 C116 72 84 92 64 114Z', PURPLE_HI)],
  diamond: [shape('M64 8 L108 64 L64 120 L20 64Z', PURPLE_HI)],
  club: [circle(64, 36, 25, GOLD), circle(35, 74, 25, GOLD), circle(93, 74, 25, GOLD), shape('M58 56 L70 56 Q70 94 82 118 L46 118 Q58 94 58 56Z', GOLD), circle(64, 66, 14, GOLD)],
};
const eyes = (y) => [circle(106, y, 7, DARK), circle(150, y, 7, DARK)];
const robe = (main, low, trim) => [
  shape('M14 326 Q18 236 84 224 L172 224 Q238 236 242 326Z', main), shape('M14 326 Q17 290 26 270 L62 326Z', low), shape('M242 326 Q239 290 230 270 L194 326Z', low),
  shape('M84 222 L128 286 L172 222 L194 234 L140 326 L116 326 L62 234Z', trim),
];
const portraits = {
  jack: [
    shape('M62 122 Q50 200 66 222 L190 222 Q206 200 194 122Z', GOLD_LO), ...robe(PURPLE, PURPLE_LO, GOLD),
    rect(108, 200, 40, 40, 10, SKIN_LO), rect(78, 96, 100, 122, 42, SKIN), ...eyes(152), line('M110 186 Q128 198 148 184', DARK, 7), shape('M124 156 L136 174 L122 174Z', SKIN_LO),
    shape('M186 86 Q240 60 226 8 Q176 14 164 80Z', WHITE), line('M222 16 Q206 60 180 82', GREY, 5),
    shape('M50 112 Q46 44 122 44 Q200 44 206 112 Q128 84 50 112Z', PURPLE), shape('M62 84 Q78 54 122 52 Q100 60 90 86Z', PURPLE_HI), shape('M46 104 Q128 74 210 104 L206 128 Q128 98 50 128Z', GOLD), circle(128, 101, 10, WHITE),
  ],
  queen: [
    shape('M58 118 Q24 220 50 268 L206 268 Q232 220 198 118 Q190 70 128 70 Q66 70 58 118Z', HAIR), ...robe(GOLD, GOLD_LO, PURPLE),
    rect(110, 200, 36, 44, 10, SKIN_LO), rect(80, 88, 96, 128, 46, SKIN),
    shape('M76 134 Q80 84 128 84 Q176 84 180 134 Q160 112 128 104 Q96 112 76 134Z', HAIR), ...eyes(152),
    line('M94 140 Q104 132 114 138', DARK, 5), line('M142 138 Q152 132 162 140', DARK, 5), shape('M112 184 Q128 176 144 184 Q128 202 112 184Z', RED),
    circle(70, 190, 9, GOLD), circle(186, 190, 9, GOLD),
    shape('M66 92 L52 24 L96 56 L128 8 L160 56 L204 24 L190 92 Q128 72 66 92Z', GOLD), shape('M128 8 L160 56 L146 62 L128 34 L110 62 L96 56Z', GOLD_HI), circle(128, 64, 11, PURPLE), circle(90, 71, 7, WHITE), circle(166, 71, 7, WHITE), circle(128, 254, 13, WHITE),
  ],
  king: [
    ...robe(PURPLE_LO, '#33207A', WHITE),
    rect(76, 84, 104, 130, 40, SKIN), ...eyes(142), line('M92 126 L116 130', HAIR, 9), line('M164 126 L140 130', HAIR, 9), shape('M122 146 L136 168 L118 168Z', SKIN_LO),
    shape('M68 122 L82 122 L88 170 Q108 164 128 176 Q148 164 168 170 L174 122 L188 122 Q202 218 128 262 Q54 218 68 122Z', HAIR), line('M108 194 L148 194', RED, 8), line('M128 214 L128 238', '#4A3D57', 5), line('M102 210 L112 230', '#4A3D57', 5), line('M154 210 L144 230', '#4A3D57', 5),
    rect(118, 4, 20, 40, 4, GOLD), rect(106, 14, 44, 16, 4, GOLD),
    shape('M58 100 L50 42 Q76 26 100 48 Q128 22 156 48 Q180 26 206 42 L198 100Z', GOLD), shape('M50 42 Q76 26 100 48 L104 82 L60 82Z', GOLD_HI), rect(54, 80, 148, 26, 8, GOLD_LO), circle(128, 93, 9, PURPLE), circle(90, 93, 6, WHITE), circle(166, 93, 6, WHITE),
  ],
  joker: [
    ...robe(PURPLE, PURPLE_LO, GOLD),
    shape('M128 60 Q60 10 26 74 Q18 96 24 112 Q56 82 84 122Z', PURPLE), shape('M128 60 Q196 10 230 74 Q238 96 232 112 Q200 82 172 122Z', GOLD), shape('M88 100 Q96 20 128 14 Q160 20 168 100Z', RED),
    rect(78, 90, 100, 128, 44, WHITE), shape('M76 112 Q128 78 180 112 L178 128 Q128 96 78 128Z', GOLD_HI),
    shape('M106 132 L118 152 L106 172 L94 152Z', PURPLE), shape('M150 132 L162 152 L150 172 L138 152Z', PURPLE), circle(106, 152, 6, DARK), circle(150, 152, 6, DARK), circle(128, 172, 10, RED), line('M100 188 Q128 212 156 188', DARK, 8),
    circle(24, 118, 13, GOLD_HI), circle(232, 118, 13, PURPLE_HI), circle(128, 14, 12, GOLD_HI),
  ],
};
const names = Object.keys(icons);
function draw(p, outline) {
  if (p.stroke) {
    const color = outline ? DARK : p.stroke, width = outline ? p.width + OUTLINE : p.width;
    return `<${p.tag} ${p.attrs} ${p.extra} fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
  }
  const stroke = outline ? `stroke="${DARK}" stroke-width="${OUTLINE}" stroke-linejoin="round"` : '';
  return `<${p.tag} ${p.attrs} ${p.extra} fill="${outline ? DARK : p.fill}" ${stroke}/>`;
}
const both = (parts) => parts.map((p) => draw(p, true)).join('') + parts.map((p) => draw(p, false)).join('');
const rects = [];
let body = '';
function place(name, art, x, y, w, h, top = 0) {
  body += `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 ${-top} ${w} ${h + top}">${art}</svg>`;
  rects.push(`\t["${name}"] = { Vector2.new(${x}, ${y}), Vector2.new(${w}, ${h}) },`);
}
// Icons fill the top (up to 4 rows less the pips row), pips sit at y=384, portraits at y=512.
const PIPS_Y = 384, PORTRAITS_Y = 512;
if (Math.ceil(names.length / COLS) * CELL > PIPS_Y) throw new Error('too many icons for this layout');
names.forEach((name, i) => place(name, both(icons[name]), (i % COLS) * CELL, Math.floor(i / COLS) * CELL, CELL, CELL));
Object.keys(pips).forEach((name, i) => place(name, pips[name].map((p) => draw(p, false)).join(''), i * CELL, PIPS_Y, CELL, CELL));
Object.keys(portraits).forEach((name, i) => place(name, both(portraits[name]), i * 256, PORTRAITS_Y, 256, 332, 10));
const W = 1024, H = 1024;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`;
const out = path.join(__dirname, '..', '..', 'assets', 'icons', 'hud-icons.png');
fs.writeFileSync(out, new Resvg(svg, { fitTo: { mode: 'original' } }).render().asPng());
console.log('Wrote', out);
console.log(rects.join('\n'));
