class_name Balance
extends RefCounted
## All tunable numbers and growth formulas live here, so balancing
## never needs to touch game logic. Values match the design doc draft.

## A floor is a horde: this many kills bring out the boss.
const KILLS_PER_STAGE := 30
const STAGES_PER_CHAPTER := 10
## At most this many zombies are on the floor at once; the rest of the
## horde keeps pouring in from empty rooms as they fall.
const MAX_ALIVE := 14
## Each horde zombie is worth this share of the old 10-a-floor reward.
const HORDE_REWARD := 10.0 / 30.0
## Floor zombies against the base curve (bosses keep their own numbers).
const ZOMBIE_HP_MULT := 1.4
const ZOMBIE_DMG_MULT := 1.1
## Share of a floor's zombies that hide in corners and ambush.
const LURK_SHARE := 0.15
## Idle mode: this many zombies wake together (see Battle.WAKE_INTERVAL).
const WAKE_PACK := 6


## Zombies waking together: fewer on the first floors, so the very
## first minutes teach the game before the packs arrive.
static func wake_pack(stage: int) -> int:
	return 3 if stage <= 2 else 4 if stage <= 6 else WAKE_PACK


## 몰려오는 무리 (Battle._process_wave): none before WAVE_FROM (the first
## floors teach the game), then a bunch of wave_size zombies every
## WAVE_EVERY s, growing to WAVE_MAX; from WAVE_TWO_SIDES from two sides,
## up to WAVE_TO.
const WAVE_FROM := 6
const WAVE_TWO_SIDES := 12
## Past this the floors are hard enough by themselves (bot: waves on every
## floor slowed stage 90 by ~2 h).
const WAVE_TO := 40
const WAVE_FIRST := 8.0
const WAVE_EVERY := 16.0
## Share of the usual wake pack that still trickles in between waves.
const WAVE_TRICKLE := 0.34
const WAVE_WARN := 2.5
const WAVE_MAX := 12
## Fewer sleepers than this on the chosen side: no wave (and no warning).
const WAVE_MIN := 3
## Cosine of the half-angle a wave side takes its zombies from (60°).
const WAVE_SECTOR := 0.5
## A side takes sleepers no further than this beyond its nearest one, and
## the near ones start up to WAVE_SYNC_MAX s later so the bunch arrives
## together.
const WAVE_BAND := 700.0
const WAVE_SYNC_MAX := 7.0
## The second side counts (and the warning says 양쪽) only with this many.
const WAVE_SIDE_MIN := 3
## The quickest of the bunch sprint (x SCREAM_BOOST) for this long.
const WAVE_SPRINTERS := 3
const WAVE_SPRINT_TIME := 6.0


static func wave_size(stage: int) -> int:
	if stage < WAVE_FROM or stage > WAVE_TO:
		return 0
	return mini(6 + (stage - WAVE_FROM) / 3, WAVE_MAX)
const TURRET_RANGE := 320.0
## The survivor takes this long to bring the gun onto a new target.
## Laser sight: the gun swings toward its target this fast (rad/s) and
## fires only once the laser lies on the zombie (within AIM_LOCK_PX of
## its middle, scaled by its size).
const AIM_TURN := {"pistol": 5.5, "smg": 4.5, "rifle": 3.4, "shotgun": 4.0, "lmg": 2.6, "sniper": 2.2, "flame": 6.0, "gl": 3.5}
const AIM_LOCK_PX := 14.0
## Target lock: once a zombie is taken as the target it stays the target
## while it is within this share of the gun's range (so fleeing and
## firing keeps the same zombie), and through walls for a short moment.
const LOCK_KEEP_MULT := 1.3
const LOCK_LOS_GRACE := 0.6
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

const EQUIP_SLOTS: Array[String] = ["weapon", "gloves", "ring", "silencer", "helmet", "shoulder", "armor", "hands", "knee", "boots"]
## Gun parts (shared by every gun) and body armor; each shows on the survivor.
const GUN_PARTS: Array[String] = ["weapon", "gloves", "ring", "silencer"]
## Six armor pieces (이드 2026-12-13): 헬멧·어깨·조끼·장갑·무릎·전투화.
const ARMOR_PARTS: Array[String] = ["helmet", "shoulder", "armor", "hands", "knee", "boots"]
const ATTACK_SLOTS: Array[String] = ["weapon", "gloves", "ring"]
const DEFENSE_SLOTS: Array[String] = ["helmet", "shoulder", "armor", "hands", "knee", "boots"]
const EQUIP_NAMES := {
	"weapon": "강화 총열",
	"gloves": "확장 탄창",
	"ring": "조준경",
	"silencer": "소음기",
	"helmet": "헬멧",
	"shoulder": "어깨 보호대",
	"armor": "방탄조끼",
	"hands": "전술 장갑",
	"knee": "무릎 보호대",
	"boots": "전투화",
}


## Weapons: damage per pellet and seconds between shots, relative to the
## pistol. Each one unlocks when the survivor first reaches its stage
## (beating a chapter boss). Later guns are a little stronger overall.
const WEAPON_ORDER: Array[String] = ["pistol", "smg", "rifle", "shotgun", "lmg", "sniper", "flame", "gl"]
const WEAPONS := {
	"pistol": {"name": "권총", "dmg": 1.31, "interval": 1.05, "pellets": 1, "unlock": 1, "range": 340, "desc": "한 발씩 정확하게",
		"trait": "헤드샷 확률 +10%, 헤드샷 피해 2.5배"},
	"smg": {"name": "기관단총", "dmg": 0.76, "interval": 0.5, "pellets": 1, "unlock": 6, "range": 300, "desc": "빠른 연사, 짧은 사거리",
		"trait": "러너에게 피해 +50%"},
	"rifle": {"name": "돌격소총", "dmg": 1.3, "interval": 0.85, "pellets": 1, "unlock": 16, "range": 480, "desc": "강한 연사, 긴 사거리",
		"trait": "브루트에게 피해 +50%, 보스에게 +20%"},
	"shotgun": {"name": "산탄총", "dmg": 0.46, "interval": 1.4, "pellets": 5, "unlock": 31, "range": 230, "desc": "가까이 몰린 좀비 여럿을 함께",
		"trait": "멀수록 약해짐 (사거리 끝 -60%)"},
	# New types (이드 2026-12-13; crossbow later dropped). "dmg" / "interval" is the gun's
	# sustained damage per second like the others; "shot" is what one round
	# (or one flame tick) really does, reloads included.
	"lmg": {"name": "경기관총", "dmg": 0.56, "interval": 0.34, "shot": 0.7, "pellets": 1, "unlock": 40, "range": 440, "desc": "오래 쏠수록 빨라지는 탄막, 무겁다",
		"trait": "계속 쏘면 연사 가속 · 쏘는 동안 이동 -30%", "spin_from": 0.55, "spin_time": 3.0, "move_mult": 0.7},
	"sniper": {"name": "저격소총", "dmg": 3.3, "interval": 1.7, "shot": 3.8, "pellets": 1, "unlock": 50, "range": 640, "desc": "느리지만 멀리서 크게, 줄 선 좀비를 관통",
		"trait": "관통: 뒤 좀비 2마리까지 70% · 방패 무시", "pierce": 2, "pierce_mult": 0.7},
	"flame": {"name": "화염방사기", "dmg": 0.197, "interval": 0.15, "shot": 0.26, "pellets": 1, "unlock": 65, "range": 200, "desc": "앞쪽 부채꼴을 한꺼번에 태운다",
		"trait": "60° 부채꼴 전부 + 불붙음 3초 · 불 좀비에겐 안 통함", "cone": 30.0, "crowd": 1.8, "pick_crowd": 1.48, "burn_time": 3.0, "burn_dps": 0.4},
	"gl": {"name": "유탄 권총", "dmg": 0.44, "interval": 0.3, "shot": 2.8, "pellets": 1, "unlock": 80, "range": 390, "desc": "포물선으로 날아가 범위 폭발",
		"trait": "반경 90 폭발 · 방패 위로 넘어감 · 80 안쪽은 피해 절반", "blast": 90.0, "crowd": 1.8, "pick_crowd": 1.34, "min_range": 80.0},
}

## Gun parts that do something else on some guns (the slot keeps its
## place; only the name and effect change). Role -> what the part raises.
const PART_ROLE := {
	"flame": {"ring": "reach"},
	"gl": {"ring": "blast"},
}
const PART_NAMES_BY_GUN := {
	"lmg": {"gloves": "탄띠"},
	"flame": {"weapon": "노즐", "gloves": "연료통", "ring": "분사관"},
	"gl": {"gloves": "탄 주머니", "ring": "신관"},
}
const PART_SHORT := {"weapon": "총열", "gloves": "탄창", "ring": "조준경", "silencer": "소음기"}
## 분사관: flame reach; 신관: blast radius.
const REACH_PER_LEVEL := 0.01
const REACH_CAP := 0.6
const BLAST_PER_LEVEL := 0.01
const BLAST_CAP := 0.6


static func part_role(gun: String, slot: String) -> String:
	return str(PART_ROLE.get(gun, {}).get(slot, slot))


static func part_name(gun: String, slot: String) -> String:
	return str(PART_NAMES_BY_GUN.get(gun, {}).get(slot, PART_SHORT[slot]))


## What one round (one flame tick) does relative to attack power.
static func shot_mult(gun: String) -> float:
	var w: Dictionary = WEAPONS[gun]
	return float(w["shot"]) if w.has("shot") else float(w["dmg"]) * mag_comp(gun)

# --- Gun grades ----------------------------------------------------------------
## Letter grades F..SSS, shared by guns, parts and armor. Each grade has
## 10 steps; the colour (and from S a glow) shows on cards and the model.
const GRADE_LETTERS: Array[String] = ["F", "E", "D", "C", "B", "A", "S", "SS", "SSS"]
const GRADE_COLORS: Array[String] = ["8e8e96", "d6d6dc", "5fd068", "45b0ff", "b07cff", "ff9a2e", "ff4b55", "ffd23f", "f3e6a0"]
## S and above shine.
const GRADE_GLOW_FROM := 6
const GUN_GRADE_NAMES := GRADE_LETTERS
const GUN_GRADE_COLORS := GRADE_COLORS
const GUN_MAX_GRADE := 8
const GUN_LEVELS_PER_GRADE := 10
const GUN_GRADE_MULT := 1.18
## Per item level (levels run 1..10 per grade: F 1-10, E up to 20, ...).
const GUN_LEVEL_BONUS := 0.015
## A gun's own trait grows with its grade.
const TRAIT_PER_GRADE := 0.12
## The rifle's trait against a boss is this share of its brute bonus.
const RIFLE_BOSS_SHARE := 0.4
## Parts and armor: level 1..10 is F, 11..20 E, ... up to SSS 10 (level 90).
const EQUIP_MAX_LEVEL := 90


static func grade_color(grade: int) -> Color:
	return Color(GRADE_COLORS[clampi(grade, 0, GRADE_LETTERS.size() - 1)])


## Grade of a part / armor level (-1 when not fitted).
static func equip_grade(level: int) -> int:
	return -1 if level <= 0 else mini((level - 1) / 10, GRADE_LETTERS.size() - 1)


## Step within the grade, 1..10.
static func equip_step(level: int) -> int:
	return 0 if level <= 0 else (level - 1) % 10 + 1


## "C 3단계" style label of a part / armor level.
static func equip_grade_label(level: int) -> String:
	if level <= 0:
		return "미장착"
	return "%s등급 %d단계" % [GRADE_LETTERS[equip_grade(level)], equip_step(level)]
## Body armor: the vest cuts damage taken, the helmet cuts ambush hits.
## Both keep growing through every grade, closing in on the cap at SSS.
const VEST_REDUCTION_CAP := 0.4
const VEST_HALF_LEVEL := 25.0
const HELMET_AMBUSH_CAP := 0.7
const HELMET_HALF_LEVEL := 20.0


static func vest_reduction(level: int) -> float:
	return VEST_REDUCTION_CAP * level / (level + VEST_HALF_LEVEL)


static func helmet_ambush(level: int) -> float:
	return HELMET_AMBUSH_CAP * level / (level + HELMET_HALF_LEVEL)
## Armor set: all three pieces past the same 10-level step add health.
const ARMOR_SET_HP_PER_TIER := 0.05


static func gun_mult(grade: int, level: int) -> float:
	return pow(GUN_GRADE_MULT, grade) * (1.0 + GUN_LEVEL_BONUS * level)


# --- Gear items: random options, merge to grade up -------------------------
## Guns and armor pieces drop as items with a grade (F..SSS) and random
## options; the option lines grow with the grade. Three items of the same
## grade merge into one of the next grade. Levels cost gold and scrap
## (고철) and stop at a cap that rises by 10 with every grade.
const ITEM_KINDS: Array[String] = ["gun", "helmet", "shoulder", "armor", "hands", "knee", "boots"]
const ITEM_NAMES := {"helmet": "헬멧", "shoulder": "어깨 보호대", "armor": "방탄조끼", "hands": "전술 장갑", "knee": "무릎 보호대", "boots": "전투화"}
## Short names for tiles and filter chips.
const ITEM_SHORT := {"helmet": "헬멧", "shoulder": "어깨", "armor": "조끼", "hands": "장갑", "knee": "무릎", "boots": "전투화"}
const OPT_LINES: Array[int] = [1, 1, 2, 2, 3, 3, 4, 4, 5]
const MERGE_COUNT := 3
const BAG_MAX := 60
## Option value at grade F; each option grade above adds 60% of it.
const GUN_OPTS := {
	"dmg": {"name": "공격력", "base": 4.0, "unit": "%"},
	"crit": {"name": "헤드샷 확률", "base": 1.5, "unit": "%p"},
	"rate": {"name": "연사 속도", "base": 3.0, "unit": "%"},
	"reload": {"name": "재장전 속도", "base": 5.0, "unit": "%"},
	"boss": {"name": "보스 피해", "base": 8.0, "unit": "%"},
	"quiet_shot": {"name": "총소리 감소", "base": 5.0, "unit": "%"},
}
const ARMOR_OPTS := {
	"hp": {"name": "체력", "base": 4.0, "unit": "%"},
	"guard": {"name": "받는 피해 감소", "base": 2.0, "unit": "%"},
	"ambush": {"name": "기습 피해 감소", "base": 5.0, "unit": "%"},
	"regen": {"name": "체력 재생", "base": 0.05, "unit": "%/초"},
	"quiet": {"name": "발소리 감소", "base": 4.0, "unit": "%"},
	"speed": {"name": "이동 속도", "base": 2.5, "unit": "%"},
}
## Caps on summed options (fractions).
const OPT_CAPS := {"guard": 0.5, "ambush": 0.7, "quiet": 0.6, "quiet_shot": 0.6, "speed": 0.4}
## Drops: each zombie may leave scrap, rarely an item; the boss always
## drops an item, a grade higher on average.
## Gear (이드): zombies drop only scrap; bosses always drop an item; a
## floor now and then has one item lying in a room to pick up.
const MAP_LOOT_CHANCE := 0.12
## A new floor starts quiet for this long: no zombie notices or wakes.
const START_GRACE := 6.0
const LOOT_PICKUP := 36.0
const SCRAP_DROP_CHANCE := 0.35
const GUN_DROP_SHARE := 0.4
## Of the dropped guns, this share is the type in hand and the next share
## the floor's counter gun (merges stay in reach). Held 0.5 alone
## snowballed one type (the grenade launcher ended two grades ahead of
## every counter gun); held 0.25 alone slowed the run by ~2 h at stage 70.
const GUN_DROP_HELD_SHARE := 0.25
const GUN_DROP_COUNTER_SHARE := 0.25
## Floors a gun the player took in hand (or a new gun type) is kept before
## the 상성 swap may change it, and how much better a non-counter gun has
## to be to swap.
const GUN_HOLD_FLOORS := 3
const GUN_SWAP_MARGIN := 1.05
## A newly unlocked gun type arrives this many grades below the gun in hand.
const NEW_GUN_GRADE_BEHIND := 1
## 강화 계승 (이드 chose A, 2026-12-22): share of the old gun's level and
## part levels a gun taken in hand inherits (when higher than its own).
const GUN_CARRY := 0.9
## 층 상성 (이드 chose B, 2026-12-22): a floor's most common special kind
## names its counter guns (first one the player owns counts); that gun hits
## the floor's zombies (not the boss) COUNTER_MULT harder.
const COUNTER_MULT := 1.5
const COUNTER := {
	"runner": ["smg", "lmg"],
	"crawler": ["flame", "shotgun"],
	"brute": ["sniper", "rifle"],
	"spitter": ["rifle", "sniper"],
	"screamer": ["sniper", "rifle"],
	"riot": ["gl", "sniper"],
	"leaper": ["shotgun", "lmg"],
	"brood": ["flame", "gl"],
	"shadow": ["shotgun", "smg"],
	"bloater": ["sniper", "rifle"],
	"burner": ["smg", "lmg"],
}


static func opts_for(kind: String) -> Dictionary:
	return GUN_OPTS if kind == "gun" else ARMOR_OPTS


static func opt_value(kind: String, stat: String, grade: int) -> float:
	var share := 1.0 if kind == "gun" else ARMOR_OPT_SHARE
	return float(opts_for(kind)[stat]["base"]) * (1.0 + 0.6 * grade) * share


static func opt_text(kind: String, stat: String, v: float) -> String:
	var o: Dictionary = opts_for(kind)[stat]
	var unit := str(o["unit"])
	var num := ("%.2f" % v) if v < 1.0 else ("%.1f" % v)
	if num.ends_with(".0"):
		num = num.substr(0, num.length() - 2)
	return "%s +%s%s" % [o["name"], num, unit.replace("%p", "%")]


static func item_level_cap(grade: int) -> int:
	return (grade + 1) * 10


static func item_gold(kind: String, level: int) -> float:
	return 100.0 * pow(1.12, level) if kind == "gun" else equip_cost(level)


static func item_scrap(level: int) -> int:
	return 1 + level / 4


## Gun parts (총열·탄창·조준경·소음기) also take scrap.
static func part_scrap(level: int) -> int:
	return 1 + level / 5


static func salvage_scrap(grade: int, level: int) -> int:
	return 2 + grade * 3 + level / 3


static func scrap_per_kill(stage: int) -> int:
	return 1 + stage / 25


## Grade of a dropped item around the floor's level: a new grade every
## 15 stages; mostly that grade or one below, rarely one above (merging
## three is the main way up). A boss adds a small extra chance.
static func drop_grade(stage: int, boss: bool, r: float) -> int:
	var base := clampi((stage - 1) / 15, 0, 6)
	var up := 0.10 if boss else 0.04
	var d := -1 if r < 0.45 else (1 if r >= 1.0 - up else 0)
	return clampi(base + d, 0, GRADE_LETTERS.size() - 1)


## Armor sets (이드 2026-12-13, option A): every armor piece belongs to
## one of three types. Wearing 2/4/6 pieces of a type turns on its
## bonuses; types mix freely (2+2+2, 4+2, 6). They replace the old suits:
## the type most worn also sets the survivor's look.
const SET_ORDER: Array[String] = ["assault", "scout", "heavy"]
const SETS := {
	"assault": {"name": "돌격", "color": "a9c46e", "unlock": 1,
		"tiers": ["연사 +6%", "공격력 +10%", "처치 후 4초간 연사 +25%"]},
	"scout": {"name": "정찰", "color": "a8b4c2", "unlock": 4,
		"tiers": ["발소리 -15%", "조준 +20% · 헤드샷 +4%", "기습 피해 2배 · 이동 +10%"]},
	"heavy": {"name": "중장갑", "color": "c99467", "unlock": 11,
		"tiers": ["받는 피해 -6%", "체력 +20%", "체력 절반 이하면 받는 피해 -25%"]},
}
const SET_STEPS: Array[int] = [2, 4, 6]
const SET_ASSAULT_RATE := 0.06
const SET_ASSAULT_DMG := 0.10
const SET_RUSH_TIME := 4.0
const SET_RUSH_RATE := 0.25
const SET_SCOUT_QUIET := 0.15
const SET_SCOUT_AIM := 0.20
const SET_SCOUT_CRIT := 0.04
const SET_SCOUT_AMBUSH := 2.0
const SET_SCOUT_SPEED := 0.10
const SET_HEAVY_GUARD := 0.06
const SET_HEAVY_HP := 0.20
const SET_HEAVY_LAST_GUARD := 0.25
## Every heavy piece worn makes footsteps this much louder.
const SET_HEAVY_NOISE_PER_PIECE := 0.05
## The old default suit's +10% fire rate now belongs to everyone.
const BASE_RATE_MULT := 1.1
## Six pieces instead of three: each piece's level counts half toward
## health, and armor options roll at this share, so the whole body stays
## near the old three-piece strength before set bonuses.
const ARMOR_LEVEL_SHARE := 0.5
const ARMOR_OPT_SHARE := 0.6


## Which bonus steps (0..3) a set reaches with this many pieces.
static func set_step(pieces: int) -> int:
	var n := 0
	for need in SET_STEPS:
		if pieces >= need:
			n += 1
	return n


## Part side effects per level, on top of the +15% stat each level gives.
## Magazine and reload per gun: [rounds, reload seconds]. The 확장 탄창
## part adds MAG_SIZE_PER_LEVEL of the base magazine per level. Damage is
## raised by mag_comp so a base magazine keeps the old sustained DPS.
const MAGAZINE := {"pistol": [12, 1.4], "smg": [30, 2.0], "rifle": [24, 2.2], "shotgun": [8, 2.4],
	"lmg": [80, 4.5], "sniper": [5, 3.0], "flame": [60, 3.0], "gl": [1, 1.9]}
const MAG_SIZE_PER_LEVEL := 0.02

## Detection (이드): zombies see the survivor in plain sight within
## SIGHT (farther while he runs), hear footsteps that carry farther the
## faster he moves, and hear every shot (each gun its own loudness, cut by
## the silencer part and quiet-shot options). Once alerted they run
## (CHASE_MULT) and call the zombies near them (ALERT_SPREAD).
const SIGHT := 360.0
const SIGHT_RUNNING := 460.0
const CHASE_MULT := 1.35
const ALERT_SPREAD := 170.0
const GUN_NOISE := {"pistol": 280.0, "smg": 260.0, "rifle": 340.0, "shotgun": 380.0, "lmg": 400.0, "sniper": 460.0, "flame": 200.0, "gl": 420.0}
## Footstep reach grows as (speed / sneak speed) ^ STEP_NOISE_POWER.
const STEP_NOISE_POWER := 1.3


static func mag_size(gun: String, part_level: int) -> int:
	return roundi(float(MAGAZINE[gun][0]) * (1.0 + MAG_SIZE_PER_LEVEL * part_level))


## Reload seconds; the 탄창 part cuts it (part_level -1 = base).
static func reload_time(gun: String, part_level := 0) -> float:
	return float(MAGAZINE[gun][1]) * (1.0 - minf(MAG_RELOAD_PER_LEVEL * maxi(part_level, 0), MAG_RELOAD_CAP))


static func barrel_mult(part_level: int) -> float:
	return 1.0 + BARREL_DMG_PER_LEVEL * part_level


static func scope_aim_mult(part_level: int) -> float:
	return 1.0 + SCOPE_AIM_PER_LEVEL * part_level


static func mag_comp(gun: String) -> float:
	var fire := float(MAGAZINE[gun][0]) * float(WEAPONS[gun]["interval"])
	return (fire + reload_time(gun)) / fire


## Gun parts (이드 2026-12-13, option A): each part raises its own stat.
## 총열 = damage, 탄창 = rounds + reload speed, 조준경 = aim speed +
## headshot, 소음기 = gunshot noise. A part goes no higher than the gun's
## level cap (its grade).
const BARREL_DMG_PER_LEVEL := 0.15
const MAG_RELOAD_PER_LEVEL := 0.01
const MAG_RELOAD_CAP := 0.5
const SCOPE_AIM_PER_LEVEL := 0.02
const SCOPE_CRIT_PER_LEVEL := 0.005
const SILENCER_PER_LEVEL := 0.03
const SILENCER_CAP := 0.6


## Gun part look: 0 none, 1 from F, 2 from E, 3 from C.
static func part_tier(level: int) -> int:
	var g := equip_grade(level)
	return 0 if g < 0 else 1 + (1 if g >= 1 else 0) + (1 if g >= 3 else 0)


## Helmet and vest look: tier by slot level (0 = not worn).
const ARMOR_TIER_LEVELS: Array[int] = [1, 10, 25]
const ARMOR_TIER_NAMES: Array[String] = ["", "경량", "방탄", "중장갑"]


## Damage per second relative to the pistol, all pellets on one target.
## Guns that hit a crowd (flame, grenades) count the zombies they
## usually catch ("crowd"). This feeds hero_dps, which the turret, wire
## and offline rewards scale with.
static func weapon_dps_mult(key: String) -> float:
	var w: Dictionary = WEAPONS[key]
	return float(w["dmg"]) * int(w["pellets"]) * ATTACK_INTERVAL / float(w["interval"]) * float(w.get("crowd", 1.0))


## The same for picking a gun (item ratings, auto equip, 층 상성 swaps):
## "pick_crowd" in place of "crowd". 1.8 made the grenade launcher out-rate
## every counter gun (bot: worn on almost every floor past 80) while a
## fixed-power bot measured it ~ the sniper.
static func weapon_pick_mult(key: String) -> float:
	var w: Dictionary = WEAPONS[key]
	return weapon_dps_mult(key) / float(w.get("crowd", 1.0)) * float(w.get("pick_crowd", w.get("crowd", 1.0)))


static func armor_tier(level: int) -> int:
	var t := 0
	for need in ARMOR_TIER_LEVELS:
		if level >= need:
			t += 1
	return t


static func exp_to_next(level: int) -> float:
	return 100.0 * pow(1.19, level - 1)


static func kill_exp(stage: int) -> float:
	return 10.0 * pow(1.095, stage - 1) * HORDE_REWARD


static func kill_gold(stage: int) -> float:
	return 5.0 * pow(1.08, stage - 1) * HORDE_REWARD


## Floor zombies grow a little slower than bosses (이드: the hunt should
## stay 3-6 shots a zombie all the way; the boss is the gate).
const MOB_HP_GROWTH := 1.12
const BOSS_HP_GROWTH := 1.13
## From this stage on, bosses get BOSS_LATE_RAMP tougher every stage.
const BOSS_LATE_FROM := 60
const BOSS_LATE_RAMP := 1.02


static func monster_hp(stage: int) -> float:
	return 25.0 * pow(MOB_HP_GROWTH, stage - 1) * (1.0 + (stage - 1) / 20.0) * early_ramp(stage) * (1.0 + early_hump(stage)) * late_ease(stage)


## Past LATE_EASE_FROM every enemy number grows a little slower, so gear
## that tops out near S still reaches the final boss. After the ending it
## winds back to the full curve at LATE_WIND per 2 stages.
## 12-26 (bug hunt: 66-79 took 147-198 min, 36-57 downs): the ease starts
## at 66 instead of 80, at a rate that leaves stage 100 where it was
## (0.9702^34 = 0.95^20). Bot from the 65 save: 80 in 102-112 min (was 170).
const LATE_EASE_FROM := 66
const LATE_EASE := 0.9702
const LATE_WIND := 0.95


static func late_ease(stage: int) -> float:
	var e := pow(LATE_EASE, maxi(mini(stage, FINAL_STAGE) - LATE_EASE_FROM, 0))
	# After the ending the ease winds back at half the rate (full curve
	# again by stage 140): bot from 101 climbs to ~108 in about 2 h, then
	# maxed gear walls it and 환생 is the way on.
	if stage > FINAL_STAGE:
		e = minf(e / pow(LATE_WIND, (stage - FINAL_STAGE) / 2.0), 1.0)
	return e


## 고비 구간 (balance 2026-12-21): from EARLY_HUMP_FROM to EARLY_HUMP_TO
## zombies are tougher (hp up to +EARLY_HUMP at the middle) and bite a bit
## harder, so the first chapters have close calls; the tutorial floors
## before it stay soft.
const EARLY_HUMP_FROM := 4
const EARLY_HUMP_TO := 32
const EARLY_HUMP := 1.0
## Bosses get this share of it (the hump is for close calls on the floors,
## not for walls at the chapter bosses).
const EARLY_HUMP_BOSS := 0.45
## Share of the hump that also goes to bites.
const EARLY_HUMP_BITE := 0.9


static func early_hump(stage: int) -> float:
	if stage <= EARLY_HUMP_FROM or stage >= EARLY_HUMP_TO:
		return 0.0
	return EARLY_HUMP * sin(PI * float(stage - EARLY_HUMP_FROM) / float(EARLY_HUMP_TO - EARLY_HUMP_FROM))


static func early_bite(stage: int) -> float:
	return 1.0 + early_hump(stage) * EARLY_HUMP_BITE


## The first three floors are softer (hp and bite) while the player learns.
static func early_ramp(stage: int) -> float:
	return minf(0.55 + 0.15 * (stage - 1), 1.0)


static func boss_hp(stage: int) -> float:
	return 25.0 * pow(BOSS_HP_GROWTH, stage - 1) * (1.0 + (stage - 1) / 20.0) * early_ramp(stage) \
		* BOSS_HP_MULT * pow(BOSS_LATE_RAMP, maxi(stage - BOSS_LATE_FROM, 0)) \
		* (FINAL_BOSS_HP if stage == FINAL_STAGE else 1.0) * (1.0 + early_hump(stage) * EARLY_HUMP_BOSS) * late_ease(stage)


static func boss_time_limit(stage: int) -> float:
	return FINAL_BOSS_TIME if is_final_stage(stage) else BOSS_TIME_LIMIT


# --- Ending and rebirth (환생) ---------------------------------------------------
## The 1st ending: the boss of this stage is the final boss. The run goes
## on past it without end.
const FINAL_STAGE := 100
const FINAL_BOSS_HP := 1.15
const FINAL_BOSS_TIME := 60.0
## Rebirth opens once a run reaches this stage.
const REBIRTH_FROM := 60
## Rebirth shop. per = effect per level; cost: "pct" = 1 point for levels
## 1-10, then 2; a number = flat cost per level; an array = cost per level.
## max 0 = no cap ("start" is capped at half the best stage).
const REBIRTH_ORDER: Array[String] = ["atk", "hp", "gold", "exp", "start", "cd", "camp", "keep"]
const REBIRTH_SHOP := {
	"atk": {"name": "화력", "per": 0.10, "cost": "pct", "max": 0, "fmt": "화력 +%d%%"},
	"hp": {"name": "체력", "per": 0.10, "cost": "pct", "max": 0, "fmt": "체력 +%d%%"},
	"gold": {"name": "골드 획득", "per": 0.10, "cost": "pct", "max": 0, "fmt": "골드 +%d%%"},
	"exp": {"name": "경험치", "per": 0.10, "cost": "pct", "max": 0, "fmt": "경험치 +%d%%"},
	"start": {"name": "시작 스테이지", "per": 5, "cost": 3, "max": 0, "fmt": "%s에서 시작"},
	"cd": {"name": "스킬 쿨타임", "per": 0.02, "cost": 1, "max": 15, "fmt": "쿨타임 -%d%%"},
	"camp": {"name": "드론 시작 레벨", "per": 1, "cost": 1, "max": 20, "fmt": "드론·실드 +%d레벨로 시작"},
	"keep": {"name": "보관함", "per": 1, "cost": [15, 30], "max": 2, "fmt": "장비 %d개 유지"},
}


## Points a rebirth gives: (best stage of this run / 10)^2.
static func rebirth_points(max_stage: int) -> int:
	return 0 if max_stage < REBIRTH_FROM else int(pow(max_stage / 10.0, 2))


## Cost of the next level of a shop entry (lv = levels owned).
static func rebirth_cost(key: String, lv: int) -> int:
	var c: Variant = REBIRTH_SHOP[key]["cost"]
	if c is Array:
		return int(c[mini(lv, c.size() - 1)])
	if c is String:
		return 1 if lv < 10 else 2
	return int(c)


## The shop line for a level: "화력 +30%".
static func rebirth_effect_text(key: String, lv: int) -> String:
	var e: Dictionary = REBIRTH_SHOP[key]
	var v: float = float(e["per"]) * lv
	match key:
		"atk", "hp", "gold", "exp", "cd":
			return e["fmt"] % roundi(v * 100.0)
		"start":
			return e["fmt"] % stage_label(1 + int(v))
	return e["fmt"] % int(v)


static func boss_damage(stage: int) -> float:
	return 15.0 * pow(1.13, stage - 1) * (1.0 + (stage - 1) / 20.0) * (1.0 + early_hump(stage) * EARLY_HUMP_BOSS * EARLY_HUMP_BITE) * late_ease(stage)


static func base_attack(level: int) -> float:
	return 10.0 * pow(1.08, level - 1)


static func base_hp(level: int) -> float:
	return 100.0 * pow(1.08, level - 1)


static func equip_cost(current_level: int) -> float:
	return 20.0 * pow(1.15, current_level)


## Stage 1..10 is chapter 1, 11..20 chapter 2, and so on.
static func chapter(stage: int) -> int:
	return (stage - 1) / STAGES_PER_CHAPTER + 1


static func stage_label(stage: int) -> String:
	return "%d-%d" % [chapter(stage), (stage - 1) % STAGES_PER_CHAPTER + 1]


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
	"wall": "에너지 실드",
	"turret": "전투 드론",
	"mine": "미사일",
	"wire": "전기 충격",
}
## Stage number at which each defense unlocks: early, so the first
## floors already need them (이드: defenses felt useless).
## Drones come before their abilities (전기 충격, 미사일), 12-23.
const DEFENSE_UNLOCK := {"wall": 1, "turret": 3, "wire": 5, "mine": 8}
const DEFENSE_BASE_COST := {"wall": 60.0, "wire": 120.0, "turret": 250.0, "mine": 500.0}
const DEFENSE_COST_GROWTH := 1.20
# --- 진지 진형 (camp formations) ------------------------------------------------
# The 진지 is one of a few ready-made formations, picked with one tap and
# set up the same way on every floor, turned toward where the zombies come
# from. Cells are "i,j" around the survivor: i left to right, j front
# (zombie side, negative) to back; the survivor stands on CAMP_HERO.
const CAMP_HERO := Vector2i(0, 1)
## World distance between formation cells.
const CAMP_CELL := 46.0
const FORMATION_ORDER: Array[String] = ["front", "turrets", "mines", "ring"]
const FORMATIONS := {
	"front": {"name": "전면 방어", "tip": "앞을 두껍게 막기", "from": 1, "cells": {
		"-1,0": "wall", "0,0": "wall", "1,0": "wall",
		"-1,-1": "wire", "0,-1": "wire", "1,-1": "wire",
		"1,1": "turret", "0,-2": "mine", "-1,-2": "mine", "1,-2": "mine"}},
	"turrets": {"name": "드론 중심", "tip": "드론 화력 2배로 양옆 제압", "from": 10, "cells": {
		"-1,0": "turret", "1,0": "turret", "0,0": "wall", "-1,1": "wall", "1,1": "wall",
		"0,-1": "wire", "-1,-2": "mine", "1,-2": "mine"}},
	"mines": {"name": "미사일 중심", "tip": "미사일을 자주 쏴요", "from": 15, "cells": {
		"0,0": "wall", "-1,0": "wall", "0,-1": "wire", "1,1": "turret",
		"-1,-2": "mine", "0,-2": "mine", "1,-2": "mine", "-2,-1": "mine", "2,-1": "mine"}},
	"ring": {"name": "사방 방어", "tip": "어느 쪽에서 와도 버티기", "from": 20, "cells": {
		"0,0": "wall", "-1,1": "wall", "1,1": "wall", "0,2": "wall",
		"-1,0": "turret", "1,2": "turret", "0,-1": "wire", "-1,2": "mine"}},
}
## Where each formation cell really stands, as [angle°, distance px] from
## the survivor: angle 0 = straight at the zombies, + = to the right, 180 =
## behind. The cells above stay the formation's grid (menu rows, counts).
## The shield panels (walls) join into one curved arc (25° apart at 100 px =
## one piece width), combat drones (turrets) hover at the survivor's
## shoulders. Wire and mine cells no longer set anything out (drone abilities).
const FORMATION_SPOTS := {
	"front": {
		"-1,0": [-25, 100], "0,0": [0, 100], "1,0": [25, 100],
		"-1,-1": [-17.5, 152], "0,-1": [0, 152], "1,-1": [17.5, 152],
		"1,1": [72, 52],
		"-1,-2": [-24, 196], "0,-2": [0, 214], "1,-2": [24, 196]},
	"turrets": {
		"-1,0": [-72, 52], "1,0": [72, 52],
		"0,0": [0, 100], "-1,1": [-25, 100], "1,1": [25, 100],
		"0,-1": [0, 150],
		"-1,-2": [-13, 196], "1,-2": [13, 206]},
	"mines": {
		"-1,0": [-12.7, 100], "0,0": [12.7, 100],
		"0,-1": [0, 150], "1,1": [72, 52],
		"-1,-2": [-30, 192], "0,-2": [-10, 212], "1,-2": [10, 192],
		"-2,-1": [30, 212], "2,-1": [0, 236]},
	"ring": {
		"0,0": [0, 100], "-1,1": [-25, 100], "1,1": [25, 100], "0,2": [180, 90],
		"-1,0": [-72, 52], "1,2": [72, 52],
		"0,-1": [0, 150], "-1,2": [-150, 125]},
}


## A formation cell's spot around the survivor (front = -y) and the turn
## that makes a piece there face away from the survivor.
static func camp_spot(form: String, cell: String) -> Dictionary:
	var spots: Dictionary = FORMATION_SPOTS.get(form, {})
	if spots.has(cell):
		var a := deg_to_rad(float(spots[cell][0]))
		var r := float(spots[cell][1])
		return {"pos": Vector2(sin(a), -cos(a)) * r, "face": a}
	var c := camp_cell(cell) - CAMP_HERO
	var face := 0.0
	if absi(c.x) > absi(c.y):
		face = signf(c.x) * PI / 2.0
	elif c.y > 0:
		face = PI
	return {"pos": Vector2(c) * CAMP_CELL, "face": face}


## 전투 드론 (12-23): how many fly is set by the drone grade (its look tier,
## Lv.1/5/10/20/40 = grade 1..5 -> 1, 1, 2, 2, 3 drones); where they hover is
## set by the formation, as [angle°, px] slots around the survivor like
## FORMATION_SPOTS. The formation's "turret" cells stay its firepower budget:
## all drones together fire as much as that many turrets did.
const DRONE_STEPS := [5, 10, 20, 40]
const DRONE_COUNTS := [1, 1, 2, 2, 3]
const DRONE_SPOTS := {
	"front": [[72, 52], [-72, 52], [-115, 64]],
	"turrets": [[-80, 54], [80, 54], [-115, 64]],
	"mines": [[72, 52], [-72, 52], [-115, 64]],
	"ring": [[-90, 52], [90, 52], [115, 64]],
}


static func drone_count(level: int) -> int:
	if level <= 0:
		return 0
	var t := 0
	for s in DRONE_STEPS:
		if level >= s:
			t += 1
	return DRONE_COUNTS[t]


## Slot i of a formation's drones (front = -y), like camp_spot().
static func drone_spot(form: String, i: int) -> Vector2:
	var slots: Array = DRONE_SPOTS.get(form, DRONE_SPOTS["front"])
	var sl: Array = slots[i % slots.size()]
	var a := deg_to_rad(float(sl[0]))
	return Vector2(sin(a), -cos(a)) * float(sl[1])


## Each drone's share of one turret's fire, so the formation's total stays
## what its turret cells gave.
static func drone_fire_share(form: String, level: int) -> float:
	var n := drone_count(level)
	return float(formation_count(form, "turret")) / float(n) if n > 0 else 0.0


## Each wall piece holds this share of a full wall's durability.
const WALL_PIECE_HP := 0.5


static func formation_cells(key: String) -> Dictionary:
	return FORMATIONS.get(key, FORMATIONS["front"])["cells"]


## How many of a kind a formation sets out.
static func formation_count(key: String, kind: String) -> int:
	var n := 0
	for c in formation_cells(key).values():
		if c == kind:
			n += 1
	return n


## Level at which a kind's look changes next (0: no more), matching the
## 3D models' tiers.
static func defense_next_look(key: String, lv: int) -> int:
	var steps: Array = {"wall": [20], "wire": [], "turret": [5, 10, 20, 40], "mine": []}[key]
	for s in steps:
		if lv < int(s):
			return int(s)
	return 0


static func camp_cell(key: String) -> Vector2i:
	var p := key.split(",")
	return Vector2i(int(p[0]), int(p[1]))


## Behind a standing wall the survivor takes this much less damage.
const WALL_COVER_REDUCTION := 0.4
## Share of the wall's durability repaired per second when no zombie is coming.
const WALL_REPAIR_PER_SEC := 0.1

# --- Zombie kinds ------------------------------------------------------------
## Floor zombies besides the plain walker. Each kind shows up from its
## stage on, as this share of the floor, and one defense answers it.
const ZOMBIE_KINDS := {
	"walker": {"name": "워커", "hp": 1.0, "dmg": 1.0, "speed": 1.0, "wall_dmg": 1.0, "reward": 1.0, "from": 1, "share": 1.0},
	"runner": {"name": "러너", "hp": 0.6, "dmg": 0.8, "speed": 1.9, "wall_dmg": 1.0, "reward": 1.0, "from": 10, "share": 0.25,
		"tip": "빠른 좀비! 전기 충격으로 늦출 수 있어요"},
	"brute": {"name": "브루트", "hp": 4.0, "dmg": 2.0, "speed": 0.7, "wall_dmg": 2.5, "reward": 2.5, "from": 30, "share": 0.12,
		"tip": "실드를 부수는 덩치! 미사일로 잡으세요"},
	# Zone specials: only on a floor with that theme (THEME_SPECIAL).
	"shadow": {"name": "그림자", "hp": 0.8, "dmg": 1.4, "speed": 1.3, "wall_dmg": 1.0, "reward": 1.5, "from": 0, "share": 0.0,
		"tip": "정전 구역의 그림자! 가까이 와야 보여요. 헬멧이 기습을 막아줘요"},
	"bloater": {"name": "익사체", "hp": 2.6, "dmg": 0.8, "speed": 0.6, "wall_dmg": 1.5, "reward": 1.8, "from": 0, "share": 0.0,
		"tip": "침수 구역의 익사체! 가까이서 터지면 크게 다쳐요. 멀리서 잡으세요"},
	"burner": {"name": "불붙은 좀비", "hp": 0.9, "dmg": 1.2, "speed": 1.6, "wall_dmg": 3.0, "reward": 1.5, "from": 0, "share": 0.0,
		"fireproof": true, "tip": "화재 구역의 불붙은 좀비! 실드를 빨리 깎아요. 전기 충격으로 늦추세요"},
	# Floor kinds added by the zombie-variety pass (limits from the balance
	# thread: hp 0.5-4, speed 0.6-1.9, hp x speed <= 2.8, dmg 0.8-2,
	# reward = max(1, hp x 0.65), share <= 25%).
	"crawler": {"name": "크롤러", "hp": 0.5, "dmg": 0.8, "speed": 1.2, "wall_dmg": 1.0, "reward": 1.0, "from": 5, "share": 0.15,
		"tip": "가구 밑에서 기어 나와 실드 밑으로 파고들어요! 전기 충격을 맞으면 못 움직여요"},
	"spitter": {"name": "스피터", "hp": 0.9, "dmg": 1.0, "speed": 0.9, "wall_dmg": 1.0, "reward": 1.0, "from": 20, "share": 0.1,
		"tip": "멀리서 산성을 뱉어요! 레이저가 먼저 노리고, 초록 웅덩이는 피하세요"},
	"screamer": {"name": "비명꾼", "hp": 1.0, "dmg": 0.8, "speed": 1.1, "wall_dmg": 1.0, "reward": 1.0, "from": 40, "share": 0.05,
		"tip": "흰 원이 퍼지면 비명! 근처 좀비가 다 깨요. 2초 안에 쏘거나 숨으세요"},
	"riot": {"name": "방패 기동대", "hp": 1.8, "dmg": 1.2, "speed": 0.65, "wall_dmg": 1.5, "reward": 1.17, "from": 50, "share": 0.08,
		"shield": 0.6, "tip": "방패가 정면 총알을 막아요! 수류탄·미사일·드론으로 잡으세요"},
	"leaper": {"name": "점퍼", "hp": 0.8, "dmg": 1.6, "speed": 1.3, "wall_dmg": 1.0, "reward": 1.0, "from": 60, "share": 0.08,
		"tip": "빨간 화살표가 보이면 뛰어들어요! 웅크릴 때 맞히면 멈춰요"},
	"brood": {"name": "번식체", "hp": 2.6, "dmg": 1.0, "speed": 0.6, "wall_dmg": 1.0, "reward": 1.69, "from": 75, "share": 0.06,
		"tip": "죽으면 크롤러가 쏟아져요! 수류탄·미사일로 터뜨리면 덜 나와요"},
}
const ZOMBIE_KIND_ORDER: Array[String] = ["walker", "runner", "brute", "crawler", "spitter", "screamer", "riot", "leaper", "brood", "shadow", "bloater", "burner"]
## Floor kinds in the order zombie_kind_for rolls them.
const FLOOR_KINDS: Array[String] = ["brute", "runner", "crawler", "spitter", "screamer", "riot", "leaper", "brood"]

## Spitter: stops this far off and spits acid every SPIT_EVERY seconds;
## the puddle burns (share of max health per second) and slows.
const SPIT_RANGE := 260.0
const SPIT_EVERY := 2.8
const SPIT_FLIGHT := 0.55
const ACID_RADIUS := 46.0
const ACID_TIME := 3.0
const ACID_HERO_DPS := 0.04
const ACID_SLOW := 0.5
## Screamer: keeps its distance, winds up, then wakes every zombie this
## close and speeds them up for a while.
const SCREAM_RANGE := 380.0
const SCREAM_KEEP := 300.0
const SCREAM_WINDUP := 2.0
const SCREAM_REACH := 650.0
const SCREAM_BOOST := 1.3
const SCREAM_BOOST_TIME := 5.0
const SCREAM_COOLDOWN := 9.0
## Leaper: crouches (red arrow), then jumps over wire and wall onto the survivor.
const LEAP_MIN := 140.0
const LEAP_MAX := 330.0
const LEAP_CROUCH := 0.8
const LEAP_TIME := 0.45
const LEAP_COOLDOWN := 6.0
## Brood: crawlers that pour out when it dies (fewer when blown up).
const BROOD_SPAWN := 4
const BROOD_SPAWN_BLAST := 2
const BROOD_CHILD_REWARD := 0.3
## Riot shield: blocks this share of shots from the front (within the angle).
const SHIELD_ANGLE := 1.05
## Elite (변이) prefix: any light floor zombie may carry one from ELITE_FROM.
const ELITE_FROM := 35
const ELITE_KINDS: Array[String] = ["walker", "runner", "crawler", "spitter", "leaper"]
const ELITE_TYPES := {
	"fast": {"name": "빠른", "speed": 1.4, "hp": 1.2},
	"tough": {"name": "단단한", "speed": 1.0, "hp": 2.5},
	"regen": {"name": "재생하는", "speed": 1.0, "hp": 1.6, "regen": 0.03},
}
const ELITE_REWARD := 3.0
const ELITE_GEAR_CHANCE := 0.2


## Share of floor zombies that are elite at a stage (3% at 35 -> 10% at 100).
static func elite_chance(stage: int) -> float:
	if stage < ELITE_FROM:
		return 0.0
	return clampf(0.03 + 0.07 * float(stage - ELITE_FROM) / 65.0, 0.0, 0.1)
## Zone theme id (map side: FloorMap.hazard_at) -> its special zombie.
const THEME_SPECIAL := {"blackout": "shadow", "flood": "bloater", "fire": "burner"}
const THEME_SPECIAL_SHARE := 0.25
## A shadow can't be seen (or shot) from further than this.
const SHADOW_REVEAL := 170.0
## A bloater bursts when it dies: everything this close takes its hit x3.
const BLOATER_BURST_RADIUS := 110.0
const BLOATER_BURST_MULT := 3.0


static func zombie_fireproof(kind: String) -> bool:
	return bool(ZOMBIE_KINDS.get(kind, {}).get("fireproof", false))


## Pick a floor zombie's kind for this stage (r in 0..1); on a themed
## floor a share of them are the theme's special kind.
static func zombie_kind_for(stage: int, r: float, theme := "") -> String:
	if THEME_SPECIAL.has(theme):
		if r < THEME_SPECIAL_SHARE:
			return THEME_SPECIAL[theme]
		r = (r - THEME_SPECIAL_SHARE) / (1.0 - THEME_SPECIAL_SHARE)
	var acc := 0.0
	for key in FLOOR_KINDS:
		var k: Dictionary = ZOMBIE_KINDS[key]
		if stage >= int(k["from"]):
			acc += float(k["share"])
			if r < acc:
				return key
	return "walker"

const ZOMBIE_ATTACK_INTERVAL := 1.2
const HERO_REGEN_PER_SEC := 0.005
const WALL_REBUILD_SEC := 8.0
const WALL_REBUILD_RATIO := 0.4
const TURRET_INTERVAL := 0.6
## Mines sit on the routes in (one per route, up to this many) and are
## dug in again this long after going off.
const MINE_SPOTS := 3
const MINE_REARM := 10.0

## Agent skills (bottom-left buttons; idle mode uses them by itself).
const AGENT_SKILLS := {
	"grenade": {"name": "수류탄", "cd": 15.0, "unlock": 1, "desc": "몰려 있는 좀비에게 폭발 (화력 x4)"},
	"aid": {"name": "응급처치", "cd": 30.0, "unlock": 2, "desc": "체력 35% 회복"},
	"decoy": {"name": "소음 미끼", "cd": 20.0, "unlock": 4, "desc": "삑삑대는 미끼로 주변 좀비를 5초간 끌어모음"},
	"focus": {"name": "집중 사격", "cd": 25.0, "unlock": 6, "desc": "6초 동안 연사 1.6배"},
	"hide": {"name": "숨기", "cd": 40.0, "unlock": 3, "manual": true, "desc": "어두운 곳의 벽 구석이나 큰 가구 옆에서 웅크리면 좀비가 못 보고 지나침"},
}
const AGENT_SKILL_ORDER: Array[String] = ["grenade", "aid", "hide", "decoy", "focus"]
## Hiding: chasers walk to where they last saw the survivor, look around
## and give up; only one that comes this close still finds them (further
## out in the open than beside a wall or furniture).
const HIDE_TIME := 5.0
const HIDE_TIME_MAX := 9.0
const HIDE_REVEAL_COVER := 45.0
const HIDE_REVEAL_OPEN := 85.0
const HIDE_COVER_DIST := 70.0
## A hiding spot is a dark room's corner or the side of big furniture;
## the survivor must stand within this of one to hide.
const HIDE_SPOT_RANGE := 48.0
const HIDE_SPOT_INSET := 30.0
const HIDE_SEARCH_STOP := 110.0
const HIDE_SEARCH_TIME := 1.6
const GRENADE_RANGE := 300.0
const GRENADE_RADIUS := 110.0
const GRENADE_MULT := 4.0
## Noise decoy: thrown up the main approach, pulls zombies around it.
const DECOY_THROW := 210.0
const DECOY_RADIUS := 330.0
const DECOY_TIME := 5.0
const FOCUS_TIME := 6.0
const FOCUS_RATE := 1.6
const AID_HEAL := 0.35
const MINE_RADIUS := 90.0
## Drone abilities (12-23, were the wire belt and the mines): 전기 충격 every
## ZAP_EVERY s on the biggest bunch within ZAP_RANGE of the survivor, slowing
## those within ZAP_RADIUS for ZAP_SLOW_SEC (wire_slow/wire_ratio by level);
## 미사일 at the biggest bunch within MISSILE_RANGE, bursting after
## MISSILE_FLIGHT with the mine blast, as often as the formation's mine cells
## used to rearm (missile_every).
const ZAP_EVERY := 3.0
const ZAP_RANGE := 240.0
const ZAP_RADIUS := 75.0
const ZAP_SLOW_SEC := 2.5
const MISSILE_RANGE := 340.0
const MISSILE_FLIGHT := 0.55


static func missile_every(form: String) -> float:
	# x2 (밸런스 bot 12-23): missiles at the old rearm pace made stage 70
	# 3.2 h -> 2.4 h; doubled it is back to 3.1 h.
	return 2.0 * MINE_REARM / float(maxi(formation_count(form, "mine"), 1))

## Boss types alternate: tanks need firepower (turret, mines),
## chargers need survival (wall, wire).
const BOSS_TANK := {"name": "탱커", "hp": 1.4, "atk": 0.8}
const BOSS_CHARGER := {"name": "돌격", "hp": 0.85, "atk": 1.0}
## The final boss (stage 100, then every 100th stage): its own look and
## three phases of telegraphed attacks (red circles on the floor that
## fill up before they hit). Same hp as the charger it replaces; its
## plain swing is softer because the patterns carry the danger.
const BOSS_FINAL := {"name": "감염 군주", "hp": 0.8, "atk": 0.9}
## Phases by hp left: 1 slam, 2 (+ roar summons, acid barrage),
## 3 (enraged: faster, + charge).
const FINAL_PHASE2 := 0.66
const FINAL_PHASE3 := 0.33
## 내려찍기: a circle on the survivor, hits after the windup.
const SLAM_RADIUS := 95.0
const SLAM_WINDUP := 1.1
const SLAM_DMG := 1.6
## 산성 포격: three circles around the survivor, acid stays after.
const BARRAGE_COUNT := 3
const BARRAGE_RADIUS := 62.0
const BARRAGE_WINDUP := 1.3
const BARRAGE_DMG := 0.8
## 돌진: a lane of circles toward the survivor, then a fast dash.
const CHARGE_RADIUS := 58.0
const CHARGE_WINDUP := 0.9
const CHARGE_TIME := 0.45
const CHARGE_DMG := 2.0
## Seconds between patterns, by phase (1..3).
const FINAL_PATTERN_GAP: Array[float] = [4.2, 3.4, 2.6]
## Roar at the start of phase 2 and 3: this many zombies join.
const FINAL_SUMMON := 4
## Phase 3: moves and swings faster.
const FINAL_RAGE_SPEED := 1.4
const FINAL_RAGE_ATTACK := 0.7


static func defense_cost(key: String, current_level: int) -> float:
	return float(DEFENSE_BASE_COST[key]) * pow(DEFENSE_COST_GROWTH, current_level)


static func is_final_stage(stage: int) -> bool:
	return stage > 0 and stage % FINAL_STAGE == 0


static func boss_type(stage: int) -> Dictionary:
	if is_final_stage(stage):
		return BOSS_FINAL
	return BOSS_TANK if stage % 2 == 1 else BOSS_CHARGER


static func zombie_damage(stage: int) -> float:
	return 4.0 * pow(1.13, stage - 1) * (1.0 + (stage - 1) / 20.0) * early_ramp(stage) * early_bite(stage) * late_ease(stage)


## Wall durability as a share of the survivor's max health.
static func wall_hp_ratio(level: int) -> float:
	return 0.3 + 0.05 * level


## Turret damage per second as a share of the survivor's damage per second.
## It covers the flanks: zombies away from the survivor's line of fire first.
static func turret_ratio(level: int) -> float:
	return 0.6 + 0.02 * level


## Mine blast damage as a multiple of the survivor's firepower.
static func mine_mult(level: int) -> float:
	return 4.0 + 0.2 * level


static func wire_slow(level: int) -> float:
	return minf(0.4 + 0.01 * level, 0.65)


## Wire damage per second as a share of the survivor's damage per second.
static func wire_ratio(level: int) -> float:
	return 0.25 + 0.01 * level


# --- Codex and achievements (the survivor's lifetime record) ------------------
## Codex entries for zombies: the floor kinds, then the two boss types.
const CODEX_ZOMBIES: Array[String] = ["walker", "runner", "brute", "crawler", "spitter", "screamer", "riot", "leaper", "brood", "elite", "shadow", "bloater", "burner", "boss_tank", "boss_charger", "boss_final"]
const CODEX_BOSS_NAMES := {"boss_tank": "탱커형 보스", "boss_charger": "돌격형 보스", "boss_final": "감염 군주", "elite": "변이 엘리트"}
## Kills for each star of a zombie entry (the first star = found).
const CODEX_KILL_STARS: Array[int] = [1, 50, 500, 5000]
const CODEX_BOSS_STARS: Array[int] = [1, 10, 50, 200]
## Each zombie star adds this much 화력, for good.
const CODEX_ATK_PER_STAR := 0.005
## Gear entries: each gun type and armor piece, by the best grade found.
const CODEX_GEAR: Array[String] = ["gun:pistol", "gun:smg", "gun:rifle", "gun:shotgun", "gun:lmg", "gun:sniper", "gun:flame", "gun:gl", "helmet", "shoulder", "armor", "hands", "knee", "boots"]
## Each grade step found (F counts 1 .. SSS 9) adds this much 체력.
const CODEX_HP_PER_GRADE := 0.003

## Achievements: a stat climbs through tiers; each tier pays scrap once.
## stat: kills / bosses / merges / level / stage / grade (best gear grade
## index) / found (zombie kinds found).
const ACHIEVEMENTS := [
	{"id": "kills", "name": "좀비 사냥꾼", "desc": "좀비 %s마리 처치", "stat": "kills",
		"tiers": [100, 1000, 5000, 20000, 100000], "scrap": [10, 30, 80, 200, 500]},
	{"id": "stage", "name": "더 깊이", "desc": "스테이지 %s 도달", "stat": "stage",
		"tiers": [5, 11, 21, 36, 51, 76, 100], "scrap": [10, 20, 40, 80, 150, 250, 400]},
	{"id": "bosses", "name": "보스 사냥", "desc": "보스 %s번 처치", "stat": "bosses",
		"tiers": [1, 10, 30, 60, 100], "scrap": [10, 30, 60, 120, 250]},
	{"id": "level", "name": "베테랑 요원", "desc": "레벨 %s 달성", "stat": "level",
		"tiers": [10, 20, 30, 50, 80], "scrap": [10, 30, 60, 120, 250]},
	{"id": "merges", "name": "합성 장인", "desc": "장비 합성 %s번", "stat": "merges",
		"tiers": [1, 5, 20, 50], "scrap": [10, 30, 80, 200]},
	{"id": "grade", "name": "명품 수집가", "desc": "%s등급 장비 얻기", "stat": "grade",
		"tiers": [2, 4, 6, 8], "scrap": [20, 60, 150, 400]},
	{"id": "found", "name": "좀비 연구가", "desc": "도감 좀비 %s종 발견", "stat": "found",
		"tiers": [3, 6, 8], "scrap": [20, 60, 150]},
]


static func codex_stars(entry: String, kills: int) -> int:
	var steps: Array[int] = CODEX_BOSS_STARS if entry.begins_with("boss_") or entry == "elite" else CODEX_KILL_STARS
	var n := 0
	for t in steps:
		if kills >= t:
			n += 1
	return n


static func codex_name(entry: String) -> String:
	if CODEX_BOSS_NAMES.has(entry):
		return CODEX_BOSS_NAMES[entry]
	if entry.begins_with("gun:"):
		return str(WEAPONS[entry.substr(4)]["name"])
	if ZOMBIE_KINDS.has(entry):
		return str(ZOMBIE_KINDS[entry]["name"])
	return str(ITEM_NAMES.get(entry, entry))



# --- Stakes: 회수 배낭 / 갈림길 / 포위전 (이드 chose B, 2026-12-21) -------------

## From this max stage on, floor loot goes into the backpack first and the
## crossroads and sieges appear (the first chapter teaches the game).
const PACK_FROM := 11
## The backpack is secured when the boss of a stage divisible by this is beaten.
const PACK_SECURE_EVERY := 5
## Share of the backpack lost when the survivor goes down.
const PACK_LOSS := 0.5
## Crossroads before these stages of a chapter (x-3, x-7).
const CROSS_AT := [3, 7]
## Seconds the crossroads card waits before it picks the auto choice.
const CROSS_WAIT := 8.0
## 감염 구역 (the risky road): tougher and busier, three times the loot.
## Toned down 2026-12-21 (bot: 1.3/1.25/2.0 walled every risky floor 15-70 min).
const DANGER := {"reward": 3.0, "hp": 1.15, "dmg": 1.1, "wake": 1.5, "elite": 0.15, "gear_chance": 0.06}
## 포위전: the last stage of a chapter (not the final boss) holds a siege
## between the floor and the boss: waves from far rooms, all charging.
const SIEGE_TIME := 90.0
const SIEGE_WAVES := [0.0, 30.0, 60.0]
const SIEGE_WAVE_SIZE := [8, 11, 14]
const SIEGE_MAX_ALIVE := 20
## Bonus gold for holding out, in floor-zombie kills.
const SIEGE_BONUS_KILLS := 20.0


static func pack_active(max_stage: int) -> bool:
	return max_stage >= PACK_FROM


static func is_cross_stage(stage: int) -> bool:
	return (stage - 1) % STAGES_PER_CHAPTER + 1 in CROSS_AT


static func is_siege_stage(stage: int) -> bool:
	return stage % STAGES_PER_CHAPTER == 0 and stage != FINAL_STAGE and stage >= PACK_FROM


static func is_safe_house(stage: int) -> bool:
	return stage % PACK_SECURE_EVERY == 0


## Stages until the next safe house (0 = this stage's boss secures it).
static func to_safe_house(stage: int) -> int:
	return (PACK_SECURE_EVERY - stage % PACK_SECURE_EVERY) % PACK_SECURE_EVERY


## How far in front of a cover piece a zombie starts going for it.
const COVER_BLOCK_DEPTH := 110.0


## Wall.blocks in the piece's own frame (front = -y): in front, within its
## width, and close (far zombies path to the survivor; see Wall.blocks).
static func cover_blocks(local: Vector2, half_width: float) -> bool:
	return absf(local.x) <= half_width + 4.0 and local.y < 0.0 and local.y > -COVER_BLOCK_DEPTH
