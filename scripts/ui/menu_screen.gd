class_name MenuScreen
extends Control
## A full-screen menu over the battle (below the top status bar), with the
## big action button and the round close button in the bottom thumb zone.

signal close_requested

const TOP := 110.0  # Battle.AREA_TOP

var action: Button
var close_button: Button


func _init() -> void:
	position = Vector2(0, TOP)
	size = Vector2(720, 1280 + UiKit.EXTRA_H - TOP)
	clip_contents = true
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	action = Button.new()
	UiKit.place(action, Vector2(40, 1040 + UiKit.EXTRA_H), Vector2(500, 100))
	UiKit.style_button(action, UiKit.ACCENT, 50)
	action.add_theme_font_size_override("font_size", 30)
	add_child(action)
	close_button = Button.new()
	close_button.icon = UiKit.icon("x", 54)
	close_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(close_button, Vector2(570, 1030 + UiKit.EXTRA_H), Vector2(120, 120))
	UiKit.style_button(close_button, Color("26262c"), 60)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	add_child(close_button)


## Screen y from the game's 1280-high layout.
func at(x: float, y_screen: float) -> Vector2:
	return Vector2(x, y_screen - TOP)


func refresh() -> void:
	pass


## A tab header: plain labels, the active one red with an underline.
func make_tabs(names: Array, y_screen: float, on_pick: Callable) -> Array[Button]:
	var out: Array[Button] = []
	var w := 150.0
	var x0 := 360.0 - w * names.size() / 2.0
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.flat = true
		b.add_theme_font_size_override("font_size", 30)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		UiKit.place(b, at(x0 + i * w, y_screen), Vector2(w, 60))
		b.pressed.connect(on_pick.bind(i))
		add_child(b)
		var bar := ColorRect.new()
		bar.color = UiKit.ACCENT
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(bar, Vector2(w / 2.0 - 24, 56), Vector2(48, 4))
		b.add_child(bar)
		out.append(b)
	return out


func style_tabs(tabs: Array[Button], active: int) -> void:
	for i in tabs.size():
		var on := i == active
		tabs[i].add_theme_color_override("font_color", UiKit.ACCENT if on else UiKit.DIM)
		tabs[i].add_theme_color_override("font_hover_color", UiKit.ACCENT if on else UiKit.WHITE)
		tabs[i].get_child(0).visible = on


## A square tile with an icon, name and level: tap to select.
func make_tile(icon_name: String, sz: Vector2) -> Dictionary:
	var b := Button.new()
	b.size = sz
	b.icon = UiKit.icon(icon_name, 56)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_constant_override("line_spacing", -4)
	return {"button": b}


func style_tile(b: Button, selected: bool) -> void:
	for state in ["normal", "hover", "pressed"]:
		var sb := UiKit.box(UiKit.TILE, 18, 10, 2 if not selected else 3, UiKit.ACCENT if selected else UiKit.LINE)
		sb.content_margin_top = 18
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", UiKit.WHITE)
