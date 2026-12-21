# 진지 models (C 성장형, 2026-12-21)

Procedural three.js (0.170) source of `assets/models/defense/*.glb`.
- `a.js` military tiers (sandbags, HESCO, T-wall, MG nest, HMG, RWS, claymore, AT mine)
- `b.js` SF tiers (shield wall, armored bulwark, twin autocannon, railgun, wires, mines)
- `export.html` + `export.js` write the GLBs (256 px JPEG textures, meshes merged per material)
  and print `meta.json` (wall tops, turret head pivot and muzzle) used by
  `battle_view_3d.gd` (WALL_TOP, TURRET_HEAD, TURRET_TIP).
- `show.html` renders the showcase / aim-check images (`?st=1..5&fx=1`, `&chk=0|1`).

Run: put three in `node_modules`, Poly Haven CC0 1k textures in `../t/` (list in lib.js
preloadAll; sandbag/concgrey/groundA are desaturated copies), serve the folder's parent
with `python3 -m http.server 8123`, then `node export.js`.
