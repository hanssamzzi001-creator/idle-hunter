"""Ground, floor and wall textures for ruins, from Poly Haven 1k files.

python3 textures.py SRC_DIR DST_DIR   (needs Pillow and numpy)

SRC_DIR holds NAME.d.jpg (diffuse), NAME.ao.jpg and NAME.n.jpg (nor_gl).
Colours are greyed and brought to a like brightness, so the tints in
RuinMap/RuinView decide how a floor looks and nothing turns orange in the sun.
The grain of the normal and occlusion maps is painted into the colour, so
stones and joints stand out on a phone without a second texture to read.
"""
import sys
import numpy as np
from PIL import Image, ImageEnhance, ImageStat
SRC, DST = sys.argv[1:3]
# name: [colour kept, mean brightness, relief]
T = {
    "forest_ground_04": [0.45, 118, 0.9], "aerial_asphalt_01": [0.25, 112, 0.6], "aerial_grass_rock": [0.5, 112, 0.5],
    "concrete_debris": [0.8, 146, 0.65], "gravel_stones": [0.5, 110, 0.8],
    "floor_tiles_06": [0.6, 150, 1.0], "floor_tiles_09": [0.5, 150, 0.8], "wood_planks_dirt": [0.6, 125, 1.0], "laminate_floor": [0.5, 135, 1.0],
    "dirty_tiles": [0.5, 95, 1.0], "dirty_concrete": [0.8, 150, 0.8], "cracked_concrete": [0.6, 135, 1.0], "concrete_pavers_02": [0.6, 130, 1.0],
    "damaged_concrete_floor": [0.6, 80, 1.0], "rubble": [0.75, 150, 1.0], "broken_wall": [0.6, 145, 1.0],
    "red_brick_plaster_patch_02": [0.62, 118, 0.9], "rebar_reinforced_concrete": [0.12, 165, 1.0],
}


def load(n, k, mode):
    return np.asarray(Image.open(f"{SRC}/{n}.{k}.jpg").convert(mode).resize((512, 512), Image.LANCZOS)).astype(np.float32) / 255.0


for n, (sat, lum, relief) in T.items():
    im = Image.open(f"{SRC}/{n}.d.jpg").convert("RGB").resize((512, 512), Image.LANCZOS)
    im = ImageEnhance.Color(im).enhance(sat)
    nor = load(n, "n", "RGB") * 2.0 - 1.0
    # Light from the upper left, only the part that differs from flat ground.
    lit = 1.0 + (nor[..., 0] * -0.6 + nor[..., 1] * 0.6) * relief
    ao = load(n, "ao", "L")
    lit *= 1.0 - (1.0 - ao / max(float(np.percentile(ao, 95)), 0.01)).clip(0, 1) * relief
    a = np.asarray(im).astype(np.float32) * lit.clip(0.25, 1.7)[..., None]
    a *= lum / a.mean()
    im = Image.fromarray(a.clip(0, 255).astype(np.uint8))
    if n == "floor_tiles_06":
        im = ImageEnhance.Contrast(im).enhance(0.6)
    im.save(f"{DST}/{n}.jpg", quality=86)
