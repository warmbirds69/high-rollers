// The three room emblems as flat shapes, about 200 units wide, y up: anchor, wings, palm.
import { THREE, extrude, stroke } from "./kit.mjs";

const arc = (cx, cy, r, from, to, n = 28) =>
	Array.from({ length: n + 1 }, (_, i) => {
		const a = from + ((to - from) * i) / n;
		return [cx + Math.cos(a) * r, cy + Math.sin(a) * r];
	});

function anchor(d) {
	const out = [
		...stroke(arc(0, 74, 17, 0, Math.PI * 2), 14, d),
		...stroke([[0, 56], [0, -86]], 14, d),
		...stroke([[-38, 32], [38, 32]], 14, d),
		...stroke(arc(0, -16, 70, Math.PI + 0.25, Math.PI * 2 - 0.25), 14, d),
	];
	for (const s of [-1, 1]) {
		const t = new THREE.Shape();
		t.moveTo(s * 88, -8);
		t.lineTo(s * 50, -30);
		t.lineTo(s * 80, -56);
		out.push(extrude(t, d));
	}
	return out;
}

function wings(d) {
	const out = [];
	for (const s of [-1, 1]) {
		for (let i = 0; i < 5; i++) {
			const f = new THREE.Shape();
			f.moveTo(s * 20, 6 - i * 13);
			f.quadraticCurveTo(s * 70, 34 - i * 13, s * (118 - i * 17), 30 - i * 17);
			f.quadraticCurveTo(s * (84 - i * 8), -2 - i * 12, s * 20, -6 - i * 13);
			out.push(extrude(f, d, 0, 10));
		}
	}
	const body = new THREE.Shape();
	[[0, 52], [26, 26], [20, -46], [0, -70], [-20, -46], [-26, 26]].forEach(([x, y], i) => (i ? body.lineTo(x, y) : body.moveTo(x, y)));
	out.push(extrude(body, d));
	return out;
}

function palm(d) {
	const trunk = new THREE.QuadraticBezierCurve(new THREE.Vector2(-8, -92), new THREE.Vector2(-14, -20), new THREE.Vector2(10, 26));
	const out = [...stroke(trunk.getPoints(12).map((p) => [p.x, p.y]), 11, d)];
	const top = new THREE.Shape(); // the leaf that stands straight up
	top.moveTo(4, 26);
	top.quadraticCurveTo(-12, 66, 10, 102);
	top.quadraticCurveTo(30, 66, 16, 26);
	out.push(extrude(top, d, 0, 10));
	for (const [x, y, k] of [[-78, 20, 50], [-58, 70, 66], [74, 66, 66], [88, 14, 50]]) {
		const f = new THREE.Shape();
		f.moveTo(10, 28);
		f.quadraticCurveTo(10 + (x - 10) * 0.5, 28 + (y - 28) * 0.5 + k * 0.42, x, y);
		f.quadraticCurveTo(10 + (x - 10) * 0.45, 28 + (y - 28) * 0.5 + k * 0.05, 10, 28);
		out.push(extrude(f, d, 0, 10));
	}
	const sand = new THREE.Shape();
	sand.absellipse(-4, -96, 62, 10, 0, Math.PI * 2);
	out.push(extrude(sand, d, 0, 16));
	return out;
}

// Adds an emblem 2 studs wide standing in the XY plane, centred, facing -Z and 0.1 thick.
export function addEmblem(model, name, kind) {
	const s = 0.01;
	for (const g of { anchor, wings, palm }[kind](10)) {
		g.scale(-s, s, -s); // half a turn, so it reads the right way from -Z
		model.add(name, g);
	}
}
