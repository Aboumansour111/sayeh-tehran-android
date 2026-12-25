// Phase 10cj step 7: owner Sketchfab models cut down without Blender (gltf-transform + meshoptimizer).
// npm i @gltf-transform/cli ; node gt_optimize.mjs <in.gltf> <out.glb> <target tris> <materials to drop, comma list>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { prune, dedup, weld, simplify, textureCompress, join, flatten, resample } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
const [,, inp, out, target, dropCsv, keepNormal] = process.argv;
const drop = new Set((dropCsv || '').split(',').filter(Boolean));
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(inp);
const root = doc.getRoot();
const tris = () => { let t = 0; for (const m of root.listMeshes()) for (const p of m.listPrimitives()) { const i = p.getIndices(); t += (i ? i.getCount() : p.getAttribute('POSITION').getCount()) / 3; } return t; };
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) { const mt = p.getMaterial(); if (mt && drop.has(mt.getName())) p.dispose(); }
for (const mt of root.listMaterials()) { if (keepNormal !== '1') { mt.setNormalTexture(null); mt.setMetallicRoughnessTexture(null); mt.setOcclusionTexture(null); } }
await doc.transform(prune(), dedup());
console.log('after drop', tris());
await doc.transform(flatten(), join({ keepNamed: false }), weld({}));
console.log('joined', tris(), 'meshes', root.listMeshes().length);
let ratio = Math.min(1, +target / tris());
for (let k = 0; k < 6 && tris() > +target * 1.1; k++) {
  await doc.transform(simplify({ simplifier: MeshoptSimplifier, ratio, error: 0.002 * Math.pow(3, k), lockBorder: false }));
  console.log('simplify', k, tris());
  ratio = Math.min(1, +target / tris());
}
if (process.env.SLOPPY) {
  await MeshoptSimplifier.ready;
  const total = tris();
  for (const m of root.listMeshes()) for (const p of m.listPrimitives()) {
    const idx = p.getIndices(); const pos = p.getAttribute('POSITION');
    if (!idx || idx.getCount() < 300) continue;
    const want = Math.max(60, Math.floor(idx.getCount() * (+process.env.SLOPPY / total) / 3) * 3);
    const ia = new Uint32Array(idx.getArray());
    const pa = new Float32Array(pos.getArray());
    const [out] = MeshoptSimplifier.simplifySloppy(ia, pa, 3, null, want, 0.05);
    idx.setArray(new Uint32Array(out));
  }
  await doc.transform(prune());
  console.log('sloppy', tris());
}
await doc.transform(textureCompress({ encoder: sharp, resize: [512, 512] }), prune());
await io.write(out, doc);
console.log('final', tris(), 'meshes', root.listMeshes().length, 'mats', root.listMaterials().length);
