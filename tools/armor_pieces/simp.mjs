// in.bin -> out.bin: nv, ni, target (int32), pos f32*3nv, uv f32*2nv, idx u32*ni -> idx u32
import fs from 'fs';
import {MeshoptSimplifier as S} from 'meshoptimizer';
await S.ready;
S.useExperimentalFeatures = true;
const [,, inp, out] = process.argv;
const b = fs.readFileSync(inp);
const h = new Int32Array(b.buffer, b.byteOffset, 3);
const nv = h[0], ni = h[1], target = h[2];
let o = 12;
const pos = new Float32Array(b.buffer.slice(b.byteOffset + o, b.byteOffset + o + nv * 12)); o += nv * 12;
const uv = new Float32Array(b.buffer.slice(b.byteOffset + o, b.byteOffset + o + nv * 8)); o += nv * 8;
const idx = new Uint32Array(b.buffer.slice(b.byteOffset + o, b.byteOffset + o + ni * 4));
let [res, err] = S.simplifyWithAttributes(idx, pos, 3, uv, 2, [0.5, 0.5], null, Math.min(ni, target * 3), 1.0, []);
// UV seams and loose shells in the scans lock borders, so some cuts stop
// far above the budget. The texture is re-baked afterwards, so fall back
// to vertex clustering: snap to a grid, grow the cell until it fits.
if (res.length > target * 3 * (target > 5000 ? 1.3 : 3.5)) {
  let cell = 0.002;
  for (let it = 0; it < 40; it++) {
    const map = new Map(), out = [];
    const id = (v) => {
      const k = Math.floor(pos[v*3]/cell)+','+Math.floor(pos[v*3+1]/cell)+','+Math.floor(pos[v*3+2]/cell);
      let r = map.get(k); if (r === undefined) { r = v; map.set(k, r); } return r;
    };
    const seen = new Set();
    for (let i = 0; i < idx.length; i += 3) {
      const a = id(idx[i]), b2 = id(idx[i+1]), c = id(idx[i+2]);
      if (a === b2 || b2 === c || a === c) continue;
      const key = [a, b2, c].sort((x, y) => x - y).join(',');
      if (seen.has(key)) continue;
      seen.add(key); out.push(a, b2, c);
    }
    if (out.length <= target * 3) { res = Uint32Array.from(out); err = cell; console.log('cluster'); break; }
    cell *= 1.15;
  }
}
// Drop loose crumbs (scan flecks, threads): pieces joined by position
// that hold under 1.5% of the triangles.
{
  const key = (v) => Math.round(pos[v*3]*1000)+','+Math.round(pos[v*3+1]*1000)+','+Math.round(pos[v*3+2]*1000);
  const id = new Map(), par = [];
  const vid = (v) => { const k = key(v); let r = id.get(k); if (r === undefined) { r = par.length; par.push(r); id.set(k, r); } return r; };
  const find = (a) => { while (par[a] !== a) { par[a] = par[par[a]]; a = par[a]; } return a; };
  const tv = [];
  for (let i = 0; i < res.length; i += 3) {
    const a = vid(res[i]), b2 = vid(res[i+1]), c = vid(res[i+2]);
    tv.push(a); par[find(a)] = find(b2); par[find(b2)] = find(c);
  }
  const cnt = new Map();
  for (const a of tv) { const r = find(a); cnt.set(r, (cnt.get(r) || 0) + 1); }
  const min = Math.max(12, tv.length * 0.015), keep = [];
  for (let t = 0; t < tv.length; t++) if (cnt.get(find(tv[t])) >= min) keep.push(res[t*3], res[t*3+1], res[t*3+2]);
  if (keep.length > res.length * 0.5) res = Uint32Array.from(keep);
}
console.log('in', ni / 3, 'out', res.length / 3, 'err', err.toFixed(4));
fs.writeFileSync(out, Buffer.from(res.buffer, res.byteOffset, res.byteLength));
