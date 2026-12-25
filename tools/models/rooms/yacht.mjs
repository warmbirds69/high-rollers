// The Yacht: the bow deck of a white motor yacht, its furniture, and what is out at sea.
// The table is at the origin, the bow points to +Z and the deck's top is y = 0.2.
import { THREE, Model, rad, rng, box, cylinder, sphere, torus, tube, lathe, extrude, triangles, matrix, city } from "./kit.mjs";
import { addEmblem } from "./emblems.mjs";

export function yacht() {
	const m = new Model();
	// Deck outline, k studs wider. x across, y = along the boat.
	const outline = (k = 0) => {
		const s = new THREE.Shape();
		const h = 22 + k;
		s.moveTo(-h, -30);
		s.lineTo(-h, 12);
		s.bezierCurveTo(-h, 26, -11 - k * 0.4, 37 + k * 0.6, 0, 43 + k);
		s.bezierCurveTo(11 + k * 0.4, 37 + k * 0.6, h, 26, h, 12);
		s.lineTo(h, -30);
		s.closePath();
		return s;
	};
	const slab = (k, depth, top) => {
		const g = extrude(outline(k), depth, 0, 40);
		return [g, { at: [0, top, 0], rot: [Math.PI / 2, 0, 0] }];
	};
	m.add("YachtDeck", ...slab(0, 0.8, 0.2));
	m.add("YachtHull", ...slab(0.9, 0.5, -0.65));
	// The hull below narrows towards the water.
	{
		const top = outline(0.9).getPoints(40);
		const low = outline(-1.6).getPoints(40);
		const pos = [];
		const idx = [];
		top.forEach((p, i) => pos.push(p.x, -1.1, p.y, low[i].x, -9.6, low[i].y));
		for (let i = 0; i < top.length - 1; i++) {
			const a = i * 2;
			idx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2);
		}
		m.add("YachtHull", triangles(pos, idx, true));
	}
	// Dark caulking between the planks, clipped to the deck.
	const edge = outline(-0.35).getPoints(80);
	const reach = (x) => {
		// how far forward the deck goes at this x
		let best = -30;
		for (let i = 0; i < edge.length - 1; i++) {
			const [a, b] = [edge[i], edge[i + 1]];
			if ((a.x - x) * (b.x - x) <= 0 && Math.abs(a.x - b.x) > 1e-6) {
				best = Math.max(best, a.y + ((b.y - a.y) * (x - a.x)) / (b.x - a.x));
			}
		}
		return best;
	};
	const r = rng(5);
	for (let x = -21.45; x < 21.7; x += 1.1) {
		const z1 = reach(x);
		if (z1 < -20) continue;
		m.add("YachtSeams", box(0.07, 0.02, z1 + 30), { at: [x, 0.205, (z1 - 30) / 2] });
		for (let z = -30 + r() * 12; z < Math.min(z1, reach(Math.min(21.4, x + 1.1))) - 1; z += 9 + r() * 7) {
			m.add("YachtSeams", box(1.1, 0.02, 0.06), { at: [x + 0.55, 0.205, z] });
		}
	}
	// Bulwark, glass and rail round the deck, open behind the camera.
	const line = (k) => outline(k).getPoints(40).slice(0, -1);
	const wall = (name, y0, y1, t, k = 0.25) => {
		const c = line(k);
		const n = c.length;
		const pos = [];
		const idx = [];
		c.forEach((p, i) => {
			const a = c[Math.max(0, i - 1)];
			const b = c[Math.min(n - 1, i + 1)];
			let nx = b.y - a.y;
			let nz = -(b.x - a.x);
			const l = Math.hypot(nx, nz) || 1;
			nx /= l;
			nz /= l;
			for (const [s, y] of [[t / 2, y0], [t / 2, y1], [-t / 2, y1], [-t / 2, y0]]) pos.push(p.x + nx * s, y, p.y + nz * s);
		});
		for (let i = 0; i < n - 1; i++) {
			for (let q = 0; q < 4; q++) {
				const a = i * 4 + q;
				const b = i * 4 + ((q + 1) % 4);
				idx.push(a, b, a + 4, b, b + 4, a + 4);
			}
		}
		m.add(name, triangles(pos, idx, true));
	};
	wall("YachtBulwark", 0.1, 1.5, 0.6);
	wall("YachtRail", 1.5, 1.62, 0.8);
	wall("YachtGlow", 0.32, 0.42, 0.68);
	wall("YachtGlass", 1.6, 3.5, 0.06);
	const rail = line(0.25).map((p) => [p.x, 3.6, p.y]);
	m.add("YachtRail", tube(rail, 0.13, 160, 8));
	const curve = new THREE.CatmullRomCurve3(rail.map((p) => new THREE.Vector3(...p)));
	for (let i = 1; i < 46; i++) {
		const p = curve.getPointAt(i / 46);
		m.add("YachtRail", cylinder(0.07, 2.1, 0.07, 10), { at: [p.x, 2.6, p.z] });
	}
	// Bow mast with the house flag, waving. The flag flies towards +X.
	m.add("FlagMast", cylinder(0.16, 13.4, 0.1, 16), { at: [0, 6.7, 0] });
	m.add("FlagBall", sphere(0.3), { at: [0, 13.6, 0] });
	const wave = (x) => Math.sin(x * 1.5) * 0.4 * Math.min(1, x / 1.2);
	const cloth = (name, y0, y1) => {
		const g = new THREE.BoxGeometry(6, y1 - y0, 0.05, 24, 1, 1);
		g.translate(3, (y0 + y1) / 2, 0);
		const p = g.attributes.position;
		for (let i = 0; i < p.count; i++) p.setZ(i, p.getZ(i) + wave(p.getX(i)));
		g.computeVertexNormals();
		m.add(name, g, { at: [0.1, 0, 0] });
	};
	cloth("FlagWhite", 10.1, 12.7);
	cloth("FlagBand", 9.6, 10.1);
	cloth("FlagBand", 12.7, 13.2);

	// Sun lounger, 2.7 wide; its head is towards +Z.
	m.add("LoungerFrame", box(2.7, 0.4, 6.4, 0.18), { at: [0, 0.75, 0] });
	m.add("LoungerPad", box(2.5, 0.5, 4.2, 0.22), { at: [0, 1.15, -0.9] });
	m.add("LoungerPad", box(2.5, 0.5, 2.9, 0.22), { at: [0, 1.95, 2.2], rot: [-0.75, 0, 0] });
	m.add("LoungerPillow", box(1.9, 0.4, 0.9, 0.18), { at: [0, 2.7, 2.55], rot: [-0.75, 0, 0] });
	for (const s of [-1, 1]) for (const q of [-2.6, 2.6]) m.add("LoungerLegs", cylinder(0.09, 0.6, 0.09, 12), { at: [s * 1.1, 0.3, q] });

	// Parasol canopy, 10.4 wide, centred under its tip.
	for (let i = 0; i < 8; i++) {
		const a0 = (i * Math.PI) / 4;
		const steps = 5;
		const pos = [0, 0.85, 0];
		const idx = [];
		const rings = [0.35, 0.7, 1];
		rings.forEach((q) => {
			for (let k = 0; k <= steps; k++) {
				const a = a0 + (k / steps) * (Math.PI / 4);
				// the cloth sags between the ribs
				const sag = Math.sin((k / steps) * Math.PI) * 0.22 * q;
				pos.push(Math.sin(a) * 5.2 * q, 0.85 - 1.7 * q ** 1.12 - sag * 0.4, Math.cos(a) * 5.2 * q);
			}
		});
		for (let k = 0; k < steps; k++) idx.push(0, 1 + k, 2 + k);
		for (let q = 0; q < 2; q++)
			for (let k = 0; k < steps; k++) {
				const a = 1 + q * (steps + 1) + k;
				idx.push(a, a + steps + 1, a + 1, a + 1, a + steps + 1, a + steps + 2);
			}
		m.add(i % 2 ? "ParasolLight" : "ParasolBright", triangles(pos, idx, true));
	}
	m.add("ParasolPole", cylinder(0.13, 8.4, 0.13, 16), { at: [0, -3.4, 0] });
	m.add("ParasolPole", sphere(0.22), { at: [0, 1, 0] });

	// Hot tub.
	m.add("TubShell", lathe([[0, 0], [3.72, 0], [3.78, 1.65], [3.7, 1.9], [3.45, 2.02], [3.2, 1.9], [3.1, 1.6], [3.1, 0.3]], 64));
	m.add("TubTrim", torus(3.8, 0.07, 8, 72), { at: [0, 1.25, 0], rot: [Math.PI / 2, 0, 0] });

	// Lantern.
	for (const x of [-1, 1]) for (const z of [-1, 1]) m.add("LanternFrame", box(0.1, 2.1, 0.1), { at: [x * 0.55, 1.1, z * 0.55] });
	m.add("LanternFrame", box(1.3, 0.12, 1.3), { at: [0, 2.15, 0] });
	m.add("LanternFrame", box(1.3, 0.12, 1.3), { at: [0, 0.08, 0] });
	m.add("LanternFrame", new THREE.ConeGeometry(0.85, 0.5, 4), { at: [0, 2.45, 0], rot: [0, Math.PI / 4, 0] });
	m.add("LanternFrame", torus(0.22, 0.04, 8, 20), { at: [0, 2.85, 0] });

	// Sailing boat, 24 tall, and a gull.
	{
		const hull = new THREE.Shape();
		hull.moveTo(-1.5, -6);
		hull.lineTo(1.5, -6);
		hull.bezierCurveTo(1.8, 1, 1.2, 5, 0, 8);
		hull.bezierCurveTo(-1.2, 5, -1.8, 1, -1.5, -6);
		m.add("BoatHull", extrude(hull, 1.8, 0.1, 10), { at: [0, 1.9, 0], rot: [Math.PI / 2, 0, 0] });
		m.add("BoatHull", cylinder(0.12, 22, 0.08, 8), { at: [0, 12, 0] });
		const sail = (pts) => {
			const s = new THREE.Shape();
			s.moveTo(...pts[0]);
			s.lineTo(...pts[1]);
			s.quadraticCurveTo(...pts[2], ...pts[3]);
			return extrude(s, 0.06, 0, 14);
		};
		m.add("BoatSail", sail([[0, 0], [-7, 0], [-4.4, 10], [0, 19]]), { at: [0, 3.4, -0.2], rot: [0, -Math.PI / 2 + 0.25, 0] });
		m.add("BoatSail", sail([[0, 0], [5.4, 0], [2.4, 6], [0, 16]]), { at: [0, 3.4, 0.4], rot: [0, -Math.PI / 2 - 0.2, 0] });
	}
	for (const s of [-1, 1]) {
		const wing = [[0, 0, 0], [s * 0.8, 0.5, 0], [s * 1.9, 0.1, 0.2]];
		m.add("Gull", tube(wing, 0.09, 10, 5), { scale: [1, 1, 2.6] });
	}
	m.add("Gull", sphere(0.2, 10), { scale: [0.8, 0.8, 2.4] });

	// The city on the horizon.
	const q = rng(77);
	const list = [];
	for (let i = 0; i < 150; i++) {
		const a = rad(-14 + q() * 62);
		const d = 560 + q() * 120;
		const mid = Math.exp(-(((a - 0.24) / 0.2) ** 2));
		list.push({
			x: Math.sin(a) * d,
			z: Math.cos(a) * d,
			y: -12,
			h: 16 + q() * 16 + mid * q() * 62,
			w: 11 + q() * 13,
			d: 11 + q() * 13,
			r: -a,
			s: q(),
		});
	}
	city(
		m,
		{ towers: () => "HorizonTowers", windows: (k) => `Horizon${k}` },
		list,
		{ lit: 0.42, cell: () => [2.8, 3.8], tint: (v) => (v < 0.8 ? "Warm" : "Cool") },
	);
	addEmblem(m, "EmblemAnchor", "anchor");
	return m;
}
