class_name LeagueWatchConfirm
extends Control

const WIDE := 520.0
const EDGE := 24.0
const PAD_TOP := 18.0
const PAD_BOTTOM := 14.0
const ACCENT_H := 3.0
const GAP := 10
const ROW_H := 42.0
const ROW_GAP := 8.0
const DOOR_H := 44.0
const TITLE_H := 30.0
const BODY_H := 16.0
const HINT_H := 14.0
const TITLE_SIZE := 24
const BODY_SIZE := 11
const HINT_SIZE := 10
const TITLE_ROLE := &"Band"
const BODY_ROLE := &"Dim"
const HINT_ROLE := &"Caption"
const OPTION_MAX := 3

var open := false
var fixture_id := ""
var fixture_label := ""
var match_only := true
var chosen := {}
var focus := 0

var _screen = null
var _sides: Array = []
var _vp := Vector2.ZERO
var _scrim: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _body_label: Label = null
var _option_box: VBoxContainer = null
var _options: Array = []
var _ok: DoorButton = null
var _no: DoorButton = null
var _hint_label: Label = null


func _init() -> void:
	name = "WatchConfirm"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	visible = false


func _process(_delta: float) -> void:
	if open:
		sync()


func _build() -> void:
	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.color = UiTheme.color(&"scrim")
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
	_scrim.set_anchors_preset(Control.PRESET_TOP_LEFT)

	_center = CenterContainer.new()
	_center.name = "Center"
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_center.set_anchors_preset(Control.PRESET_TOP_LEFT)

	_panel = PanelContainer.new()
	_panel.name = "Sheet"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(_panel)
	var sheet_box := UiTheme.box(&"Panel", &"sheet")
	if sheet_box != null:
		sheet_box.content_margin_left = 0.0
		sheet_box.content_margin_top = 0.0
		sheet_box.content_margin_right = 0.0
		sheet_box.content_margin_bottom = 0.0
		_panel.add_theme_stylebox_override("panel", sheet_box)

	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 0)
	_panel.add_child(stack)

	var accent := ColorRect.new()
	accent.name = "Accent"
	accent.color = UiTheme.color(&"gold")
	accent.custom_minimum_size = Vector2(0.0, ACCENT_H)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(accent)

	var pad := MarginContainer.new()
	pad.name = "Pad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", int(EDGE))
	pad.add_theme_constant_override("margin_right", int(EDGE))
	pad.add_theme_constant_override("margin_top", int(PAD_TOP))
	pad.add_theme_constant_override("margin_bottom", int(PAD_BOTTOM))
	stack.add_child(pad)

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", GAP)
	pad.add_child(rows)

	_title_label = _label("Title", TITLE_ROLE, TITLE_SIZE, TITLE_H)
	rows.add_child(_title_label)
	_body_label = _label("Body", BODY_ROLE, BODY_SIZE, BODY_H)
	rows.add_child(_body_label)

	_option_box = VBoxContainer.new()
	_option_box.name = "Options"
	_option_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_option_box.add_theme_constant_override("separation", int(ROW_GAP))
	rows.add_child(_option_box)
	for i in range(OPTION_MAX):
		var option := TickButton.new()
		option.custom_minimum_size = Vector2(0.0, ROW_H)
		option.visible = false
		_option_box.add_child(option)
		_options.append(option)

	var doors := HBoxContainer.new()
	doors.name = "Doors"
	doors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	doors.add_theme_constant_override("separation", GAP)
	rows.add_child(doors)
	_ok = _door()
	_no = _door()
	doors.add_child(_ok)
	doors.add_child(_no)

	_hint_label = _label("Hint", HINT_ROLE, HINT_SIZE, HINT_H)
	rows.add_child(_hint_label)


func _label(node_name: String, role: StringName, px: int, height: float) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = role
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.custom_minimum_size = Vector2(0.0, height)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	return label

func _door() -> DoorButton:
	var door := DoorButton.new()
	door.custom_minimum_size = Vector2(0.0, DOOR_H)
	return door


func is_open() -> bool:
	return open


func ask(screen: Object, fixture: Dictionary, sides: Array) -> void:
	_screen = screen
	fixture_id = str(fixture.get("id", ""))
	fixture_label = "%s v %s" % [
		str(fixture.get("home_abbr", "")), str(fixture.get("away_abbr", ""))]
	_sides = sides.duplicate(true)
	match_only = true
	chosen.clear()
	focus = 0
	open = true
	visible = true
	_paint()
	_settle()
	move_to_front()


func clear() -> void:
	open = false
	visible = false
	fixture_id = ""
	fixture_label = ""
	match_only = true
	chosen.clear()
	_sides.clear()
	focus = 0
	_vp = Vector2.ZERO


func confirm(screen: Object) -> void:
	var host = screen if screen != null else _screen
	var target := fixture_id
	var only := match_only
	var clubs: Array = []
	for side in _sides:
		var cid := str((side as Dictionary).get("id", ""))
		if bool(chosen.get(cid, false)):
			clubs.append(cid)
	clear()
	if host == null or host.season == null:
		return
	if only:
		host.season.set_watch(target, false)
	else:
		for cid in clubs:
			LeagueInterest.set_club_watch(host.season.save, str(cid), false)
	host.refresh()


func cancel(screen: Object) -> void:
	var host = screen if screen != null else _screen
	clear()
	if host != null:
		host.refresh()


func hit(p: Vector2) -> String:
	if not open:
		return ""
	var ids := _option_ids()
	for i in range(ids.size()):
		if rect_for(ids[i]).has_point(p):
			return "watch:match" if ids[i] == "match" else "watch:club:" + str(ids[i])
	if rect_for("confirm").has_point(p):
		return "watch:confirm"
	if rect_for("cancel").has_point(p):
		return "watch:cancel"
	return ""


func rect_for(id: String) -> Rect2:
	if not open:
		return Rect2()
	if id == "confirm":
		return _ok.get_global_rect()
	if id == "cancel":
		return _no.get_global_rect()
	var ids := _option_ids()
	var key := id.substr("club:".length()) if id.begins_with("club:") else id
	var index := ids.find(key)
	if index < 0 or index >= _options.size():
		return Rect2()
	return (_options[index] as TickButton).get_global_rect()


func press(id: String) -> bool:
	if not open:
		return false
	if id == "watch:match":
		match_only = true
		chosen.clear()
		_paint()
		return true
	if id.begins_with("watch:club:"):
		_toggle_club(id.substr("watch:club:".length()))
		return true
	if id == "watch:confirm":
		confirm(_screen)
		return true
	if id == "watch:cancel":
		cancel(_screen)
		return true
	return false


func key(code: int) -> bool:
	if not open:
		return false
	match code:
		KEY_UP, KEY_W:
			_move_focus(-1)
			return true
		KEY_DOWN, KEY_S, KEY_TAB:
			_move_focus(1)
			return true
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_activate_focus()
			return true
		KEY_ESCAPE, KEY_BACKSPACE:
			cancel(_screen)
			return true
	return false


func sync() -> void:
	if not open or _screen == null:
		return
	var vp: Vector2 = _screen.design_vp()
	if vp != _vp:
		_settle()


func _toggle_club(club_id: String) -> void:
	if club_id == "":
		return
	match_only = false
	chosen[club_id] = not bool(chosen.get(club_id, false))
	var any := false
	for side in _sides:
		if bool(chosen.get(str((side as Dictionary).get("id", "")), false)):
			any = true
	if not any:
		match_only = true
	_paint()


func _option_ids() -> Array:
	var ids: Array = ["match"]
	for side in _sides:
		ids.append(str((side as Dictionary).get("id", "")))
	return ids


func _paint() -> void:
	var ids := _option_ids()
	for i in range(_options.size()):
		var option := _options[i] as TickButton
		if i >= ids.size():
			option.visible = false
			continue
		option.visible = true
		if ids[i] == "match":
			option.setup("THIS MATCH ONLY", match_only, false,
				"Just this fixture goes Auto.")
			continue
		var cid := str(ids[i])
		var side := {}
		for entry in _sides:
			if str((entry as Dictionary).get("id", "")) == cid:
				side = entry
				break
		var abbr := str(side.get("abbr", cid))
		option.setup("ALL FOR %s" % abbr, bool(chosen.get(cid, false)), false,
			"Set %s's unplayed ties to Auto." % abbr)
	_body_label.text = "%s — choose how far this goes." % fixture_label
	_hint_label.text = "TAP A CHOICE, THEN CONFIRM" \
		if _screen != null and bool(_screen.touch) else "ENTER CHOOSES · ESC CANCELS"
	_sync_focus()


func _move_focus(step: int) -> void:
	var count := _option_ids().size() + 2
	focus = posmod(focus + step, count)
	_sync_focus()


func _activate_focus() -> void:
	var ids := _option_ids()
	if focus < ids.size():
		press("watch:match" if ids[focus] == "match" else "watch:club:" + str(ids[focus]))
	elif focus == ids.size():
		press("watch:confirm")
	else:
		press("watch:cancel")


func _sync_focus() -> void:
	var total := _option_ids().size()
	focus = clampi(focus, 0, total + 1)
	for i in range(_options.size()):
		(_options[i] as TickButton).set_hover(i < total and focus == i)
	_ok.set_focused(focus == total)
	_no.set_focused(focus == total + 1)


func _settle() -> void:
	if _screen == null:
		return
	_vp = _screen.design_vp()
	size = _vp
	position = Vector2.ZERO
	_scrim.position = Vector2.ZERO
	_scrim.size = _vp
	_center.position = Vector2.ZERO
	_center.size = _vp
	var wide: float = minf(WIDE, maxf(_vp.x - 2.0 * EDGE, 1.0))
	var count := _option_ids().size()
	var height := ACCENT_H + PAD_TOP + PAD_BOTTOM + TITLE_H + BODY_H + HINT_H + DOOR_H \
		+ float(count) * ROW_H + float(maxi(count - 1, 0)) * ROW_GAP + float(4 * GAP)
	_panel.custom_minimum_size = Vector2(wide, height)
	_ok.custom_minimum_size = Vector2(0.0, DOOR_H)
	_no.custom_minimum_size = Vector2(0.0, DOOR_H)
	_sort(self)


func _sort(node: Node) -> void:
	if node is Container:
		(node as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children():
		_sort(child)
