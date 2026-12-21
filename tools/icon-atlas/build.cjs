// Builds the icon atlas. Usage: cd tools/icon-atlas && npm install && npm run build
const path = require('path');
const fs = require('fs');
const base = path.join(__dirname, 'node_modules');
const { Resvg } = require(path.join(base, '@resvg/resvg-js'));
// Order matters: a cell's position is its index. Add new icons at the END so existing
// offsets in src/client/UI/Core/Icons.luau stay valid, then re-upload and update the map.
const names = require('./icons.json');
const out = path.join(__dirname, '..', '..', 'assets', 'icons', 'atlas.png');
const CELL = 64, ICON = 48, COLS = 8;
const rows = Math.ceil(names.length / COLS);
const W = CELL * COLS, H = CELL * rows;
let body = '';
const map = {};
names.forEach((n, i) => {
  let svg = fs.readFileSync(path.join(base, 'lucide-static/icons', n + '.svg'), 'utf8');
  const inner = svg.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');
  const x = (i % COLS) * CELL + (CELL - ICON) / 2, y = Math.floor(i / COLS) * CELL + (CELL - ICON) / 2;
  body += `<g transform="translate(${x} ${y}) scale(${ICON / 24})" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${inner}</g>`;
  map[n] = [(i % COLS) * CELL, Math.floor(i / COLS) * CELL];
});
const full = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`;
const png = new Resvg(full, { fitTo: { mode: 'original' } }).render().asPng();
fs.writeFileSync(out, png);
console.log('Wrote', out);
console.log('Paste into Icons.luau RECTS:');
for (const [n, [x, y]] of Object.entries(map)) console.log(`\t["${n}"] = Vector2.new(${x}, ${y}),`);
