class_name LeagueWatchConfirm
extends LeagueWatchConfirmLayout

const ACTION_AUTHORITY := {
	"watch:cancel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"watch:club:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"watch:confirm": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"watch:match": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



func _init() -> void:
	name = "WatchConfirm"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var view := LeagueWatchConfirmView.build(self)
	_scrim = view["scrim"]
	_center = view["center"]
	_panel = view["panel"]
	_title_label = view["title"]
	_body_label = view["body"]
	_option_box = view["option_box"]
	_options = view["options"]
	_ok = view["ok"]
	_no = view["no"]
	visible = false


func _process(_delta: float) -> void:
	if open:
		sync()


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
	_hover = ""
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
	_hover = ""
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
		KEY_LEFT, KEY_A:
			_move_door(-1)
			return true
		KEY_RIGHT, KEY_D:
			_move_door(1)
			return true
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_activate_focus()
			return true
		KEY_ESCAPE, KEY_BACKSPACE:
			cancel(_screen)
			return true
	return false


func set_mouse(p: Vector2) -> void:
	if not open or (_screen != null and bool(_screen.touch)):
		if _hover != "":
			_hover = ""
			_sync_focus()
		return
	var next := hit(p)
	if next == _hover:
		return
	_hover = next
	_sync_focus()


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


func _move_focus(step: int) -> void:
	var count := _option_ids().size() + 2
	focus = posmod(focus + step, count)
	_hover = ""
	_sync_focus()


func _move_door(step: int) -> void:
	var count := _option_ids().size()
	if focus < count:
		return
	var next := focus + step
	if next < count:
		next = count
	if next > count + 1:
		next = count + 1
	if next == focus:
		return
	_hover = ""
	focus = next
	_sync_focus()


func _activate_focus() -> void:
	var ids := _option_ids()
	if focus < ids.size():
		press("watch:match" if ids[focus] == "match" else "watch:club:" + str(ids[focus]))
	elif focus == ids.size():
		press("watch:confirm")
	else:
		press("watch:cancel")
