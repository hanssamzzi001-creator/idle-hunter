import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
export { THREE };
const TL = new THREE.TextureLoader();
const cache = {};
export async function preloadAll() {
  const names = ['hessian_230','rusty_corrugated_iron','rough_concrete','weathered_planks','green_metal_rust','metal_plate','dense_sand','concrete_floor_damaged_01','rusty_metal_02','painted_concrete','plywood','sandbag','concgrey','groundA'];
  await Promise.all(names.flatMap(n => [['_diff', true], ['_nor', false], ['_rough', false]].map(async ([k, srgb]) => {
    const t = await TL.loadAsync('../t/' + n + k + '.jpg');
    t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 4; if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    cache[n + k] = t;
  })));
}
function load(n, srgb) {
  if (!cache[n]) {
    const t = TL.load('../t/' + n + '.jpg');
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.anisotropy = 4;
    if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    cache[n] = t;
  }
  return cache[n];
}
// PBR material from a Poly Haven texture set, tinted.
export function pbr(name, o = {}) {
  const m = new THREE.MeshStandardMaterial({
    map: load(name + '_diff', true), normalMap: load(name + '_nor'), roughnessMap: load(name + '_rough'),
    color: o.color ?? 0xffffff, metalness: o.metal ?? 0, roughness: o.rough ?? 1,
  });
  m.normalScale.set(o.ns ?? 1, o.ns ?? 1);
  return m;
}
export const flat = (c, o = {}) => new THREE.MeshStandardMaterial({ color: c, roughness: o.rough ?? 0.8, metalness: o.metal ?? 0, emissive: o.em ?? 0, emissiveIntensity: o.ei ?? 1 });
// Triplanar-style box UVs so textures keep real-world scale (s = tiles per meter).
export function triUV(g, s = 1, off = [0, 0]) {
  g = g.index ? g.toNonIndexed() : g;
  const p = g.attributes.position, n = g.attributes.normal, uv = new Float32Array(p.count * 2);
  for (let i = 0; i < p.count; i++) {
    const ax = Math.abs(n.getX(i)), ay = Math.abs(n.getY(i)), az = Math.abs(n.getZ(i));
    let u, v;
    if (ax >= ay && ax >= az) { u = p.getZ(i); v = p.getY(i); }
    else if (ay >= az) { u = p.getX(i); v = p.getZ(i); }
    else { u = p.getX(i); v = p.getY(i); }
    uv[i * 2] = u * s + off[0]; uv[i * 2 + 1] = v * s + off[1];
  }
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  return g;
}
export function mesh(g, m, parent, pos = [0, 0, 0], rot = [0, 0, 0]) {
  const o = new THREE.Mesh(g, m);
  o.position.set(...pos); o.rotation.set(...rot);
  o.castShadow = o.receiveShadow = true;
  if (parent) parent.add(o);
  return o;
}
export function box(w, h, d, m, parent, pos, rot, s = 1) {
  const r = Math.min(w, h, d) * 0.12;
  const g = triUV(r > 0.006 ? new RoundedBoxGeometry(w, h, d, 2, Math.min(r, 0.03)) : new THREE.BoxGeometry(w, h, d), s);
  return mesh(g, m, parent, pos, rot);
}
export function cyl(rt, rb, h, seg, m, parent, pos, rot) {
  return mesh(new THREE.CylinderGeometry(rt, rb, h, seg), m, parent, pos, rot);
}
// Seeded random.
export function rng(seed) { let s = seed >>> 0; return () => ((s = (s * 1664525 + 1013904223) >>> 0) / 4294967296); }
// Pillow-shaped bag (sandbag): superellipsoid.
export function bagGeo(w, h, d, r, e = 0.28) {
  const g = new THREE.SphereGeometry(1, 12, 7);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    let x = p.getX(i), y = p.getY(i), z = p.getZ(i);
    const f = (v, k) => Math.sign(v) * Math.pow(Math.abs(v), k);
    x = f(x, e); y = f(y, 0.55); z = f(z, e);
    // sag: the middle top a bit lower, ends pinched
    const pinch = 1 - 0.18 * Math.pow(Math.abs(x), 6);
    p.setXYZ(i, x * w / 2, y * h / 2 * pinch * (1 + (r() - 0.5) * 0.08), z * d / 2 * pinch);
  }
  g.computeVertexNormals();
  return g;
}
// Merge all meshes of a group by material (fewer draw calls, phone friendly).
export function bake(group) {
  group.updateMatrixWorld(true);
  const by = new Map();
  group.traverse(o => {
    if (!o.isMesh) return;
    let g = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone();
    for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(k)) g.deleteAttribute(k);
    if (!g.attributes.uv) g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
    g.applyMatrix4(o.matrixWorld);
    if (!by.has(o.material)) by.set(o.material, []);
    by.get(o.material).push(g);
  });
  const out = new THREE.Group();
  let tris = 0;
  for (const [m, gs] of by) {
    const g = mergeGeometries(gs);
    tris += g.attributes.position.count / 3;
    mesh(g, m, out);
  }
  out.userData.tris = tris; out.userData.draws = by.size;
  return out;
}
// Concertina razor wire: coil along x.
export function coilGeo(len, radius, loops, r = 0.012) {
  class C extends THREE.Curve {
    getPoint(t, tg = new THREE.Vector3()) {
      const a = t * loops * Math.PI * 2;
      const wob = 1 + 0.06 * Math.sin(a * 0.37);
      return tg.set(-len / 2 + t * len + Math.sin(a) * radius * 0.25, radius + Math.cos(a) * radius * wob, Math.sin(a) * radius * wob);
    }
  }
  return new THREE.TubeGeometry(new C(), loops * 14, r, 3, false);
}
// Stencil text texture on a transparent canvas.
export function textTex(txt, o = {}) {
  const c = document.createElement('canvas'); c.width = o.w ?? 256; c.height = o.h ?? 64;
  const x = c.getContext('2d');
  if (o.bg) { x.fillStyle = o.bg; x.fillRect(0, 0, c.width, c.height); }
  x.fillStyle = o.color ?? '#e8e2d0'; x.font = `bold ${o.size ?? 40}px Impact, Arial Black, sans-serif`;
  x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText(txt, c.width / 2, c.height / 2 + 2);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
export function decal(tex, w, h, parent, pos, rot, opacity = 0.9) {
  const m = new THREE.MeshStandardMaterial({ map: tex, transparent: true, opacity, roughness: 1, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 });
  return mesh(new THREE.PlaneGeometry(w, h), m, parent, pos, rot);
}
// Hazard stripes texture.
export function stripeTex(c1 = '#e8b820', c2 = '#1a1a1a') {
  const c = document.createElement('canvas'); c.width = c.height = 64; const x = c.getContext('2d');
  x.fillStyle = c1; x.fillRect(0, 0, 64, 64); x.fillStyle = c2;
  for (let i = -64; i < 128; i += 32) { x.beginPath(); x.moveTo(i, 0); x.lineTo(i + 16, 0); x.lineTo(i + 16 + 64, 64); x.lineTo(i + 64, 64); x.fill(); }
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; return t;
}
// Welded wire grid (HESCO mesh) texture with alpha.
export function gridTex(n = 4) {
  const c = document.createElement('canvas'); c.width = c.height = 128; const x = c.getContext('2d');
  x.strokeStyle = '#c9ccc8'; x.lineWidth = 5;
  for (let i = 0; i <= 128; i += 128 / n) { x.beginPath(); x.moveTo(i, 0); x.lineTo(i, 128); x.stroke(); x.beginPath(); x.moveTo(0, i); x.lineTo(128, i); x.stroke(); }
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; return t;
}
// Hex energy-field texture.
export function hexTex(col = '120,220,255') {
  const c = document.createElement('canvas'); c.width = 256; c.height = 222; const x = c.getContext('2d');
  const r = 32, h = Math.sqrt(3) * r / 2;
  x.strokeStyle = `rgba(${col},0.9)`; x.lineWidth = 3;
  for (let row = -1; row < 6; row++) for (let col2 = -1; col2 < 6; col2++) {
    const cx = col2 * r * 1.5, cy = row * h * 2 + (col2 % 2 ? h : 0);
    x.beginPath(); for (let i = 0; i <= 6; i++) { const a = Math.PI / 3 * i; x.lineTo(cx + Math.cos(a) * r * 0.92, cy + Math.sin(a) * r * 0.92); } x.stroke();
  }
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; return t;
}
// Vertical gradient (glow fade) texture.
export function fadeTex(col = '120,220,255') {
  const c = document.createElement('canvas'); c.width = 4; c.height = 128; const x = c.getContext('2d');
  const gr = x.createLinearGradient(0, 0, 0, 128); gr.addColorStop(0, `rgba(${col},0)`); gr.addColorStop(1, `rgba(${col},0.55)`);
  x.fillStyle = gr; x.fillRect(0, 0, 4, 128);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
