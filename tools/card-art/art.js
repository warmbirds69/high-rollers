// Draws one room's card art: the back, the suits, the room's emblem and the four portraits,
// laid out as src/client/UI/Components/PlayingCard.luau reads them (ROOM_ART).
/* global THEME, HUD */
const SUITS = ['spade', 'heart', 'diamond', 'club'];
const rng = (s) => () => ((s = (s * 16807) % 2147483647) / 2147483647);

function canvas(w, h, draw) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  draw(c.getContext('2d', { willReadFrequently: true }));
  return c;
}

const EMBLEM = {
  palm(g, c) {
    g.strokeStyle = g.fillStyle = c;
    g.lineCap = 'round';
    g.lineWidth = 11;
    g.beginPath();
    g.moveTo(-8, 92);
    g.quadraticCurveTo(-14, 20, 10, -26);
    g.stroke();
    for (const [x, y, k] of [[-78, -20, -50], [-58, -70, -66], [10, -96, -50], [74, -66, -66], [88, -14, -50]]) {
      g.beginPath();
      g.moveTo(10, -28);
      g.quadraticCurveTo(10 + (x - 10) * 0.5, -28 + (y + 28) * 0.5 + k * 0.42, x, y);
      g.quadraticCurveTo(10 + (x - 10) * 0.45, -28 + (y + 28) * 0.5 + k * 0.05, 10, -28);
      g.fill();
    }
    g.beginPath();
    g.ellipse(-4, 96, 62, 10, 0, 0, 7);
    g.fill();
  },
  wings(g, c) {
    g.fillStyle = c;
    for (const s of [-1, 1])
      for (let i = 0; i < 5; i++) {
        g.save();
        g.scale(s, 1);
        g.beginPath();
        g.moveTo(20, -6 + i * 13);
        g.quadraticCurveTo(70, -34 + i * 13, 118 - i * 17, -30 + i * 17);
        g.quadraticCurveTo(84 - i * 8, 2 + i * 12, 20, 6 + i * 13);
        g.fill();
        g.restore();
      }
    g.beginPath();
    g.moveTo(0, -52);
    for (const [x, y] of [[26, -26], [20, 46], [0, 70], [-20, 46], [-26, -26]]) g.lineTo(x, y);
    g.fill();
  },
  crown(g, c) {
    g.fillStyle = c;
    g.beginPath();
    g.moveTo(-74, 34);
    for (const [x, y] of [[-96, -46], [-48, -10], [0, -78], [48, -10], [96, -46], [74, 34]]) g.lineTo(x, y);
    g.fill();
    g.fillRect(-74, 46, 148, 22);
    for (const [x, y, r] of [[-96, -56, 12], [0, -90, 14], [96, -56, 12]]) {
      g.beginPath();
      g.arc(x, y, r, 0, 7);
      g.fill();
    }
  },
  anchor(g, c) {
    g.strokeStyle = g.fillStyle = c;
    g.lineWidth = 14;
    g.lineCap = 'round';
    g.beginPath();
    g.arc(0, -74, 17, 0, 7);
    g.stroke();
    g.beginPath();
    g.moveTo(0, -56);
    g.lineTo(0, 86);
    g.moveTo(-38, -32);
    g.lineTo(38, -32);
    g.stroke();
    g.beginPath();
    g.arc(0, 16, 70, 0.25, Math.PI - 0.25);
    g.stroke();
    for (const s of [-1, 1]) {
      g.beginPath();
      g.moveTo(s * 88, 8);
      g.lineTo(s * 50, 30);
      g.lineTo(s * 80, 56);
      g.fill();
    }
  },
};

function rays(g, color, count, width, alpha = 1) {
  g.save();
  g.translate(250, 350);
  g.globalAlpha = alpha;
  g.fillStyle = color;
  for (let i = 0; i < count; i++) {
    g.rotate((Math.PI * 2) / count);
    g.beginPath();
    g.moveTo(0, 0);
    g.lineTo(-width, -520);
    g.lineTo(width, -520);
    g.fill();
  }
  g.restore();
}

function gradient(g, y0, y1, stops) {
  const l = g.createLinearGradient(0, y0, 0, y1);
  for (const [at, color] of stops) l.addColorStop(at, color);
  return l;
}

// Each back is drawn in a 500 x 700 box.
const ROOMS = {
  // Not a room: the VIP pass's own deck (Config/CardDecks), polished gold with a black crown seal.
  Vip: {
    emblem: 'crown', a: '#a3122f', b: '#17100a', pa: '#9c1330', pb: '#fff0c2', line: '#1a1108',
    back(g) {
      const metal = [[0, '#fff0b8'], [0.22, '#e3a92f'], [0.45, '#ffdf84'], [0.68, '#c98a1c'], [1, '#f7cf63']];
      g.fillStyle = gradient(g, 0, 700, metal);
      g.fillRect(0, 0, 500, 700);
      rays(g, '#fff3c4', 40, 20, 0.32);
      // Quilted lines with a stud where they cross.
      g.strokeStyle = 'rgba(92,52,4,.55)';
      g.lineWidth = 3;
      for (let i = -12; i <= 20; i++)
        for (const s of [-1, 1]) {
          g.beginPath();
          g.moveTo(i * 62.5, s > 0 ? 0 : 700);
          g.lineTo(i * 62.5 + 375, s > 0 ? 700 : 0);
          g.stroke();
        }
      // A black band round the edge, lined with gold.
      g.strokeStyle = '#17100a';
      g.lineWidth = 40;
      g.strokeRect(20, 20, 460, 660);
      g.strokeStyle = '#ffe08a';
      g.lineWidth = 5;
      g.strokeRect(24, 24, 452, 652);
      g.strokeRect(44, 44, 412, 612);
      // The seal: a black diamond with the crown, and VIP at both ends, the same upside down.
      const diamond = (w, h, fill, line, width) => {
        g.beginPath();
        g.moveTo(250, 350 - h);
        for (const [x, y] of [[250 + w, 350], [250, 350 + h], [250 - w, 350]]) g.lineTo(x, y);
        g.closePath();
        g.fillStyle = fill;
        g.fill();
        g.strokeStyle = line;
        g.lineWidth = width;
        g.stroke();
      };
      diamond(186, 250, '#17100a', '#fff0b8', 8);
      diamond(162, 220, '#17100a', '#d49a2a', 4);
      const gold = (y0, y1) => gradient(g, y0, y1, [[0, '#fff3c4'], [0.5, '#f3c14a'], [1, '#c98a1c']]);
      for (const s of [1, -1]) {
        g.save();
        g.translate(250, 350);
        g.scale(s, s);
        g.fillStyle = gold(-150, -40);
        g.font = '900 68px "Liberation Serif", Georgia, serif';
        g.textAlign = 'center';
        g.fillText('VIP', 0, -88);
        g.restore();
      }
      g.save();
      g.translate(250, 360);
      g.scale(0.86, 0.86);
      EMBLEM.crown(g, gold(-90, 70));
      g.restore();
    },
  },
  Rooftop: {
    emblem: 'palm', a: '#ff4fa0', b: '#2fe0f5', pa: '#ff3d94', pb: '#24cfe6', line: '#0a0616', glow: '#26dcf2',
    back(g) {
      g.fillStyle = gradient(g, 30, 670, [[0, '#150b3e'], [0.45, '#7a1a86'], [0.62, '#ff4d7e'], [0.63, '#0c0820'], [1, '#150a34']]);
      g.fillRect(0, 0, 500, 700);
      g.fillStyle = gradient(g, 200, 440, [[0, '#ffd75a'], [1, '#ff2f86']]);
      g.beginPath();
      g.arc(250, 330, 130, Math.PI, 0);
      g.lineTo(380, 440);
      g.lineTo(120, 440);
      g.fill();
      const r = rng(6);
      for (let x = 20; x < 480; ) {
        const w = 26 + r() * 34, h = 60 + r() * 150;
        g.fillStyle = '#0c0820';
        g.fillRect(x, 440 - h, w, h + 4);
        for (let i = 0; i < w - 10; i += 9)
          for (let j = 8; j < h; j += 12)
            if (r() < 0.4) {
              g.fillStyle = r() < 0.6 ? '#ffd28a' : '#2fe0f5';
              g.fillRect(x + 6 + i, 440 - h + j, 4, 6);
            }
        x += w + 3;
      }
      g.strokeStyle = '#2fe0f5';
      g.lineWidth = 3;
      g.globalAlpha = 0.8;
      for (let i = -9; i <= 9; i++) {
        g.beginPath();
        g.moveTo(250 + i * 22, 441);
        g.lineTo(250 + i * 110, 700);
        g.stroke();
      }
      for (let i = 0; i < 8; i++) {
        g.beginPath();
        g.moveTo(0, 441 + i * i * 5);
        g.lineTo(500, 441 + i * i * 5);
        g.stroke();
      }
      g.globalAlpha = 1;
    },
  },
  SkyJet: {
    emblem: 'wings', a: '#a3243b', b: '#14203f', pa: '#1f3a78', pb: '#cfa35a', line: '#101930',
    back(g) {
      g.fillStyle = '#121d3b';
      g.fillRect(0, 0, 500, 700);
      rays(g, '#1c2c58', 36, 24);
      g.strokeStyle = '#cfa35a';
      for (let i = 0; i < 5; i++) {
        g.lineWidth = i ? 2 : 5;
        g.globalAlpha = i ? 0.75 : 1;
        g.beginPath();
        g.arc(250, 350, 120 + i * 17, 0, 7);
        g.stroke();
      }
      g.globalAlpha = 1;
      g.fillStyle = '#0d1630';
      g.beginPath();
      g.arc(250, 350, 117, 0, 7);
      g.fill();
      for (const s of [-1, 1]) {
        g.save();
        g.translate(250, 350 + s * 230);
        g.scale(0.72, 0.72 * s);
        EMBLEM.wings(g, '#e6c98d');
        g.restore();
      }
      g.save();
      g.translate(250, 346);
      EMBLEM.wings(g, '#f0d59b');
      g.restore();
      g.lineWidth = 4;
      for (const [x, y, a, b] of [[62, 62, 1, 1], [438, 62, -1, 1], [62, 638, 1, -1], [438, 638, -1, -1]]) {
        g.beginPath();
        g.moveTo(x + a * 90, y);
        g.lineTo(x, y);
        g.lineTo(x, y + b * 90);
        g.stroke();
      }
    },
  },
  Yacht: {
    emblem: 'anchor', a: '#ff6a4d', b: '#0e8f8c', pa: '#1fb0a8', pb: '#ff9a52', line: '#0b3a44',
    back(g) {
      g.fillStyle = gradient(g, 0, 360, [[0, '#ff8a5c'], [0.6, '#ffb469'], [1, '#ffe0a0']]);
      g.fillRect(0, 0, 500, 700);
      rays(g, '#ffd38a', 30, 20, 0.55);
      g.fillStyle = '#0e8f8c';
      g.fillRect(0, 350, 500, 350);
      g.save();
      g.beginPath();
      g.rect(0, 350, 500, 350);
      g.clip();
      for (let j = 0; j < 11; j++)
        for (let i = -1; i < 9; i++)
          for (let k = 0; k < 3; k++) {
            g.beginPath();
            g.arc(i * 68 + (j % 2) * 34 + 34, 406 + j * 32, 34 - k * 10, Math.PI, 0);
            g.lineWidth = k ? 2.5 : 4;
            g.strokeStyle = k ? 'rgba(255,255,255,.55)' : '#e9c36c';
            g.fillStyle = ['#0f9a96', '#13aca6', '#36c4ba'][k];
            g.fill();
            g.stroke();
          }
      g.restore();
      g.fillStyle = '#fffaf0';
      g.beginPath();
      g.arc(250, 350, 82, 0, 7);
      g.fill();
      g.lineWidth = 7;
      g.strokeStyle = '#dba949';
      g.stroke();
      g.save();
      g.translate(250, 352);
      g.scale(0.58, 0.58);
      EMBLEM.anchor(g, '#0e7f80');
      g.restore();
    },
  },
};

// ---- colour helpers
const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
function toHsl([r, g, b]) {
  r /= 255; g /= 255; b /= 255;
  const hi = Math.max(r, g, b), lo = Math.min(r, g, b), l = (hi + lo) / 2, d = hi - lo;
  if (!d) return [0, 0, l];
  const h = hi === r ? ((g - b) / d + 6) % 6 : hi === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return [h * 60, d / (1 - Math.abs(2 * l - 1)), l];
}
function fromHsl([h, s, l]) {
  const f = (n) => {
    const k = (n + h / 30) % 12;
    return Math.round(255 * (l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1))));
  };
  return [f(0), f(8), f(4)];
}

function suit(index, color) {
  return canvas(128, 128, (g) => {
    g.drawImage(HUD, index * 128, 384, 128, 128, 0, 0, 128, 128);
    g.globalCompositeOperation = 'source-in';
    g.fillStyle = color;
    g.fillRect(0, 0, 128, 128);
  });
}

// The game's own portraits with purple turned into `pa` and gold into `pb`.
function portrait(index, room) {
  return canvas(256, 332, (g) => {
    g.drawImage(HUD, index * 256, 512, 256, 332, 0, 0, 256, 332);
    const image = g.getImageData(0, 0, 256, 332), d = image.data;
    const a = toHsl(rgb(room.pa)), b = toHsl(rgb(room.pb)), line = rgb(room.line);
    for (let i = 0; i < d.length; i += 4) {
      if (!d[i + 3]) continue;
      const [h, s, l] = toHsl([d[i], d[i + 1], d[i + 2]]);
      let to;
      if (h > 235 && h < 285 && s > 0.35) to = fromHsl([a[0], a[1], Math.min(0.95, Math.max(0.04, (a[2] * l) / 0.62))]);
      else if (h > 36 && h < 54 && s > 0.55 && l <= 0.84) to = fromHsl([b[0], b[1], Math.min(0.95, Math.max(0.04, (b[2] * l) / 0.57))]);
      else if (l < 0.09) to = line;
      if (to) [d[i], d[i + 1], d[i + 2]] = to;
    }
    g.putImageData(image, 0, 0);
  });
}

function draw(name) {
  const room = ROOMS[name];
  const sheet = canvas(1024, 1024, (g) => {
    g.save();
    g.beginPath();
    g.rect(0, 0, 420, 588);
    g.clip();
    g.scale(420 / 500, 588 / 700);
    room.back(g);
    g.restore();
    SUITS.forEach((_, i) => g.drawImage(suit(i, i === 1 || i === 2 ? room.a : room.b), 440 + i * 140, 4));
    g.save();
    g.translate(440 + 128, 160 + 128);
    g.scale(1.05, 1.05);
    EMBLEM[room.emblem](g, '#ffffff'); // white: the game tints it
    g.restore();
    for (let i = 0; i < 4; i++) {
      if (room.glow) {
        g.shadowColor = room.glow;
        g.shadowBlur = 16;
      }
      g.drawImage(portrait(i, room), i * 256 + 10, 640 + 14, 236, 306);
      g.shadowBlur = 0;
    }
  });
  document.body.append(sheet);
}
