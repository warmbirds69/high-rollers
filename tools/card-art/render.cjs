// Draws assets/cards/<room>.png: the card back, suits, emblem and portraits of each room
// that has its own cards, and of the VIP deck. Name some to draw only those. Upload each as an Image and put its id in Config/Assets.
// Usage: node tools/card-art/render.cjs [vip ...]   (needs Microsoft Edge or Chrome; BROWSER = its path)
const { execFileSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { pathToFileURL } = require('url');

const ROOT = path.join(__dirname, '..', '..');
const BROWSERS = [
  process.env.BROWSER,
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
];
const browser = BROWSERS.find((b) => b && fs.existsSync(b));
if (!browser) throw new Error('No browser found: set BROWSER to the path of Edge or Chrome');

const work = fs.mkdtempSync(path.join(os.tmpdir(), 'card-art-'));
const hud = fs.readFileSync(path.join(ROOT, 'assets/icons/hud-icons.png')).toString('base64');
const code = fs.readFileSync(path.join(__dirname, 'art.js'), 'utf8');
const out = path.join(ROOT, 'assets/cards');
fs.mkdirSync(out, { recursive: true });
for (const [room, file] of [['Rooftop', 'rooftop'], ['SkyJet', 'sky-jet'], ['Yacht', 'yacht'], ['Vip', 'vip']]) {
  if (process.argv.length > 2 && !process.argv.includes(file)) continue;
  const page = path.join(work, `${file}.html`);
  fs.writeFileSync(
    page,
    `<!doctype html><style>*{margin:0}canvas{display:block}</style><body><script>${code}
const HUD = new Image();HUD.onload = () => draw('${room}');HUD.src = 'data:image/png;base64,${hud}';</script>`,
  );
  execFileSync(browser, [
    '--headless=new', '--hide-scrollbars', '--force-device-scale-factor=1', '--window-size=1024,1024',
    '--default-background-color=00000000', '--virtual-time-budget=4000', `--user-data-dir=${path.join(work, 'profile')}`,
    `--screenshot=${path.join(out, `${file}.png`)}`, pathToFileURL(page).href,
  ], { stdio: 'ignore', timeout: 60000 });
  console.log(`assets/cards/${file}.png`);
}
