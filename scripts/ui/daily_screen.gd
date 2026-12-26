class_name DailyScreen
extends MenuScreen
## 일일 미션 / 출석 tabs (Daily autoload). Missions: a points track with
## three chests, then five mission cards. 출석: 7 boxes, today's in red,
## take it plain or with an ad for double.

var _tabs: Array[Button]
var _tab := 0
var _page: Control
var _note := ""
var _timer: Label
var _ad_button: Button


func _init() -> void:
	super()
	_tabs = make_tabs(["일일 미션", "출석"], 116, _pick_tab)
	_page = Control.new()
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_page, Vector2.ZERO, size)
	add_child(_page)
	action.pressed.connect(_act)
	Daily.changed.connect(func() -> void:
		if visible:
			refresh())


func open(tab := 0) -> void:
	_tab = tab
	_note = ""


func _pick_tab(i: int) -> void:
	_tab = i
	_note = ""
	refresh()


func _act() -> void:
	var got := Daily.claim_all() if _tab == 0 else Daily.claim_attend(1.0)
	_note = got.replace("\n", ", ") if got != "" else ""
	refresh()


func _process(_delta: float) -> void:
	if visible and _timer and _tab == 0:
		var s := Daily.seconds_to_reset()
		_timer.text = "초기화까지 %d:%02d:%02d" % [s / 3600, (s % 3600) / 60, s % 60]


func refresh() -> void:
	# 일일 미션 opens with the guide (1-5); before that only 출석 works (release polish 8).
	var daily_open := Guide.is_open("daily")
	if not daily_open:
		_tab = 1
	style_tabs(_tabs, _tab)
	_tabs[0].disabled = not daily_open
	_tabs[0].add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	for c in _page.get_children():
		c.queue_free()
	_timer = null
	if _tab == 0:
		_missions()
	else:
		_attend()
	if _ad_button:
		_ad_button.visible = _tab == 1


func _lbl(text: String, at: Vector2, sz := 22, color := UiKit.WHITE) -> Label:
	var l := UiKit.label(text, sz, color)
	l.position = at
	_page.add_child(l)
	return l


func _missions() -> void:
	_timer = _lbl("", at(30, 196), 20, UiKit.DIM)
	_lbl("%d / 100점" % Daily.points(), at(530, 194), 22, UiKit.GOLD).size = Vector2(160, 30)
	# Points track with three chests.
	var track := ProgressBar.new()
	track.show_percentage = false
	track.max_value = 100
	track.value = Daily.points()
	track.add_theme_stylebox_override("background", UiKit.box(Color("2e2e34"), 8, 0))
	track.add_theme_stylebox_override("fill", UiKit.box(UiKit.ACCENT, 8, 0))
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(track, at(30, 268), Vector2(600, 16))
	_page.add_child(track)
	for i in Daily.CHESTS.size():
		var ch: Dictionary = Daily.CHESTS[i]
		var x := 30.0 + 600.0 * float(ch["at"]) / 100.0
		var got := i in Daily.chests
		var ready := Daily.chest_ready(i)
		var b := Button.new()
		b.icon = UiKit.icon("chest", 40, UiKit.GOLD if ready else (Color(1, 1, 1, 0.35) if got else UiKit.WHITE), 2.0)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.style_button(b, Color(UiKit.ACCENT, 0.35) if ready else Color(0.08, 0.08, 0.1), 32, 3, UiKit.GOLD if ready else UiKit.LINE)
		UiKit.place(b, at(x - 32, 244), Vector2(64, 64))
		b.disabled = not ready
		var idx := i
		b.pressed.connect(func() -> void:
			_note = Daily.claim_chest(idx)
			refresh())
		_page.add_child(b)
		var cap := _lbl("%d점" % int(ch["at"]), at(x - 40, 314), 17, UiKit.DIM)
		cap.size = Vector2(80, 22)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var y := 356.0
	for m in Daily.MISSIONS:
		var done := Daily.mission_done(m)
		var got: bool = m["id"] in Daily.claimed
		var card := Panel.new()
		card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, 0, 2 if not (done and not got) else 3, UiKit.ACCENT if done and not got else UiKit.LINE))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(card, at(24, y), Vector2(672, 122))
		card.modulate.a = 0.5 if got else 1.0
		_page.add_child(card)
		var t := UiKit.label(str(m["text"]) % int(m["goal"]), 26)
		t.position = Vector2(20, 12)
		card.add_child(t)
		var sub := UiKit.label("+%d점 · %s" % [Daily.MISSION_POINTS, Daily.reward_text(m["reward"])], 18, UiKit.GOLD)
		sub.position = Vector2(20, 50)
		card.add_child(sub)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = int(m["goal"])
		bar.value = Daily.progress(m)
		bar.add_theme_stylebox_override("background", UiKit.box(Color("2e2e34"), 5, 0))
		bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.ACCENT, 5, 0))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(bar, Vector2(20, 90), Vector2(420, 10))
		card.add_child(bar)
		var pv := UiKit.label("%d / %d" % [Daily.progress(m), int(m["goal"])], 17, UiKit.DIM)
		pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UiKit.place(pv, Vector2(300, 62), Vector2(140, 24))
		card.add_child(pv)
		var b := Button.new()
		b.text = "완료" if got else ("받기" if done else "진행 중")
		b.add_theme_font_size_override("font_size", 22)
		UiKit.style_button(b, UiKit.ACCENT if done and not got else Color("2a2a30"), 34)
		b.disabled = got or not done
		UiKit.place(b, Vector2(474, 26), Vector2(178, 70))
		var id: String = m["id"]
		b.pressed.connect(func() -> void:
			_note = Daily.claim_mission(id)
			refresh())
		card.add_child(b)
		y += 134.0
	if _note != "":
		var n := _lbl(_note, at(30, y + 4), 20, UiKit.GOLD)
		n.size = Vector2(660, 28)
	var ready := Daily.missions_ready()
	action.text = "모두 받기 (%d)" % ready if ready > 0 else "모두 받기"
	action.disabled = ready == 0


func _attend() -> void:
	var idx := Daily.attend_index()
	var ready := Daily.attend_ready()
	var day_n := Daily.att_count + (1 if ready else 0)
	_lbl("출석 %d일째 · 빠진 날이 있어도 이어서 받아요" % maxi(day_n, 1), at(30, 196), 21, UiKit.DIM)
	var loop_start := Daily.att_count - (Daily.att_count % Daily.ATTEND.size())
	if not ready and Daily.att_count % Daily.ATTEND.size() == 0:
		loop_start -= Daily.ATTEND.size()
	for i in Daily.ATTEND.size():
		var big := i == 6
		var pos := at(30 + (i % 3) * 230, 250 + (i / 3) * 220) if not big else at(30, 690)
		var sz := Vector2(200, 196) if not big else Vector2(660, 200)
		var got := loop_start + i < Daily.att_count
		var today := i == idx and ready
		var card := Panel.new()
		var border := UiKit.ACCENT if today else (UiKit.GOLD if big else UiKit.LINE)
		card.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, 0, 3 if today or big else 2, border))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.place(card, pos, sz)
		_page.add_child(card)
		var r: Dictionary = Daily.ATTEND[i]
		var head := UiKit.label("%d일%s" % [i + 1, " · 큰 보상" if big else ""], 20, UiKit.ACCENT if today else UiKit.DIM)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(head, Vector2(0, 10), Vector2(sz.x, 26))
		card.add_child(head)
		var icn := "chest" if r.has("box") else ("scrap" if r.has("scrap") else "coin")
		var tex := UiKit.icon(icn, 64 if not big else 80, Color("9fb4c8") if icn == "scrap" else UiKit.GOLD, 2.0)
		var ic := UiKit.art_rect(tex, 64 if not big else 80)
		ic.position = Vector2((sz.x - ic.size.x) / 2.0, 44)
		card.add_child(ic)
		var t := UiKit.label(Daily.reward_text(r), 18 if not big else 22, UiKit.GOLD)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiKit.place(t, Vector2(8, 120 if not big else 134), Vector2(sz.x - 16, 60))
		card.add_child(t)
		if got:
			card.modulate.a = 0.45
			var chk := UiKit.art_rect(UiKit.icon("check", 110, UiKit.ACCENT, 3.0), 110)
			chk.position = (sz - chk.size) / 2.0
			card.add_child(chk)
	if _ad_button == null:
		_ad_button = Button.new()
		_ad_button.text = "광고 보고 2배"
		_ad_button.add_theme_font_size_override("font_size", 24)
		UiKit.style_button(_ad_button, Color("2ea043"), 40)
		_ad_button.pressed.connect(func() -> void:
			_ad_button.disabled = true
			Ads.show_rewarded(func(ok: bool) -> void:
				_note = Daily.claim_attend(2.0 if ok else 1.0)
				refresh()))
		add_child(_ad_button)
	UiKit.place(_ad_button, at(30, 920), Vector2(660, 84))
	if _note != "":
		var n := _lbl(_note, at(30, 1010), 20, UiKit.GOLD)
		n.size = Vector2(660, 28)
	action.text = "받기" if ready else "내일 또 와요"
	action.disabled = not ready
	_ad_button.disabled = not ready or not Ads.is_available()

