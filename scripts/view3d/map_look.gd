class_name MapLook
extends RefCounted
## Colours of a floor (이드 2026-12-22: 같은 맵이 반복돼 보이지 않게). Each card
## (MapDeck) names a look: a wall colour, a floor colour per material and an
## accent for its furniture, chosen together so a hotel, a car park and a
## clinic read apart at a glance. Colours stay a little dusty: these are
## abandoned buildings, and zombies and pick-ups must stand out on them.

## wall top, wall side, door frame, accent; then floors by material.
const LOOKS := {
	"": {"wall": "b9ae9c", "rim": "3e3832", "jamb": "e2d9c8", "accent": ""},
	"home_oak": {"wall": "c6b594", "rim": "43392c", "jamb": "eadfc6", "accent": "7a5a3a", "wood": "b08452", "tile": "c4bca8", "check": "a8b4a8"},
	"home_grey": {"wall": "a9aeb2", "rim": "33373b", "jamb": "e2e4e4", "accent": "56657a", "wood": "9a8a78", "tile": "b4b8b8", "check": "92a4ac"},
	"dorm_cream": {"wall": "d2c08c", "rim": "4a4028", "jamb": "f0e4bc", "accent": "8a7038", "lino": "b8aa78", "tile": "c2b898", "wood": "a8804e"},
	"brick": {"wall": "9c5a42", "rim": "38211a", "jamb": "d8c0a4", "accent": "4e6a5c", "lino": "9c9478", "terrazzo": "a49888", "wood": "9a744c", "tile": "b4a898", "check": "8c9c94", "carpet": "8a5c4c"},
	"office_blue": {"wall": "8fa4b8", "rim": "28323e", "jamb": "dfe8ee", "accent": "35557a", "carpet": "5a7490", "marble": "c4cacc", "wood": "a08868", "tile": "aeb8be", "check": "a2b2ba"},
	"office_oak": {"wall": "b8a68a", "rim": "3a3024", "jamb": "eee2cc", "accent": "3f5a4c", "carpet": "76806a", "marble": "d0c6b2", "wood": "aa7a48", "tile": "bcb29c", "check": "aeb0a0"},
	"civic_blue": {"wall": "6f8098", "rim": "1f2733", "jamb": "d6dde6", "accent": "2c4a78", "terrazzo": "a2a8ae", "tile": "98a6b2", "concrete": "8c9094", "wood": "94785a", "check": "9aaab4"},
	"civic_grey": {"wall": "8d8f88", "rim": "2a2b28", "jamb": "d4d4cc", "accent": "5a5f52", "terrazzo": "a6a498", "tile": "9ca098", "concrete": "8a8880", "wood": "8c7656", "check": "9ca49c"},
	"clinic_mint": {"wall": "9cc4b4", "rim": "2a3e38", "jamb": "eaf6f0", "accent": "3f8a78", "tile": "b4ccc2", "wood": "b09c7c", "check": "9cbcb4", "clean": "c0dcd6", "concrete": "a0a8a4"},
	"clinic_white": {"wall": "d4d6d4", "rim": "3a4146", "jamb": "f6f8f8", "accent": "4a7aa0", "tile": "c2cacc", "wood": "b4a48c", "check": "a8bcc6", "clean": "d2e2e8", "concrete": "a8aaaa", "carpet": "8898a8", "metal": "9aa6ae"},
	"school_green": {"wall": "8fa67a", "rim": "2c3824", "jamb": "eceed8", "accent": "4a7040", "wood": "b8904e", "tile": "b8bca4", "concrete": "98988a"},
	"school_cream": {"wall": "d8c49a", "rim": "4a3e28", "jamb": "f4e8c8", "accent": "a0582e", "wood": "a87444", "tile": "c4b89c", "concrete": "a09888"},
	"hotel_red": {"wall": "c8a878", "rim": "3c2418", "jamb": "f0dcb0", "accent": "7a2a26", "carpet": "7c4e46", "marble": "d2c6b0", "wood": "8c5c38", "check": "b0a898", "concrete": "9a9084"},
	"hotel_blue": {"wall": "b4a68c", "rim": "20283a", "jamb": "efe4c8", "accent": "26406a", "carpet": "3c5478", "marble": "ccc8bc", "wood": "8a6a4c", "check": "a4aeb4", "concrete": "8e9096"},
	"museum_dark": {"wall": "4e4c54", "rim": "17161a", "jamb": "b8a478", "accent": "8a6c34", "marble": "a8a49c", "wood": "74573a", "carpet": "5c464a", "tile": "8c8a88"},
	"museum_sand": {"wall": "d6c6a4", "rim": "4a3f2c", "jamb": "f4e8cc", "accent": "7a5a30", "marble": "dccfb4", "wood": "a47c4c", "carpet": "7c6a50", "tile": "c4b89c"},
	"cinema_red": {"wall": "5c2c30", "rim": "1c0e10", "jamb": "d8a860", "accent": "a02c30", "carpet": "5e4648", "marble": "b0a098", "tile": "9c9088", "check": "94908c", "concrete": "7c7674"},
	"cinema_navy": {"wall": "34405e", "rim": "0f1422", "jamb": "a8b8d8", "accent": "2f5cae", "carpet": "3c4a70", "marble": "a4a8b0", "tile": "8c949e", "check": "8c98a2", "concrete": "72767c"},
	"sauna_clay": {"wall": "b87c50", "rim": "40281a", "jamb": "f0d4a8", "accent": "a4582c", "wood": "c09458", "bath": "9cb8b4", "clay": "b06a3c", "terrazzo": "b4a690", "tile": "bcae98", "concrete": "988c80"},
	"sauna_blue": {"wall": "7aa6b0", "rim": "20343a", "jamb": "e4f2f2", "accent": "2f7a8c", "wood": "b49870", "bath": "88b8c4", "clay": "a87650", "terrazzo": "a4b0b0", "tile": "acbcbe", "concrete": "88908f"},
	"shop_warm": {"wall": "d08c44", "rim": "40270f", "jamb": "f6e2bc", "accent": "b0402a", "terrazzo": "b8a88c", "tile": "c4bca4", "wood": "a8784a", "check": "a4b0a8", "carpet": "8a6a58", "concrete": "9c9284", "metal": "98a0a4"},
	"metro_green": {"wall": "4f8a6c", "rim": "16281f", "jamb": "dce8dc", "accent": "2c8a58", "terrazzo": "a0a8a0", "tile": "98a8a0", "metal": "9aa2a6", "check": "94a6a2", "concrete": "787c78"},
	"metro_orange": {"wall": "c07038", "rim": "32190a", "jamb": "efdcc4", "accent": "c8661e", "terrazzo": "a8a094", "tile": "aca498", "metal": "9c9c9c", "check": "9ca4a0", "wood": "9a7048", "carpet": "7e5648", "concrete": "7e7a74"},
	"park_green": {"wall": "7c8c80", "rim": "1e2822", "jamb": "e0d040", "accent": "3c7a54", "epoxy": "74887c", "concrete": "84867e", "tile": "9aa49c"},
	"park_yellow": {"wall": "8a8a84", "rim": "24241f", "jamb": "f0b828", "accent": "a88420", "epoxy": "86898c", "concrete": "7c7c78", "tile": "a0a09a"},
	"works_green": {"wall": "5f7a62", "rim": "1a241c", "jamb": "e6c83c", "accent": "38684a", "concrete": "8c9086", "metal": "7c8c84", "tile": "9ca49a", "wood": "8e7450", "check": "94a098", "epoxy": "6c8a74"},
	"works_rust": {"wall": "8e5e42", "rim": "2a1a12", "jamb": "e8b84a", "accent": "9c4c22", "concrete": "988c80", "metal": "8e8880", "tile": "a89c8c", "wood": "8c6a44", "check": "a09c90"},
	"sewer": {"wall": "56604c", "rim": "141910", "jamb": "a8a060", "accent": "4a5c30", "wetstone": "7a8468", "concrete": "787a6c"},
	"bunker": {"wall": "6e705c", "rim": "1c1d16", "jamb": "d0b844", "accent": "5c6238", "concrete": "84826e", "metal": "7e8074", "tile": "94947e", "check": "8c9484", "epoxy": "7a8070"},
}
## Floors a look does not name.
const FLOORS := {
	"wood": "b8946f", "tile": "ccc7b8", "check": "bdb8a8", "concrete": "d1c9ba", "paving": "d6c7b2", "asphalt": "b2b2b2", "dirt": "cca880",
	"marble": "ccc6ba", "terrazzo": "b4aea2", "carpet": "8c6a58", "metal": "98a0a4", "epoxy": "84908a", "clean": "ccdcdc",
	"bath": "9cbcc2", "clay": "b0764a", "lino": "b4aa84", "wetstone": "7c8474",
}
## Sun colour, energy, height, turn, sky fill colour, fill energy.
const LIGHT := {
	"noon": [Color("ffe6c2"), 0.9, -68.0, -35.0, Color("cfd6df"), 0.45],
	"morning": [Color("fff0cc"), 0.92, -52.0, 40.0, Color("c4d6ea"), 0.46],
	"sunset": [Color("ffb070"), 0.98, -46.0, -62.0, Color("c0b4d4"), 0.46],
	"cloudy": [Color("dfe6ee"), 0.5, -78.0, 20.0, Color("d4dee8"), 0.72],
	"moon": [Color("a0b8f0"), 0.34, -56.0, 38.0, Color("647cb4"), 0.3],
	"lamps": [Color("e8f0e4"), 0.6, -84.0, 12.0, Color("c8d2d4"), 0.5],
}
## Furniture that takes the look's accent colour.
const ACCENTED := ["sofa", "locker", "bench", "seat", "cineseat", "partition", "gate", "goods", "lift", "rug", "game"]


static func _entry() -> Dictionary:
	return LOOKS.get(FloorMap.LOOK, LOOKS[""])


## Walls and frames are drawn unshaded, so paint comes out loud: they are
## greyed a little, as old paint is.
static func color(key: String) -> Color:
	var c := Color(str(_entry()[key]))
	if FloorMap.LOOK == "":
		return c
	var l := c.get_luminance()
	return c.lerp(Color(l, l, l), 0.3)


static func floor_color(kind: String) -> Color:
	return Color(str(_entry().get(kind, FLOORS.get(kind, "ccc4b8"))))


static func furniture(look: String, base: Color) -> Color:
	if look == "pool_w" and FloorMap.CARD == "sewer":
		return Color("39452f")  # standing water, not a bath
	var a := str(_entry()["accent"])
	if a == "" or not look in ACCENTED:
		return base
	return base.lerp(Color(a), 0.75)


## Texture and colour of the start yard's ground.
static func yard() -> Array:
	match FloorMap.FRONT:
		"plaza": return ["paving", Color("b4a894")]
		"carpark": return ["asphalt", Color("78787a")]
		"alley": return ["wetstone", Color("a89a88")]
		"works": return ["concrete", Color("9a968c")]
		"garden": return ["paving", Color("a8a48c")]
		"ground": return ["dirt", Color("c4a070")]
		"under":
			if FloorMap.CARD == "sewer":
				return ["wetstone", floor_color("wetstone")]
			if FloorMap.CARD in ["subway", "arcade"]:
				return ["terrazzo", floor_color("terrazzo")]
			var kind := str({"cinema": "carpet", "sauna": "clay", "lab": "epoxy"}.get(FloorMap.CARD, ""))
			if kind != "":
				return [kind, floor_color(kind)]
			return ["concrete", floor_color("concrete").darkened(0.1)]
	return ["concrete", Color("8a8478")]


## The open ground around the building.
static func site_color() -> Color:
	match FloorMap.FRONT:
		"plaza": return Color("9c9484")
		"carpark": return Color("6c6c6a")
		"alley": return Color("7c7468")
		"works": return Color("8c8474")
		"garden": return Color("70804c")
		"ground": return Color("a48c60")
		"under": return Color("34332f")
	return Color(0.62, 0.58, 0.46)


## Weeds and tree tops round the building (not in a paved yard, nor below).
static func green() -> bool:
	return FloorMap.FRONT in ["street", "garden", "ground"]
