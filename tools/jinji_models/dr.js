// 드론 + 에너지 실드 concept (2026-12-22): no structures at all. The survivor stands alone;
// drones hover over him, a shield shows only when it takes a hit. T1 = scrap/military, T5 = SF.
// Shape changes per tier first (quadcopter -> ducted-fan gunship; flat amber panels -> hex shell
// held by 3 orbiting nodes), colour second. Hero at origin, zombies from -z, model metres.
import { THREE, flat, box, cyl, mesh, bake, hexTex } from './lib.js';
const M = {};
const DS = 1.6; // drones drawn bigger than life so they read from the top camera (hero is too)
function mats() {
  if (M.tan) return M;
  M.tan = flat(0xd2b47c, { rough: 0.8 }); M.od = flat(0x5d6447, { rough: 0.8 }); M.carbon = flat(0x24262a, { rough: 0.6 });
  M.gun = flat(0x1d1f1e, { rough: 0.45 }); M.steel = flat(0x77736c, { rough: 0.6 }); M.tape = flat(0x8a8f95, { rough: 0.9 });
  M.white = flat(0xe2e4e0, { rough: 0.45 }); M.graph = flat(0x353b42, { rough: 0.5 }); M.orange = flat(0xd0611c, { rough: 0.5 });
  M.gold = flat(0xc49a45, { rough: 0.35, metal: 0.1 });
  M.blur = new THREE.MeshBasicMaterial({ color: 0x9a9a9a, transparent: true, opacity: 0.22, depthWrite: false, side: THREE.DoubleSide });
  M.red = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff3020).multiplyScalar(2.0) });
  M.amberL = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffa030).multiplyScalar(1.8) });
  M.cyan = new THREE.MeshBasicMaterial({ color: new THREE.Color(0x39d8ff).multiplyScalar(2.2) });
  M.amberP = new THREE.MeshBasicMaterial({ color: 0xffb040, transparent: true, opacity: 0.35, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
  M.amberE = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffb040).multiplyScalar(1.6), transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false });
  M.hex = new THREE.MeshBasicMaterial({ color: 0x8fe6ff, map: hexTex('80,200,255'), transparent: true, opacity: 0.55, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
  M.hex.map.repeat.set(6, 3);
  M.ring = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xbff4ff).multiplyScalar(1.8), transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
  return M;
}
function rotor(g, x, z, y, r, guard) {
  cyl(0.03, 0.03, 0.06, 6, M.carbon, g, [x, y, z]);
  const d = new THREE.CircleGeometry(r, 20); d.rotateX(-Math.PI / 2); mesh(d, M.blur, g, [x, y + 0.04, z]);
  box(r * 1.9, 0.01, 0.04, M.carbon, g, [x, y + 0.045, z], [0, 0.6, 0]);
  if (guard) { const t = new THREE.TorusGeometry(r + 0.02, 0.018, 4, 20); t.rotateX(Math.PI / 2); mesh(t, guard, g, [x, y + 0.04, z]); }
}
function arm(g, x, z, y, mat) {
  const len = Math.hypot(x, z); const a = box(0.06, 0.04, len, mat, g, [x / 2, y, z / 2]); a.rotation.y = Math.atan2(x, z);
}
function addHead(root, name, h, tip, pos) {
  const p = new THREE.Group(); p.name = name; p.position.set(...pos); h.scale.setScalar(DS); p.add(bake(h)); root.add(p);
  root.userData.heads = root.userData.heads || []; root.userData.heads.push({ name, pos, tip: tip.clone().multiplyScalar(DS).toArray() });
}
// T1 attack: X-frame quadcopter, tan body taped up, carbine slung under the belly.
function quadGun() {
  const h = new THREE.Group();
  box(0.3, 0.12, 0.42, M.tan, h, [0, 0, 0]); box(0.22, 0.06, 0.2, M.od, h, [0, 0.09, 0.05]);
  box(0.32, 0.03, 0.06, M.tape, h, [0, 0.02, -0.05]);
  for (const [x, z] of [[-0.42, -0.42], [0.42, -0.42], [-0.42, 0.42], [0.42, 0.42]]) { arm(h, x, z, 0.02, M.carbon); rotor(h, x, z, 0.05, 0.24, null); }
  // carbine under the belly
  box(0.08, 0.1, 0.42, M.gun, h, [0, -0.13, -0.05]); box(0.05, 0.14, 0.06, M.gun, h, [0, -0.24, -0.02]);
  cyl(0.022, 0.022, 0.4, 8, M.gun, h, [0, -0.11, -0.45], [Math.PI / 2, 0, 0]);
  box(0.05, 0.05, 0.03, M.red, h, [0, 0.0, -0.22]);
  return { h, tip: new THREE.Vector3(0, -0.11, -0.66) };
}
// T1 shield drone: hexacopter (olive) with a belly projector; shield = 3 flat amber panels in front.
function hexaGuard() {
  const h = new THREE.Group();
  cyl(0.2, 0.22, 0.12, 6, M.od, h, [0, 0, 0]); cyl(0.08, 0.1, 0.12, 8, M.steel, h, [0, -0.11, 0]);
  box(0.05, 0.05, 0.05, M.amberL, h, [0, -0.18, -0.06]);
  for (let i = 0; i < 6; i++) { const a = i * Math.PI / 3 + Math.PI / 6; const x = Math.sin(a) * 0.42, z = Math.cos(a) * 0.42; arm(h, x, z, 0.03, M.carbon); rotor(h, x, z, 0.06, 0.15, null); }
  return h;
}
function amberPanels(g) {
  const s = new THREE.Group(); s.name = 'shield_hit'; g.add(s);
  for (const [a, w] of [[-0.62, 1.0], [0, 1.15], [0.62, 1.0]]) {
    const p = new THREE.Group(); s.add(p); p.rotation.y = a; 
    const q = new THREE.PlaneGeometry(w, 1.3); const m = mesh(q, M.amberP, p, [0, 0.75, -1.45]);
    for (const y of [0.12, 1.38]) box(w, 0.03, 0.03, M.amberE, p, [0, y, -1.45]);
    for (const x of [-w / 2, w / 2]) box(0.03, 1.3, 0.03, M.amberE, p, [x, 0.75, -1.45]);
    for (let i = 1; i < 4; i++) box(w, 0.012, 0.012, M.amberE, p, [0, 0.12 + i * 0.315, -1.45]);
  }
  return s;
}
export function setLow() {
  mats(); const root = new THREE.Group();
  const q = quadGun(); addHead(root, 'head0', q.h, q.tip, [-1.75, 2.1, -0.35]);
  const g = new THREE.Group(); g.add(hexaGuard()); g.scale.setScalar(DS); g.position.set(1.7, 1.9, 0.3); root.add(bake(g));
  amberPanels(root);
  return root;
}
// T5 attack: ducted-fan gunship, white/graphite hull with orange spine, twin rail barrels + cyan coils.
function gunship() {
  const h = new THREE.Group();
  const hull = new THREE.Shape([[-0.16, 0.45], [0.16, 0.45], [0.22, 0.1], [0.12, -0.5], [-0.12, -0.5], [-0.22, 0.1]].map(([x, y]) => new THREE.Vector2(x, y)));
  const hg = new THREE.ExtrudeGeometry(hull, { depth: 0.16, bevelEnabled: true, bevelSize: 0.03, bevelThickness: 0.03, bevelSegments: 1 });
  hg.rotateX(Math.PI / 2); hg.translate(0, 0.08, 0); mesh(hg, M.white, h, [0, 0, 0]);
  box(0.06, 0.03, 0.8, M.orange, h, [0, 0.13, 0]);
  box(0.24, 0.08, 0.3, M.graph, h, [0, 0.12, 0.22]);
  box(0.12, 0.04, 0.06, M.cyan, h, [0, 0.05, -0.47]);
  for (const sx of [-1, 1]) {
    box(0.26, 0.05, 0.12, M.graph, h, [sx * 0.3, 0.02, 0.05]);
    const t = new THREE.TorusGeometry(0.24, 0.055, 6, 22); t.rotateX(Math.PI / 2); mesh(t, M.white, h, [sx * 0.58, 0.02, 0.05]);
    const tt = new THREE.TorusGeometry(0.24, 0.02, 4, 22); tt.rotateX(Math.PI / 2); mesh(tt, M.orange, h, [sx * 0.58, 0.075, 0.05]);
    const d = new THREE.CircleGeometry(0.2, 20); d.rotateX(-Math.PI / 2); mesh(d, M.blur, h, [sx * 0.58, 0.04, 0.05]);
    cyl(0.05, 0.05, 0.06, 8, M.graph, h, [sx * 0.58, 0.02, 0.05]);
    box(0.02, 0.18, 0.12, M.graph, h, [sx * 0.12, 0.2, 0.4], [0, 0, sx * 0.35]);
    // rail barrels under the nose
    box(0.06, 0.07, 0.55, M.graph, h, [sx * 0.07, -0.1, -0.3]);
    cyl(0.02, 0.02, 0.5, 8, M.gun, h, [sx * 0.07, -0.1, -0.75], [Math.PI / 2, 0, 0]);
    for (const z of [-0.6, -0.78, -0.92]) { const c = new THREE.TorusGeometry(0.035, 0.012, 4, 10); mesh(c, M.cyan, h, [sx * 0.07, -0.1, z]); }
  }
  return { h, tip: new THREE.Vector3(0, -0.1, -1.0) };
}
// T5 shield node: small triangular satellite, graphite + white plates, gold collar, cyan core.
function node() {
  const n = new THREE.Group();
  const tri = new THREE.CylinderGeometry(0.22, 0.22, 0.08, 3); mesh(tri, M.white, n, [0, 0, 0]);
  const tri2 = new THREE.CylinderGeometry(0.14, 0.14, 0.12, 3); mesh(tri2, M.graph, n, [0, 0.05, 0]);
  cyl(0.07, 0.07, 0.05, 10, M.gold, n, [0, 0.1, 0]); cyl(0.045, 0.045, 0.06, 10, M.cyan, n, [0, 0.13, 0]);
  return n;
}
function hexShell(g) {
  const s = new THREE.Group(); s.name = 'shield_hit'; g.add(s);
  // only the struck part of a 2.0 m shell shows: a hex patch in front, fading to the sides
  const sh = new THREE.SphereGeometry(2.0, 28, 12, Math.PI * 1.25, Math.PI * 0.5, Math.PI * 0.27, Math.PI * 0.3);
  mesh(sh, M.hex, s, [0, 0, 0]);
  const r1 = new THREE.TorusGeometry(0.28, 0.025, 4, 24); const r2 = new THREE.TorusGeometry(0.55, 0.015, 4, 28);
  const hit = new THREE.Vector3(0.25, 0.7, -1.8).normalize().multiplyScalar(2.0);
  for (const r of [r1, r2]) { const m = mesh(r, M.ring, s, hit.toArray()); m.lookAt(0, 0, 0); }
  return s;
}
export function setHigh() {
  mats(); const root = new THREE.Group();
  const gs = gunship(); addHead(root, 'head0', gs.h, gs.tip, [-1.85, 2.2, -0.3]);
  const gs2 = gunship(); addHead(root, 'head1', gs2.h, gs2.tip, [1.85, 2.2, -0.3]);
  for (let i = 0; i < 3; i++) { const a = i * Math.PI * 2 / 3 + Math.PI / 3; const n = node(); n.scale.setScalar(1.4); n.position.set(Math.sin(a) * 1.3, 1.5, Math.cos(a) * 1.3); n.rotation.y = a; root.add(bake(n)); }
  hexShell(root);
  return root;
}

// v2 (이드 15:20: too big, no round rotors needed). Small (~0.55 m), no props/ducts, three shapes.
const DS2 = 1.0;
function head2(root, name, h, tip, pos) {
  const p = new THREE.Group(); p.name = name; p.position.set(...pos); h.scale.setScalar(DS2); p.add(bake(h)); root.add(p);
  root.userData.heads = root.userData.heads || []; root.userData.heads.push({ name, pos, tip: tip.clone().multiplyScalar(DS2).toArray() });
}
// J 반중력 코어: graphite core ball between two white armour shells, a gold collar, short barrel,
// a cyan ring under it instead of rotors.
function orb() {
  const h = new THREE.Group();
  const core = new THREE.SphereGeometry(0.14, 14, 10); mesh(core, M.graph, h, [0, 0, 0]);
  for (const sx of [-1, 1]) {
    const sh = new THREE.SphereGeometry(0.19, 14, 10, sx > 0 ? -Math.PI * 0.35 : Math.PI * 0.65, Math.PI * 0.7, Math.PI * 0.12, Math.PI * 0.76);
    mesh(sh, M.white, h, [sx * 0.03, 0, 0]);
    box(0.03, 0.05, 0.2, M.orange, h, [sx * 0.205, 0, 0.02]);
  }
  const col = new THREE.TorusGeometry(0.12, 0.025, 5, 18); col.rotateX(Math.PI / 2); mesh(col, M.gold, h, [0, 0.0, 0]);
  cyl(0.05, 0.05, 0.03, 10, M.cyan, h, [0, 0.0, -0.135], [Math.PI / 2, 0, 0]);
  cyl(0.022, 0.022, 0.3, 8, M.gun, h, [0, -0.08, -0.25], [Math.PI / 2, 0, 0]);
  box(0.06, 0.05, 0.12, M.gun, h, [0, -0.08, -0.1]);
  const ring = new THREE.TorusGeometry(0.1, 0.014, 4, 18); ring.rotateX(Math.PI / 2); mesh(ring, M.cyan, h, [0, -0.2, 0]);
  return { h, tip: new THREE.Vector3(0, -0.08, -0.4) };
}
// K 쐐기 기체: flat arrowhead hull (graphite with white top plate + orange edge), one barrel in the
// nose slot, two small amber thrust slits at the back.
function dart() {
  const h = new THREE.Group();
  const sh = (pts) => new THREE.Shape(pts.map(([x, y]) => new THREE.Vector2(x, y)));
  const base = new THREE.ExtrudeGeometry(sh([[0, -0.38], [0.3, 0.22], [0.12, 0.14], [0, 0.22], [-0.12, 0.14], [-0.3, 0.22]]), { depth: 0.07, bevelEnabled: true, bevelSize: 0.015, bevelThickness: 0.015, bevelSegments: 1 });
  base.rotateX(Math.PI / 2); base.translate(0, 0.035, 0); mesh(base, M.graph, h, [0, 0, 0]);
  const top = new THREE.ExtrudeGeometry(sh([[0, -0.3], [0.17, 0.08], [0, 0.03], [-0.17, 0.08]]), { depth: 0.03, bevelEnabled: false });
  top.rotateX(Math.PI / 2); top.translate(0, 0.08, 0); mesh(top, M.white, h, [0, 0, 0]);
  for (const sx of [-1, 1]) { const e = box(0.025, 0.03, 0.66, M.orange, h, [sx * 0.15, 0.06, -0.08]); e.rotation.y = sx * 0.4636; box(0.07, 0.03, 0.03, M.amberL, h, [sx * 0.2, 0.02, 0.22]); }
  cyl(0.02, 0.02, 0.22, 8, M.gun, h, [0, 0.0, -0.44], [Math.PI / 2, 0, 0]);
  return { h, tip: new THREE.Vector3(0, 0.0, -0.55) };
}
// L 칼날 날개: short tan/olive spine with four swept blade wings (no rotors), gold blade edges,
// gun under the spine, a red sensor eye.
function blade() {
  const h = new THREE.Group();
  box(0.1, 0.08, 0.42, M.od, h, [0, 0, 0]); box(0.08, 0.05, 0.16, M.tan, h, [0, 0.06, 0.04]);
  box(0.04, 0.03, 0.03, M.red, h, [0, 0.03, -0.22]);
  for (const sx of [-1, 1]) for (const [z, sw, len] of [[-0.06, 0.45, 0.36], [0.14, 0.75, 0.24]]) {
    const w = new THREE.Group(); h.add(w); w.position.set(sx * 0.05, 0.02, z); 
    const bl = new THREE.Shape([[0, 0.04], [len, 0.01], [len, -0.03], [0, -0.05]].map(([x, y]) => new THREE.Vector2(x, y)));
    const g = new THREE.ExtrudeGeometry(bl, { depth: 0.02, bevelEnabled: false }); g.rotateX(Math.PI / 2); g.scale(sx, 1, 1);
    mesh(g, M.tan, w, [0, 0, 0]); box(len, 0.025, 0.012, M.gold, w, [sx * len / 2, 0.0, -0.045]);
    w.rotation.y = -sx * sw;
  }
  box(0.05, 0.05, 0.22, M.gun, h, [0, -0.07, -0.08]); cyl(0.018, 0.018, 0.22, 8, M.gun, h, [0, -0.07, -0.29], [Math.PI / 2, 0, 0]);
  return { h, tip: new THREE.Vector3(0, -0.07, -0.4) };
}
function pair(f) {
  mats(); const root = new THREE.Group();
  const a = f(); head2(root, 'head0', a.h, a.tip, [-1.15, 1.95, -0.25]);
  const b = f(); head2(root, 'head1', b.h, b.tip, [1.15, 1.95, -0.25]);
  hexShell(root);
  return root;
}
export const setOrb = () => pair(orb), setDart = () => pair(dart), setBlade = () => pair(blade);

// K 쐐기 기체 by grade (이드 picked K 16:53). Shape changes first, then material:
// T1 plywood scrap dart, T2 olive military dart + tail fins, T3 graphite/white tactical (the pick),
// T4 white/gold SF dart with canards + twin coil barrels, T5 black split twin-blade with crimson core + rail.
const sh2 = (pts) => new THREE.Shape(pts.map(([x, y]) => new THREE.Vector2(x, y)));
function slab(pts, depth, mat, g, y, bevel = 0.012) {
  const e = new THREE.ExtrudeGeometry(sh2(pts), { depth, bevelEnabled: bevel > 0, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 1 });
  e.rotateX(Math.PI / 2); e.translate(0, y + depth, 0); return mesh(e, mat, g, [0, 0, 0]);
}
function edge(g, a, b, y, mat, w = 0.025) {
  const dx = b[0] - a[0], dz = b[1] - a[1], len = Math.hypot(dx, dz);
  const e = box(w, 0.03, len, mat, g, [(a[0] + b[0]) / 2, y, (a[1] + b[1]) / 2]); e.rotation.y = Math.atan2(dx, dz); return e;
}
const DART = [[0, -0.38], [0.3, 0.22], [0.12, 0.14], [0, 0.22], [-0.12, 0.14], [-0.3, 0.22]];
function dartT(t) {
  mats();
  if (!M.ply) { M.ply = flat(0x7a5a38, { rough: 0.9 }); M.crimson = flat(0x8a1622, { rough: 0.4 }); M.black = flat(0x16171a, { rough: 0.35 });
    M.crimL = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff3040).multiplyScalar(1.8) }); }
  const h = new THREE.Group(); let tip;
  if (t === 1) { // scrap: plywood arrowhead, tape, strapped battery, short carbine
    slab([[0, -0.32], [0.26, 0.2], [0, 0.12], [-0.26, 0.2]], 0.04, M.ply, h, 0, 0);
    for (const z of [-0.08, 0.08]) box(0.36 - (z + 0.1) * 0.2, 0.015, 0.05, M.tape, h, [0, 0.05, z]);
    box(0.12, 0.07, 0.14, M.od, h, [0.0, 0.08, 0.05]); box(0.03, 0.02, 0.03, M.red, h, [0.04, 0.12, 0.0]);
    box(0.05, 0.06, 0.26, M.gun, h, [0, -0.03, -0.12]); box(0.035, 0.08, 0.04, M.gun, h, [0, -0.09, -0.08]);
    cyl(0.018, 0.018, 0.14, 6, M.gun, h, [0, -0.02, -0.32], [Math.PI / 2, 0, 0]);
    tip = new THREE.Vector3(0, -0.02, -0.39);
  } else if (t === 2) { // military: olive hull, tan top, twin tail fins, rifle with brake
    if (!M.od2) { M.od2 = flat(0x3c432c, { rough: 0.85 }); M.tan2 = flat(0x8e7a52, { rough: 0.85 }); }
    slab(DART, 0.06, M.od2, h, 0); slab([[0, -0.26], [0.14, 0.08], [0, 0.04], [-0.14, 0.08]], 0.025, M.tan2, h, 0.07, 0);
    for (const sx of [-1, 1]) { box(0.02, 0.12, 0.14, M.od2, h, [sx * 0.11, 0.12, 0.15]); edge(h, [0, -0.38], [sx * 0.3, 0.22], 0.04, M.carbon, 0.02); }
    box(0.05, 0.05, 0.3, M.gun, h, [0, -0.03, -0.18]); cyl(0.018, 0.018, 0.2, 8, M.gun, h, [0, -0.03, -0.42], [Math.PI / 2, 0, 0]);
    box(0.045, 0.045, 0.05, M.gun, h, [0, -0.03, -0.53]);
    tip = new THREE.Vector3(0, -0.03, -0.56);
  } else if (t === 3) { // tactical (the picked K)
    slab(DART, 0.07, M.graph, h, 0); slab([[0, -0.3], [0.17, 0.08], [0, 0.03], [-0.17, 0.08]], 0.03, M.white, h, 0.085, 0);
    for (const sx of [-1, 1]) { edge(h, [0, -0.38], [sx * 0.3, 0.22], 0.06, M.orange); box(0.07, 0.03, 0.03, M.amberL, h, [sx * 0.2, 0.02, 0.22]); }
    cyl(0.02, 0.02, 0.22, 8, M.gun, h, [0, 0.0, -0.44], [Math.PI / 2, 0, 0]);
    tip = new THREE.Vector3(0, 0.0, -0.55);
  } else if (t === 4) { // SF: longer white dart, graphite spine, forward canards, gold trim, twin coil barrels
    slab([[0, -0.46], [0.32, 0.2], [0.18, 0.2], [0.1, 0.3], [-0.1, 0.3], [-0.18, 0.2], [-0.32, 0.2]], 0.06, M.white, h, 0);
    slab([[0, -0.36], [0.06, -0.1], [0.06, 0.3], [-0.06, 0.3], [-0.06, -0.1]], 0.05, M.graph, h, 0.07, 0);
    for (const sx of [-1, 1]) {
      edge(h, [0, -0.46], [sx * 0.32, 0.2], 0.05, M.gold, 0.02);
      slab([[sx * 0.06, -0.24], [sx * 0.2, -0.3], [sx * 0.2, -0.24], [sx * 0.06, -0.16]], 0.02, M.graph, h, 0.04, 0);
      box(0.06, 0.03, 0.03, M.cyan, h, [sx * 0.05, 0.05, 0.31]);
      cyl(0.016, 0.016, 0.3, 8, M.gun, h, [sx * 0.05, -0.02, -0.5], [Math.PI / 2, 0, 0]);
      for (const z of [-0.44, -0.56]) mesh(new THREE.TorusGeometry(0.028, 0.01, 4, 10), M.cyan, h, [sx * 0.05, -0.02, z]);
    }
    tip = new THREE.Vector3(0, -0.02, -0.65);
  } else { // T5 elite: split twin blades joined by a rear bar, black + gold edges, crimson core, long rail
    for (const sx of [-1, 1]) {
      slab([[sx * 0.1, -0.44], [sx * 0.3, 0.26], [sx * 0.16, 0.16], [sx * 0.06, 0.2]], 0.055, M.black, h, 0);
      edge(h, [sx * 0.1, -0.44], [sx * 0.3, 0.26], 0.05, M.gold, 0.018);
      edge(h, [sx * 0.1, -0.44], [sx * 0.06, 0.2], 0.05, M.gold, 0.012);
    }
    box(0.26, 0.05, 0.07, M.black, h, [0, 0.03, 0.17]);
    slab([[0, -0.12], [0.07, 0.0], [0, 0.12], [-0.07, 0.0]], 0.06, M.crimson, h, 0.02, 0);
    box(0.05, 0.03, 0.05, M.crimL, h, [0, 0.1, 0.0]);
    box(0.04, 0.04, 0.5, M.graph, h, [0, 0.0, -0.3]); cyl(0.014, 0.014, 0.3, 8, M.gun, h, [0, 0.0, -0.66], [Math.PI / 2, 0, 0]);
    for (const z of [-0.55, -0.66, -0.77]) mesh(new THREE.TorusGeometry(0.03, 0.01, 4, 10), M.gold, h, [0, 0.0, z]);
    tip = new THREE.Vector3(0, 0.0, -0.81);
  }
  return { h, tip };
}
const SLOTS = { 1: [[-1.1, 1.9, -0.25]], 2: [[-1.1, 1.9, -0.25]], 3: [[-1.15, 1.95, -0.25], [1.15, 1.95, -0.25]], 4: [[-1.15, 1.95, -0.25], [1.15, 1.95, -0.25]], 5: [[-1.2, 2.0, -0.2], [1.2, 2.0, -0.2], [0, 2.25, -1.35]] };
export function dartSet(t) {
  mats(); const root = new THREE.Group(); let i = 0;
  for (const pos of SLOTS[t]) { const d = dartT(t); head2(root, 'head' + i++, d.h, d.tip, pos); }
  return root;
}

// v3 darts (12-23, 이드 OK'd coordinator's advice): same size, but thick and mechanical — a real
// fuselage with height, thick bevelled wings, engines/nozzles, panels. T3 gunmetal+tan vs T4 white
// ceramic+navy so they no longer look alike.
function taper(w0, h0, w1, h1, len, mat, g, pos) { // box along z: back (+z) w0/h0, nose (-z) w1/h1
  const geo = new THREE.BoxGeometry(1, 1, len, 1, 1, 1); const p = geo.attributes.position;
  for (let i = 0; i < p.count; i++) { const f = p.getZ(i) < 0; p.setX(i, p.getX(i) * (f ? w1 : w0)); p.setY(i, p.getY(i) * (f ? h1 : h0)); }
  geo.computeVertexNormals(); return mesh(geo, mat, g, pos);
}
function wing(g, sx, pts, th, mat, y) { // pts in +x half; mirrored for sx=-1
  const s = pts.map(([x, z]) => [x * sx, z]); if (sx < 0) s.reverse();
  return slab(s, th, mat, g, y - th / 2, 0.012);
}
function nozzle(g, x, z, y, r, shell, glow) {
  cyl(r, r * 1.1, 0.14, 10, shell, g, [x, y, z], [Math.PI / 2, 0, 0]);
  cyl(r * 0.7, r * 0.7, 0.02, 10, glow, g, [x, y, z + 0.075], [Math.PI / 2, 0, 0]);
}
function dartV3(t) {
  mats();
  if (!M.ply) { M.ply = flat(0x7a5a38, { rough: 0.9 }); M.crimson = flat(0x8a1622, { rough: 0.4 }); M.black = flat(0x16171a, { rough: 0.35 });
    M.crimL = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff3040).multiplyScalar(1.8) }); }
  if (!M.rust) { M.rust = flat(0x6b4a34, { rough: 0.85 }); M.od2 = flat(0x3c432c, { rough: 0.85 }); M.tan2 = flat(0x8e7a52, { rough: 0.85 });
    M.gm = flat(0x3a3f45, { rough: 0.5 }); M.sand = flat(0xb49a6a, { rough: 0.75 }); M.cer = flat(0xe8e9e4, { rough: 0.35 });
    M.navy = flat(0x1f2f52, { rough: 0.45 }); M.dark = flat(0x111214, { rough: 0.6 }); M.blueL = new THREE.MeshBasicMaterial({ color: new THREE.Color(0x4fb6ff).multiplyScalar(2.0) }); }
  const h = new THREE.Group(); let tip;
  const W = [[0.05, -0.18], [0.32, 0.2], [0.24, 0.24], [0.06, 0.16]];
  if (t === 1) { // scrap: plywood box body, tin-can motor, taped wings, carbine under
    taper(0.13, 0.09, 0.07, 0.05, 0.5, M.ply, h, [0, 0, -0.03]);
    for (const sx of [-1, 1]) wing(h, sx, [[0.05, -0.08], [0.28, 0.18], [0.2, 0.22], [0.05, 0.14]], 0.03, M.ply, 0);
    for (const z of [-0.12, 0.08]) box(0.15, 0.1, 0.04, M.tape, h, [0, 0, z]);
    cyl(0.055, 0.055, 0.14, 8, M.rust, h, [0, 0.02, 0.25], [Math.PI / 2, 0, 0]);
    box(0.09, 0.06, 0.11, M.od, h, [0, 0.075, 0.04]); box(0.025, 0.02, 0.025, M.red, h, [0.03, 0.11, 0.0]);
    box(0.045, 0.06, 0.24, M.gun, h, [0, -0.07, -0.12]); box(0.035, 0.07, 0.04, M.gun, h, [0, -0.13, -0.06]);
    cyl(0.017, 0.017, 0.16, 6, M.gun, h, [0, -0.06, -0.32], [Math.PI / 2, 0, 0]);
    tip = new THREE.Vector3(0, -0.06, -0.4);
  } else if (t === 2) { // military: olive armoured hull, twin steel engines, tail fins, ammo box, rifle
    taper(0.16, 0.11, 0.07, 0.06, 0.58, M.od2, h, [0, 0, -0.04]);
    box(0.1, 0.03, 0.22, M.tan2, h, [0, 0.07, 0.0]);
    for (const sx of [-1, 1]) {
      wing(h, sx, W, 0.04, M.od2, 0);
      cyl(0.045, 0.045, 0.2, 10, M.steel, h, [sx * 0.11, 0.01, 0.17], [Math.PI / 2, 0, 0]);
      cyl(0.03, 0.03, 0.02, 8, M.dark, h, [sx * 0.11, 0.01, 0.275], [Math.PI / 2, 0, 0]);
      box(0.018, 0.1, 0.12, M.od2, h, [sx * 0.07, 0.1, 0.2], [0, 0, sx * -0.3]);
    }
    box(0.07, 0.06, 0.08, M.tan2, h, [0.05, -0.07, 0.04]);
    box(0.05, 0.05, 0.3, M.gun, h, [0, -0.07, -0.18]); cyl(0.018, 0.018, 0.2, 8, M.gun, h, [0, -0.07, -0.42], [Math.PI / 2, 0, 0]);
    box(0.04, 0.04, 0.05, M.gun, h, [0, -0.07, -0.53]);
    tip = new THREE.Vector3(0, -0.07, -0.56);
  } else if (t === 3) { // tactical: gunmetal body + sand armour plates, orange stripe, intakes, amber nozzles, shrouded gun
    taper(0.18, 0.13, 0.06, 0.06, 0.62, M.gm, h, [0, 0, -0.04]);
    taper(0.12, 0.04, 0.05, 0.03, 0.36, M.sand, h, [0, 0.075, -0.06]);
    box(0.03, 0.012, 0.36, M.orange, h, [0, 0.1, -0.06]);
    for (const sx of [-1, 1]) {
      wing(h, sx, [[0.06, -0.22], [0.34, 0.2], [0.26, 0.25], [0.07, 0.17]], 0.05, M.gm, 0);
      wing(h, sx, [[0.12, -0.04], [0.26, 0.15], [0.2, 0.18], [0.12, 0.1]], 0.02, M.sand, 0.035);
      box(0.05, 0.05, 0.08, M.dark, h, [sx * 0.1, 0.03, -0.12]);
      nozzle(h, sx * 0.07, 0.27, 0.0, 0.04, M.gm, M.amberL);
    }
    box(0.06, 0.06, 0.34, M.gm, h, [0, -0.08, -0.2]); box(0.07, 0.07, 0.12, M.dark, h, [0, -0.08, -0.38]);
    cyl(0.018, 0.018, 0.12, 8, M.gun, h, [0, -0.08, -0.5], [Math.PI / 2, 0, 0]);
    tip = new THREE.Vector3(0, -0.08, -0.56);
  } else if (t === 4) { // SF: white ceramic round fuselage, navy wing roots + belly, gold trim, canards, twin coil barrels, blue nozzles
    const f = new THREE.CylinderGeometry(0.075, 0.085, 0.46, 10); f.rotateX(Math.PI / 2); f.scale(1, 0.85, 1); mesh(f, M.cer, h, [0, 0, 0.02]);
    const n = new THREE.ConeGeometry(0.075, 0.2, 10); n.rotateX(-Math.PI / 2); n.scale(1, 0.85, 1); mesh(n, M.cer, h, [0, 0, -0.31]);
    box(0.12, 0.03, 0.36, M.navy, h, [0, -0.06, 0.0]);
    const cp = new THREE.SphereGeometry(0.05, 10, 6, 0, Math.PI * 2, 0, Math.PI / 2); cp.scale(0.8, 0.7, 1.6); mesh(cp, M.navy, h, [0, 0.06, -0.12]);
    for (const sx of [-1, 1]) {
      wing(h, sx, [[0.06, -0.12], [0.36, 0.18], [0.3, 0.24], [0.07, 0.2]], 0.045, M.cer, 0);
      wing(h, sx, [[0.06, -0.06], [0.16, 0.06], [0.16, 0.2], [0.06, 0.2]], 0.05, M.navy, 0.004);
      edge(h, [sx * 0.07, -0.13], [sx * 0.36, 0.17], 0.03, M.gold, 0.018);
      wing(h, sx, [[0.06, -0.3], [0.17, -0.26], [0.16, -0.22], [0.06, -0.22]], 0.025, M.navy, 0.0);
      nozzle(h, sx * 0.05, 0.3, 0.0, 0.035, M.navy, M.blueL);
      cyl(0.016, 0.016, 0.3, 8, M.gun, h, [sx * 0.12, -0.04, -0.3], [Math.PI / 2, 0, 0]);
      box(0.04, 0.04, 0.16, M.navy, h, [sx * 0.12, -0.04, -0.1]);
      for (const z of [-0.26, -0.36]) mesh(new THREE.TorusGeometry(0.027, 0.01, 4, 10), M.gold, h, [sx * 0.12, -0.04, z]);
    }
    tip = new THREE.Vector3(0, -0.04, -0.45);
  } else { // T5 elite: thick split twin blades on nacelles, crimson core in a gold ring, long rail with gold coils
    for (const sx of [-1, 1]) {
      slab([[sx * 0.1, -0.44], [sx * 0.31, 0.24], [sx * 0.17, 0.18], [sx * 0.07, 0.2]], 0.06, M.black, h, -0.03, 0.014);
      edge(h, [sx * 0.1, -0.44], [sx * 0.31, 0.24], 0.04, M.gold, 0.018);
      taper(0.07, 0.07, 0.04, 0.04, 0.3, M.gm, h, [sx * 0.16, -0.02, 0.1]);
      nozzle(h, sx * 0.16, 0.27, -0.02, 0.035, M.black, M.crimL);
    }
    box(0.28, 0.06, 0.08, M.black, h, [0, 0.0, 0.16]);
    const ring = new THREE.TorusGeometry(0.075, 0.022, 6, 16); ring.rotateX(Math.PI / 2); mesh(ring, M.gold, h, [0, 0.02, 0.0]);
    mesh(new THREE.SphereGeometry(0.06, 12, 8), M.crimson, h, [0, 0.02, 0.0]); box(0.04, 0.02, 0.04, M.crimL, h, [0, 0.08, 0.0]);
    box(0.045, 0.05, 0.5, M.black, h, [0, -0.04, -0.3]); cyl(0.014, 0.014, 0.28, 8, M.gun, h, [0, -0.04, -0.68], [Math.PI / 2, 0, 0]);
    for (const z of [-0.56, -0.67, -0.78]) mesh(new THREE.TorusGeometry(0.03, 0.01, 4, 10), M.gold, h, [0, -0.04, z]);
    tip = new THREE.Vector3(0, -0.04, -0.82);
  }
  return { h, tip };
}
export function dartSet3(t) {
  mats(); const root = new THREE.Group(); let i = 0;
  for (const pos of SLOTS[t]) { const d = dartV3(t); head2(root, 'head' + i++, d.h, d.tip, pos); }
  return root;
}
// Game export: one drone per tier, pivot at origin, nose -Z, model metres.
export function droneOnly(t) { const d = dartV3(t); const g = new THREE.Group(); g.add(bake(d.h)); g.userData.tip = d.tip.toArray(); return g; }
