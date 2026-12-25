// Renders the game picker's pictures: assets/icons/game-dealers-run.png,
// game-meltdown.png, game-hands-off.png and game-joker.png. Needs three@0.128 and playwright:
//     THREE_DIR=path/to/three node tools/game-pictures/render.cjs [picture ...]   (from the repo root)
// Upload each as an Image and put its id in src/shared/Config/Assets.luau.

const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const three = process.env.THREE_DIR || path.dirname(require.resolve("three/package.json"));
const root = path.join(__dirname, "..", "..");
const read = (file, encoding) => fs.readFileSync(path.join(root, file), encoding);
const WIDTH = 1088;
const HEIGHT = 704;

// Runs in the page.
async function draw({ picture, icons, width, height }) {
  const T = window.THREE;
  const renderer = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
  renderer.setSize(width, height);
  renderer.outputEncoding = T.sRGBEncoding;
  renderer.toneMapping = T.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 0.72;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = T.PCFSoftShadowMap;
  document.body.appendChild(renderer.domElement);
  const scene = new T.Scene();
  scene.background = new T.Color(0x120a1c).convertSRGBToLinear();
  const env = new T.PMREMGenerator(renderer);
  const studio = new T.Scene();
  studio.add(new T.Mesh(new T.BoxGeometry(40, 40, 40), new T.MeshBasicMaterial({ color: 0x1a1022, side: T.BackSide })));
  for (const [x, y, z, w, h, c] of [[0, 19, 0, 16, 16, 0xffe2b4], [-19, 6, 0, 8, 14, 0x9a5cff], [19, 8, 6, 6, 12, 0xffc070]]) {
    const m = new T.Mesh(new T.PlaneGeometry(w, h), new T.MeshBasicMaterial({ color: new T.Color(c).multiplyScalar(4), side: T.DoubleSide }));
    m.position.set(x, y, z);
    m.lookAt(0, 0, 0);
    studio.add(m);
  }
  scene.environment = env.fromScene(studio, 0.03).texture;

  const color = (hex) => new T.Color(hex).convertSRGBToLinear();
  const material = (hex, rough, metal, glow) =>
    new T.MeshStandardMaterial({
      color: color(hex), roughness: rough, metalness: metal || 0,
      emissive: glow ? color(hex) : new T.Color(0), emissiveIntensity: glow || 0,
      side: T.DoubleSide, envMapIntensity: 0.7,
    });
  const add = (geometry, mat, x = 0, y = 0, z = 0) => {
    const m = new T.Mesh(geometry, mat);
    m.position.set(x, y, z);
    m.castShadow = m.receiveShadow = true;
    scene.add(m);
    return m;
  };
  add(new T.CircleGeometry(60, 64), material(0x1c0d30, 0.95), 0, 0, 0).rotation.x = -Math.PI / 2;
  const key = new T.SpotLight(0xffe6c0, 1.7, 0, 0.75, 0.7, 0);
  key.position.set(6, 22, 8);
  key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048);
  key.shadow.bias = -0.0005;
  scene.add(key);
  const rim = new T.DirectionalLight(0x9a5cff, 0.9);
  rim.position.set(-12, 6, -10);
  scene.add(rim);
  const camera = new T.PerspectiveCamera(34, width / height, 0.1, 200);

  const chip = (x, y, z, body, turn) => {
    add(new T.CylinderGeometry(0.72, 0.72, 0.2, 48), material(body, 0.4), x, y + 0.1, z).rotation.y = turn;
    for (let i = 0; i < 4; i++) {
      add(new T.BoxGeometry(1.47, 0.204, 0.2), material(0xe8b451, 0.35, 0.6), x, y + 0.1, z).rotation.y = turn + (i * Math.PI) / 4;
    }
    add(new T.CylinderGeometry(0.5, 0.5, 0.224, 48), material(body, 0.4), x, y + 0.1, z);
    const r = add(new T.TorusGeometry(0.5, 0.025, 8, 48), material(0xe8b451, 0.3, 0.7), x, y + 0.212, z);
    r.rotation.x = Math.PI / 2;
  };

  // Real card faces from the HUD art, one card turned over, and match chips.
  const sheet = new Image();
  sheet.src = `data:image/png;base64,${icons}`;
  await sheet.decode();
  const COURT = { J: 0, Q: 256, K: 512, "★": 768 };
  const SUIT = { spade: 0, heart: 128, diamond: 256, club: 384 };
  const face = (rank, suit) => {
    const c = document.createElement("canvas");
    c.width = 500;
    c.height = 700;
    const g = c.getContext("2d");
    const round = (x, y, w, h, r) => {
      g.beginPath();
      g.moveTo(x + r, y);
      g.arcTo(x + w, y, x + w, y + h, r);
      g.arcTo(x + w, y + h, x, y + h, r);
      g.arcTo(x, y + h, x, y, r);
      g.arcTo(x, y, x + w, y, r);
    };
    g.fillStyle = "#17131c";
    g.fillRect(0, 0, 500, 700);
    g.strokeStyle = "#e2b054";
    g.lineWidth = 10;
    round(16, 16, 468, 668, 30);
    g.stroke();
    if (!rank) {
      g.fillStyle = "#4b2483";
      round(40, 40, 420, 620, 20);
      g.fill();
      g.lineWidth = 5;
      for (let i = -12; i < 16; i++) {
        g.save();
        round(40, 40, 420, 620, 20);
        g.clip();
        g.beginPath();
        g.moveTo(i * 60, 0);
        g.lineTo(i * 60 + 700, 700);
        g.moveTo(i * 60 + 700, 0);
        g.lineTo(i * 60, 700);
        g.stroke();
        g.restore();
      }
    } else {
      g.fillStyle = "#f0c56c";
      g.textAlign = "center";
      if (!suit && !(rank in COURT)) {
        // Dealer's Run: just a big number.
        g.font = "900 330px Montserrat, Arial, sans-serif";
        g.fillText(rank, 250, 470);
        g.font = "900 90px Montserrat, Arial, sans-serif";
        g.fillText(rank, 85, 125);
      } else {
        g.font = "bold 120px Georgia, serif";
        g.fillText(rank, 88, 138);
        if (suit) g.drawImage(sheet, SUIT[suit], 384, 128, 128, 50, 160, 78, 78);
        if (rank in COURT) g.drawImage(sheet, COURT[rank], 512, 256, 332, 120, 200, 330, 428);
        else g.drawImage(sheet, SUIT[suit], 384, 128, 128, 130, 270, 250, 250);
      }
    }
    const t = new T.CanvasTexture(c);
    t.encoding = T.sRGBEncoding;
    t.anisotropy = 8;
    return t;
  };
  const card = (rank, suit, x, y, z, turn, tilt) => {
    const edge = material(0x2a2230, 0.5);
    const top = new T.MeshStandardMaterial({ map: face(rank, suit), roughness: 0.45, envMapIntensity: 0.5 });
    const m = add(new T.BoxGeometry(2.5, 0.03, 3.5), [edge, edge, top, edge, edge, edge], x, y, z);
    m.rotation.set(tilt || 0, turn, 0, "YXZ");
  };
  if (picture === "meltdown") {
    // The reactor: some slices melted, the pile in the middle, the spark on its rail.
    const disc = (r, h, mat) => add(new T.CylinderGeometry(r, r, h, 96), mat, 0, h / 2, 0);
    disc(6.6, 0.2, material(0xe2b054, 0.3, 0.8));
    disc(6.4, 0.26, material(0x15121a, 0.4));
    disc(5.65, 0.3, material(0xe2b054, 0.3, 0.8));
    disc(5.5, 0.32, material(0x15121a, 0.4));
    const COUNT = 16;
    const each = (Math.PI * 2) / COUNT;
    for (let i = 0; i < COUNT; i++) {
      const hot = [0, 2, 3, 7, 11, 13, 14].includes(i);
      const slice = new T.Shape();
      slice.absarc(0, 0, 5.4, 0.012, each - 0.012, false);
      slice.absarc(0, 0, 2.3, each - 0.03, 0.03, true);
      const m = add(
        new T.ExtrudeGeometry(slice, { depth: 0.1, bevelEnabled: false, curveSegments: 12 }),
        hot ? material(0xd02c02, 0.8, 0, 0.75) : material(i % 2 ? 0x5a2f96 : 0x3a1f66, 0.45), 0, 0.3, 0);
      m.rotation.set(-Math.PI / 2, 0, i * each);
    }
    disc(2.42, 0.42, material(0xe2b054, 0.3, 0.8));
    disc(2.3, 0.45, material(0x15121a, 0.4));
    for (let t = 0; t < 7; t++) {
      const a = (t * Math.PI) / 3;
      const [x, z] = t ? [Math.cos(a) * 1.5, Math.sin(a) * 1.5] : [0, 0];
      const n = 9 - ((t * 2) % 5) + (t ? 0 : 3);
      for (let i = 0; i < n; i++) chip(x + Math.sin(i * 5 + t) * 0.03, 0.45 + i * 0.215, z, t % 2 ? 0x6a34c4 : 0x18141d, i + t);
    }
    for (let i = 0; i < 40; i++) {
      const a = -1.02 + i * 0.022;
      const m = material(0x4fc4ff, 0.4, 0, 1.1);
      m.transparent = true;
      m.opacity = i ? 0.35 * (1 - i / 40) : 1;
      m.depthWrite = !i;
      const s = add(new T.SphereGeometry(0.33 * (1 - i / 70), 24, 24), m, Math.cos(a) * 6, 0.6, -Math.sin(a) * 6);
      s.castShadow = false;
    }
    camera.position.set(0, 12.2, 13.4);
    camera.lookAt(0, 0.2, 0.75);
    renderer.render(scene, camera);
    return renderer.domElement.toDataURL("image/png");
  }
  if (picture === "hands-off") {
    // Three piles; one card alone at the biggest, two that both went for the next.
    [[-4.3, 5], [0, 12], [4.3, 7]].forEach(([x, high], p) => {
      for (let t = 0; t < 4; t++) {
        const n = high - ((t * 2 + p) % 3);
        for (let i = 0; i < n; i++) {
          chip(x + ((t % 2) - 0.5) * 1.5 + Math.sin(i * 5 + t) * 0.03, i * 0.215, -1.9 + ((t >> 1) - 0.5) * 1.5, (t + p) % 2 ? 0x6a34c4 : 0x18141d, i + t);
        }
      }
    });
    const lit = add(new T.BoxGeometry(2.8, 0.02, 3.8), material(0xffc050, 0.5, 0, 1.2), 0, 0.02, 1.75);
    lit.rotation.y = 0.04;
    card(null, null, 0, 0.05, 1.75, 0.04);
    card(null, null, 3.35, 0.03, 1.45, 0.2);
    card(null, null, 4.7, 0.07, 1.6, -0.16);
    camera.position.set(0.3, 7.6, 11.4);
    camera.lookAt(0.2, 0.55, -0.35);
    renderer.render(scene, camera);
    return renderer.domElement.toDataURL("image/png");
  }
  if (picture === "dealers-run") {
    ["4", "9", "12"].forEach((n, i) => card(n, null, -4.05 + i * 2.62, 0.03, 0.9 + (i % 2) * 0.12, 0.05 - i * 0.05));
    card("7", null, 3.95, 0.8, 0.8, -0.13, 0.3); // coming down
    [6, 9, 11, 8, 5].forEach((n, t) => {
      for (let i = 0; i < n; i++) chip(-2.9 + t * 1.55 + Math.sin(i * 5 + t) * 0.03, i * 0.215, -2.7 - (t % 2) * 0.25, t % 2 ? 0x6a34c4 : 0x18141d, i + t);
    });
    camera.position.set(0.1, 8.1, 10.9);
    camera.lookAt(0, 0.3, -0.45);
    renderer.render(scene, camera);
    return renderer.domElement.toDataURL("image/png");
  }
  // The mountain, a row of backs with one pushed up, and the Joker right behind it.
  for (let t = 0; t < 19; t++) {
    const ring = t ? (t < 7 ? 1 : 2) : 0;
    const a = ((t - (ring > 1 ? 7 : 1)) / (ring * 6 || 1)) * Math.PI * 2 + ring * 0.2;
    const n = [15, 9, 4][ring] - ((t * 2) % 3);
    for (let i = 0; i < n; i++) {
      chip(Math.cos(a) * ring * 1.5 + Math.sin(i * 5 + t) * 0.03, i * 0.215, -3.4 + Math.sin(a) * ring * 1.5, t % 2 ? 0x6a34c4 : 0x18141d, i + t);
    }
  }
  [-4.6, -2.3, 2.3, 4.6].forEach((x, i) => card(null, null, x, 0.05 + i * 0.03, 3.1 + x * x * 0.03, -x * 0.05, 0.16));
  card("\u2605", null, 0, 0.45, 1.8, 0.04, 0.2);
  camera.position.set(0, 8.6, 12.2);
  camera.lookAt(0, 0.55, -0.5);
  renderer.render(scene, camera);
  return renderer.domElement.toDataURL("image/png");
}

(async () => {
  const browser = await chromium.launch({ args: ["--use-gl=swiftshader", "--enable-webgl", "--ignore-gpu-blocklist"] });
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } });
  await page.addScriptTag({ path: path.join(three, "build", "three.min.js") });
  const wanted = process.argv.slice(2);
  for (const picture of ["hands-off", "meltdown", "joker", "dealers-run"].filter((p) => !wanted.length || wanted.includes(p))) {
    const url = await page.evaluate(draw, {
      picture, width: WIDTH, height: HEIGHT,
      icons: read("assets/icons/hud-icons.png", "base64"),
    });
    const file = path.join(root, "assets", "icons", `game-${picture}.png`);
    fs.writeFileSync(file, Buffer.from(url.split(",")[1], "base64"));
    console.log("wrote", path.relative(root, file));
  }
  await browser.close();
})();
