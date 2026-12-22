class_name MapDeck
extends RefCounted
## Deals the next floor's map so the same kind doesn't come round again
## soon (이드 2026-12-22). A card is one kind of building: a blueprint, a
## plan from the earlier set (apartment, hospital, school), a maze-like
## floor or a complex. Dealing goes like a shuffled deck with a memory:
##  - a card seen in the last KEEP floors is not dealt;
##  - never the same skeleton family, nor the same view out of the start
##    yard, two floors in a row;
##  - the room layout, mirror, colours and light are drawn anew each time,
##    so even a card that does come back is a different floor.
## What was dealt is kept in user://maps.cfg, so closing the game neither
## repeats the last buildings nor swaps the floor being searched.
##
## References: Dead Cells' level design (each biome has its own graph and
## its own rooms), and "oatmeal" notes on generated content (few, big,
## discrete choices that go together read as different; many small random
## ones all read the same).

const PATH := "user://maps.cfg"
## Floors a card stays out for.
const KEEP := 9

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
	var prev: Dictionary = info(recent.back()) if not recent.is_empty() else {}
	var pool: Array = []
	# Rules relax one by one if they ever leave nothing.
	for strict in [2, 1, 0]:
		var keep := KEEP if strict == 2 else 4
		var seen := recent.slice(maxi(recent.size() - keep, 0))
		for id in ids():
			var c := info(id)
			if not c["below" if below else "above"] or stage < int(c["from"]):
				continue
			if id in seen:
				continue
			if strict > 0 and not prev.is_empty():
				if c["family"] == prev["family"] or (not below and c["front"] == prev["front"]):
					continue
			pool.append(id)
		if not pool.is_empty():
			break
	var id: String = pool[rng.randi() % pool.size()]
	var c := info(id)
	var looks: Array = c["looks"]
	last_card = {
		"id": id, "salt": rng.randi() % 100000,
		"look": looks[rng.randi() % looks.size()],
		"light": "lamps" if below or c["front"] == "under" else LIGHTS[rng.randi() % LIGHTS.size()],
	}
	last_stage = stage
	recent.append(id)
	while recent.size() > KEEP + 3:
		recent.pop_front()
	_save()
	return last_card


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not persist:
		return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	var known := ids()
	for id in cfg.get_value("m", "recent", []):
		if id in known:
			recent.append(id)
	var card: Variant = cfg.get_value("m", "card", {})
	if card is Dictionary and card.has_all(["id", "salt", "look", "light"]) and card["id"] in known:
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
