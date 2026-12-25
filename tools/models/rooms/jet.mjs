// The Sky Jet: a private jet's cabin. The walls stand along Z; each side is modelled as the
// +X wall about the cabin's middle (z = 0 here) and turned half round for the other side.
import { THREE, Model, rng, box, cylinder, torus, tube, extrude, triangles, matrix } from "./kit.mjs";
import { addEmblem } from "./emblems.mjs";

export const CABIN = { halfWidth: 16.6, length: 56, windows: [-21.25, -12.75, -4.25, 4.25, 12.75, 21.25] };

export function jet() {
	const m = new Model();
	const { halfWidth: WX, length: L, windows } = CABIN;
	const H = L / 2;
	const CY = 6.35;
	const W = 5.9;
	const T = 5.7;
	const oval = (Shape, x, y, w, h, R) => {
		const p = new Shape();
		const X = x - w / 2;
		const Y = y - h / 2;
		p.moveTo(X + R, Y);
		p.lineTo(X + w - R, Y);
		p.absarc(X + w - R, Y + R, R, -Math.PI / 2, 0);
		p.lineTo(X + w, Y + h - R);
		p.absarc(X + w - R, Y + h - R, R, 0, Math.PI / 2);
		p.lineTo(X + R, Y + h);
		p.absarc(X + R, Y + h - R, R, Math.PI / 2, Math.PI);
		p.lineTo(X, Y + R);
		p.absarc(X + R, Y + R, R, Math.PI, Math.PI * 1.5);
		return p;
	};
	// Drawn in x = along the wall, y up, +z into the cabin; then turned to stand at +X.
	const stand = matrix({ at: [WX, 0, 0], rot: [0, -Math.PI / 2, 0] });
	const put = (name, g, place) => m.add(name, g, stand.clone().multiply(matrix(place)));
	const wall = new THREE.Shape();
	wall.moveTo(-H, 3);
	wall.lineTo(H, 3);
	wall.lineTo(H, 10.2);
	wall.lineTo(-H, 10.2);
	wall.closePath();
	for (const z of windows) wall.holes.push(oval(THREE.Path, z, CY, W, T, 2.3));
	put("JetWall", extrude(wall, 0.9, 0.12, 12, 3), { at: [0, 0, -0.9] });
	for (const z of windows) {
		const ring = (w, h, R, t, d) => {
			const c = oval(THREE.Path, z, CY, w, h, R).getPoints(12).map((p) => [p.x, p.y, d]);
			c.pop();
			return tube(c, t, 72, 8, true);
		};
		put("JetWindowRings", ring(W + 0.36, T + 0.36, 2.45, 0.16, 0.14));
		put("JetWindowGlow", ring(W - 0.12, T - 0.12, 2.24, 0.06, -0.5));
	}
	// Lamps between the windows.
	for (let i = 0; i < windows.length - 1; i++) {
		const x = (windows[i] + windows[i + 1]) / 2;
		put("JetLampGlow", cylinder(0.34, 1.5, 0.34, 20), { at: [x, 7.1, 0.38] });
		for (const y of [-0.85, 0.85]) put("JetLampCaps", cylinder(0.42, 0.18, 0.42, 20), { at: [x, 7.1 + y, 0.38] });
	}
	// Walnut ledge under the windows.
	put("JetLedge", box(L, 2.8, 1.5, 0.12), { at: [0, 1.6, 0.4] });
	put("JetLedgeTop", box(L, 0.16, 1.9, 0.06), { at: [0, 3.08, 0.45] });
	put("JetTrim", box(L, 0.12, 0.1), { at: [0, 2.6, 1.18] });
	put("JetTrim", box(L, 0.2, 0.2), { at: [0, 10.25, 0.12] });
	put("JetGlow", box(L, 0.1, 0.08), { at: [0, 0.42, 1.2] });
	put("JetGlow", box(L, 0.12, 0.12), { at: [0, 10.45, 0.4] });
	// The shoulder curving up to the ceiling, with brass ribs.
	const profile = [];
	for (let i = 0; i <= 24; i++) {
		const a = ((i / 24) * Math.PI) / 2;
		profile.push([WX - 7.6 * (1 - Math.cos(a)), 10.2 + 4.6 * Math.sin(a)]);
	}
	const pos = [];
	const nor = [];
	profile.forEach(([x, y], i) => {
		const a = ((i / 24) * Math.PI) / 2;
		const n = new THREE.Vector3(-Math.cos(a) * 4.6, -Math.sin(a) * 7.6, 0).normalize();
		for (let k = 0; k <= 8; k++) {
			pos.push(x, y, -H + (k / 8) * L);
			nor.push(n.x, n.y, 0);
		}
	});
	const idx = [];
	for (let i = 0; i < 24; i++)
		for (let k = 0; k < 8; k++) {
			const a = i * 9 + k;
			idx.push(a, a + 9, a + 1, a + 1, a + 9, a + 10);
		}
	const shoulder = new THREE.BufferGeometry();
	shoulder.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
	shoulder.setAttribute("normal", new THREE.Float32BufferAttribute(nor, 3));
	// Faces must point into the cabin (down and to -X).
	const p = (i) => new THREE.Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]);
	const n0 = p(idx[1]).sub(p(idx[0])).cross(p(idx[2]).sub(p(idx[0])));
	if (n0.x * nor[0] + n0.y * nor[1] < 0) for (let i = 0; i < idx.length; i += 3) [idx[i + 1], idx[i + 2]] = [idx[i + 2], idx[i + 1]];
	shoulder.setIndex(idx);
	m.add("JetShoulder", shoulder);
	for (let i = 0; i <= 6; i++) {
		const z = -25.5 + i * 8.5;
		m.add("JetRibs", tube(profile.map(([x, y]) => [x - 0.08, y - 0.06, z]), 0.08, 30, 8));
	}

	// Audience seat. Origin on the floor under the seat's middle; the sitter faces -Z.
	const cream = (g, place) => m.add("JetSeatBody", g, matrix(place));
	cream(box(3.3, 0.75, 3, 0.32, 4), { at: [0, 1.75, 0] });
	cream(box(3.3, 3.9, 0.95, 0.42, 4), { at: [0, 3.7, 1.35], rot: [0.12, 0, 0] });
	for (const s of [-1, 1]) cream(box(0.62, 1.5, 2.8, 0.28, 4), { at: [s * 1.6, 2.1, 0.1] });
	m.add("JetSeatPillow", box(2.1, 0.9, 0.55, 0.26, 4), { at: [0, 5.35, 1.05], rot: [0.12, 0, 0] });
	for (const s of [-1, 1]) m.add("JetSeatWood", box(0.64, 0.1, 2.3, 0.04), { at: [s * 1.6, 2.87, 0] });
	m.add("JetSeatBase", box(3.0, 1.2, 2.4, 0.15), { at: [0, 0.8, 0.1] });
	m.add("JetSeatBrass", box(3.35, 0.07, 0.07), { at: [0, 1.42, -1.45] });

	// Lightning, 150 tall, struck twice with different forks.
	for (const [name, seed] of [["BoltA", 5], ["BoltB", 11]]) {
		const r = rng(seed);
		const go = (a, b, size, forks) => {
			const pts = [];
			for (let i = 0; i <= 16; i++) {
				const t = i / 16;
				const j = i && i < 16 ? 1 : 0;
				pts.push(new THREE.Vector3(...a).lerp(new THREE.Vector3(...b), t).add(new THREE.Vector3((r() - 0.5) * 9 * j, (r() - 0.5) * 4 * j, (r() - 0.5) * 9 * j)));
			}
			for (let i = 0; i < 16; i++) {
				const d = pts[i + 1].clone().sub(pts[i]);
				const g = new THREE.CylinderGeometry(size, size, d.length() * 1.04, 5);
				const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.normalize());
				g.applyQuaternion(q);
				const c = pts[i].clone().add(pts[i + 1]).multiplyScalar(0.5);
				m.add(name, g, { at: [c.x, c.y, c.z] });
			}
			if (forks)
				for (let k = 0; k < 4; k++) {
					const s = pts[3 + k * 3];
					go([s.x, s.y, s.z], [s.x + (r() - 0.5) * 46, s.y - 24, s.z + (r() - 0.5) * 46], size * 0.45, forks - 1);
				}
		};
		go([0, 75, 0], [18, -75, 10], 0.5, 1);
	}

	// The right wing, seen through the windows. x runs out from the cabin.
	const wing = new THREE.Shape();
	wing.moveTo(0, -8);
	wing.lineTo(74, 12);
	wing.lineTo(74, 17);
	wing.lineTo(0, 7);
	m.add("JetWing", extrude(wing, 0.7, 0.25, 4, 2), { rot: [Math.PI / 2, 0, 0] });
	m.add("JetWing", box(5, 4.4, 0.5, 0.2), { at: [75, 1.4, 14.8], rot: [0, 0, 1.1] });
	const engine = new THREE.CylinderGeometry(2.6, 1.9, 11, 28);
	m.add("JetWing", engine, { at: [24, -3.2, 0], rot: [-Math.PI / 2, 0, 0] });

	// A big soft cloud puff, about 40 wide.
	{
		const r = rng(9);
		for (let i = 0; i < 9; i++) {
			const g = new THREE.IcosahedronGeometry(6 + r() * 6, 3);
			m.add("Cloud", g, { at: [(r() - 0.5) * 34, (r() - 0.5) * 7, (r() - 0.5) * 14], scale: [1.25, 0.72, 1] });
		}
	}
	// Ceiling light rings over the table.
	m.add("JetRingBrass", torus(7.2, 0.3, 14, 96), { rot: [Math.PI / 2, 0, 0] });
	m.add("JetRingBrass", torus(4.4, 0.2, 12, 72), { rot: [Math.PI / 2, 0, 0] });
	m.add("JetRingGlow", torus(6.72, 0.17, 10, 96), { rot: [Math.PI / 2, 0, 0] });
	m.add("JetRingGlow", torus(4.07, 0.13, 10, 72), { rot: [Math.PI / 2, 0, 0] });
	addEmblem(m, "EmblemWings", "wings");
	return m;
}
