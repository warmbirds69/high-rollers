// Makes assets/models/{yacht,jet,rooftop}.glb and tools/maps/room-models.luau (sizes).
//     cd tools/models/rooms && npm install && npm run build
// Upload each .glb as a Model asset, then put its mesh ids in tools/maps/room-mesh-ids.luau.
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { writeGlb } from "./kit.mjs";
import { yacht } from "./yacht.mjs";
import { jet } from "./jet.mjs";
import { rooftop } from "./rooftop.mjs";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
mkdirSync(`${root}/assets/models`, { recursive: true });
const n = (v) => (Math.abs(v) < 5e-5 ? 0 : v).toFixed(4);
let lua = "-- Written by tools/models/rooms/build.mjs. Size and centre of each room mesh.\nreturn {\n";
for (const [file, make] of Object.entries({ yacht, jet, rooftop })) {
	const meshes = make().build();
	const data = await writeGlb(meshes);
	writeFileSync(`${root}/assets/models/${file}.glb`, data);
	let total = 0;
	for (const { name, geometry, triangles } of meshes) {
		const { min, max } = geometry.boundingBox;
		lua += `\t${name} = { size = { ${n(max.x - min.x)}, ${n(max.y - min.y)}, ${n(max.z - min.z)} }, centre = { ${n((min.x + max.x) / 2)}, ${n((min.y + max.y) / 2)}, ${n((min.z + max.z) / 2)} } },\n`;
		total += triangles;
		console.log(`  ${name}: ${triangles}`);
	}
	console.log(`${file}.glb: ${meshes.length} meshes, ${total} triangles, ${(data.length / 1e6).toFixed(1)} MB`);
}
writeFileSync(`${root}/tools/maps/room-models.luau`, lua + "}\n");
