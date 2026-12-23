"""Ground, floor and wall textures for ruins, from Poly Haven 1k files.

python3 textures.py SRC_DIR DST_DIR   (needs Pillow)

Colours are greyed and brought to a like brightness, so the tints in
RuinMap/RuinView decide how a floor looks and nothing turns orange in the sun.
"""
import sys
from PIL import Image, ImageEnhance, ImageStat
SRC, DST = sys.argv[1:3]
# name: [colour kept, mean brightness]
T = {
    "forest_ground_04": [0.45, 118], "aerial_asphalt_01": [0.25, 112], "aerial_grass_rock": [0.5, 112],
    "concrete_debris": [0.7, 150], "gravel_stones": [0.5, 110],
    "floor_tiles_06": [0.6, 150], "floor_tiles_09": [0.5, 150], "wood_planks_dirt": [0.6, 125], "laminate_floor": [0.5, 135],
    "dirty_tiles": [0.5, 95], "dirty_concrete": [0.8, 150], "cracked_concrete": [0.6, 135], "concrete_pavers_02": [0.6, 130],
    "damaged_concrete_floor": [0.6, 80], "broken_brick_wall": [0.62, 105], "broken_wall": [0.6, 145],
}
for n, (sat, lum) in T.items():
    im = Image.open(f"{SRC}/{n}.jpg").convert("RGB").resize((512, 512), Image.LANCZOS)
    im = ImageEnhance.Color(im).enhance(sat)
    im = ImageEnhance.Brightness(im).enhance(lum / ImageStat.Stat(im.convert("L")).mean[0])
    if n == "floor_tiles_06":
        im = ImageEnhance.Contrast(im).enhance(0.6)
    im.save(f"{DST}/{n}.jpg", quality=85)
