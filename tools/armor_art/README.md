# Armor piece pictures (all six parts, 9 grades)
256x256 transparent PNGs in assets/ui/gear/{helmet,vest,shoulder,hands,knee,boots}_g0..8.png, cut out of
free CC0 models with clipping planes (parts.json holds the model, cut box and turn per part and grade;
parts.json key "glove" renders the hands_g* files).
Render: serve a folder with `npm i three@0.170.0` and a `gear/` folder holding parts.html, parts.json, s6.js
and the models in `gear/m/`, then from gear/: `node s6.js '[["m=helmet&g=0","out.png"]]'` (768x768, the game
files are that picture shrunk to 256x256 and reduced to 256 colours to keep the download small).
Each grade is a different object, not a recolour (이드 2026-12-22: design and shape first, material second):
- F 0 scrap worker: construction-worker (helmet, vest, boots), leather-armor-warrior pauldron, garden gloves, female-mechanic knee
- E 1 rescue: firefighter (helmet, shoulder, hands, knee), police-officer (vest, boots)
- D 2 army: soldier
- C 3 hazard suit: Poly Haven old gas mask (helmet), sf_c = Sci-fi soldier in hazard yellow and olive (vest, shoulder, hands, knee, boots)
- B 4 special forces: female-soldier (helmet, vest, knee, boots), cyberpunk-character shoulder, cyborg robot hand
- A 5 steel plate: pknight (vest, shoulder, hands, knee, boots) in two-tone steel; astronaut-in-spacesuit gold-visor helmet
- S 6 exo-suit: sf_s = Sci-fi soldier in white and grey
- SS 7 gilded plate: pknight (all six) in its own silver and gold
- SSS 8 prototype: sf_sss = Sci-fi soldier in gold and gunmetal, octa_sss = Octaminator pauldrons
Licenses: grab3d.com models are CC0 (https://grab3d.com/models/characters/<name>/, gauntlet at
https://grab3d.com/models/weapons/gauntlet/; AI-assisted bases). Poly Haven garden_gloves_01 and old_gas_mask are CC0
(https://polyhaven.com/a/garden_gloves_01, https://polyhaven.com/a/old_gas_mask).
Model files are in the project's shared folder idle-hunter/ui-mockups/armor-sets/src/m.
pknight.glb: "Knight (rigged mid poly)" by crownjoshua, CC0, https://opengameart.org/content/knight-rigged-mid-poly
(Knight_0.blend). Its armour objects were joined and exported by tools/armor_pieces/pknight_export.py (Blender
5.3 as the pip `bpy` module): flat colours on a 4x8 palette, UV column = colour, UV row = source part, so the
icon (parts.json "rows") and tools/armor_pieces/extract.gd can take whole parts instead of cut boxes.

sf_*.glb: "Sci-fi soldier" (OpenGameArt, CC0, https://opengameart.org/content/sci-fi-soldier), exported by
tools/armor_pieces/sf_export.py with textures repainted by tools/armor_pieces/repaint.py (Military and Federal skins
as masks). octa_*.glb: "Octaminator (Engine-Ready)" by its OGA author, CC0,
https://opengameart.org/content/octaminator-engine-ready, exported by tools/armor_pieces/octa_export.py. These are
cut with their own UVs (extract.gd FLAT): no thinning or bake, so no torn edges. Copies in the shared folder
ui-mockups/armor-sets/src/m.
