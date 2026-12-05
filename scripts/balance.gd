class_name Balance
extends RefCounted
## All tunable numbers and growth formulas live here, so balancing
## never needs to touch game logic. Values match the design doc draft.

const KILLS_PER_STAGE := 10
const BOSS_HP_MULT := 10.0
const BOSS_REWARD_MULT := 5.0
const BOSS_TIME_LIMIT := 30.0
const BOSS_ATTACK_INTERVAL := 1.0

const ATTACK_INTERVAL := 0.8
const RESPAWN_DELAY := 0.4
const SPAWN_ANIM_TIME := 0.5
const WALK_TIME_EST := 0.7
const CRIT_MULT := 2.0
const CRIT_BASE := 0.05
const CRIT_PER_POINT := 0.01
const CRIT_CAP := 0.6

const STAT_POINTS_PER_LEVEL := 3
const STAT_BONUS_PER_POINT := 0.05
const EQUIP_BONUS_PER_LEVEL := 0.15

const OFFLINE_MAX_SEC := 12 * 3600
const OFFLINE_MIN_SEC := 60
const OFFLINE_EFFICIENCY := 0.6

const EQUIP_SLOTS: Array[String] = ["weapon", "gloves", "ring", "helmet", "armor", "boots"]
const ATTACK_SLOTS: Array[String] = ["weapon", "gloves", "ring"]
const DEFENSE_SLOTS: Array[String] = ["helmet", "armor", "boots"]
const EQUIP_NAMES := {
	"weapon": "총",
	"gloves": "탄창",
	"ring": "조준경",
	"helmet": "헬멧",
	"armor": "방탄조끼",
	"boots": "전투화",
}


static func exp_to_next(level: int) -> float:
	return 100.0 * pow(1.15, level - 1)


static func kill_exp(stage: int) -> float:
	return 10.0 * pow(1.095, stage - 1)


static func kill_gold(stage: int) -> float:
	return 5.0 * pow(1.07, stage - 1)


static func monster_hp(stage: int) -> float:
	return 20.0 * pow(1.08, stage - 1)


static func boss_hp(stage: int) -> float:
	return monster_hp(stage) * BOSS_HP_MULT


static func boss_damage(stage: int) -> float:
	return 5.0 * pow(1.08, stage - 1)


static func base_attack(level: int) -> float:
	return 10.0 * pow(1.08, level - 1)


static func base_hp(level: int) -> float:
	return 100.0 * pow(1.08, level - 1)


static func equip_cost(current_level: int) -> float:
	return 20.0 * pow(1.12, current_level)


## Stage 1..10 is chapter 1, 11..20 chapter 2, and so on.
static func chapter(stage: int) -> int:
	return (stage - 1) / KILLS_PER_STAGE + 1


static func stage_label(stage: int) -> String:
	return "%d-%d" % [chapter(stage), (stage - 1) % KILLS_PER_STAGE + 1]


## Korean short number format: 1.2만, 3.4억, 5.6조, 7.8경.
static func format_num(value: float) -> String:
	var v := absf(value)
	var prefix := "-" if value < 0.0 else ""
	if v < 10000.0:
		return prefix + str(int(floor(v)))
	var units := [[1e16, "경"], [1e12, "조"], [1e8, "억"], [1e4, "만"]]
	if v >= 1e20:
		return prefix + "%.2e" % v
	for u in units:
		if v >= u[0]:
			var scaled: float = v / u[0]
			var text := "%.1f" % scaled if scaled < 100.0 else str(int(floor(scaled)))
			if text.ends_with(".0"):
				text = text.substr(0, text.length() - 2)
			return prefix + text + u[1]
	return prefix + str(int(floor(v)))


# --- Defenses --------------------------------------------------------------
# Numbers follow the balance thread's "방어 시설 (v2 초안)": every defense
# scales with the survivor's own firepower or health, so none falls behind.

const DEFENSES: Array[String] = ["wall", "turret", "mine", "wire"]
const DEFENSE_NAMES := {
	"wall": "방벽",
	"turret": "자동 포탑",
	"mine": "지뢰",
	"wire": "철조망",
}
## Stage number at which each defense unlocks.
const DEFENSE_UNLOCK := {"wall": 1, "turret": 20, "mine": 40, "wire": 60}
const DEFENSE_BASE_COST := {"wall": 100.0, "turret": 2000.0, "mine": 15000.0, "wire": 60000.0}
const DEFENSE_COST_GROWTH := 1.25

const ZOMBIE_ATTACK_INTERVAL := 1.2
const HERO_REGEN_PER_SEC := 0.02
const WALL_REBUILD_SEC := 8.0
const WALL_REBUILD_RATIO := 0.4
const TURRET_INTERVAL := 0.6
const MINE_COOLDOWN := 10.0
const MINE_MAX_ACTIVE := 3
const MINE_RADIUS := 90.0

## Boss types alternate: tanks need firepower (turret, mines),
## chargers need survival (wall, wire).
const BOSS_TANK := {"name": "탱커", "hp": 1.3, "atk": 0.6}
const BOSS_CHARGER := {"name": "돌격", "hp": 0.8, "atk": 2.0}


static func defense_cost(key: String, current_level: int) -> float:
	return float(DEFENSE_BASE_COST[key]) * pow(DEFENSE_COST_GROWTH, current_level)


static func boss_type(stage: int) -> Dictionary:
	return BOSS_TANK if stage % 2 == 1 else BOSS_CHARGER


static func zombie_damage(stage: int) -> float:
	return 1.0 * pow(1.08, stage - 1)


## Wall durability as a share of the survivor's max health.
static func wall_hp_ratio(level: int) -> float:
	return 0.3 + 0.05 * level


## Turret damage per second as a share of the survivor's damage per second.
static func turret_ratio(level: int) -> float:
	return 0.2 + 0.0025 * level


## Mine blast damage as a multiple of the survivor's firepower.
static func mine_mult(level: int) -> float:
	return 2.0 + 0.04 * level


static func wire_slow(level: int) -> float:
	return minf(0.2 + 0.003 * level, 0.5)


## Wire damage per second as a share of the survivor's damage per second.
static func wire_ratio(level: int) -> float:
	return 0.1 + 0.0015 * level
