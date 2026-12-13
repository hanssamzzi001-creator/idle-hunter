// procedural attachments in model space (cm-ish units after normalization: gun length=60, muzzle +X)
import * as THREE from 'three';
const M=(c,r=.45,m=.8)=>new THREE.MeshStandardMaterial({color:c,roughness:r,metalness:m});
const cyl=(r1,r2,l,mat,seg=28)=>{const g=new THREE.CylinderGeometry(r1,r2,l,seg);g.rotateZ(Math.PI/2);return new THREE.Mesh(g,mat);};
export function suppressor(mat){const g=new THREE.Group();const b=cyl(1.35,1.35,13,mat);b.position.x=6.5;g.add(b);for(const x of [0.3,12.7]){const r=cyl(1.45,1.45,.6,mat);r.position.x=x;g.add(r);}return g;}
export function redDot(mat,lens){const g=new THREE.Group();const b=new THREE.Mesh(new THREE.BoxGeometry(4.2,1.2,2.2),mat);b.position.y=.6;g.add(b);const h=cyl(1.25,1.25,3.4,mat);h.position.y=2.3;g.add(h);const l=cyl(1.0,1.0,.2,lens);l.position.set(1.75,2.3,0);g.add(l);return g;}
export function scope(mat,lens){const g=new THREE.Group();const t=cyl(1.1,1.1,14,mat);t.position.y=3.2;g.add(t);for(const s of [-1,1]){const bell=cyl(s>0?1.7:1.5,1.1,4,mat);bell.position.set(s*8.5,3.2,0);bell.rotation.z=s>0?Math.PI/2:-Math.PI/2;bell.rotation.z=0;g.add(bell);const ln=cyl(s>0?1.55:1.35,s>0?1.55:1.35,.15,lens);ln.position.set(s*10.55,3.2,0);g.add(ln);}
 const tur=new THREE.Mesh(new THREE.CylinderGeometry(.7,.7,1.8,16),mat);tur.position.set(0,4.8,0);g.add(tur);const tur2=tur.clone();tur2.rotation.x=Math.PI/2;tur2.position.set(0,3.2,1.6);g.add(tur2);
 for(const x of [-3.5,3.5]){const r=new THREE.Mesh(new THREE.BoxGeometry(1.4,2.2,2.4),mat);r.position.set(x,1.1,0);g.add(r);}return g;}
export function laser(mat,glow){const g=new THREE.Group();const b=new THREE.Mesh(new THREE.BoxGeometry(4.5,1.8,1.6),mat);g.add(b);const l=cyl(.35,.35,.2,glow);l.position.set(2.3,.3,0);g.add(l);return g;}
export function grip(mat){const g=new THREE.Group();const v=new THREE.Mesh(new THREE.CylinderGeometry(.9,1.0,6,16),mat);v.position.y=-3;g.add(v);return g;}
export function drumMag(mat){const g=new THREE.Group();const d=new THREE.Mesh(new THREE.CylinderGeometry(4.2,4.2,3,32),mat);d.rotation.x=Math.PI/2;d.position.y=-5;g.add(d);return g;}
export const mats=(gr)=>{return{body:gr===7?M('#3a4048',.22,1):gr===8?M('#b9bec6',.16,1):gr===6?M('#4a4c52',.2,1):M('#1c1d20',.55,.6),lens:new THREE.MeshPhysicalMaterial({color:gr===6?'#ff3040':gr>=7?'#80d8ff':'#203048',roughness:.05,metalness:.3,clearcoat:1,emissive:gr===6?'#ff2030':gr>=7?'#60c8ff':'#000',emissiveIntensity:gr>=6?.6:0}),glow:new THREE.MeshStandardMaterial({color:'#000',emissive:gr>=8?'#e8f6ff':gr===7?'#6fd0ff':'#ff2a2a',emissiveIntensity:4})};};
