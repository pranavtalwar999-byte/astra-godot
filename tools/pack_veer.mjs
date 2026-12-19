// veer_rig.glb (repaired legs) + anim/mx/*.json  ->  veer.glb with 30 named animations, for Godot
import fs from 'fs'; import path from 'path';
import * as THREE from '/home/claude/conv/node_modules/three/build/three.module.js';
import { GLTFLoader } from '/home/claude/conv/node_modules/three/examples/jsm/loaders/GLTFLoader.js';
import { GLTFExporter } from '/home/claude/conv/node_modules/three/examples/jsm/exporters/GLTFExporter.js';
globalThis.self = globalThis; globalThis.window = { URL: { createObjectURL: () => 'blob:x' } };
globalThis.FileReader = class { readAsArrayBuffer(b) { b.arrayBuffer().then(r => { this.result = r; this.onload && this.onload({ target: this }); this.onloadend && this.onloadend(); }); } readAsDataURL(b) { b.arrayBuffer().then(r => { this.result = 'data:application/octet-stream;base64,' + Buffer.from(r).toString('base64'); this.onload && this.onload({ target: this }); this.onloadend && this.onloadend(); }); } };
const [rig, clipDir, out] = process.argv.slice(2);
const buf = fs.readFileSync(rig);
const gl = await new Promise((res, rej) => new GLTFLoader().parse(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength), '', res, rej));
const S = gl.scene; let sk; S.traverse(o => { if (o.isSkinnedMesh) sk = o; }); sk.name = 'Veer'; sk.material.name = 'veer_skin';
const have = new Set(sk.skeleton.bones.map(b => b.name)); const hipsRest = sk.skeleton.bones.find(b => b.name === 'mixamorigHips').position.clone();
const dec = s => { const b = Buffer.from(s, 'base64'); return new Float32Array(b.buffer, b.byteOffset, b.length / 4); };
const clips = [];
for (const f of fs.readdirSync(clipDir).filter(f => f.endsWith('.json')).sort()) {
  const J = JSON.parse(fs.readFileSync(path.join(clipDir, f))); const Q = dec(J.q), P = dec(J.hp), nb = J.bones.length, n = J.n;
  const times = Float32Array.from({ length: n }, (_, i) => i / J.fps); const tracks = [];
  J.bones.forEach((bn, b) => { if (!have.has(bn)) return; const v = new Float32Array(n * 4);
    for (let i = 0; i < n; i++) { for (let c = 0; c < 4; c++) v[i * 4 + c] = Q[(i * nb + b) * 4 + c]; if (i && (v[i*4]*v[i*4-4]+v[i*4+1]*v[i*4-3]+v[i*4+2]*v[i*4-2]+v[i*4+3]*v[i*4-1]) < 0) for (let c = 0; c < 4; c++) v[i*4+c] *= -1; }
    tracks.push(new THREE.QuaternionKeyframeTrack(bn + '.quaternion', times, v)); });
  // hips: keep the height, take out the forward drift (in place) and clamp the sway to +-0.25 m, like the browser build
  const hp = new Float32Array(n * 3); const x0 = P[0], z0 = P[2], dx = P[(n - 1) * 3] - x0, dz = P[(n - 1) * 3 + 2] - z0;
  for (let i = 0; i < n; i++) { const t = n > 1 ? i / (n - 1) : 0; hp[i*3] = hipsRest.x + THREE.MathUtils.clamp(P[i*3] - x0 - dx * t, -.25, .25); hp[i*3+1] = P[i*3+1]; hp[i*3+2] = hipsRest.z + THREE.MathUtils.clamp(P[i*3+2] - z0 - dz * t, -.25, .25); }
  tracks.push(new THREE.VectorKeyframeTrack('mixamorigHips.position', times, hp));
  clips.push(new THREE.AnimationClip(f.replace('.json', ''), J.dur, tracks));
}
const glb = await new Promise((res, rej) => new GLTFExporter().parse(S, res, rej, { binary: true, onlyVisible: false, animations: clips }));
fs.writeFileSync(out, Buffer.from(glb)); console.log('wrote', out, (glb.byteLength / 1e6).toFixed(2) + 'MB', clips.length, 'animations:', clips.map(c => c.name).join(' '));
