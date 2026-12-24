// Renders the game picker's pictures: assets/icons/game-stop-the-ball.png,
// game-called-bluff.png and game-dealers-run.png. Needs three@0.128 and playwright:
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
async function draw({ picture, wheel, icons, width, height }) {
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

  if (picture === "stop-the-ball") {
    const LOOK = {
      Shell: [0x15121a, 0.25], Track: [0x2c1f3e, 0.4], LaneOut: [0x5a2f96, 0.5], LaneMid: [0x452279, 0.5],
      LaneIn: [0x5a2f96, 0.5], Dish: [0x1a1522, 0.35], Stand: [0x3a2060, 0.5], Gold: [0xe2b054, 0.25, 0.9],
      BulbsA: [0xffc050, 0.5, 0, 1.1], BulbsB: [0xffc050, 0.5, 0, 1.1],
      TargetGlow: [0xffb020, 0.5, 0, 1.3], TargetLine: [0xfffae8, 0.5, 0, 1.5],
    };
    const bytes = Uint8Array.from(atob(wheel), (c) => c.charCodeAt(0));
    const gltf = await new Promise((ok, bad) => new T.GLTFLoader().parse(bytes.buffer, "", ok, bad));
    const aim = 1.02;
    gltf.scene.traverse((m) => {
      if (!m.isMesh) return;
      const name = m.name || m.parent.name;
      m.material = material(...LOOK[name]);
      m.castShadow = m.receiveShadow = true;
      if (name.startsWith("Target")) m.rotation.y = -aim;
    });
    scene.add(gltf.scene);
    const at = (a, r, y) => [Math.cos(a) * r, y, Math.sin(a) * r];
    const COLORS = [0xffffff, 0xff5d73, 0x35d0ff, 0xff9a3d, 0x66e08a, 0xff7fd1, 0xd6ee52];
    const stopped = [[aim + 0.005, 5, 0], [aim + 0.2, 5.65, 1], [aim - 0.24, 4.35, 3], [aim + 0.42, 4.35, 4]];
    for (const [a, r, c] of stopped) add(new T.SphereGeometry(0.33, 40, 40), material(COLORS[c], 0.18), ...at(a, r, 0.61));
    for (const [a, c] of [[2.35, 2], [-0.35, 5], [4.1, 6]]) {
      add(new T.SphereGeometry(0.33, 40, 40), material(COLORS[c], 0.18), ...at(a, 6.6, 1.05));
      for (let i = 1; i < 26; i++) {
        const m = material(COLORS[c], 0.5, 0, 0.9);
        m.transparent = true;
        m.opacity = 0.3 * (1 - i / 26);
        m.depthWrite = false;
        const s = add(new T.SphereGeometry(0.3 * (1 - i / 34), 16, 16), m, ...at(a - i * 0.028, 6.6, 1.05));
        s.castShadow = false;
      }
    }
    for (let i = 0; i < 9; i++) {
      const a = ((i % 3) / 3) * Math.PI * 2 + 0.4;
      chip(Math.cos(a) * 0.95, 0.65 + Math.floor(i / 3) * 0.215, Math.sin(a) * 0.95, 0x6a34c4, i);
    }
    camera.position.set(2.2, 12.6, 14.6);
    camera.lookAt(0.5, -0.3, 1.3);
  } else {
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
    card("K", "heart", -3.3, 0.04, 0.4, 0.38);
    card("K", "spade", -1.5, 0.08, -0.1, 0.13);
    card("Q", "diamond", 0.4, 0.12, -0.1, -0.1);
    card(null, null, 2.3, 0.16, 0.4, -0.36);
    [[4.7, -1.4, 5], [5.9, -0.5, 3], [-5.3, -1.7, 4], [4.9, 2.9, 1], [-4.9, 3.2, 2]].forEach(([x, z, n], s) => {
      for (let i = 0; i < n; i++) chip(x + Math.sin(i * 7) * 0.03, i * 0.215, z, s % 2 ? 0x6a34c4 : 0x18141d, i + s);
    });
    camera.position.set(0.5, 7.4, 7.6);
    camera.lookAt(-0.35, 0, 0.1);
  }
  renderer.render(scene, camera);
  return renderer.domElement.toDataURL("image/png");
}

(async () => {
  const browser = await chromium.launch({ args: ["--use-gl=swiftshader", "--enable-webgl", "--ignore-gpu-blocklist"] });
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } });
  await page.addScriptTag({ path: path.join(three, "build", "three.min.js") });
  await page.addScriptTag({ path: path.join(three, "examples", "js", "loaders", "GLTFLoader.js") });
  const wanted = process.argv.slice(2);
  for (const picture of ["stop-the-ball", "called-bluff", "dealers-run"].filter((p) => !wanted.length || wanted.includes(p))) {
    const url = await page.evaluate(draw, {
      picture, width: WIDTH, height: HEIGHT,
      wheel: read("assets/models/ball-wheel.glb", "base64"),
      icons: read("assets/icons/hud-icons.png", "base64"),
    });
    const file = path.join(root, "assets", "icons", `game-${picture}.png`);
    fs.writeFileSync(file, Buffer.from(url.split(",")[1], "base64"));
    console.log("wrote", path.relative(root, file));
  }
  await browser.close();
})();
