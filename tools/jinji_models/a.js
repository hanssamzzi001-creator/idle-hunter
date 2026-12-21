// Option A: 군 전초기지 (military FOB). Enemy side = -z.
import { THREE, pbr, flat, box, cyl, mesh, rng, bagGeo, coilGeo, triUV, textTex, decal, stripeTex, gridTex } from './lib.js';
export const W = 1.8;
const M = {};
export function mats() {
  if (M.bag) return M;
  M.bag = pbr('sandbag', { color: 0xd6cdb4, ns: 1.2 });
  M.bag2 = pbr('sandbag', { color: 0xc2b89a, ns: 1.2 });
  M.bag3 = pbr('sandbag', { color: 0xa9a483, ns: 1.2 });
  M.wood = pbr('weathered_planks', { color: 0xd8c8a8 });
  M.sand = pbr('sandbag', { color: 0xb8ab8a, ns: 2 });
  M.fabric = pbr('sandbag', { color: 0xcfc2a0, ns: 0.6 });
  M.grid = new THREE.MeshStandardMaterial({ map: gridTex(4), alphaTest: 0.5, metalness: 0.7, roughness: 0.45, color: 0xd0d0cc, side: THREE.DoubleSide });
  M.conc = pbr('concgrey', { color: 0xc4c4c0 });
  M.conc2 = pbr('concgrey', { color: 0x99968d });
  M.steel = pbr('metal_plate', { color: 0x6a6e66, metal: 0.6, rough: 1 });
  M.od = pbr('green_metal_rust', { color: 0x9aa07a, metal: 0.3 });
  M.gun = flat(0x1d1f1e, { metal: 0.7, rough: 0.45 });
  M.gun2 = flat(0x2e322c, { metal: 0.5, rough: 0.55 });
  M.wire = flat(0xb9bcbc, { metal: 0.9, rough: 0.3 });
  M.picket = flat(0x4d5a3a, { metal: 0.4, rough: 0.7 });
  M.stripe = new THREE.MeshStandardMaterial({ map: stripeTex(), roughness: 0.8 });
  M.red = flat(0xc8261e, { rough: 0.6 });
  M.glass = flat(0x0d1a22, { metal: 0.8, rough: 0.15, em: 0x2a8fd0, ei: 0.25 });
  M.lens = flat(0xff5a30, { em: 0xff3010, ei: 1.6 });
  
  return M;
}
// One row of sandbags along x (w), returns height used.
function bagRow(g, r, w, y, z, layer, mat, bw = 0.6, bh = 0.16, bd = 0.32) {
  const n = Math.round(w / bw);
  const off = layer % 2 ? bw / 2 : 0;
  for (let i = 0; i < n + (layer % 2 ? 0 : 0); i++) {
    let x = -w / 2 + bw / 2 + i * bw + off - (layer % 2 ? bw / 4 : 0);
    if (x > w / 2 - bw * 0.3) continue;
    const m = [M.bag, M.bag2, M.bag3][Math.floor(r() * 3)];
    const b = mesh(bagGeo(bw * 1.02, bh, bd, r), mat ?? m, g, [x + (r() - 0.5) * 0.04, y + bh / 2, z + (r() - 0.5) * 0.04], [0, (r() - 0.5) * 0.12, (r() - 0.5) * 0.05]);
  }
  return bh * 0.9;
}
function sandbagWall(g, r, w, layers, z = 0, depthRows = 1) {
  let y = 0;
  for (let l = 0; l < layers; l++) {
    for (let k = 0; k < depthRows; k++) bagRow(g, r, w, y, z + (k - (depthRows - 1) / 2) * 0.33, l + k);
    y += 0.145;
  }
  return y;
}
export function hesco(g, r, x, z, s = 0.95, h = 1.0) {
  const c = new THREE.Group(); g.add(c); c.position.set(x, 0, z);
  box(s * 0.98, h * 0.97, s * 0.98, M.fabric, c, [0, h * 0.485, 0], [0, 0, 0], 1.2);
  // wire mesh cage
  const cage = mesh(triUV(new THREE.BoxGeometry(s, h, s), 1 / s), M.grid, c, [0, h / 2, 0]);
  cage.castShadow = false;
  // lumpy sand top
  const tg = new THREE.PlaneGeometry(s * 0.96, s * 0.96, 6, 6); tg.rotateX(-Math.PI / 2);
  const p = tg.attributes.position;
  for (let i = 0; i < p.count; i++) { const e = Math.max(Math.abs(p.getX(i)), Math.abs(p.getZ(i))) / (s * 0.48); p.setY(i, (1 - e * e) * 0.07 + r() * 0.03); }
  tg.computeVertexNormals();
  mesh(tg, M.sand, c, [0, h * 0.96, 0]);
  // vertical coil joints at corners
  for (const sx of [-1, 1]) cyl(0.025, 0.025, h, 5, M.wire, c, [sx * s / 2, h / 2, -s / 2]);
  return c;
}
function jersey(len, h = 0.82) {
  const s = new THREE.Shape();
  s.moveTo(-0.3, 0); s.lineTo(0.3, 0); s.lineTo(0.3, 0.08); s.lineTo(0.18, 0.26); s.lineTo(0.08, h); s.lineTo(-0.08, h); s.lineTo(-0.18, 0.26); s.lineTo(-0.3, 0.08); s.closePath();
  const g = new THREE.ExtrudeGeometry(s, { depth: len, bevelEnabled: true, bevelSize: 0.02, bevelThickness: 0.02, bevelSegments: 1 });
  g.translate(0, 0, -len / 2); g.rotateY(Math.PI / 2);
  return triUV(g, 0.8);
}
export function mg(heavy = false) {
  const g = new THREE.Group();
  const L = heavy ? 1.15 : 0.95;
  box(0.12, 0.12, 0.42, M.gun, g, [0, 0, 0.05]);
  cyl(heavy ? 0.035 : 0.022, heavy ? 0.035 : 0.022, L, 8, M.gun, g, [0, 0.02, -L / 2], [Math.PI / 2, 0, 0]);
  if (heavy) cyl(0.05, 0.05, 0.5, 8, M.gun2, g, [0, 0.02, -0.4], [Math.PI / 2, 0, 0]);
  cyl(0.032, 0.026, 0.08, 6, M.gun, g, [0, 0.02, -L], [Math.PI / 2, 0, 0]);
  box(0.16, 0.13, 0.2, M.od, g, [0.15, -0.02, 0.06]); // ammo can
  box(0.04, 0.1, 0.12, M.gun, g, [0, -0.1, 0.18]);
  if (heavy) { for (const sx of [-0.06, 0.06]) box(0.02, 0.1, 0.03, M.gun, g, [sx, 0, 0.3]); }
  else box(0.08, 0.1, 0.24, M.gun2, g, [0, -0.02, 0.36]);
  return g;
}
export function wall(t) {
  mats(); const g = new THREE.Group(); const r = rng(t * 97 + 3);
  if (t === 1) { sandbagWall(g, r, W, 3); }
  else if (t === 2) {
    sandbagWall(g, r, W, 5, 0, 2);
    for (const x of [-0.85, 0.85]) box(0.1, 0.95, 0.1, M.wood, g, [x, 0.47, 0.36], [0, 0, 0], 2);
    box(W, 0.14, 0.05, M.wood, g, [0, 0.85, 0.36], [0, 0, 0], 2);
  } else if (t === 3) {
    hesco(g, r, -0.45, 0); hesco(g, r, 0.45, 0, 0.9, 1.0);
    sandbagWall(g, r, W, 2, 0.6);
  } else if (t === 4) {
    mesh(jersey(W * 0.99, 0.95), M.conc, g, [0, 0, -0.08]);
    sandbagWall(g, r, W, 2, 0.42);
    // sandbags on top of barrier + stencil
    for (let i = 0; i < 3; i++) mesh(bagGeo(0.56, 0.15, 0.22, r), M.bag, g, [-0.6 + i * 0.6, 1.03, -0.08], [0, (r() - 0.5) * 0.2, 0]);
    decal(textTex('FOB-07', { color: '#2a2a26', size: 44 }), 0.7, 0.18, g, [0, 0.5, 0.2], [-0.12, 0, 0]);
    decal(textTex('', { bg: '#00000000' }), 0.01, 0.01, g, [0, -1, 0]);
    const st = mesh(new THREE.PlaneGeometry(W * 0.98, 0.1), M.stripe, g, [0, 0.16, 0.235], [-0.6, 0, 0]);
    st.material.map.repeat.set(10, 1);
  } else {
    // T-wall blast wall + HESCO base + concertina on top
    const tw = new THREE.Group(); g.add(tw);
    box(W * 0.98, 1.55, 0.22, M.conc2, tw, [0, 0.9, -0.12], [0, 0, 0], 0.8);
    box(W * 0.98, 0.18, 0.9, M.conc2, tw, [0, 0.09, -0.1], [0, 0, 0], 0.8);
    for (const x of [-0.5, 0.5]) box(0.1, 0.06, 0.1, M.steel, tw, [x, 1.7, -0.12]);
    // firing port with steel shutter
    box(0.32, 0.14, 0.24, flat(0x111111), tw, [0.2, 1.15, -0.11]);
    box(0.4, 0.04, 0.05, M.steel, tw, [0.2, 1.26, 0.02]);
    decal(textTex('FOB-07', { color: '#3a3a34', size: 44 }), 0.8, 0.2, g, [-0.35, 0.8, 0.0]);
    const st = mesh(new THREE.PlaneGeometry(W * 0.98, 0.12), M.stripe, g, [0, 0.45, 0.0]); st.material.map.repeat.set(10, 1);
    sandbagWall(g, r, W, 3, 0.62, 1);
    const c = mesh(coilGeo(W * 0.98, 0.17, 14, 0.008), M.wire, g, [0, 1.62, -0.12]);
    // floodlight on post
    cyl(0.03, 0.03, 0.5, 6, M.steel, g, [0.78, 1.9, -0.12]);
    box(0.2, 0.14, 0.1, M.gun2, g, [0.78, 2.15, -0.16]);
    box(0.17, 0.11, 0.02, flat(0xfff3c8, { em: 0xfff0b0, ei: 2 }), g, [0.78, 2.15, -0.22]);
  }
  return g;
}
export function wire(t) {
  mats(); const g = new THREE.Group(); const r = rng(t * 31);
  const pick = (x, z, h) => { box(0.04, h, 0.04, M.picket, g, [x, h / 2, z], [0, 0.4, 0]); };
  if (t === 1) {
    mesh(coilGeo(W, 0.3, 11, 0.009), M.wire, g, [0, 0, 0]);
    for (const x of [-0.8, 0, 0.8]) pick(x, 0.0, 0.55);
  } else if (t === 2) {
    for (const z of [-0.33, 0.33]) mesh(coilGeo(W, 0.3, 11, 0.009), M.wire, g, [0, 0, z]);
    for (const x of [-0.8, 0, 0.8]) for (const z of [-0.33, 0.33]) pick(x, z, 0.6);
  } else {
    for (const z of [-0.33, 0.33]) mesh(coilGeo(W, 0.3, 11, 0.009), M.wire, g, [0, 0, z]);
    mesh(coilGeo(W, 0.3, 11, 0.009), M.wire, g, [0, 0.5, 0]);
    for (const x of [-0.85, 0, 0.85]) for (const z of [-0.36, 0.36]) pick(x, z, 1.1);
    // straight strands between pickets
    for (const y of [0.3, 0.7, 1.05]) for (const z of [-0.36, 0.36]) cyl(0.006, 0.006, W, 3, M.wire, g, [0, y, z], [0, 0, Math.PI / 2]);
    // warning sign
    box(0.36, 0.26, 0.01, M.red, g, [0.42, 0.75, -0.38], [0, 0, 0.05]);
    decal(textTex('DANGER', { color: '#fff', size: 46 }), 0.32, 0.09, g, [0.42, 0.78, -0.39], [0, Math.PI, 0.05], 1);
  }
  return g;
}
export function turret(t) {
  mats(); const g = new THREE.Group(); const r = rng(t * 13);
  if (t === 1) {
    // MG nest: horseshoe of sandbags + bipod MG
    for (let l = 0; l < 3; l++) for (let i = 0; i < 9; i++) {
      const a = Math.PI * (0.05 + i / 8 * 0.9) + (l % 2) * 0.09;
      const b = mesh(bagGeo(0.48, 0.15, 0.28, r), [M.bag, M.bag2, M.bag3][i % 3], g, [Math.cos(a) * 0.62, l * 0.135 + 0.075, -Math.sin(a) * 0.62], [0, a + Math.PI / 2, 0]);
    }
    const gun = mg(false); gun.position.set(0, 0.5, -0.25); gun.name = 'head'; g.add(gun);
    for (const sx of [-0.06, 0.06]) cyl(0.008, 0.008, 0.25, 4, M.gun, gun, [sx, -0.1, -0.5], [0.3, 0, sx * 3]);
  } else if (t === 2) {
    // reinforced pit: sandbag ring + tripod HMG with gun shield
    for (let l = 0; l < 4; l++) for (let i = 0; i < 12; i++) {
      const a = Math.PI * (-0.1 + i / 11 * 1.2) + (l % 2) * 0.07;
      mesh(bagGeo(0.5, 0.15, 0.3, r), [M.bag, M.bag2, M.bag3][(i + l) % 3], g, [Math.cos(a) * 0.72, l * 0.135 + 0.075, -Math.sin(a) * 0.72], [0, a + Math.PI / 2, 0]);
    }
    const head = new THREE.Group(); head.name = 'head'; head.position.set(0, 0.55, -0.05); g.add(head);
    for (let i = 0; i < 3; i++) { const a = i * 2.1; cyl(0.015, 0.015, 0.62, 5, M.gun, g, [Math.sin(a) * 0.16, 0.27, Math.cos(a) * 0.16 - 0.05], [Math.cos(a) * 0.35, 0, -Math.sin(a) * 0.35]); }
    const gun = mg(true); gun.position.set(0, 0.08, 0); head.add(gun);
    const sh = box(0.62, 0.38, 0.03, M.od, head, [0, 0.12, -0.3], [-0.12, 0, 0], 1.2);
    for (const sx of [-1, 1]) box(0.22, 0.34, 0.03, M.od, head, [sx * 0.38, 0.1, -0.24], [-0.1, sx * 0.5, 0], 1.2);
  } else {
    // remote weapon station on armored pedestal, HESCO ring
    for (const [x, z] of [[-0.6, -0.75], [0.6, -0.75]]) hesco(g, r, x, z, 0.7, 0.75);
    box(0.75, 0.5, 0.75, M.od, g, [0, 0.25, 0], [0, 0, 0], 1.5);
    box(0.85, 0.06, 0.85, M.gun2, g, [0, 0.52, 0]);
    const head = new THREE.Group(); head.name = 'head'; head.position.set(0, 0.55, 0); g.add(head);
    cyl(0.22, 0.26, 0.16, 10, M.od, head, [0, 0.08, 0]);
    box(0.36, 0.26, 0.5, M.od, head, [0, 0.3, 0.02], [0, 0, 0], 1.5);
    box(0.2, 0.2, 0.22, M.gun2, head, [0.3, 0.3, -0.02]);
    box(0.14, 0.12, 0.02, M.glass, head, [0.3, 0.32, -0.14]);
    for (const sx of [-0.07, 0.07]) {
      cyl(0.03, 0.03, 1.0, 8, M.gun, head, [sx, 0.32, -0.55], [Math.PI / 2, 0, 0]);
      cyl(0.045, 0.045, 0.3, 8, M.gun2, head, [sx, 0.32, -0.3], [Math.PI / 2, 0, 0]);
    }
    box(0.16, 0.18, 0.24, M.od, head, [-0.3, 0.26, 0.05]);
    const ant = cyl(0.008, 0.008, 0.6, 3, M.gun, head, [-0.14, 0.7, 0.22]);
    box(0.05, 0.03, 0.03, M.lens, head, [0.3, 0.42, -0.12]);
  }
  return g;
}
export function mine(t) {
  mats(); const g = new THREE.Group();
  if (t === 1) {
    // claymore
    const cg = new THREE.CylinderGeometry(0.5, 0.5, 0.2, 12, 1, true, -0.35, 0.7); cg.scale(0.45, 0.7, 0.12);
    mesh(new THREE.BoxGeometry(0.26, 0.14, 0.05), M.od, g, [0, 0.15, 0], [0, 0, 0]);
    decal(textTex('FRONT TOWARD ENEMY', { color: '#d8d4a8', size: 22, w: 256, h: 40 }), 0.22, 0.035, g, [0, 0.17, -0.027], [0, Math.PI, 0], 1);
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) cyl(0.006, 0.006, 0.13, 3, M.gun, g, [sx * 0.09, 0.05, sz * 0.02], [sz * 0.3, 0, sx * 0.3]);
    const w = cyl(0.004, 0.004, 0.6, 3, flat(0x222222), g, [0.1, 0.005, 0.3], [Math.PI / 2, 0, 0.3]);
  } else {
    // AT mine half buried + flag
    cyl(0.17, 0.18, 0.08, 14, M.od, g, [0, 0.025, 0]);
    cyl(0.06, 0.06, 0.03, 10, M.gun2, g, [0, 0.07, 0]);
    cyl(0.2, 0.22, 0.03, 14, pbr('dense_sand', { color: 0x9a8a6a }), g, [0, 0.0, 0]);
    cyl(0.006, 0.006, 0.45, 3, flat(0x8a7a5a), g, [0.2, 0.22, 0.05]);
    const fl = mesh(new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(0, 0, 0), new THREE.Vector3(0.16, -0.06, 0), new THREE.Vector3(0, -0.12, 0)]), new THREE.MeshStandardMaterial({ color: 0xd42020, side: THREE.DoubleSide }), g, [0.2, 0.44, 0.05]);
    fl.geometry.computeVertexNormals();
  }
  return g;
}
