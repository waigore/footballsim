class_name MatchInput
extends RefCounted

const ACTION_AUTHORITY := {
	"attrs:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"attrs:sheet": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"camera": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"card:stats": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"dugout": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"dugout:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"dugout:down": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"dugout:up": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"hud": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"league": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"manager_card": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"menu": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"mode": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pause": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"profile": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"restart": {"category": "all", "scope": "world", "sim_entry": ["MatchEngine._init"], "god_coupled": false},
	"skip": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"speed": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"stats:down": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"stats:up": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"team_0": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"team_1": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"teams": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



var game = null


var gestures: MatchGestures = null
var held_by = null
var held_at := Vector2(-1, -1)
var dugout_drag := Vector2(-1, -1)

func _init(host) -> void:
	game = host
	gestures = MatchGestures.new(host, self)


func handle(event: InputEvent) -> bool:


	if game.prematch != null and game.prematch.is_open():
		var point: Vector2 = Vector2.ZERO
		if event is InputEventMouse:
			point = game.view.design(event.position, game.chrome_scale)
		game.prematch.handle_input(event, point)
		return true
	if game.wiki_host != null and game.wiki_host.is_showing():
		game.wiki_host.handle_input(event)
		return true
	if game.select_open:
		_select(event)
		return true
	if event is InputEventMouse and game.menus != null \
			and (event as InputEventMouse).device == InputEvent.DEVICE_ID_EMULATION:
		if gestures.suppress_emulated_mouse():
			return true
	var point: Vector2 = event.position if event is InputEventMouse \
		or event is InputEventPanGesture else Vector2.ZERO
	if game.menus != null and game.menus.handle_input(event, point):
		return true
	if event is InputEventScreenTouch:
		gestures.handle_touch(event)
	elif event is InputEventScreenDrag:
		gestures.handle_drag(event)
	elif event is InputEventPanGesture:
		gestures.handle_pan(event)
	elif event is InputEventMagnifyGesture:
		_zoom_camera(event.factor)
	elif event is InputEventMouseMotion:
		_motion(event)
	elif event is InputEventMouseButton:
		_pointer(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)
	return false


func _select(event: InputEvent) -> void:
	var sheet = game.selector
	if event is InputEventMouseMotion:
		game.mouse = event.position
		sheet.mouse = game.view.design(event.position, game.chrome_scale)
		if held_by != null:
			held_by.move(sheet.mouse)
		if not game.touch:
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if sheet.button_at(sheet.mouse) != "" else Input.CURSOR_ARROW)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		game.mouse = event.position
		sheet.mouse = game.view.design(event.position, game.chrome_scale)
		if event.pressed:

			if sheet.interest.press_at(sheet.mouse):
				held_by = sheet.interest
				held_at = event.position
				return
			var sid: String = sheet.button_at(sheet.mouse)
			if sid != "":
				sheet.click(sid)
		else:
			_release(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		sheet.key(event.keycode, event.shift_pressed)


func _motion(event: InputEventMouseMotion) -> void:
	game.mouse = event.position
	if held_by != null:
		held_by.move(game.view.design(event.position))
	if gestures.drag_motion(event.position):
		return
	if dugout_drag.y >= 0.0:
		var dy: float = event.position.y - dugout_drag.y
		if absf(dy) >= 18.0:
			game.hud.scroll_dugout(-1 if dy > 0.0 else 1)
			dugout_drag = event.position
	game.view.hover(game.mouse)


func _pointer(event: InputEventMouseButton) -> void:
	var dugout_open: bool = game.hud != null and game.hud.dugout != null \
		and game.hud.dugout.visible()
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		if dugout_open:
			game.hud.scroll_dugout(-1)
		else:
			_zoom_camera(MatchCamera.ZOOM_STEP)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if dugout_open:
			game.hud.scroll_dugout(1)
		else:
			_zoom_camera(1.0 / MatchCamera.ZOOM_STEP)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		game.mouse = event.position
		if event.pressed:
			_press_pitch_or_hud(event.position)
		else:
			_finish_press(event.position)


func _press_pitch_or_hud(pos: Vector2) -> void:
	var design: Vector2 = game.view.design(pos)
	if game.hud != null and game.hud.dugout != null and game.hud.dugout.visible() \
			and game.hud.dugout.box.has_point(design):
		dugout_drag = pos
		return
	if game.hud != null and game.hud.interest.press_at(design):
		held_by = game.hud.interest
		held_at = pos
		return
	if game.hud != null and game.hud.chrome_claims(design):
		click(pos)
		return
	gestures.begin_drag(pos)


func _finish_press(pos: Vector2) -> void:
	if gestures.drag_pressed:
		var was_drag: bool = gestures.finish_drag()
		dugout_drag = Vector2(-1, -1)
		if not was_drag:
			_select_at(pos)
		return
	_release(pos)


func _select_at(screen: Vector2) -> void:
	game.hover_id = game.view.pick(screen)
	game.focus_id = -1 if game.hover_id < 0 or game.focus_id == game.hover_id \
		else game.hover_id
	game.actors.focus_id = game.focus_id


func _release(screen_point: Vector2) -> void:
	dugout_drag = Vector2(-1, -1)
	if held_by == null:
		return
	var hold = held_by
	held_by = null
	var design: Vector2 = game.view.design(screen_point,
		game.chrome_scale if game.select_open else -1.0)
	if hold.release_at(design):
		return
	var sheet = game.selector if game.select_open else null
	if sheet != null:
		var sid: String = sheet.button_at(design)
		if sid != "":
			sheet.click(sid)
		return
	click(held_at if held_at.x >= 0.0 else screen_point)


func click(p: Vector2) -> void:
	var b: String = game.view.button_at(p)
	if b == "pause":
		game.paused = not game.paused
	elif b == "speed":
		_cycle_speed()
	elif b == "mode":
		game._toggle_mode()
	elif b == "skip":
		game._skip()
	elif b == "camera":
		_toggle_camera()
	elif b == "hud":
		game.hud.toggle_hud()
	elif b == "teams":
		if not MatchBilling.league_watch(game):
			game.open_select()
	elif b == "menu":
		game.menus.open_menu()
	elif b == "league":
		game.wiki_host.open_league()
	elif b == "team_0":
		game.wiki_host.open_team(str(game.engine.teams[0]["id"]))
	elif b == "team_1":
		game.wiki_host.open_team(str(game.engine.teams[1]["id"]))
	elif b == "profile":
		var tracked = game.engine.by_id.get(game.focus_id, null)
		if tracked != null and str(tracked.key) != "":
			game.wiki_host.open_player(str(tracked.key))
	elif b == "attrs:sheet":
		Prefs.save_attrs("FULL")
		var focused = game.engine.by_id.get(game.focus_id, null)
		if focused != null and str(focused.key) != "":
			game.wiki_host.open_player(str(focused.key))
	elif b.begins_with("attrs:"):
		Prefs.save_attrs(b.substr(6))
	elif b == "card:stats":
		game.hud.toggle_player_stats()
	elif b == "stats:up":
		game.hud.scroll_stats(-1)
	elif b == "stats:down":
		game.hud.scroll_stats(1)
	elif b == "manager_card":
		game.hud.manager_card.dismiss()
		game.hud.open_dugout()
	elif b == "dugout":
		game.hud.toggle_dugout()
	elif b == "dugout:close":
		game.hud.close_dugout()
	elif b == "dugout:up":
		game.hud.scroll_dugout(-1)
	elif b == "dugout:down":
		game.hud.scroll_dugout(1)
	elif b == "restart":
		if not MatchBilling.league_watch(game):
			game.new_match(game.seeded + randi_range(0, 9999))
	if b != "":
		return


func _cycle_speed() -> void:
	var opts := [1.0, 2.0, 4.0, 8.0]
	var idx := opts.find(game.speed)
	game.speed = opts[(idx + 1) % opts.size()]


func _camera() -> Variant:
	if game == null:
		return null
	return game.get("camera")


func _toggle_camera() -> void:
	if game.get("result_hold") == true and game.engine != null \
			and str(game.engine.phase) == "full_time":
		return
	var cam = _camera()
	if cam != null:
		cam.toggle_or_recenter()


func _zoom_camera(factor: float) -> void:
	if not is_finite(factor) or factor <= 0.0:
		return
	var cam = _camera()
	if cam != null:
		cam.zoom_by(factor)


func _key(k: int) -> void:


	var over: bool = game.engine != null and str(game.engine.phase) == "full_time"
	if over and k in [KEY_SPACE, KEY_1, KEY_2, KEY_3, KEY_4, KEY_S]:
		return
	if k == KEY_SPACE:
		game.paused = not game.paused
	elif k == KEY_1:
		game.speed = 1.0
	elif k == KEY_2:
		game.speed = 2.0
	elif k == KEY_3:
		game.speed = 4.0
	elif k == KEY_4:
		game.speed = 8.0
	elif k == KEY_H:
		game._toggle_mode()
	elif k == KEY_S:
		game._skip()
	elif k == KEY_R:
		if not MatchBilling.league_watch(game):
			game.new_match(game.seeded + randi_range(0, 9999))
	elif k == KEY_N:
		game.names_visible = not game.names_visible
		game.actors.names_visible = game.names_visible
	elif k == KEY_C:
		_toggle_camera()
	elif k == KEY_U:
		game.hud.toggle_hud()
	elif k == KEY_D:
		game.hud.toggle_dugout()
	elif k == KEY_M:
		game.menus.open_menu()
	elif k == KEY_T:
		if not MatchBilling.league_watch(game):
			game.open_select()
	elif k == KEY_L:
		game.wiki_host.open_league()
	elif k == KEY_ESCAPE:
		if game.focus_id >= 0:
			game.focus_id = -1
		else:
			game.menus.ask_quit()
