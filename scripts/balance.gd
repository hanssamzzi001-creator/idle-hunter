class_name Balance
extends RefCounted
## All tunable numbers and growth formulas live here, so balancing
## never needs to touch game logic. Values match the design doc draft.

const KILLS_PER_STAGE := 10
## Floor zombies hit harder and take more to bring down than the base
## curve (bosses keep their own numbers).
const ZOMBIE_HP_MULT := 1.6
const ZOMBIE_DMG_MULT := 1.5
## Share of a floor's zombies that hide in corners and ambush.
const LURK_SHARE := 0.7
## Idle mode: this many zombies wake together (see Battle.WAKE_INTERVAL).
const WAKE_PACK := 3
const TURRET_RANGE := 320.0
## The survivor takes this long to bring the gun onto a new target.
const AIM_TIME := 0.4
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
const STAT_BONUS_PER_POINT := 0.03
const EQUIP_BONUS_PER_LEVEL := 0.05

const OFFLINE_MAX_SEC := 12 * 3600
const OFFLINE_MIN_SEC := 60
const OFFLINE_EFFICIENCY := 0.6

const EQUIP_SLOTS: Array[String] = ["weapon", "gloves", "ring", "silencer", "helmet", "armor", "boots"]
## Gun parts (shared by every gun) and body armor; each shows on the survivor.
const GUN_PARTS: Array[String] = ["weapon", "gloves", "ring", "silencer"]
const ARMOR_PARTS: Array[String] = ["helmet", "armor", "boots"]
const ATTACK_SLOTS: Array[String] = ["weapon", "gloves", "ring"]
const DEFENSE_SLOTS: Array[String] = ["helmet", "armor", "boots"]
const EQUIP_NAMES := {
	"weapon": "강화 총열",
	"gloves": "확장 탄창",
	"ring": "조준경",
	"silencer": "소음기",
	"helmet": "헬멧",
	"armor": "방탄조끼",
	"boots": "전투화",
}


## Weapons: damage per pellet and seconds between shots, relative to the
## pistol. Each one unlocks when the survivor first reaches its stage
## (beating a chapter boss). Later guns are a little stronger overall.
const WEAPON_ORDER: Array[String] = ["pistol", "smg", "rifle", "shotgun"]
const WEAPONS := {
	"pistol": {"name": "권총", "dmg": 1.31, "interval": 1.05, "pellets": 1, "unlock": 1, "range": 260, "desc": "한 발씩 정확하게"},
	"smg": {"name": "기관단총", "dmg": 0.66, "interval": 0.5, "pellets": 1, "unlock": 6, "range": 230, "desc": "빠른 연사, 짧은 사거리"},
	"rifle": {"name": "돌격소총", "dmg": 1.3, "interval": 0.85, "pellets": 1, "unlock": 16, "range": 380, "desc": "강한 연사, 긴 사거리"},
	"shotgun": {"name": "산탄총", "dmg": 0.46, "interval": 1.4, "pellets": 5, "unlock": 31, "range": 170, "desc": "가까이 몰린 좀비 여럿을 함께"},
}
## Suits change how the survivor plays (and looks): a light scout suit
## is quiet, heavy armor is tough but loud and slow.
const SUIT_ORDER: Array[String] = ["assault", "scout", "heavy"]
const SUITS := {
	"assault": {"name": "전투복", "hp": 1.0, "noise": 1.0, "speed": 1.0, "unlock": 1, "desc": "균형형"},
	"scout": {"name": "정찰복", "hp": 0.9, "noise": 0.65, "speed": 1.12, "unlock": 4, "desc": "발소리 35%↓ 이동 12%↑ 체력 10%↓"},
	"heavy": {"name": "중장갑복", "hp": 1.3, "noise": 1.35, "speed": 0.85, "unlock": 11, "desc": "체력 30%↑ 발소리 35%↑ 이동 15%↓"},
}
## Part side effects per level, on top of the +15% stat each level gives.
const MAG_RATE_PER_LEVEL := 0.01
const MAG_RATE_CAP := 0.25
const SCOPE_CRIT_PER_LEVEL := 0.005
const SILENCER_PER_LEVEL := 0.03
const SILENCER_CAP := 0.6


## Gun part look: 0 none, then 1..3 by level (same steps as armor).
static func part_tier(level: int) -> int:
	return armor_tier(level)


## Helmet and vest look: tier by slot level (0 = not worn).
const ARMOR_TIER_LEVELS: Array[int] = [1, 10, 25]
const ARMOR_TIER_NAMES: Array[String] = ["", "경량", "방탄", "중장갑"]


## Damage per second relative to the pistol, all pellets on one target.
static func weapon_dps_mult(key: String) -> float:
	var w: Dictionary = WEAPONS[key]
	return float(w["dmg"]) * int(w["pellets"]) * ATTACK_INTERVAL / float(w["interval"])


static func armor_tier(level: int) -> int:
	var t := 0
	for need in ARMOR_TIER_LEVELS:
		if level >= need:
			t += 1
	return t


static func exp_to_next(level: int) -> float:
	return 100.0 * pow(1.15, level - 1)


static func kill_exp(stage: int) -> float:
	return 10.0 * pow(1.095, stage - 1)


static func kill_gold(stage: int) -> float:
	return 5.0 * pow(1.08, stage - 1)


static func monster_hp(stage: int) -> float:
	return 25.0 * pow(1.11, stage - 1)


static func boss_hp(stage: int) -> float:
	return monster_hp(stage) * BOSS_HP_MULT


static func boss_damage(stage: int) -> float:
	return 15.0 * pow(1.11, stage - 1)


static func base_attack(level: int) -> float:
	return 10.0 * pow(1.08, level - 1)


static func base_hp(level: int) -> float:
	return 100.0 * pow(1.08, level - 1)


static func equip_cost(current_level: int) -> float:
	return 20.0 * pow(1.15, current_level)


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
const HERO_REGEN_PER_SEC := 0.005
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
	return 4.0 * pow(1.11, stage - 1)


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
