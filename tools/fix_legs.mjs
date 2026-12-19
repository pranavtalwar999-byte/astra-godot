// Re-joint Veer's legs to the mesh and recompute leg skin weights (Mixamo's auto-rig crossed the shins).
import fs from 'fs';
import * as THREE from '/home/claude/conv/node_modules/three/build/three.module.js';
import { GLTFLoader } from '/home/claude/conv/node_modules/three/examples/jsm/loaders/GLTFLoader.js';
import { GLTFExporter } from '/home/claude/conv/node_modules/three/examples/jsm/exporters/GLTFExporter.js';
globalThis.self = globalThis; globalThis.window = { URL: { createObjectURL: () => 'blob:x' } };
globalThis.FileReader = class { readAsArrayBuffer(b) { b.arrayBuffer().then(r => { this.result = r; this.onload && this.onload({ target: this }); this.onloadend && this.onloadend(); }); } readAsDataURL(b) { b.arrayBuffer().then(r => { this.result = 'data:application/octet-stream;base64,' + Buffer.from(r).toString('base64'); this.onload && this.onload({ target: this }); this.onloadend && this.onloadend(); }); } };
const [inp, out] = process.argv.slice(2);
const buf = fs.readFileSync(inp);
const gl = await new Promise((res, rej) => new GLTFLoader().parse(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength), '', res, rej));
const S = gl.scene; let sk; S.traverse(o => { if (o.isSkinnedMesh) sk = o; });
S.updateMatrixWorld(true);
const B = n => sk.skeleton.bones.find(b => b.name === 'mixamorig' + n);
// sanity: bind pose == current pose?
{ let e = 0; sk.skeleton.bones.forEach((b, i) => { const m = new THREE.Matrix4().multiplyMatrices(b.matrixWorld, sk.skeleton.boneInverses[i]); const id = new THREE.Matrix4(); for (let k = 0; k < 16; k++) e = Math.max(e, Math.abs(m.elements[k] - id.elements[k])); }); console.log('bind drift', e.toFixed(5)); }
// world-space targets for the leg joints (measured from the mesh: knees ~0.5 m, ankles ~0.1 m, toes forward on +Z)
const T = { UpLeg: [0.115, 0.92, 0.0], Leg: [0.15, 0.50, -0.01], Foot: [0.205, 0.10, -0.05], ToeBase: [0.235, 0.025, 0.10] };
// add the missing left toe bone
if (!B('LeftToeBase')) { const t = new THREE.Bone(); t.name = 'mixamorigLeftToeBase'; B('LeftFoot').add(t); sk.skeleton.bones.push(t); sk.skeleton.boneInverses.push(new THREE.Matrix4()); console.log('added LeftToeBase'); }
const setWorld = (bone, w) => { bone.parent.updateMatrixWorld(true); const inv = new THREE.Matrix4().copy(bone.parent.matrixWorld).invert(); bone.position.copy(new THREE.Vector3(...w).applyMatrix4(inv)); bone.updateMatrixWorld(true); };
for (const side of ['Left', 'Right']) { const sx = side === 'Left' ? 1 : -1;
  for (const j of ['UpLeg', 'Leg', 'Foot', 'ToeBase']) { const t = T[j]; setWorld(B(side + j), [sx * t[0], t[1], t[2]]); } }
S.updateMatrixWorld(true); sk.skeleton.calculateInverses();
// leg weights
const g = sk.geometry, P = g.attributes.position, I = g.attributes.skinIndex, Wt = g.attributes.skinWeight, bones = sk.skeleton.bones;
const idx = n => bones.indexOf(B(n)); const legSet = new Set(['Hips', 'LeftUpLeg', 'LeftLeg', 'LeftFoot', 'LeftToeBase', 'RightUpLeg', 'RightLeg', 'RightFoot', 'RightToeBase'].map(idx));
const wp = n => B(n).getWorldPosition(new THREE.Vector3());
const segs = side => [[side + 'UpLeg', wp(side + 'UpLeg'), wp(side + 'Leg')], [side + 'Leg', wp(side + 'Leg'), wp(side + 'Foot')], [side + 'Foot', wp(side + 'Foot'), wp(side + 'ToeBase')], [side + 'ToeBase', wp(side + 'ToeBase'), wp(side + 'ToeBase').add(new THREE.Vector3(0, 0, .09))]];
const SG = { Left: segs('Left'), Right: segs('Right') };
const segD = (p, a, b) => { const ab = b.clone().sub(a), t = THREE.MathUtils.clamp(p.clone().sub(a).dot(ab) / ab.lengthSq(), 0, 1); return p.distanceTo(a.clone().addScaledVector(ab, t)); };
const ss = (a, b, x) => { const t = THREE.MathUtils.clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
let changed = 0; const p = new THREE.Vector3();
for (let i = 0; i < P.count; i++) { p.fromBufferAttribute(P, i); if (p.y > 1.0 || Math.abs(p.x) > .45) continue;
  let legW = 0; for (let c = 0; c < 4; c++) if (legSet.has(I.getComponent(i, c))) legW += Wt.getComponent(i, c); if (legW < .5) continue;
  const W = new Map(); const add = (n, w) => { const k = idx(n); W.set(k, (W.get(k) || 0) + w); };
  const hipsW = ss(.80, .97, p.y); add('Hips', hipsW);
  const sideL = p.y < .38 ? (p.x > 0 ? 1 : 0) : ss(-.07, .07, p.x);
  for (const [side, sw] of [['Left', sideL], ['Right', 1 - sideL]]) { if (sw <= 0) continue;
    const ws = SG[side].map(([n, a, b]) => [n, 1 / Math.pow(segD(p, a, b) + .02, 6)]); const tot = ws.reduce((s, x) => s + x[1], 0);
    for (const [n, w] of ws) add(n, (1 - hipsW) * sw * w / tot); }
  const top = [...W.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4); const tot = top.reduce((s, x) => s + x[1], 0);
  for (let c = 0; c < 4; c++) { I.setComponent(i, c, top[c] ? top[c][0] : 0); Wt.setComponent(i, c, top[c] ? top[c][1] / tot : 0); } changed++; }
I.needsUpdate = Wt.needsUpdate = true; console.log('reweighted verts', changed);
// re-bind the mesh to the new skeleton
sk.bind(new THREE.Skeleton(bones, sk.skeleton.boneInverses), sk.matrixWorld);
const glb = await new Promise((res, rej) => new GLTFExporter().parse(S, res, rej, { binary: true, onlyVisible: false }));
fs.writeFileSync(out, Buffer.from(glb)); console.log('wrote', out, (glb.byteLength / 1e6).toFixed(2) + 'MB', 'bones', bones.length);
