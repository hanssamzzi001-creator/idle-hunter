// grade skin for textured CC0 models: keeps original normal/rough detail, recolors metal vs furniture by metalness map
import * as THREE from 'three';
function filMask(){const c=document.createElement('canvas');c.width=c.height=512;const g=c.getContext('2d');g.fillStyle='#000';g.fillRect(0,0,512,512);
 g.strokeStyle='#fff';g.lineCap='round';let s=11;const R=()=>{s=(s*16807)%2147483647;return s/2147483647};
 for(let i=0;i<46;i++){let x=R()*512,y=R()*512,a=R()*6.28,r=10+R()*26;g.lineWidth=1.6+R()*1.4;g.beginPath();
  for(let t=0;t<26;t++){a+=.32;r*=.93;g.lineTo(x+Math.cos(a)*r,y+Math.sin(a)*r);}g.stroke();
  g.beginPath();g.moveTo(x,y);let b=R()*6.28;for(let t=0;t<12;t++){b+=(R()-.5)*.6;x+=Math.cos(b)*9;y+=Math.sin(b)*9;g.lineTo(x,y);}g.stroke();}
 const t=new THREE.CanvasTexture(c);t.wrapS=t.wrapT=THREE.RepeatWrapping;return t;}
let FIL=null;
// metal:[col,rough,metal] furn:[col,rough,metal]
export const SKINS=[
 {mix:.85,metal:['#3a3532',.8,.55],furn:['#4a3a2c',.9,0],rust:1},          // F rusty
 {mix:0},                                                                     // E original worn
 {mix:1,metal:['#2c2d30',.6,.75],furn:['#202124',.8,0]},                      // D matte black
 {mix:1,metal:['#4c5057',.42,.9],furn:['#5a5e64',.7,0]},                      // C wolf grey
 {mix:1,metal:['#2b2d2b',.5,.85],furn:['#4b5236',.75,0]},                     // B OD
 {mix:1,metal:['#7d6b51',.5,.45],furn:['#a48d68',.7,0]},                      // A FDE cerakote
 {mix:1,metal:['#5a5c63',.16,1],furn:['#141417',.3,.2],pat:['#ff4b55',.9,0,3],rim:['#ff4b55',1.2]}, // S chrome + red lines
 {mix:1,metal:['#141518',.28,.9],furn:['#3a4048',.22,1],pat:['#6fd0ff',.2,.6,1.4],rim:['#8fd8ff',.9]}, // SS black titanium + cyan engraving
 {mix:1,metal:['#e6e4df',.3,.15],furn:['#b9bec6',.16,1],pat:['#ffffff',.2,.3,1.8],rim:['#ffffff',1.5]}, // SSS pearl white + platinum, white glow
];
export function skin(root,gr,{patRep=3}={}){
 const S=SKINS[gr];if(!FIL)FIL=filMask();
 root.traverse(o=>{if(!o.isMesh)return;const mats=Array.isArray(o.material)?o.material:[o.material];
  const nm=mats.map(m0=>{const m=m0.clone();if(!S.mix&&!S.rim)return m;
   const u={uMix:{value:S.mix},uMetal:{value:new THREE.Color(S.metal[0])},uMR:{value:S.metal[1]},uMM:{value:S.metal[2]},uFurn:{value:new THREE.Color(S.furn[0])},uFR:{value:S.furn[1]},uFM:{value:S.furn[2]},
    uPat:{value:S.pat?1:0},uPC:{value:new THREE.Color(S.pat?S.pat[0]:'#000')},uPR:{value:S.pat?S.pat[1]:0},uPM:{value:S.pat?S.pat[2]:0},uPE:{value:S.pat?S.pat[3]:0},uFil:{value:FIL},uRep:{value:patRep},
    uRim:{value:new THREE.Color(S.rim?S.rim[0]:'#000').multiplyScalar(S.rim?S.rim[1]:0)},uRust:{value:S.rust||0}};
   m.onBeforeCompile=sh=>{Object.assign(sh.uniforms,u);
    sh.vertexShader=sh.vertexShader.replace('#include <common>','#include <common>\nvarying vec2 vGU;').replace('#include <uv_vertex>','#include <uv_vertex>\nvGU=uv;');
    sh.fragmentShader=sh.fragmentShader.replace('#include <common>',`#include <common>
uniform float uMix,uMR,uMM,uFR,uFM,uPat,uPR,uPM,uPE,uRep,uRust;uniform vec3 uMetal,uFurn,uPC,uRim;uniform sampler2D uFil;varying vec2 vGU;float gPat=0.;
float hsh(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hsh(i),hsh(i+vec2(1,0)),f.x),mix(hsh(i+vec2(0,1)),hsh(i+vec2(1,1)),f.x),f.y);}`)
    .replace('#include <metalnessmap_fragment>',`#include <metalnessmap_fragment>
{float mm=smoothstep(.35,.65,metalnessFactor);float lum=dot(diffuseColor.rgb,vec3(.299,.587,.114));float det=clamp(pow(lum/.22,.7),.45,1.5);
 vec3 c=mix(uFurn,uMetal,mm)*det;float r=mix(uFR,uMR,mm)*(.75+.5*roughnessFactor);float mt=mix(uFM,uMM,mm);
 if(uRust>0.){float n=vn(vGU*60.)*.5+vn(vGU*190.)*.3+vn(vGU*600.)*.2;float rs=smoothstep(.5,.66,n)*mm;c=mix(c,vec3(.30,.12,.045)*(.5+.9*vn(vGU*900.)),rs);r=mix(r,.95,rs);mt=mix(mt,0.,rs);}
 diffuseColor.rgb=mix(diffuseColor.rgb,c,uMix);roughnessFactor=mix(roughnessFactor,clamp(r,.05,1.),uMix);metalnessFactor=mix(metalnessFactor,mt,uMix);
 if(uPat>0.){gPat=smoothstep(.35,.8,texture2D(uFil,vGU*uRep).r)*mm;diffuseColor.rgb=mix(diffuseColor.rgb,uPC,gPat);roughnessFactor=mix(roughnessFactor,uPR,gPat);metalnessFactor=mix(metalnessFactor,uPM,gPat);}}`)
    .replace('#include <emissivemap_fragment>',`#include <emissivemap_fragment>
 totalEmissiveRadiance+=uPC*gPat*uPE;totalEmissiveRadiance+=uRim*pow(1.-abs(dot(normal,normalize(vViewPosition))),5.);`);};
   m.customProgramCacheKey=()=>'gskin'+gr;return m;});
  o.material=Array.isArray(o.material)?nm:nm[0];});
 return root;}

// untextured models: grime map + metal/furniture split + box UVs
function grime(){const c=document.createElement('canvas');c.width=c.height=512;const g=c.getContext('2d');g.fillStyle='#3a3a3a';g.fillRect(0,0,512,512);
 let s=5;const R=()=>{s=(s*16807)%2147483647;return s/2147483647};
 for(let i=0;i<14000;i++){g.fillStyle=`rgba(${R()>.5?255:0},${R()>.5?255:0},${R()>.5?255:0},0)`;g.fillStyle=R()>.5?'rgba(255,255,255,.05)':'rgba(0,0,0,.08)';const z=1+R()*3;g.fillRect(R()*512,R()*512,z,z);}
 for(let i=0;i<60;i++){const x=R()*512,y=R()*512,r=10+R()*50;const gr=g.createRadialGradient(x,y,0,x,y,r);gr.addColorStop(0,'rgba(0,0,0,.18)');gr.addColorStop(1,'rgba(0,0,0,0)');g.fillStyle=gr;g.fillRect(x-r,y-r,2*r,2*r);}
 g.strokeStyle='rgba(255,255,255,.22)';for(let i=0;i<140;i++){g.lineWidth=.5+R();g.beginPath();const x=R()*512,y=R()*512,a=R()*6.28,l=5+R()*40;g.moveTo(x,y);g.lineTo(x+Math.cos(a)*l,y+Math.sin(a)*l);g.stroke();}
 const t=new THREE.CanvasTexture(c);t.colorSpace=THREE.SRGBColorSpace;t.wrapS=t.wrapT=THREE.RepeatWrapping;return t;}
export function prepPlain(root,furnRe){const G=grime();root.updateMatrixWorld(true);const B=new THREE.Box3().setFromObject(root);const sz=B.getSize(new THREE.Vector3());const L=Math.max(sz.x,sz.y,sz.z)/2.5;
 root.traverse(o=>{if(!o.isMesh)return;const g=o.geometry=o.geometry.index?o.geometry.toNonIndexed():o.geometry.clone();g.computeVertexNormals();
  const p=g.attributes.position,n=g.attributes.normal,uv=new Float32Array(p.count*2),v=new THREE.Vector3(),nn=new THREE.Vector3();
  for(let i=0;i<p.count;i++){v.fromBufferAttribute(p,i).applyMatrix4(o.matrixWorld);nn.fromBufferAttribute(n,i).transformDirection(o.matrixWorld);const a=[Math.abs(nn.x),Math.abs(nn.y),Math.abs(nn.z)];
   let u,w;if(a[0]>=a[1]&&a[0]>=a[2]){u=v.z;w=v.y}else if(a[1]>=a[2]){u=v.x;w=v.z}else{u=v.x;w=v.y}uv[i*2]=u/L;uv[i*2+1]=w/L;}
  g.setAttribute('uv',new THREE.BufferAttribute(uv,2));const f=furnRe&&furnRe.test(o.name);
  o.material=new THREE.MeshStandardMaterial({map:G,color:f?'#b07a4c':'#ffffff',metalness:f?0:1,roughness:f?.7:.45});});}
