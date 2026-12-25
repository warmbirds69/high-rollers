// Helpers for the room models: shapes are collected under a mesh name, then each name is
// written as one mesh. No textures: colours and materials are set by the map scripts.
import * as THREE from "three";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";
import { mergeGeometries, mergeVertices } from "three/addons/utils/BufferGeometryUtils.js";
import { GLTFExporter } from "three/addons/exporters/GLTFExporter.js";

export { THREE };
export const rad = (d) => (d * Math.PI) / 180;

// Seeded random numbers, so a rebuild gives the same city.
export function rng(s) {
	return () => {
		s |= 0;
		s = (s + 0x6d2b79f5) | 0;
		let t = Math.imul(s ^ (s >>> 15), 1 | s);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

export class Model {
	constructor() {
		this.parts = new Map();
	}
	// place = { at, rot, scale } or a Matrix4
	add(name, geometry, place = {}) {
		let g = geometry.index ? geometry.toNonIndexed() : geometry.clone();
		for (const key of Object.keys(g.attributes)) {
			if (key !== "position" && key !== "normal") g.deleteAttribute(key);
		}
		if (!g.attributes.normal) g.computeVertexNormals();
		g.applyMatrix4(place.isMatrix4 ? place : matrix(place));
		if (!this.parts.has(name)) this.parts.set(name, []);
		this.parts.get(name).push(g);
	}
	build() {
		const out = [];
		for (const [name, list] of this.parts) {
			const g = mergeVertices(mergeGeometries(list), 1e-4);
			g.computeBoundingBox();
			const triangles = g.index.count / 3;
			if (triangles > 20000) throw new Error(`${name}: ${triangles} triangles is over Roblox's limit`);
			out.push({ name, geometry: g, triangles });
		}
		return out;
	}
}

export function matrix({ at = [0, 0, 0], rot = [0, 0, 0], scale = [1, 1, 1] } = {}) {
	const s = typeof scale === "number" ? [scale, scale, scale] : scale;
	return new THREE.Matrix4().compose(
		new THREE.Vector3(...at),
		new THREE.Quaternion().setFromEuler(new THREE.Euler(...rot)),
		new THREE.Vector3(...s),
	);
}

export const box = (w, h, d, r = 0, seg = 3) =>
	r > 0 ? new RoundedBoxGeometry(w, h, d, seg, Math.min(r, w / 2.01, h / 2.01, d / 2.01)) : new THREE.BoxGeometry(w, h, d);
export const cylinder = (r, h, r2 = r, seg = 32) => new THREE.CylinderGeometry(r2, r, h, seg);
export const sphere = (r, seg = 20) => new THREE.SphereGeometry(r, seg, Math.round(seg * 0.7));
export const torus = (r, t, a = 10, b = 64, arc = Math.PI * 2) => new THREE.TorusGeometry(r, t, a, b, arc);
export const lathe = (points, seg = 64) => new THREE.LatheGeometry(points.map((p) => new THREE.Vector2(...p)), seg);
export function tube(points, r, seg = 40, around = 8, closed = false) {
	const curve = new THREE.CatmullRomCurve3(points.map((p) => new THREE.Vector3(...p)), closed, "centripetal");
	return new THREE.TubeGeometry(curve, seg, r, around, closed);
}
export function extrude(shape, depth, bevel = 0, curve = 24, bevelSegments = 3) {
	return new THREE.ExtrudeGeometry(shape, {
		depth,
		bevelEnabled: bevel > 0,
		bevelSize: bevel,
		bevelThickness: bevel,
		bevelSegments,
		curveSegments: curve,
	});
}
// A geometry from triangles given as flat position numbers; `both` draws both sides.
export function triangles(position, index, both = false) {
	const g = new THREE.BufferGeometry();
	g.setAttribute("position", new THREE.Float32BufferAttribute(position, 3));
	const all = both ? index.concat(index.reduce((o, _, i) => (i % 3 ? o : o.concat(index[i], index[i + 2], index[i + 1])), [])) : index;
	g.setIndex(all);
	const n = g.toNonIndexed();
	n.computeVertexNormals();
	return n;
}
// A line of width w (in the shape's plane), drawn as an extruded outline.
export function stroke(points, w, depth, round = true) {
	const shapes = [];
	for (let i = 0; i < points.length - 1; i++) {
		const [ax, ay] = points[i];
		const [bx, by] = points[i + 1];
		const a = Math.atan2(by - ay, bx - ax);
		const s = new THREE.Shape();
		const h = w / 2;
		if (round) {
			s.absarc(ax, ay, h, a + Math.PI / 2, a + Math.PI * 1.5, false);
			s.absarc(bx, by, h, a - Math.PI / 2, a + Math.PI / 2, false);
		} else {
			const nx = -Math.sin(a) * h;
			const ny = Math.cos(a) * h;
			s.moveTo(ax + nx, ay + ny);
			s.lineTo(ax - nx, ay - ny);
			s.lineTo(bx - nx, by - ny);
			s.lineTo(bx + nx, by + ny);
		}
		shapes.push(extrude(s, depth, 0, 6));
	}
	return shapes;
}

// Buildings as boxes, with only the lit windows on the sides that face the table.
// list: { x, z, y, h, w, d, r?, s } ; cell(b) = window grid for that building.
export function city(model, names, list, { lit, cell, tint }) {
	for (const b of list) {
		const place = matrix({ at: [b.x, b.y + b.h / 2, b.z], rot: [0, b.r || 0, 0] });
		model.add(names.towers(b), new THREE.BoxGeometry(b.w, b.h, b.d), place);
		const r = rng(Math.floor(b.s * 1e6) + 1);
		const [cw, ch] = cell(b);
		for (let side = 0; side < 4; side++) {
			const width = side % 2 ? b.d : b.w;
			const out = (side % 2 ? b.w : b.d) / 2 + 0.12;
			const turn = matrix({ rot: [0, (side * Math.PI) / 2, 0] });
			const face = place.clone().multiply(turn);
			const normal = new THREE.Vector3(0, 0, 1).transformDirection(face);
			if (normal.x * b.x + normal.z * b.z >= 0) continue;
			const across = Math.floor((width - 1) / cw);
			const up = Math.floor(Math.min(b.h, b.show || 1e9) / ch) - 1;
			const quads = {};
			for (let j = 0; j < up; j++) {
				const floor = r();
				const chance = lit * (floor > 0.85 ? 2.2 : floor < 0.25 ? 0.3 : 0.95);
				for (let i = 0; i < across; i++) {
					if (r() > chance) continue;
					const x = (i - (across - 1) / 2) * cw;
					const y = b.h / 2 - ch * (j + 1);
					const kind = tint(r());
					const w = cw * 0.33;
					const h = ch * 0.3;
					const list2 = (quads[kind] ||= { p: [], n: 0, i: [] });
					list2.p.push(x - w, y - h, out, x + w, y - h, out, x + w, y + h, out, x - w, y + h, out);
					const k = list2.n * 4;
					list2.i.push(k, k + 1, k + 2, k, k + 2, k + 3);
					list2.n++;
				}
			}
			for (const kind in quads) model.add(names.windows(kind), triangles(quads[kind].p, quads[kind].i), face);
		}
	}
}

// Writes one GLB with a node per mesh.
export async function writeGlb(meshes) {
	globalThis.FileReader ||= class {
		readAsArrayBuffer(blob) {
			blob.arrayBuffer().then((b) => {
				this.result = b;
				this.onloadend();
			});
		}
	};
	const scene = new THREE.Scene();
	const material = new THREE.MeshStandardMaterial();
	for (const m of meshes) {
		const mesh = new THREE.Mesh(m.geometry, material);
		mesh.name = m.name;
		m.geometry.name = m.name;
		scene.add(mesh);
	}
	const data = await new Promise((ok, bad) => new GLTFExporter().parse(scene, ok, bad, { binary: true }));
	return Buffer.from(data);
}
