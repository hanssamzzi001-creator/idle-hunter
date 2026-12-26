extends Node
## Sound: a small pool of effect players plus one music player, on their
## own buses so the 설정 sliders set them. All files are CC0 (see
## assets/audio/LICENSES.md), short mono OGG to stay light on phones.
##
## Sfx.play("shot_rifle") from anywhere; the same sound is never started
## again within its gap (a horde dying at once stays one clean sound).

const DIR := "res://assets/audio/"
const POOL := 10

## name -> [files (one is picked at random), volume dB, minimum gap s]
const SOUNDS := {
	"shot_pistol": [["pistol1", "pistol2"], -6.0, 0.05],
	"shot_smg": [["smg1", "smg2"], -9.0, 0.05],
	"shot_rifle": [["rifle1", "rifle2"], -7.0, 0.05],
	"shot_shotgun": [["shotgun1"], -5.0, 0.08],
	"shot_sniper": [["sniper1"], -4.0, 0.1],
	"shot_lmg": [["lmg1", "lmg2"], -10.0, 0.05],
	"shot_flame": [["flame1"], -12.0, 0.25],
	"shot_gl": [["gl1"], -6.0, 0.1],
	"reload": [["reload1", "reload2"], -8.0, 0.3],
	"boom": [["boom1"], -4.0, 0.12],
	"zombie_alert": [["zgroan1", "zgroan2", "zgroan3", "zgroan4"], -10.0, 0.9],
	"zombie_die": [["zdie1", "zdie2", "zdie3"], -12.0, 0.15],
	"hurt": [["hurt1"], -6.0, 0.35],
	"coin": [["coin1", "coin2"], -16.0, 0.12],
	"level_up": [["levelup"], -6.0, 0.5],
	"boss": [["boss"], -4.0, 2.0],
	"clear": [["clear"], -6.0, 1.0],
	"drop": [["drop"], -8.0, 0.3],
	"reward": [["reward"], -6.0, 0.2],
	"click": [["click"], -12.0, 0.05],
	"skill": [["skill"], -8.0, 0.1],
	# 12-26: drones, shield, survivor down, menus, one sound per skill.
	# Drones fire all fight long: quiet and at most ~8 starts a second in all.
	"drone_shot": [["drone1", "drone2"], -18.0, 0.12],
	"zap": [["zap1"], -10.0, 0.4],
	"missile": [["missile1"], -10.0, 0.3],
	"shield_hit": [["shield_hit1", "shield_hit2"], -16.0, 0.25],
	"shield_break": [["shield_break"], -7.0, 0.5],
	"down": [["down"], -4.0, 1.0],
	"upgrade": [["upgrade"], -8.0, 0.08],
	"merge": [["merge"], -6.0, 0.3],
	"sk_grenade": [["sk_grenade"], -8.0, 0.1],
	"sk_aid": [["sk_aid"], -6.0, 0.1],
	"sk_decoy": [["sk_decoy"], -8.0, 0.1],
	"sk_focus": [["sk_focus"], -9.0, 0.1],
	"sk_hide": [["sk_hide"], -6.0, 0.1],
}
const MUSIC := {"field": "music_field", "boss": "music_boss"}

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _cache := {}
var _music: AudioStreamPlayer
var _music_key := ""
var _music_tween: Tween
var _sfx_bus := 0
var _music_bus := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sfx_bus = _bus("SFX")
	_music_bus = _bus("Music")
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	apply_volumes()
	# Every button clicks, unless it makes its own sound (meta "no_click").
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is BaseButton and not n.has_meta("no_click"):
			n.pressed.connect(func() -> void:
				if not n.has_meta("no_click"):
					play("click")))


func _bus(bus_name: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	return i


func apply_volumes() -> void:
	var s := get_node_or_null("/root/Settings")
	if s == null:
		return
	_set_bus(_sfx_bus, s.sfx)
	_set_bus(_music_bus, s.music)


func _set_bus(i: int, v: float) -> void:
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


func _stream(file: String) -> AudioStream:
	if not _cache.has(file):
		var path := DIR + file + ".ogg"
		_cache[file] = load(path) if ResourceLoader.exists(path) else null
	return _cache[file]


## Play an effect by name; vol_db adds to its own level.
func play(sound: String, vol_db := 0.0, pitch_jitter := 0.06) -> void:
	if DisplayServer.get_name() == "headless" or not SOUNDS.has(sound):
		return
	var spec: Array = SOUNDS[sound]
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(sound, -9.0)) < float(spec[2]):
		return
	_last[sound] = now
	var files: Array = spec[0]
	var st := _stream(files[randi() % files.size()])
	if st == null:
		return
	# Take a free player, else the oldest one.
	var p: AudioStreamPlayer = null
	for i in POOL:
		var c := _players[(_next + i) % POOL]
		if not c.playing:
			p = c
			break
	if p == null:
		p = _players[_next]
	_next = (_next + 1) % POOL
	p.stream = st
	p.volume_db = float(spec[1]) + vol_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## Switch the background music ("field" / "boss" / "" for none) with a
## short fade.
func music(key: String) -> void:
	if key == _music_key or DisplayServer.get_name() == "headless":
		return
	_music_key = key
	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween()
	if _music.playing:
		_music_tween.tween_property(_music, "volume_db", -40.0, 0.6)
	_music_tween.tween_callback(func() -> void:
		_music.stop()
		var st: AudioStream = _stream(MUSIC[key]) if MUSIC.has(key) else null
		if st:
			if "loop" in st:
				st.loop = true
			_music.stream = st
			_music.volume_db = -40.0
			_music.play()
			create_tween().tween_property(_music, "volume_db", -8.0, 1.2))
