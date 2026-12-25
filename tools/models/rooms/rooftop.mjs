// The Rooftop: a penthouse roof at night, the city round it, and a helicopter.
import { THREE, Model, rad, rng, box, cylinder, sphere, torus, tube, lathe, triangles, matrix, city } from "./kit.mjs";
import { addEmblem } from "./emblems.mjs";

// String-light lines: from, to, how far they hang.
export const POLES = [[-13.6, 14, -16], [-13.6, 14.5, 8], [14.5, 14.5, 8], [26, 14, -14], [27.5, 14, 16]];
const STRINGS = [
	[POLES[0], POLES[2]],
	[POLES[1], POLES[3]],
	[POLES[4], [12.5, 15, 27.2]],
	[POLES[2], POLES[4]],
	[POLES[1], [-12.5, 15.2, 27.2]],
	[[-12.5, 15.6, 27], [12.5, 15.6, 27]],
];

export function rooftop() {
	const m = new Model();
	// The city, all the way round: near towers get small windows, far ones bigger and fewer.
	const r = rng(21);
	const list = [];
	for (let gx = -15; gx <= 15; gx++)
		for (let gz = -13; gz <= 16; gz++) {
			const x = gx * 38 + (r() - 0.5) * 9;
			const z = gz * 38 + (r() - 0.5) * 9;
			const d = Math.hypot(x, z - 5);
			if (d < 72 || d > 560) continue;
			if (d > 260 && r() < 0.35) continue;
			const top = -46 + r() * 50 + (r() < 0.28 ? r() * 78 : 0) + Math.min(30, d * 0.05) - (d < 135 ? 14 : 0);
			const w = 17 + r() * 11;
			const e = 17 + r() * 11;
			const show = d < 200 ? 110 : 90;
			list.push({ x, z, y: -130, h: 130 + top, w, d: e, s: r(), far: d, show });
			if (r() < 0.3) list.push({ x, z, y: 90 + top - 90, h: 8 + r() * 12, w: w * 0.55, d: e * 0.55, s: r(), far: d });
		}
	city(
		m,
		{
			towers: (b) => (b.far < 190 ? "RoofCityNear" : b.far < 370 ? "RoofCityMid" : "RoofCityFar"),
			windows: (k) => `RoofCity${k}`,
		},
		list,
		{
			lit: 0.3,
			cell: (b) => (b.far < 150 ? [3.4, 4.2] : b.far < 260 ? [4.6, 5.6] : b.far < 400 ? [7, 8] : [9, 10]),
			tint: (v) => (v < 0.36 ? "WarmA" : v < 0.7 ? "WarmB" : v < 0.9 ? "Cool" : "Pink"),
		},
	);
	// Neon crowns on some roofs.
	list.forEach((b, i) => {
		if (b.h < 60 || i % 4) return;
		for (const [w, d, x, z] of [[b.w + 0.5, 0.4, 0, b.d / 2], [b.w + 0.5, 0.4, 0, -b.d / 2], [0.4, b.d + 0.5, b.w / 2, 0], [0.4, b.d + 0.5, -b.w / 2, 0]])
			m.add(i % 8 ? "RoofCrownPink" : "RoofCrownCyan", box(w, 1.1, d), { at: [b.x + x, b.y + b.h - 1.2, b.z + z] });
	});

	// Palm: 9 studs of trunk leaning to +X, origin at its foot.
	const P = (t) => [1.1 * t * t, 9 * t, 0];
	m.add("PalmTrunk", tube([0, 0.25, 0.5, 0.75, 1].map(P), 0.24, 20, 10));
	for (let i = 0; i < 16; i++) m.add("PalmTrunk", torus(0.26, 0.04, 6, 14), { at: P(i / 16), rot: [Math.PI / 2, 0, 0] });
	const q = rng(7);
	for (let i = 0; i < 15; i++) {
		const len = 3.2 + q() * 1.3;
		const up = 0.5 + q() * 1.1;
		const n = 22;
		const at = (t) => [len * t, up * t * 2 - (up + 2.1) * t * t * 1.25];
		const pos = [];
		const idx = [];
		for (let k = 1; k < n; k++) {
			const t = k / n;
			const [x, y] = at(t);
			const w = 0.95 * Math.sin(Math.PI * Math.min(1, t * 0.92 + 0.08)) ** 0.7;
			for (const s of [-1, 1]) {
				const b = pos.length / 3;
				pos.push(x - 0.09, y, 0, x + 0.09, y, 0, x + 0.45, y - w * 0.35, s * w);
				idx.push(b, b + 1, b + 2);
			}
		}
		const place = { at: P(1), rot: [0, (i / 15) * Math.PI * 2 + q() * 0.3, 0] };
		m.add("PalmLeaves", triangles(pos, idx, true), place);
		m.add("PalmLeaves", tube([0, 0.33, 0.66, 1].map((t) => [...at(t), 0]), 0.035, 8, 4), place);
	}
	m.add("PalmPot", lathe([[0, 0], [1.2, 0], [1.3, 0.1], [1.55, 2.1], [1.5, 2.2], [1.36, 2.2], [1.3, 1.9], [0, 1.9]], 40));

	// Helicopter, nose to -Z, about 11 long. The rotor is its own mesh so it can spin.
	m.add("HeliBody", sphere(1, 28), { scale: [1.35, 1.25, 2.1] });
	m.add("HeliBody", cylinder(0.42, 5, 0.16, 16), { at: [0, 0.45, 3.9], rot: [Math.PI / 2, 0, 0] });
	m.add("HeliBody", box(0.12, 1.7, 0.9, 0.05), { at: [0, 1.05, 6.2], rot: [0.35, 0, 0] });
	m.add("HeliBody", box(1.9, 0.1, 0.5), { at: [0, 0.5, 5.7] });
	m.add("HeliBody", cylinder(0.14, 0.9, 0.14, 12), { at: [0, 1.55, 0] });
	for (const s of [-1, 1]) {
		m.add("HeliBody", tube([[s, -1.75, -2], [s, -1.85, -1], [s, -1.85, 1.6]], 0.08, 12, 6));
		for (const z of [-0.8, 0.9]) m.add("HeliBody", tube([[s * 0.7, -0.9, z], [s, -1.8, z]], 0.06, 3, 6));
		m.add("HeliGlow", box(0.06, 0.12, 2.6), { at: [s * 1.36, -0.2, 0.3] });
	}
	m.add("HeliGlass", sphere(1, 24), { at: [0, 0.12, -0.75], scale: [1.2, 1.0, 1.6] });
	for (const a of [0, Math.PI / 2]) m.add("HeliRotor", box(10.8, 0.05, 0.3), { rot: [0, a, 0] });

	// Fire bowl and the stones in it.
	m.add("FireBowl", lathe([[0, 0.2], [2.9, 0], [3.0, 0.2], [3.25, 1.5], [2.9, 1.6], [2.45, 1.5], [2.35, 1.25], [0, 1.25]], 56));
	m.add("FireTrim", torus(2.85, 0.2, 12, 72), { at: [0, 1.58, 0], rot: [Math.PI / 2, 0, 0] });
	const k = rng(3);
	for (let i = 0; i < 60; i++) {
		const a = k() * 7;
		const d = k() * 2;
		m.add(i % 2 ? "FireStones" : "FireEmbers", new THREE.IcosahedronGeometry(0.24 + k() * 0.16, 1), { at: [Math.cos(a) * d, 1.4 + k() * 0.1, Math.sin(a) * d] });
	}

	// String lights: wires and bulbs in room coordinates.
	for (const [a, b] of STRINGS) {
		const len = Math.hypot(b[0] - a[0], b[2] - a[2]);
		const sag = 1.7;
		const at = (t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - sag * 4 * t * (1 - t), a[2] + (b[2] - a[2]) * t];
		m.add("StringWire", tube([0, 0.17, 0.33, 0.5, 0.67, 0.83, 1].map(at), 0.035, 24, 5));
		const n = Math.round(len / 1.9);
		for (let i = 1; i < n; i++) {
			const [x, y, z] = at(i / n);
			m.add("StringCaps", cylinder(0.08, 0.18, 0.08, 8), { at: [x, y - 0.1, z] });
			m.add("StringBulbs", sphere(0.2, 12), { at: [x, y - 0.34, z] });
		}
	}

	// Swim ring in two colours, and rings for the speakers.
	for (let i = 0; i < 12; i++)
		m.add(i % 2 ? "FloatA" : "FloatB", torus(1.5, 0.5, 12, 6, Math.PI / 6), { rot: [Math.PI / 2, 0, (i * Math.PI) / 6] });
	for (const [y, s] of [[1.6, 1], [3.9, 0.85], [5.4, 0.4]]) {
		m.add("SpeakerCones", cylinder(s, 0.12, s * 0.9, 32), { at: [0, y, 0], rot: [Math.PI / 2, 0, 0] });
		m.add("SpeakerRings", torus(s, 0.06, 8, 48), { at: [0, y, -0.08] });
	}

	// Light on the pool: a net of soft bright lines, 12 wide and 24 long, on y = 0.
	{
		const c = rng(12);
		const cells = [];
		for (let i = 0; i < 8; i++) for (let j = 0; j < 15; j++) cells.push([-7 + i * 2 + c() * 1.7, -14 + j * 2 + c() * 1.7]);
		const step = 0.2;
		const field = (x, z) => {
			let a = 9;
			let b = 9;
			for (const [u, v] of cells) {
				const d = Math.hypot(x - u, z - v);
				if (d < a) (b = a), (a = d);
				else if (d < b) b = d;
			}
			return 0.24 - (b - a);
		};
		// marching squares: the area where field > 0
		const pos = [];
		for (let x = -6; x < 6 - 1e-6; x += step)
			for (let z = -12; z < 12 - 1e-6; z += step) {
				const corner = [[x, z], [x + step, z], [x + step, z + step], [x, z + step]];
				const f = corner.map(([u, v]) => field(u, v));
				const poly = [];
				for (let i = 0; i < 4; i++) {
					const j = (i + 1) % 4;
					if (f[i] > 0) poly.push(corner[i]);
					if (f[i] > 0 !== f[j] > 0) {
						const t = f[i] / (f[i] - f[j]);
						poly.push([corner[i][0] + (corner[j][0] - corner[i][0]) * t, corner[i][1] + (corner[j][1] - corner[i][1]) * t]);
					}
				}
				for (let i = 1; i < poly.length - 1; i++)
					for (const [u, v] of [poly[0], poly[i + 1], poly[i]]) pos.push(u, 0, v);
			}
		m.add("PoolLight", triangles(pos, pos.reduce((o, _, i) => (i % 3 ? o : o.concat(i / 3)), [])));
	}
	addEmblem(m, "EmblemPalm", "palm");
	return m;
}
