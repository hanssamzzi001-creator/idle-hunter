class_name MapDeck
extends RefCounted
## Deals the next floor's map so the same kind doesn't come round again
## soon (이드 2026-12-22). Every floor is a bombed-out building (RuinMap,
## 이드 2026-12-23: 방안 A). A card is a way it came down, what it was and
## what it stands on:
##  - none of the last KEEP_SHAPE ways and KEEP_KIND buildings;
##  - not the same ground nor the same light two floors in a row;
##  - sizes, angles and breaks are drawn anew each time (salt), so even a
##    card that does come back is a different floor.
## What was dealt is kept in user://maps.cfg, so closing the game neither
## repeats the last buildings nor swaps the floor being searched.
## The blueprint buildings (ids(), info()) are no longer dealt; "-- bp ID"
## still shows them.
##
## References: Dead Cells' level design (each biome has its own graph and
## its own rooms), and "oatmeal" notes on generated content (few, big,
## discrete choices that go together read as different; many small random
## ones all read the same).

const PATH := "user://maps.cfg"
const RUIN := "ruin"
const KEEP_SHAPE := 6
const KEEP_KIND := 5
const KEEP := 12

## id: [theme, plan, family, front, palettes, below ground, above ground,
## from stage].
const OLD := {
	"apt": [0, MapPlans.REAL, "apt", "garden", ["home_oak", "home_grey"], false, true, 1],
	"apt_tower": [0, MapPlans.REAL, "apt", "carpark", ["home_grey", "dorm_cream"], false, true, 1],
	"hospital": [3, MapPlans.REAL, "ward", "carpark", ["clinic_mint", "clinic_white"], false, true, 1],
	"school": [4, MapPlans.REAL, "school", "ground", ["school_green", "school_cream"], false, true, 1],
	"maze_home": [0, RealPlans.MAZE, "maze", "garden", ["home_oak", "home_grey"], false, true, 1],
	"maze_office": [1, RealPlans.MAZE, "maze", "street", ["office_oak", "office_blue"], false, true, 1],
	"maze_clinic": [3, RealPlans.MAZE, "maze", "street", ["clinic_white", "clinic_mint"], false, true, 1],
	"maze_store": [2, RealPlans.MAZE, "maze", "under", ["works_green", "bunker"], true, false, 1],
	"site_apt": [0, RealPlans.COMPLEX, "complex", "street", ["home_grey", "home_oak"], false, true, 13],
	"site_school": [4, RealPlans.COMPLEX, "complex", "street", ["school_cream", "school_green"], false, true, 13],
	"site_hospital": [3, RealPlans.COMPLEX, "complex", "street", ["clinic_white", "clinic_mint"], false, true, 13],
	"site_depot": [2, RealPlans.COMPLEX, "complex", "works", ["works_rust", "works_green"], false, true, 13],
}
## RealPlans variant for the old cards that have several.
const VARIANT := {"apt": 0, "apt_tower": 1}
## Light over the floor: [name, sun colour, energy, height, turn, sky fill,
## fill energy]. Underground floors have lamps instead.
const LIGHTS := ["noon", "morning", "sunset", "cloudy"]
## About one floor in three is at night (이드, 2026-12-23): never two in a
## row, and an even chance after each day.
const NIGHT := "moon"
const NIGHT_CHANCE := 0.5
const NIGHT_FROM := 3

static var recent: Array = []
static var last_stage := -1
static var last_card := {}
static var _loaded := false
## Debug and tests: keep nothing on disk.
static var persist := true


static func ids() -> Array:
	return Blueprints.TYPES.keys() + OLD.keys()


## Everything about a card in one dictionary.
static func info(id: String) -> Dictionary:
	if Blueprints.TYPES.has(id):
		var t: Array = Blueprints.TYPES[id]
		return {"id": id, "theme": t[1], "plan": Blueprints.PLAN, "family": "ring" if id in ["hotel", "lab", "office"] else id, "front": t[2], "looks": t[3], "below": t[4], "above": t[5], "from": 1}
	var o: Array = OLD[id]
	return {"id": id, "theme": o[0], "plan": o[1], "family": o[2], "front": o[3], "looks": o[4], "below": o[5], "above": o[6], "from": o[7]}


## The map for a stage. The stage being searched keeps its map, also after
## the game was closed.
static func deal(stage: int, rng: RandomNumberGenerator) -> Dictionary:
	_load()
	if stage == last_stage and not last_card.is_empty():
		return last_card
	var below := FloorMap.basement(stage) > 0
	last_card = {
		"id": RUIN, "salt": rng.randi() % 100000, "look": "",
		"shape": _draw(RuinMap.SHAPES, "shape", KEEP_SHAPE, rng),
		"kind": _draw(RuinMap.KINDS.keys(), "kind", KEEP_KIND, rng),
		"site": _draw(RuinMap.SITES, "site", 2, rng),
		"light": "lamps" if below else _light(stage, rng),
	}
	last_stage = stage
	recent.append(last_card)
	while recent.size() > KEEP:
		recent.pop_front()
	_save()
	return last_card


## One of `all` that none of the last `keep` cards had.
static func _draw(all: Array, key: String, keep: int, rng: RandomNumberGenerator) -> String:
	var pool := all.duplicate()
	for c in recent.slice(maxi(recent.size() - keep, 0)):
		pool.erase(c[key])
	return pool[rng.randi() % pool.size()]


static func _light(stage: int, rng: RandomNumberGenerator) -> String:
	var last: String = recent.back()["light"] if not recent.is_empty() else ""
	if stage >= NIGHT_FROM and last != NIGHT and rng.randf() < NIGHT_CHANCE:
		return NIGHT
	return _draw(LIGHTS, "light", 2, rng)


static func _valid(c: Variant) -> bool:
	return c is Dictionary and c.has_all(["id", "salt", "look", "shape", "kind", "site", "light"]) and c["id"] == RUIN \
			and c["shape"] in RuinMap.SHAPES and RuinMap.KINDS.has(c["kind"]) and c["site"] in RuinMap.SITES


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not persist:
		return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	# Cards of the earlier buildings are dropped.
	for c in cfg.get_value("m", "recent", []):
		if _valid(c):
			recent.append(c)
	var card: Variant = cfg.get_value("m", "card", {})
	if _valid(card):
		last_card = card
		last_stage = int(cfg.get_value("m", "stage", -1))


static func _save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("m", "recent", recent)
	cfg.set_value("m", "card", last_card)
	cfg.set_value("m", "stage", last_stage)
	cfg.save(PATH)
