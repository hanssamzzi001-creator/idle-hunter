class_name DamagePopup
extends Label
## Floating number that pops, rises with ease-out, then fades.


static func spawn(parent: Node, at: Vector2, text_value: String, color: Color, big := false) -> void:
	var l := DamagePopup.new()
	l.text = text_value
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 48 if big else 32)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 10)
	l.size = Vector2(240, 64)
	l.pivot_offset = l.size / 2.0
	l.position = at - l.size / 2.0 + Vector2(randf_range(-24.0, 24.0), 0.0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.scale = Vector2.ONE * 0.4
	var t := l.create_tween()
	t.tween_property(l, "scale", Vector2.ONE * (1.15 if big else 1.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "position:y", l.position.y - 96.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.25)
	t.tween_callback(l.queue_free)
