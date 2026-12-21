class_name TouchScroll
extends ScrollContainer
## A scroll box a thumb can drag from anywhere, buttons included.
##
## Godot's ScrollContainer only drag-scrolls when the press reaches the
## container itself, but buttons (bag cells, filter chips) stop the press,
## so on a phone a list made of buttons would not move at all. Every
## button added inside is switched to MOUSE_FILTER_PASS: the button still
## sees the tap, the container also sees the drag, and once the finger
## travels past DEADZONE the container cancels the button press
## (NOTIFICATION_SCROLL_BEGIN), so a swipe never counts as a tap.
## With a mouse (PC browser, no touch screen) the same drag is done here,
## since Godot drag-scrolls only on touch screens.
##
## Menus rebuild their rows whenever the game state changes (every kill
## while the fight goes on behind the menu). Rebuilding under a finger
## frees the button it pressed and the drag dies, so main.gd holds menu
## refreshes while busy() is true: a finger is down on a scroll box or
## a fling is still gliding.

const DEADZONE := 14

var _m_down := false
var _m_from := Vector2.ZERO
var _m_start := Vector2.ZERO
var _m_dragging := false
## Scroll boxes with a finger down or a fling running, by instance id.
static var _busy := {}
## Scroll to restore once the content is laid out (see keep_vertical).
var _keep_v := -1


static func busy() -> bool:
	return not _busy.is_empty()


func _init() -> void:
	scroll_deadzone = DEADZONE
	scroll_started.connect(func() -> void: _set_busy("fling", true))
	scroll_ended.connect(func() -> void: _set_busy("fling", false))


func _set_busy(why: String, on: bool) -> void:
	var id := get_instance_id()
	var whys: Dictionary = _busy.get(id, {})
	if on:
		whys[why] = true
		_busy[id] = whys
	else:
		whys.erase(why)
		if whys.is_empty():
			_busy.erase(id)


## Put a rebuilt list back where the player left it. Setting
## scroll_vertical right away (or deferred) is clamped to 0 while the new
## rows have no size yet, so the list jumped to the top on every rebuild;
## this waits for the layout pass that gives the rows their height.
func keep_vertical(v: int) -> void:
	_keep_v = v
	scroll_vertical = v


## Where the list is, or where it is about to be put back.
func wanted_vertical() -> int:
	return _keep_v if _keep_v >= 0 else scroll_vertical


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _keep_v >= 0:
		scroll_vertical = _keep_v
		var bar := get_v_scroll_bar()
		if scroll_vertical == _keep_v or bar.max_value - bar.page >= _keep_v:
			_keep_v = -1


func _input(e: InputEvent) -> void:
	# Watch the finger before any button can take it.
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if not e.pressed:
			_set_busy("finger", false)
		elif is_visible_in_tree() and get_global_rect().has_point(e.position):
			_set_busy("finger", true)


func _enter_tree() -> void:
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	_pass_all(self)


func _exit_tree() -> void:
	_busy.erase(get_instance_id())
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is Control and is_ancestor_of(n):
		# Builders often set mouse_filter right after add_child; look later.
		_pass_one.call_deferred(n)


func _pass_one(n: Variant) -> void:
	if is_instance_valid(n) and n is Control and not n is ScrollBar and n.mouse_filter == Control.MOUSE_FILTER_STOP:
		n.mouse_filter = Control.MOUSE_FILTER_PASS


func _pass_all(n: Node) -> void:
	for c in n.get_children():
		if not c is ScrollBar:
			_pass_one(c)
			_pass_all(c)


func _gui_input(e: InputEvent) -> void:
	if DisplayServer.is_touchscreen_available():
		return  # the built-in drag (with fling) handles touch
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_m_down = true
			_m_dragging = false
			_m_from = e.global_position
			_m_start = Vector2(scroll_horizontal, scroll_vertical)
		else:
			if _m_dragging:
				accept_event()
				propagate_notification(NOTIFICATION_SCROLL_END)
				scroll_ended.emit()
			_m_down = false
			_m_dragging = false
	elif e is InputEventMouseMotion and _m_down:
		var d: Vector2 = e.global_position - _m_from
		if not _m_dragging:
			var h := horizontal_scroll_mode != SCROLL_MODE_DISABLED
			var v := vertical_scroll_mode != SCROLL_MODE_DISABLED
			if (h and absf(d.x) > DEADZONE) or (v and absf(d.y) > DEADZONE):
				_m_dragging = true
				propagate_notification(NOTIFICATION_SCROLL_BEGIN)
				scroll_started.emit()
		if _m_dragging:
			# global_position is in viewport pixels; undo any canvas scale.
			d /= get_global_transform_with_canvas().get_scale()
			if horizontal_scroll_mode != SCROLL_MODE_DISABLED:
				scroll_horizontal = int(_m_start.x - d.x)
			if vertical_scroll_mode != SCROLL_MODE_DISABLED:
				scroll_vertical = int(_m_start.y - d.y)
			accept_event()
