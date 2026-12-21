// Option B: 근미래 SF 기지. Enemy side = -z. Cyan = friendly tech glow.
import { THREE, pbr, flat, box, cyl, mesh, rng, coilGeo, triUV, textTex, decal, stripeTex, hexTex, fadeTex } from './lib.js';
export const W = 1.8;
const M = {};
const CY = 0x39d8ff;
function mats() {
  if (M.plate) return M;
  M.plate = pbr('metal_plate', { color: 0x5d646c, metal: 0.25, rough: 0.55, ns: 0.6 }); M.plate.map = pbr('concgrey').map; M.plate.normalMap = null; M.plate.roughnessMap = null; M.plate.roughness = 0.62; M.plate.metalness = 0.2; M.plate.color.set(0x7d8466);
  M.plate2 = M.plate.clone(); M.plate2.color.set(0xc2ab7e);   // sand-tan armor panels
  M.orange = flat(0xd0611c, { rough: 0.55 });                  // safety orange paint
  M.steel = pbr('rusty_metal_02', { color: 0x9a9a98, metal: 0.8, rough: 0.6 });   // white composite armor
  M.dark = pbr('metal_plate', { color: 0x1f2328, metal: 0.65, rough: 0.6 }); M.dark.map = null; M.dark.roughness = 0.5; M.dark.normalScale.set(0.5, 0.5);              // gunmetal frame
  M.black = flat(0x15181c, { metal: 0.6, rough: 0.4 });
  M.conc = pbr('concgrey', { color: 0xa8aaa8 });
  M.glow = new THREE.MeshBasicMaterial({ color: new THREE.Color(CY).multiplyScalar(2.2) });
  M.amber = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xffa030).multiplyScalar(1.8) });
  M.glowR = new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff3a3a).multiplyScalar(2.0) });
  M.stripe = new THREE.MeshStandardMaterial({ map: stripeTex('#e8a020', '#16181b'), roughness: 0.7 });
  M.hex = new THREE.MeshBasicMaterial({ color: 0x7fe0ff, map: hexTex('80,200,255'), transparent: true, opacity: 0.6, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
  M.field = new THREE.MeshBasicMaterial({ map: fadeTex(), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
  M.fieldR = new THREE.MeshBasicMaterial({ map: fadeTex('255,90,60'), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
  M.glass = flat(0x0a1620, { metal: 0.9, rough: 0.1, em: CY, ei: 0.35 });
  return M;
}
function strip(parent, w, pos, rot = [0, 0, 0], m) { return box(w, 0.025, 0.012, m ?? M.glow, parent, pos, rot); }
// Angled armor plate panel on a frame.
function panel(g, x, w, h, z = 0, lean = 0.12) {
  const p = new THREE.Group(); g.add(p); p.position.set(x, 0, z); p.rotation.x = -lean;
  box(w, h, 0.09, M.plate, p, [0, h / 2 + 0.05, 0], [0, 0, 0], 1.2);
  box(w * 0.92, h * 0.3, 0.1, M.dark, p, [0, h * 0.22, 0.005], [0, 0, 0], 1.2);
  strip(p, w * 0.7, [0, h * 0.82, 0.05]);
  box(w, 0.05, 0.14, M.dark, p, [0, h + 0.05, 0]);
  return p;
}
export function wall(t) {
  mats(); const g = new THREE.Group();
  if (t === 1) {
    // deployable ballistic shields with kick-stands
    for (const x of [-0.6, 0, 0.6]) { panel(g, x, 0.56, 0.75, 0, 0.18); box(0.04, 0.04, 0.5, M.dark, g, [x, 0.1, 0.2], [0.5, 0, 0]); }
  } else if (t === 2) {
    // stacked armored blocks
    for (const [x, y, w] of [[-0.45, 0, 0.88], [0.45, 0, 0.88], [0, 0.42, 0.88], [-0.67, 0.42, 0.44], [0.67, 0.42, 0.44]]) {
      box(w - 0.03, 0.4, 0.55, M.plate, g, [x, y + 0.2, 0], [0, 0, 0], 1.3);
      box(w - 0.1, 0.12, 0.56, M.dark, g, [x, y + 0.2, 0]);
      strip(g, w * 0.4, [x, y + 0.2, 0.285]);
    }
  } else if (t === 3) {
    // tall angled bulwark with vents & sensor
    box(W, 0.35, 0.7, M.dark, g, [0, 0.175, 0], [0, 0, 0], 1.2);
    panel(g, -0.46, 0.88, 1.05, -0.05, 0.22); panel(g, 0.46, 0.88, 1.05, -0.05, 0.22);
    for (let i = 0; i < 4; i++) box(0.3, 0.03, 0.05, M.black, g, [-0.6 + i * 0.4, 0.25, 0.36]);
    const s = cyl(0.06, 0.06, 0.18, 8, M.black, g, [0.8, 1.25, -0.15]);
    box(0.06, 0.03, 0.02, M.glowR, g, [0.8, 1.3, -0.22]);
    const st = mesh(new THREE.PlaneGeometry(W, 0.08), M.stripe, g, [0, 0.32, 0.352]); st.material.map.repeat.set(12, 1);
  } else if (t === 4) {
    // armored base + emitter pylons + full energy shield
    box(W, 0.4, 0.75, M.dark, g, [0, 0.2, 0], [0, 0, 0], 1.2);
    strip(g, W * 0.8, [0, 0.3, 0.38]);
    const ph = 1.4, by = 0.4;
    for (const x of [-0.84, 0.84]) {
      box(0.18, ph, 0.26, M.plate2, g, [x, ph / 2, -0.05], [0, 0, 0], 1.3);
      box(0.2, 0.3, 0.28, M.dark, g, [x, ph - 0.25, -0.05]);
      box(0.04, ph * 0.6, 0.02, M.glow, g, [x + (x > 0 ? -0.1 : 0.1), ph * 0.55, -0.05]);
    }
    const fh = ph - by - 0.05;
    const f = mesh(new THREE.PlaneGeometry(W * 0.84, fh), M.hex, g, [0, by + fh / 2, -0.1]); f.castShadow = false;
    f.material = M.hex.clone(); f.material.map = M.hex.map.clone(); f.material.map.repeat.set(2.4, 2.4 * fh / (W * 0.84)); f.material.map.needsUpdate = true;
    const f2 = mesh(new THREE.PlaneGeometry(W * 0.84, fh), M.field, g, [0, by + fh / 2, -0.09], [0, 0, Math.PI]); f2.castShadow = false;
  } else {
    // 5: a different object, not "4 with more glow": a heavy sloped armor bulwark
    // (tan hull, olive armor tiles, firing slits, orange crash rail) with only a thin shield blade on top.
    const sh = new THREE.Shape();
    sh.moveTo(-0.45, 0); sh.lineTo(0.42, 0); sh.lineTo(0.36, 0.55); sh.lineTo(0.12, 1.0); sh.lineTo(-0.16, 1.0); sh.lineTo(-0.34, 0.6); sh.closePath();
    const eg = new THREE.ExtrudeGeometry(sh, { depth: W * 0.98, bevelEnabled: true, bevelSize: 0.03, bevelThickness: 0.03, bevelSegments: 2 });
    eg.translate(0, 0, -W * 0.49); eg.rotateY(-Math.PI / 2);   // profile across z, length along x; enemy side (-z) is the long slope
    mesh(triUV(eg, 0.9), M.plate2, g, [0, 0, 0]);
    // olive armor tiles on the enemy-facing slope, two rows, slightly staggered
    for (let row = 0; row < 2; row++) for (let i = 0; i < 4; i++) {
      const x = -0.66 + i * 0.44 + (row ? 0.22 : 0); if (x > 0.8) continue;
      box(0.4, 0.34, 0.06, M.plate, g, [x, 0.22 + row * 0.38, -0.4 + row * 0.14], [0.35 + row * 0.25, 0, 0]);
    }
    // hero-side face: dark lower band, firing slits, step
    box(W * 0.96, 0.22, 0.1, M.dark, g, [0, 0.13, 0.4]);
    for (let i = 0; i < 4; i++) box(0.4, 0.42, 0.05, M.plate, g, [-0.66 + i * 0.44, 0.78, 0.265], [-0.49, 0, 0]);   // olive armor tiles on the crest slope
    for (const x of [-0.45, 0.45]) { box(0.36, 0.08, 0.05, M.black, g, [x, 0.42, 0.405]); box(0.1, 0.02, 0.02, M.amber, g, [x + 0.25, 0.42, 0.425]); }
    box(W * 0.98, 0.07, 0.12, M.orange, g, [0, 1.02, -0.02]);   // crash rail on the crest
    // shield blade: emitter bar + short field above the crest
    box(W * 0.9, 0.06, 0.08, M.dark, g, [0, 1.08, -0.02]);
    box(W * 0.86, 0.015, 0.02, M.glow, g, [0, 1.115, -0.02]);
    const bh = 0.45;
    const f = mesh(new THREE.PlaneGeometry(W * 0.86, bh), M.hex.clone(), g, [0, 1.12 + bh / 2, -0.03]); f.castShadow = false;
    f.material.map = M.hex.map.clone(); f.material.map.repeat.set(2.4, 2.4 * bh / (W * 0.86)); f.material.map.needsUpdate = true;
    decal(textTex('S-07', { color: '#2a2e24', size: 46 }), 0.45, 0.15, g, [0.55, 0.13, 0.46]);
  }
  return g;
}
export function wire(t) {
  mats(); const g = new THREE.Group();
  const post = (x, z, h) => { box(0.1, h, 0.1, M.dark, g, [x, h / 2, z]); box(0.12, 0.1, 0.12, M.plate, g, [x, h, z]); box(0.03, 0.05, 0.11, M.glowR, g, [x, h * 0.75, z]); };
  if (t === 1) {
    for (const x of [-0.85, 0.85]) post(x, 0, 0.6);
    for (const y of [0.18, 0.36, 0.54]) box(1.6, 0.012, 0.012, M.glowR, g, [0, y, 0]);
  } else if (t === 2) {
    for (const x of [-0.85, 0, 0.85]) post(x, 0, 0.8);
    for (const y of [0.2, 0.42, 0.64]) for (const s of [-1, 1]) box(0.85, 0.01, 0.01, M.glow, g, [s * 0.425, y, 0], [0, 0, (Math.random() - 0.5) * 0.03]);
    // arcs
    for (let i = 0; i < 6; i++) { const a = mesh(new THREE.TorusGeometry(0.08, 0.004, 3, 8, Math.PI), M.glow, g, [-0.6 + i * 0.24, 0.42 + (i % 2) * 0.22, 0], [0, 0, i]); a.castShadow = false; }
    const f = mesh(new THREE.PlaneGeometry(W * 0.95, 0.8), M.field, g, [0, 0.4, 0], [0, 0, Math.PI]); f.castShadow = false;
  } else {
    for (const x of [-0.85, 0, 0.85]) for (const z of [-0.3, 0.3]) post(x, z, 1.0);
    for (const z of [-0.3, 0.3]) {
      const f = mesh(new THREE.PlaneGeometry(W * 0.95, 1.0), M.fieldR, g, [0, 0.5, z], [0, 0, Math.PI]); f.castShadow = false; f.material = M.fieldR.clone(); f.material.opacity = 0.6;
      const h = mesh(new THREE.PlaneGeometry(W * 0.95, 0.9), M.hex.clone(), g, [0, 0.5, z]); h.castShadow = false;
      h.material.color.set(0xff6a50); h.material.opacity = 0.4;
    }
    box(W * 0.95, 0.06, 0.66, M.dark, g, [0, 0.03, 0]);
    for (const z of [-0.2, 0, 0.2]) box(W * 0.9, 0.012, 0.03, M.glowR, g, [0, 0.065, z]);
  }
  return g;
}
export function turret(t) {
  mats(); const g = new THREE.Group();
  const head = new THREE.Group(); head.name = 'head';
  if (t === 1) {
    // compact sentry gun on tripod
    for (let i = 0; i < 3; i++) { const a = i * 2.1 + 0.5; cyl(0.02, 0.02, 0.6, 5, M.dark, g, [Math.sin(a) * 0.17, 0.26, Math.cos(a) * 0.17], [Math.cos(a) * 0.4, 0, -Math.sin(a) * 0.4]); }
    cyl(0.07, 0.07, 0.14, 8, M.dark, g, [0, 0.55, 0]);
    head.position.set(0, 0.62, 0); g.add(head);
    box(0.26, 0.2, 0.42, M.plate, head, [0, 0.1, 0], [0, 0, 0], 1.5);
    box(0.27, 0.06, 0.3, M.dark, head, [0, 0.04, 0.02]);
    cyl(0.03, 0.03, 0.55, 8, M.black, head, [0, 0.1, -0.45], [Math.PI / 2, 0, 0]);
    cyl(0.045, 0.045, 0.14, 8, M.black, head, [0, 0.1, -0.7], [Math.PI / 2, 0, 0]);
    box(0.1, 0.05, 0.02, M.glass, head, [0.08, 0.18, -0.22]);
    box(0.2, 0.18, 0.18, M.dark, g, [0, 0.15, 0.25]);  // ammo/battery pack
    strip(g, 0.1, [0, 0.2, 0.345]);
  } else if (t === 2) {
    // twin autocannon on armored hex base
    cyl(0.5, 0.56, 0.34, 6, M.dark, g, [0, 0.17, 0]);
    cyl(0.52, 0.52, 0.06, 6, M.dark, g, [0, 0.3, 0]);
    for (let i = 0; i < 6; i++) { const a = i * Math.PI / 3 + Math.PI / 6; box(0.18, 0.025, 0.01, M.amber, g, [Math.sin(a) * 0.5, 0.18, Math.cos(a) * 0.5], [0, a, 0]); }
    head.position.set(0, 0.34, 0); g.add(head);
    cyl(0.26, 0.3, 0.12, 10, M.dark, head, [0, 0.06, 0]);
    box(0.44, 0.3, 0.5, M.plate2, head, [0, 0.27, 0.04], [0, 0, 0], 1.5);
    box(0.46, 0.1, 0.3, M.dark, head, [0, 0.2, 0.12]);
    for (const sx of [-0.27, 0.27]) {
      box(0.12, 0.16, 0.34, M.dark, head, [sx, 0.26, -0.1]);
      cyl(0.035, 0.035, 0.7, 8, M.black, head, [sx, 0.26, -0.55], [Math.PI / 2, 0, 0]);
      cyl(0.05, 0.05, 0.12, 8, M.black, head, [sx, 0.26, -0.88], [Math.PI / 2, 0, 0]);
    }
    box(0.18, 0.08, 0.02, M.glass, head, [0, 0.36, -0.22]);
    strip(head, 0.3, [0, 0.43, -0.05], [-Math.PI / 2, 0, 0]);
  } else {
    // railgun battery: heavy base, coil rails, glowing capacitor
    cyl(0.6, 0.68, 0.4, 8, M.dark, g, [0, 0.2, 0]);
    cyl(0.62, 0.62, 0.08, 8, M.dark, g, [0, 0.42, 0]);
    for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4 + Math.PI / 8; box(0.2, 0.03, 0.01, M.amber, g, [Math.sin(a) * 0.62, 0.22, Math.cos(a) * 0.62], [0, a, 0]); box(0.12, 0.34, 0.1, M.dark, g, [Math.sin(a + Math.PI / 8) * 0.64, 0.17, Math.cos(a + Math.PI / 8) * 0.64], [0, a + Math.PI / 8, 0]); }
        head.position.set(0, 0.46, 0); g.add(head);
    cyl(0.34, 0.38, 0.12, 12, M.dark, head, [0, 0.06, 0]);
    // armored wedge body (side profile extruded across x)
    const sh = new THREE.Shape();
    sh.moveTo(0.42, 0); sh.lineTo(-0.3, 0); sh.lineTo(-0.42, 0.16); sh.lineTo(-0.2, 0.46); sh.lineTo(0.3, 0.5); sh.lineTo(0.46, 0.3); sh.closePath();
    const eg = new THREE.ExtrudeGeometry(sh, { depth: 0.56, bevelEnabled: true, bevelSize: 0.025, bevelThickness: 0.025, bevelSegments: 2 });
    eg.translate(0, 0, -0.28); eg.rotateY(Math.PI / 2);
    mesh(triUV(eg, 1), M.plate2, head, [0, 0.12, 0]);
    // dark side armor + vents
    for (const sx of [-1, 1]) {
      box(0.04, 0.26, 0.6, M.plate, head, [sx * 0.31, 0.32, 0.04]);
      for (let i = 0; i < 4; i++) box(0.02, 0.025, 0.36, M.black, head, [sx * 0.335, 0.24 + i * 0.05, 0.08]);
      box(0.012, 0.03, 0.4, M.glow, head, [sx * 0.335, 0.44, 0.04]);
    }
    // sensor visor
    box(0.3, 0.07, 0.04, M.glass, head, [0, 0.52, -0.32], [0.5, 0, 0]);
    // twin rails with ribs and coil rings
    const rl = 1.3;
    for (const sx of [-0.1, 0.1]) box(0.07, 0.16, rl, M.dark, head, [sx, 0.34, -0.25 - rl / 2]);
    box(0.03, 0.03, rl * 0.95, M.glow, head, [0, 0.34, -0.25 - rl / 2]);
    for (let i = 0; i < 6; i++) {
      const z = -0.45 - i * 0.19;
      box(0.34, 0.06, 0.05, M.steel, head, [0, 0.44, z]);
      box(0.34, 0.06, 0.05, M.steel, head, [0, 0.24, z]);
      if (i % 2 === 0) mesh(new THREE.TorusGeometry(0.14, 0.012, 4, 14), M.glow, head, [0, 0.34, z - 0.09]);
    }
    box(0.36, 0.3, 0.08, M.orange, head, [0, 0.34, -0.25 - rl]);
    // rear capacitor pack
    box(0.4, 0.22, 0.22, M.dark, head, [0, 0.3, 0.46]);
    for (let i = 0; i < 3; i++) cyl(0.05, 0.05, 0.24, 8, M.black, head, [-0.12 + i * 0.12, 0.44, 0.46], [0, 0, Math.PI / 2 * 0]);
    for (let i = 0; i < 3; i++) cyl(0.052, 0.052, 0.03, 8, M.glow, head, [-0.12 + i * 0.12, 0.5, 0.46]);
  }
  return g;
}
export function mine(t) {
  mats(); const g = new THREE.Group();
  if (t === 1) {
    cyl(0.15, 0.17, 0.06, 12, M.dark, g, [0, 0.03, 0]);
    cyl(0.1, 0.12, 0.04, 12, M.plate, g, [0, 0.07, 0]);
    const r = mesh(new THREE.TorusGeometry(0.135, 0.008, 3, 20), M.glowR, g, [0, 0.062, 0], [Math.PI / 2, 0, 0]); r.castShadow = false;
  } else {
    cyl(0.2, 0.23, 0.07, 6, M.dark, g, [0, 0.035, 0]);
    const d = mesh(new THREE.SphereGeometry(0.13, 12, 6, 0, Math.PI * 2, 0, Math.PI / 2), M.glass, g, [0, 0.07, 0]);
    const r = mesh(new THREE.TorusGeometry(0.2, 0.008, 3, 24), M.glowR, g, [0, 0.072, 0], [Math.PI / 2, 0, 0]); r.castShadow = false;
    for (let i = 0; i < 3; i++) { const a = i * 2.1; box(0.06, 0.04, 0.03, M.plate, g, [Math.sin(a) * 0.2, 0.05, Math.cos(a) * 0.2], [0, a, 0]); }
  }
  return g;
}
