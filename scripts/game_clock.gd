class_name GameClock
extends RefCounted
## A game clock that never runs backwards.
##
## Offline rewards and the daily reset used the phone's clock directly, so
## moving the clock forward paid out hours of hunting or a week of
## attendance in a minute. A phone offers no trusted time without a server,
## so instead the game's time is the latest time it has ever seen: if the
## phone's clock is set back, game time stays where it was until the real
## time catches up. Moving the clock forward, collecting, and moving it back
## therefore only borrows: the game waits out the same span before anything
## (offline reward, new day) pays again. Changing the time zone does not
## touch this (unix time).
##
## State lives in user://clock.json so a rebirth or a lost save keeps it.

const PATH := "user://clock.json"
## Saves "last seen" at most this often (seconds of game time).
const SAVE_EVERY := 30
## Longest the game clock waits after the phone clock is set back. An
## honest phone whose clock was wrong is held at most a day; a cheater
## gains at most what a day of real play would give anyway.
const MAX_FREEZE := 24 * 3600

static var _loaded := false
static var _last := 0
static var _saved_last := 0
## Tests set this to fake the phone's clock (-1 = real clock).
static var fake_system := -1
## Tests turn this off so they never touch the real file.
static var persist := true


static func system_unix() -> int:
	return fake_system if fake_system >= 0 else int(Time.get_unix_time_from_system())


## Game time in unix seconds: the phone's clock, but never less than the
## latest value handed out.
static func now() -> int:
	_ensure_loaded()
	var t := system_unix()
	if _last - t > MAX_FREEZE:
		_last = t + MAX_FREEZE
		_save()
	if t > _last:
		_last = t
		if _last - _saved_last >= SAVE_EVERY:
			_save()
	return _last


## Records a game time read from a save (keeps an old save's time honest
## the first time this clock runs).
static func note_seen(t: int) -> void:
	_ensure_loaded()
	if t > _last:
		_last = t
	now()


## Seconds the phone's clock is behind game time (0 normally; above 0
## after the clock was set back, until real time catches up).
static func debt() -> int:
	_ensure_loaded()
	return maxi(0, _last - system_unix())


## Local date and time for the game clock (daily reset, attendance).
static func local_datetime() -> Dictionary:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_dict_from_unix_time(now() + bias)


static func flush() -> void:
	if _loaded:
		_save()


## Test helper: forget everything.
static func reset(last := 0) -> void:
	_loaded = true
	_last = last
	_saved_last = last


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not persist:
		return
	var d: Variant = SafeFile.read_json(PATH)
	if d is Dictionary:
		_last = maxi(0, int(d.get("last", 0)))
		_saved_last = _last


static func _save() -> void:
	_saved_last = _last
	if persist:
		SafeFile.write_json(PATH, {"last": _last})
