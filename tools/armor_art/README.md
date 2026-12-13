# Armor piece pictures (어깨 보호대 / 전술 장갑 / 무릎 보호대)
384x384 transparent PNGs in assets/ui/gear/{shoulder,hands,knee}_g0..8.png, cut out of free CC0 models
with clipping planes and the same grade tints as the helmet/vest/boots art (no gold).
Render: serve a folder with `npm i three@0.170.0` one level up and the models in `m/`, then
`node s6.js '[["m=shoulder&g=0","out.png"]]'` (parts.json holds the model and cut box per grade).
Shapes per grade band:
- shoulder: F leather-armor-warrior pauldron, E firefighter, D·C soldier, B·A cyberpunk-character, S·SS space-marine, SSS sci-fi-soldier
- knee: F female-mechanic, E firefighter, D·C soldier, B·A female-soldier, S·SS space-marine, SSS sci-fi-soldier
- hands: F Poly Haven garden_gloves_01, E firefighter, D·C soldier, B·A space-marine glove (retinted), S·SS space-marine, SSS sci-fi-soldier
Licenses: grab3d.com character models are CC0 (https://grab3d.com/models/characters/<name>/; AI-assisted bases);
Poly Haven garden_gloves_01 is CC0 (https://polyhaven.com/a/garden_gloves_01).
Model files are in the project's shared folder idle-hunter/ui-mockups/armor-sets/src/m.
