extends SceneTree

const DEFAULT_SEED := 3173
const PHONE := Vector2i(640, 1424)
const LAND := Vector2i(913, 411)
const HOLD_MAX_MS := 2000
const GUARD_MS := 320
const DEFAULT_WALL_BUDGET := 900.0
const DEFAULT_FAIL_FILE := ".gd-tools/mobile-input-failures.json"
const DEVICE_EMU := InputEvent.DEVICE_ID_EMULATION
const CLEAR_INSET := 28.0

var started := 0
var failed := false
var closed := false
var fail_message := ""
var seed_value := DEFAULT_SEED
var fail_file := DEFAULT_FAIL_FILE
var wall_budget := DEFAULT_WALL_BUDGET
var current_phase := "boot"
var gate: E2ERuntimeGate = null
var scratch: E2EScratch = null
var season = null
var scene: Node2D = null
var driver: UiRobotDriver = null
var screen = null
var passed: Array[String] = []


func _init() -> void:
	_parse_args()
	call_deferred("_run")


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var raw := str(arg).strip_edges()
		if raw.begins_with("--seed="):
			var text := raw.substr(7).strip_edges()
			if text.is_valid_int():
				seed_value = int(text)
		elif raw.begins_with("--fail-file="):
			var path := raw.substr(12).strip_edges()
			if not path.is_empty():
				fail_file = path
		elif raw.begins_with("--wall-budget="):
			var budget := raw.substr(14).strip_edges()
			if budget.is_valid_float():
				wall_budget = maxf(float(budget), 10.0)


func _now_ms() -> int:
	return Time.get_ticks_msec()


func _elapsed() -> float:
	return float(_now_ms() - started) / 1000.0


func _expect(cond: bool, message: String) -> bool:
	if cond:
		return true
	if not failed:
		failed = true
		fail_message = message
		printerr("MOBILE_INPUT FAIL: " + message)
	return false


func _case(tag: String) -> void:
	passed.append(tag)


func _check_gate(phase: String) -> bool:
	if gate == null:
		return true
	if not gate.check(phase):
		return _expect(false, "runtime errors during " + phase + ": " + str(gate.unexpected()))
	if _elapsed() > wall_budget:
		return _expect(false, "wall budget exceeded during " + phase)
	return true


func _replay_command() -> String:
	return "godot --headless --path . --script res://tools/e2e/mobile_input_e2e.gd -- --seed=%d --fail-file=%s --wall-budget=%.0f" % [
		seed_value, fail_file, wall_budget]


func _write_failure_payload() -> void:
	if fail_file.is_empty():
		return
	var dir := fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var rows: Array = []
	if gate != null:
		for rec in gate.unexpected():
			rows.append({
				"file": str(rec.get("file", "")),
				"line": int(rec.get("line", 0)),
				"message": str(rec.get("message", "")),
				"frame": str(rec.get("frame", "")),
			})
	var detail := fail_message
	if detail.is_empty() and not rows.is_empty():
		detail = str((rows[0] as Dictionary).get("message", ""))
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": "mobile-input",
		"seed": seed_value,
		"phase": current_phase,
		"detail": detail,
		"summary": detail,
		"script": "res://tools/e2e/mobile_input_e2e.gd",
		"replay": _replay_command(),
		"error_count": rows.size(),
		"errors": rows,
		"missing_expected": [],
	}
	var handle := FileAccess.open(fail_file, FileAccess.WRITE)
	if handle == null:
		return
	handle.store_string(JSON.stringify(payload, "  "))
	handle.close()


func _shutdown(code: int) -> void:
	if closed:
		return
	closed = true
	if driver != null:
		driver = null
	if season != null:
		season.close()
		season = null
	if gate != null:
		gate.detach()
	if scene != null and is_instance_valid(scene):
		scene.queue_free()
		scene = null
	if scratch != null:
		scratch.cleanup()
	quit(code)


func _frames(count: int = 2) -> void:
	for i in range(maxi(count, 1)):
		await process_frame


func _wait_ms(ms: int) -> void:
	var until := _now_ms() + ms
	while _now_ms() < until:
		await process_frame
		if failed or closed:
			return


func _run() -> void:
	started = _now_ms()
	gate = E2ERuntimeGate.new()
	gate.attach("mobile-input")
	scratch = E2EScratch.new()
	scratch.setup("mobile-input", false, false)
	seed(seed_value)
	current_phase = "boot"
	var ok: bool = await _boot_scene()
	if ok:
		current_phase = "phase-a"
		ok = await _phase_a_holds()
	if ok:
		current_phase = "phase-b-stack"
		ok = await _phase_b_stack()
	if ok:
		current_phase = "phase-b-match"
		ok = await _phase_b_match()
	if ok:
		current_phase = "phase-c-match"
		ok = await _phase_c_match_gestures()
	if ok:
		current_phase = "phase-d-resizes"
		ok = await _phase_d_resizes()
	if ok:
		current_phase = "finish"
		ok = _check_gate("finish")
	if ok and not failed:
		print("MOBILE_INPUT_OK cases=%d wall=%.1fs" % [passed.size(), _elapsed()])
		_shutdown(0)
	else:
		if fail_message == "":
			fail_message = "unexpected phase failure"
		_write_failure_payload()
		print("MOBILE_INPUT_FAIL [%s] %s" % [current_phase, fail_message])
		_shutdown(1)


func _boot_scene() -> bool:
	scene = load("res://scenes/main.tscn").instantiate() as Node2D
	if not _expect(scene != null, "main scene did not instantiate"):
		return false
	root.add_child(scene)
	await _frames(6)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if scene.menus != null and scene.menus.shell != null:
		scene.menus.shell.prefs_path = scratch.prefs_path
	await _frames(2)
	driver = UiRobotDriver.new(self, scene)
	var res: Dictionary = await driver.set_viewport("phone-portrait", PHONE.x, PHONE.y, true, seed_value)
	if not _expect(bool(res.get("ok", false)), "phone portrait viewport failed: " + str(res)):
		return false
	await _frames(2)
	if not _expect(scene.touch, "scene.touch not true on phone portrait"):
		return false
	if not _expect_phone_vp(scene.menus.shell.design_vp(), true, "boot shell"):
		return false
	_case("boot-phone")
	return _check_gate("boot")


func _to_screen(p_design: Vector2) -> Vector2:
	return driver.to_screen(p_design)


func _mouse_button(p_design: Vector2, pressed: bool, device: int = DEVICE_EMU) -> void:
	var pos := _to_screen(p_design)
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	ev.device = device
	scene._input(ev)


func _mouse_motion(p_design: Vector2, rel_design: Vector2, mask: int = 0, device: int = DEVICE_EMU) -> void:
	var sc: float = driver.active_scale()
	var pos := _to_screen(p_design)
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.relative = rel_design * sc
	ev.button_mask = mask
	ev.device = device
	scene._input(ev)


func _touch_px(index: int, pos_px: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos_px
	ev.pressed = pressed
	scene._input(ev)


func _drag_px(index: int, pos_px: Vector2, rel_px: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos_px
	ev.relative = rel_px
	scene._input(ev)


func _emulated_mouse_px(pos_px: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos_px
	ev.global_position = pos_px
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	ev.device = DEVICE_EMU
	scene._input(ev)


func _emulated_click(p_design: Vector2) -> void:
	var pos := _to_screen(p_design)
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	mv.device = DEVICE_EMU
	scene._input(mv)
	_emulated_mouse_px(pos, true)
	_emulated_mouse_px(pos, false)


func _touch_tap(p_design: Vector2) -> void:
	var pos := _to_screen(p_design)
	_touch_px(0, pos, true)
	_touch_px(0, pos, false)
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	mv.device = DEVICE_EMU
	scene._input(mv)
	_emulated_mouse_px(pos, true)
	_emulated_mouse_px(pos, false)


func _mouse_down(p_design: Vector2) -> void:
	_mouse_motion(p_design, Vector2.ZERO, 0)
	_mouse_button(p_design, true)


func _mouse_up(p_design: Vector2) -> void:
	_mouse_button(p_design, false)


func _mouse_drag(from: Vector2, delta: Vector2, steps: int = 6) -> void:
	_mouse_motion(from, Vector2.ZERO, 0)
	_mouse_button(from, true)
	var cur := from
	var step := delta / float(maxi(steps, 1))
	for i in range(steps):
		_mouse_motion(cur + step, step, MOUSE_BUTTON_MASK_LEFT)
		cur += step
		await _frames(1)
	_mouse_up(cur)
	await _frames(1)


func _resize_live(size: Vector2i) -> void:
	root.size = size
	scene._notification(Node.NOTIFICATION_WM_SIZE_CHANGED)
	await _frames(4)


func _phone_vp(vp: Vector2, portrait: bool) -> bool:
	if vp.x <= 0.0 or vp.y <= 0.0:
		return false
	var ratio: float = vp.x / vp.y
	if portrait:
		return vp.x < vp.y and absf(ratio - (411.0 / 914.0)) < 0.03
	return vp.x > vp.y and absf(ratio - (913.0 / 411.0)) < 0.03


func _expect_phone_vp(vp: Vector2, portrait: bool, tag: String) -> bool:
	return _expect(_phone_vp(vp, portrait), "%s design_vp %s not phone %s" % [tag, str(vp), "portrait" if portrait else "landscape"])


func _back_raw() -> void:
	scene._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(2)
	await _frames(1)


func _back() -> void:
	await _wait_ms(GUARD_MS + 10)
	await _back_raw()


func _key_escape() -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	scene._input(ev)
	await _frames(2)


func _key_event(code: int, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ev.physical_keycode = code
	ev.unicode = unicode
	scene._input(ev)


func _type_text(text: String) -> void:
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		_key_event(0, ch.unicode_at(0))
	await _frames(2)


func _type_backspaces(count: int) -> void:
	for i in range(count):
		_key_event(KEY_BACKSPACE, 0)
	await _frames(2)


func _wait_not_busy(max_ms: int = 20000) -> bool:
	var t0 := _now_ms()
	while _now_ms() - t0 < max_ms:
		var ls = scene.menus.league.screen if scene.menus != null and scene.menus.league != null else null
		if ls == null or not LeagueBusy.busy(ls):
			return true
		await process_frame
	_expect(false, "league busy timeout after %dms" % max_ms)
	return false


func _create_season(title: String) -> bool:
	season = LeagueSeason.create(title, "generated", "", seed_value, ["PL"], false, [], false, false, "europe")
	if not _expect(season != null, "season create failed for " + title):
		return false
	scene.menus.league.show_season(season)
	await _frames(2)
	screen = scene.menus.league.screen
	if not _expect(screen != null and screen.season == season, "show_season did not bind season"):
		return false
	var setup_confirm = LeagueSetupSheet.confirm_of(screen)
	if setup_confirm != null and setup_confirm.is_open():
		screen.click("setup_no")
		await _frames(1)
	if screen.mode == "setup":
		screen.click("setup:skip")
		await _frames(1)
	if screen.mode != screen.MODE_HUB:
		screen.click("nav:fixtures")
		await _frames(2)
	if not _expect(await _wait_not_busy(20000), "league busy after opening season"):
		return false
	if not _expect(screen.mode == screen.MODE_HUB, "season did not land on League Hub (mode=%s)" % str(screen.mode)):
		return false
	await _frames(2)
	return true


func _advance_to_matchday() -> bool:
	var guard := 0
	while season.record.fixtures.unplayed() > 0 and season.plan().is_empty() and guard < 400:
		season.advance()
		guard += 1
	screen.refresh()
	await _frames(2)
	if not await _wait_not_busy(20000):
		return _expect(false, "league busy after advancing to matchday")
	if not _expect(not season.plan().is_empty(), "no fixtures on hub after advancing %d days" % guard):
		return false
	return true


func _zone_candidates(screen_obj, kind: String) -> Array:
	var out: Array = []
	var names = screen_obj.rows_names
	var body = screen_obj.body
	if names == null or body == null:
		return out
	var offset := Vector2(body.hscroll, body.scroll)
	var clip := Rect2(body.position, body.size)
	for i in range(names.zones.size() - 1, -1, -1):
		var z: Dictionary = names.zones[i]
		if str(z.get("kind", InterestNames.CLUB)) != kind:
			continue
		var zid := str(z.get("id", ""))
		if zid == "":
			continue
		var r: Rect2 = z["rect"]
		var p := Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5) - offset
		if p.y < clip.position.y + 12.0 or p.y > clip.end.y - 24.0:
			continue
		if p.x < clip.position.x + 8.0 or p.x > clip.end.x - 8.0:
			continue
		if screen_obj.interest != null and screen_obj.interest.entity_at.is_valid():
			var hit: Dictionary = screen_obj.interest.entity_at.call(p)
			if str(hit.get("id", "")) != zid:
				continue
		out.append({"p": p, "id": zid, "kind": kind, "rect": Rect2(r.position - offset, r.size)})
	return out


func _pick_candidate(cands: Array, screen_obj, kind: String) -> Dictionary:
	for c in cands:
		var cid := str(c["id"])
		if kind == InterestNames.CLUB:
			if not season.record.interest.is_interested(cid):
				return c
		elif kind == InterestNames.PLAYER:
			if not season.record.player_interest.is_starred(cid):
				return c
		else:
			return c
	return {}


func _menu_open_elapsed(hold, start_ms: int) -> int:
	var deadline := start_ms + HOLD_MAX_MS
	while _now_ms() < deadline:
		await process_frame
		if hold.is_open():
			return _now_ms() - start_ms
	return -1


func _hold_menu_check(hold, p: Vector2, kind: String, id: String, tag: String) -> bool:
	var start := _now_ms()
	_mouse_down(p)
	await _frames(1)
	if not _expect(not hold.is_open(), "%s: interest card opened immediately on press" % tag):
		_mouse_up(p)
		return false
	var waited: int = await _menu_open_elapsed(hold, start)
	if not _expect(waited >= 0, "%s: interest card did not open within %dms" % [tag, HOLD_MAX_MS]):
		_mouse_up(p)
		return false
	if not _expect(waited >= 430, "%s: interest card opened too early at %dms (threshold ~450ms)" % [tag, waited]):
		_mouse_up(p)
		return false
	await _frames(1)
	var menu = hold.menu
	if not _expect(menu.is_open(), "%s: menu not open after hold" % tag):
		_mouse_up(p)
		return false
	if not _expect(menu.touch, "%s: menu.touch is false" % tag):
		_mouse_up(p)
		return false
	if not _expect(menu.kind == kind and menu.club_id == id, "%s: target %s/%s != %s/%s" % [tag, menu.kind, menu.club_id, kind, id]):
		_mouse_up(p)
		return false
	var vp: Vector2 = hold.vp
	var cr: Rect2 = menu.close_rect(vp)
	if not _expect(cr.size.x >= 44.0 and cr.size.y >= 44.0, "%s: close target %s < 44x44" % [tag, str(cr.size)]):
		_mouse_up(p)
		return false
	if kind == InterestNames.CLUB:
		if not _expect(menu.eyebrow() == "TEAMS OF INTEREST", "%s: eyebrow %s != TEAMS OF INTEREST" % [tag, menu.eyebrow()]):
			_mouse_up(p)
			return false
		var followed: bool = season.record.interest.is_interested(id)
		var want_label := ("STOP FOLLOWING " if followed else "FOLLOW ")
		if not _expect(menu.door_label().begins_with(want_label), "%s: door label %s not %s" % [tag, menu.door_label(), want_label]):
			_mouse_up(p)
			return false
	else:
		if not _expect(menu.eyebrow() == "PLAYERS OF INTEREST", "%s: eyebrow %s != PLAYERS OF INTEREST" % [tag, menu.eyebrow()]):
			_mouse_up(p)
			return false
		var starred: bool = season.record.player_interest.is_starred(id)
		var want_player_label := ("UNSTAR PLAYER" if starred else "STAR PLAYER")
		if not _expect(menu.door_label() == want_player_label, "%s: door label %s != %s" % [tag, menu.door_label(), want_player_label]):
			_mouse_up(p)
			return false
	_mouse_up(p)
	await _frames(2)
	if not _expect(menu.is_open(), "%s: release dismissed the interest card" % tag):
		return false
	_case(tag + "-hold")
	return true


func _interest_toggle(hold, kind: String, id: String, tag: String) -> bool:
	var menu = hold.menu
	var vp: Vector2 = hold.vp
	var dr: Rect2 = menu.door_rect(vp)
	await _touch_tap(dr.get_center())
	await _frames(2)
	if not _expect(not menu.is_open(), "%s: card did not close after door tap" % tag):
		return false
	if kind == InterestNames.CLUB:
		if not _expect(season.record.interest.is_interested(id), "%s: club %s not interested after FOLLOW" % [tag, id]):
			return false
	else:
		if not _expect(season.record.player_interest.is_starred(id), "%s: player %s not starred after STAR" % [tag, id]):
			return false
	_case(tag + "-toggle")
	return true


func _interest_dismiss_close(hold, tag: String) -> bool:
	var menu = hold.menu
	var vp: Vector2 = hold.vp
	var cr: Rect2 = menu.close_rect(vp)
	await _touch_tap(cr.get_center())
	await _frames(2)
	if not _expect(not menu.is_open(), "%s: close target did not dismiss card" % tag):
		return false
	_case(tag + "-close")
	return true


func _interest_dismiss_outside(hold, tag: String, unchanged_id: String, kind: String) -> bool:
	var menu = hold.menu
	var vp: Vector2 = hold.vp
	var before_state: bool = season.record.interest.is_interested(unchanged_id) if kind == InterestNames.CLUB else season.record.player_interest.is_starred(unchanged_id)
	var rect: Rect2 = menu.rect(vp)
	var candidates := [Vector2(8.0, vp.y - 8.0), Vector2(vp.x - 8.0, vp.y - 8.0),
		Vector2(8.0, 8.0), Vector2(vp.x - 8.0, 8.0), Vector2(vp.x * 0.5, 4.0)]
	var pt := Vector2(-1.0, -1.0)
	for c in candidates:
		if not rect.has_point(c) and not menu.close_rect(vp).has_point(c):
			pt = c
			break
	if not _expect(pt.x >= 0.0, "%s: no outside tap point found" % tag):
		return false
	await _touch_tap(pt)
	await _frames(2)
	if not _expect(not menu.is_open(), "%s: outside tap did not dismiss card" % tag):
		return false
	if kind == InterestNames.CLUB:
		if not _expect(season.record.interest.is_interested(unchanged_id) == before_state, "%s: outside tap changed follow state" % tag):
			return false
	else:
		if not _expect(season.record.player_interest.is_starred(unchanged_id) == before_state, "%s: outside tap changed star state" % tag):
			return false
	_case(tag + "-outside")
	return true


func _panel_wait(want_open: bool, max_ms: int = 1200) -> bool:
	var t0 := _now_ms()
	while _now_ms() - t0 < max_ms:
		if screen.panel.is_open() == want_open and screen.panel.settled():
			return true
		await process_frame
	return false


func _panel_index(target: String) -> int:
	var items: Array = screen.panel.items()
	for i in range(items.size()):
		var it = items[i]
		if it is Dictionary and str(it.get("id", "")) == target:
			return i
	return -1


func _rect_inside(inner: Rect2, outer: Vector2) -> bool:
	var vp := Rect2(Vector2.ZERO, outer)
	return vp.encloses(inner) or (inner.position.x >= 0.0 and inner.position.y >= 0.0 and inner.end.x <= outer.x + 0.5 and inner.end.y <= outer.y + 0.5)


func _nav_via_panel(target: String) -> bool:
	if not await _wait_not_busy(20000):
		return _expect(false, "league busy before panel nav " + target)
	var vp: Vector2 = screen.design_vp()
	if not screen.panel.is_open():
		var tab: Rect2 = screen.panel.tab_rect(vp)
		if not _expect(_rect_inside(tab, vp), "panel tab rect %s outside vp %s" % [str(tab), str(vp)]):
			return false
		await _touch_tap(tab.get_center())
		await _frames(1)
		if not _expect(await _panel_wait(true), "panel did not open for " + target):
			return false
	var idx := _panel_index(target)
	if not _expect(idx >= 0, "panel item %s missing (items=%s)" % [target, str(screen.panel.items())]):
		return false
	var ir: Rect2 = screen.panel.item_rect(vp, idx)
	if not _expect(_rect_inside(ir, vp), "panel item %s rect %s outside vp %s" % [target, str(ir), str(vp)]):
		return false
	await _touch_tap(ir.get_center())
	await _frames(2)
	if not _expect(await _panel_wait(false), "panel did not close after " + target):
		return false
	if not await _wait_not_busy(20000):
		return _expect(false, "league busy after nav " + target)
	await _frames(2)
	return true


func _search_doors() -> Array:
	if screen.search_layer == null:
		return []
	return screen.search_layer.doors()


func _find_door_exact(doors: Array, id: String) -> Dictionary:
	for d in doors:
		if str(d.get("id", "")) == id:
			return d
	return {}


func _find_door_prefix(doors: Array, prefix: String) -> Dictionary:
	for d in doors:
		if str(d.get("id", "")).begins_with(prefix):
			return d
	return {}


func _door_ids(doors: Array) -> String:
	var ids: Array = []
	for d in doors:
		ids.append(str(d.get("id", "")))
	return str(ids)


func _ensure_search_collapsed() -> void:
	screen.search.touch = screen.touch
	if screen.search.field_shown() or screen.search.state.expanded:
		screen.search.collapse()
		await _frames(1)
	screen.refresh()
	await _frames(2)
	if not await _wait_not_busy(20000):
		return
	await _frames(2)


func _open_collapsed_search() -> bool:
	await _ensure_search_collapsed()
	var doors := _search_doors()
	var door := _find_door_exact(doors, "search:door")
	if door.is_empty():
		return _expect(false, "collapsed touch search door missing (doors=%s)" % _door_ids(doors))
	var r: Rect2 = door["rect"]
	await _touch_tap(r.get_center())
	await _frames(2)
	if not screen.search.focused:
		var field := _find_door_prefix(_search_doors(), "search:field")
		if not field.is_empty():
			await _touch_tap((field["rect"] as Rect2).get_center())
			await _frames(2)
	if not _expect(screen.search.focused, "search field not focused after door tap (mode=%s has=%s layer_vis=%s doors=%s expanded=%s field_shown=%s vp=%s)" % [str(screen.mode), str(screen.has_search()), str(screen.search_layer.visible), str(_door_ids(_search_doors())), str(screen.search.state.expanded), str(screen.search.field_shown()), str(screen.design_vp())]):
		return false
	if not _expect(screen.search.field_shown(), "search field not shown after door tap"):
		return false
	await _frames(1)
	return true


func _search_clear() -> void:
	var clear := _find_door_exact(_search_doors(), "search:clear")
	if not clear.is_empty():
		await _touch_tap((clear["rect"] as Rect2).get_center())
		await _frames(2)
	if screen.search.state.query != "":
		await _type_backspaces(screen.search.state.query.length())
		await _frames(2)


func _search_row_rect(index: int) -> Rect2:
	var doors := _search_doors()
	var d := _find_door_exact(doors, "search:row:%d" % index)
	if d.is_empty():
		return Rect2()
	return d["rect"]


func _search_club_row(wanted_id: String) -> Dictionary:
	var rows: Array = screen.search.state.rows
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if str(row.get("type", "")) != EntitySearch.CLUB:
			continue
		if str(row.get("id", "")) == wanted_id:
			return {"index": i, "id": wanted_id}
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if str(row.get("type", "")) == EntitySearch.CLUB:
			var cid := str(row.get("id", ""))
			if not season.record.interest.is_interested(cid):
				return {"index": i, "id": cid}
	return {}


func _search_player_row() -> Dictionary:
	var rows: Array = screen.search.state.rows
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if str(row.get("type", "")) != EntitySearch.PLAYER:
			continue
		var pid := str(row.get("id", ""))
		if not season.record.player_interest.is_starred(pid):
			return {"index": i, "id": pid}
	return {}


func _club_name(club_id: String) -> String:
	var row: Dictionary = PLRepository.shared().club_row(club_id)
	return str(row.get("name", club_id))


func _player_candidates() -> Array:
	var out: Array = []
	var rows: Array = PLDatabase.rows("SELECT id, name FROM player WHERE club_id <> '' ORDER BY id LIMIT 400;")
	for r in rows:
		var name := str(r.get("name", ""))
		var parts: PackedStringArray = name.split(" ", false)
		for part in parts:
			var tok := part.strip_edges()
			if tok.length() >= 4:
				out.append({"id": str(r.get("id", "")), "query": tok})
				break
	return out


func _table_club_ids() -> Array:
	var out: Array = []
	for e in screen.buttons:
		var eid := str(e.get("id", ""))
		if not eid.begins_with("club:"):
			continue
		var cid := eid.substr(5)
		if cid != "" and not out.has(cid):
			out.append(cid)
	return out


func _find_button_entry(screen_obj, exact: String, prefix: String, clip: Rect2 = Rect2()) -> Dictionary:
	var arr: Array = screen_obj.buttons
	for i in range(arr.size() - 1, -1, -1):
		var e = arr[i]
		if not (e is Dictionary):
			continue
		var eid := str(e.get("id", ""))
		var match_id := exact != "" and eid == exact
		if prefix != "" and eid.begins_with(prefix):
			match_id = true
		if not match_id:
			continue
		var r: Rect2 = e.get("rect", Rect2())
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if clip != Rect2() and not clip.has_point(r.get_center()):
			continue
		return e
	return {}


func _phase_a_holds() -> bool:
	if not await _create_season("Mobile Input"):
		return false
	if not await _advance_to_matchday():
		return false
	var state_before := "%s|%s|%d" % [str(season.save.current_date()), str(screen.mode), season.record.fixtures.unplayed()]
	var hub_clubs: Array = _zone_candidates(screen, InterestNames.CLUB)
	if not _expect(not hub_clubs.is_empty(), "hub fixture list has no club name zones (rows_names=%s)" % str(screen.rows_names.zones.size())):
		return false
	var hub_pick := _pick_candidate(hub_clubs, screen, InterestNames.CLUB)
	if not _expect(not hub_pick.is_empty(), "no unfollowed club zone on hub"):
		return false
	var hub_id := str(hub_pick["id"])
	if not await _hold_menu_check(screen.interest, hub_pick["p"], InterestNames.CLUB, hub_id, "hub-club"):
		return false
	if not await _interest_toggle(screen.interest, InterestNames.CLUB, hub_id, "hub-club"):
		return false
	if not await _hold_menu_check(screen.interest, hub_pick["p"], InterestNames.CLUB, hub_id, "hub-dismiss"):
		return false
	if not await _interest_dismiss_close(screen.interest, "hub-dismiss"):
		return false
	if not await _hold_menu_check(screen.interest, hub_pick["p"], InterestNames.CLUB, hub_id, "hub-outside"):
		return false
	if not await _interest_dismiss_outside(screen.interest, "hub-outside", hub_id, InterestNames.CLUB):
		return false
	if not _expect(str(screen.mode) == LeagueScreen.MODE_HUB and not scene.wiki_host.is_showing(),
			"hub state changed after holds"):
		return false
	_case("phase-a-hub")

	if not await _nav_via_panel("nav:table"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_TABLE, "table did not open via panel (mode=%s)" % str(screen.mode)):
		return false
	if not _expect(screen.touch, "league screen touch false on table"):
		return false
	var table_clubs: Array = _zone_candidates(screen, InterestNames.CLUB)
	if not _expect(not table_clubs.is_empty(), "table has no visible club name zones"):
		return false
	var drag_pick := _pick_candidate(table_clubs, screen, InterestNames.CLUB)
	if drag_pick.is_empty():
		drag_pick = table_clubs[0]
	var before_scroll: float = screen.body.scroll
	await _mouse_drag(drag_pick["p"], Vector2(0, -130.0), 7)
	await _frames(2)
	var after_scroll: float = screen.body.scroll
	if not _expect(after_scroll > before_scroll, "table vertical touch-drag did not scroll (scroll %f -> %f)" % [before_scroll, after_scroll]):
		return false
	if not _expect(not screen.interest.is_open(), "table drag opened interest card"):
		return false
	if not _expect(not scene.wiki_host.is_showing(), "table drag opened Club Wiki"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_TABLE, "table drag left table mode"):
		return false
	_case("table-drag")

	var table_after: Array = _zone_candidates(screen, InterestNames.CLUB)
	var table_pick := _pick_candidate(table_after, screen, InterestNames.CLUB)
	if table_pick.is_empty():
		table_pick = table_after[0] if not table_after.is_empty() else {}
	if not _expect(not table_pick.is_empty(), "no table club zone after drag"):
		return false
	var table_id := str(table_pick["id"])
	var table_was_followed: bool = season.record.interest.is_interested(table_id)
	if not await _hold_menu_check(screen.interest, table_pick["p"], InterestNames.CLUB, table_id, "table-club"):
		return false
	if not await _interest_toggle(screen.interest, InterestNames.CLUB, table_id, "table-club"):
		return false
	if not _expect(season.record.interest.is_interested(table_id) != table_was_followed, "table follow did not toggle"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_TABLE, "table hold changed mode"):
		return false
	_case("phase-a-table")

	screen.pages.land_hub()
	await _frames(3)
	if not await _wait_not_busy(20000):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_HUB, "hub did not reopen from table"):
		return false
	if not await _open_collapsed_search():
		return false
	var search_clubs: Array = _zone_candidates(screen, InterestNames.CLUB)
	var query_club := _pick_candidate(search_clubs, screen, InterestNames.CLUB)
	var q_club_id := str(query_club["id"]) if not query_club.is_empty() else ""
	if q_club_id == "":
		var buckets: Array = _table_club_ids()
		for cid in buckets:
			if not season.record.interest.is_interested(str(cid)):
				q_club_id = str(cid)
				break
	if not _expect(q_club_id != "", "no unfollowed club id for search query"):
		return false
	var q_name := _club_name(q_club_id)
	await _type_text(q_name)
	await _frames(2)
	if not _expect(screen.search.state.query == q_name, "search query mismatch: %s != %s" % [screen.search.state.query, q_name]):
		return false
	if not _expect(screen.search.state.open, "search results not open after typing club query"):
		return false
	var club_row := _search_club_row(q_club_id)
	if not _expect(not club_row.is_empty(), "no club result row for query %s (rows=%s)" % [q_name, str(screen.search.state.rows.size())]):
		return false
	var club_rid := str(club_row["id"])
	var club_row_rect := _search_row_rect(int(club_row["index"]))
	if not _expect(club_row_rect.size.x > 0.0 and club_row_rect.size.y > 0.0, "search club row rect missing"):
		return false
	if not await _hold_menu_check(screen.interest, club_row_rect.get_center(), InterestNames.CLUB, club_rid, "search-club"):
		return false
	if not await _interest_toggle(screen.interest, InterestNames.CLUB, club_rid, "search-club"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_HUB and not scene.wiki_host.is_showing(), "search club hold navigated or loaded a page"):
		return false
	_case("search-club")

	await _search_clear()
	await _frames(1)
	var candidates: Array = _player_candidates()
	var picked := {}
	var player_rect := Rect2()
	for cand in candidates:
		await _search_clear()
		var pq := str(cand["query"])
		await _type_text(pq)
		await _frames(2)
		var prow := _search_player_row()
		if prow.is_empty():
			continue
		var rect := _search_row_rect(int(prow["index"]))
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		picked = prow
		player_rect = rect
		break
	if not _expect(not picked.is_empty(), "no player result row came back for any candidate surname"):
		return false
	var player_id := str(picked["id"])
	if not await _hold_menu_check(screen.interest, player_rect.get_center(), InterestNames.PLAYER, player_id, "search-player"):
		return false
	if not await _interest_toggle(screen.interest, InterestNames.PLAYER, player_id, "search-player"):
		return false
	if not _expect(not scene.wiki_host.is_showing(), "search player hold opened a wiki page"):
		return false
	_case("search-player")
	await _search_clear()
	await _key_escape()
	await _key_escape()
	await _ensure_search_collapsed()
	if not _expect(screen.mode == LeagueScreen.MODE_HUB, "hub mode lost during search holds"):
		return false
	if not _expect(state_before.begins_with(str(season.save.current_date())), "season date changed unexpectedly"):
		return false
	_case("phase-a-portrait")

	await _resize_live(LAND)
	if not _expect_phone_vp(screen.design_vp(), false, "landscape league"):
		return false
	if not _expect(screen.touch, "league screen touch false on landscape"):
		return false
	await _frames(2)
	var land_clubs: Array = _zone_candidates(screen, InterestNames.CLUB)
	if not _expect(not land_clubs.is_empty(), "landscape hub has no club zones"):
		return false
	var land_pick := _pick_candidate(land_clubs, screen, InterestNames.CLUB)
	if land_pick.is_empty():
		land_pick = land_clubs[0]
	var land_id := str(land_pick["id"])
	if not await _hold_menu_check(screen.interest, land_pick["p"], InterestNames.CLUB, land_id, "hub-landscape"):
		return false
	if not await _interest_dismiss_outside(screen.interest, "hub-landscape", land_id, InterestNames.CLUB):
		return false
	var land_drag: Array = _zone_candidates(screen, InterestNames.CLUB)
	var ld: Dictionary = land_drag[0] if not land_drag.is_empty() else {}
	if not _expect(not ld.is_empty(), "landscape hub has no zone for drag"):
		return false
	var ls_before: float = screen.body.scroll
	await _mouse_drag(ld["p"], Vector2(0, -120.0), 7)
	await _frames(2)
	var ls_after: float = screen.body.scroll
	if not _expect(not screen.interest.is_open(), "landscape drag opened interest card"):
		return false
	if not _expect(not scene.wiki_host.is_showing(), "landscape drag opened wiki"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_HUB, "landscape drag changed hub mode"):
		return false
	if screen.body.max_scroll() > 0.01:
		if not _expect(ls_after > ls_before, "landscape drag did not scroll hub (%f -> %f)" % [ls_before, ls_after]):
			return false
	_case("phase-a-landscape")
	await _resize_live(PHONE)
	if not _expect_phone_vp(screen.design_vp(), true, "league portrait"):
		return false
	return _check_gate("phase-a")


func _wiki_wait_body() -> bool:
	var t0 := _now_ms()
	while _now_ms() - t0 < 3000:
		var w = scene.wiki_host.screen
		if w != null and w.body != null and w.body.rows().size() > 0:
			return true
		await process_frame
	return false


func _wiki_in_body(p: Vector2) -> bool:
	var w = scene.wiki_host.screen
	var body = w.body
	var clip := Rect2(body.position, body.size)
	return p.x >= clip.position.x + 6.0 and p.x <= clip.end.x - 6.0 and p.y >= clip.position.y + 10.0 and p.y <= clip.end.y - 10.0


func _wiki_stat_cell() -> Dictionary:
	var w = scene.wiki_host.screen
	var body = w.body
	var origin: Vector2 = body.position
	var scroll_y: float = body.scroll
	for row in body.rows():
		var cells: Array = row.get("stat_cells", [])
		if cells.is_empty():
			continue
		var rr: Rect2 = row["rect"]
		for cell in cells:
			var st: Dictionary = cell.get("stat", {})
			var metric := str(st.get("metric", ""))
			if metric == "":
				continue
			var lr: Rect2 = cell["rect"]
			var content := rr.position + lr.position + lr.size * 0.5
			var p := origin + Vector2(content.x, content.y - scroll_y)
			if not _wiki_in_body(p):
				continue
			return {"p": p, "metric": metric, "scope": str(st.get("scope", "")), "position": str(st.get("position", ""))}
	return {}


func _wiki_stathub_door_point() -> Vector2:
	var w = scene.wiki_host.screen
	var body = w.body
	var origin: Vector2 = body.position
	var scroll_y: float = body.scroll
	for row in body.rows():
		if str(row.get("k", "")) != "door":
			continue
		var id := str(row.get("id", ""))
		if not id.begins_with("stathub:"):
			continue
		var rr: Rect2 = row["rect"]
		var p := origin + Vector2(rr.position.x + rr.size.x * 0.5, rr.position.y + rr.size.y * 0.5 - scroll_y)
		if _wiki_in_body(p):
			return p
	return Vector2(-1.0, -1.0)


func _phase_b_stack() -> bool:
	if not await _nav_via_panel("nav:table"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_TABLE, "phase-b: not on table"):
		return false
	var club_ids: Array = _table_club_ids()
	if not _expect(club_ids.size() >= 2, "phase-b: need two club ids on table (got %s)" % str(club_ids)):
		return false
	var open_club := ""
	var body_clip := Rect2(screen.body.position, screen.body.size)
	for cid in club_ids:
		var entry := _find_button_entry(screen, "club:" + str(cid), "", body_clip)
		if entry.is_empty():
			continue
		open_club = str(cid)
		var r: Rect2 = entry["rect"]
		await _touch_tap(r.get_center())
		await _frames(2)
		break
	if not _expect(open_club != "", "phase-b: no visible club row on table"):
		return false
	var wt0 := _now_ms()
	while _now_ms() - wt0 < 2500 and not scene.wiki_host.is_showing():
		await process_frame
	if not _expect(scene.wiki_host.is_showing(), "phase-b: tapping club row did not open Wiki over league"):
		return false
	if not _expect(scene.wiki_host.from_league, "phase-b: wiki not opened over league"):
		return false
	if not _expect(not scene.menus.league.layer.visible, "phase-b: league layer still visible under wiki"):
		return false
	if not _expect(await _wiki_wait_body(), "phase-b: wiki body rows not ready"):
		return false
	var first_cur: Dictionary = scene.wiki_host.screen.current()
	var first_wiki_page := str(first_cur.get("page", ""))
	if not _expect(first_wiki_page == "team", "phase-b: wiki opened page %s != team" % first_wiki_page):
		return false
	_case("phase-b-open-wiki")
	var stat_cell := _wiki_stat_cell()
	if stat_cell.is_empty():
		var prow: Dictionary = PLDatabase.row("SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [open_club])
		if not _expect(not prow.is_empty(), "phase-b: team wiki has no stat cell and no player to push"):
			return false
		scene.wiki_host.screen.push(WikiModel.PLAYER, str(prow["id"]))
		await _frames(4)
		if not await _wiki_wait_body():
			return _expect(false, "phase-b: player wiki body rows not ready")
		stat_cell = _wiki_stat_cell()
	if not _expect(not stat_cell.is_empty(), "phase-b: wiki has no stat metric cell"):
		return false
	await _touch_tap(stat_cell["p"])
	await _frames(3)
	if not _expect(str(scene.wiki_host.screen.state.stat_expanded.get("metric", "")) == str(stat_cell["metric"]), "phase-b: stat cell did not expand (expanded=%s metric=%s)" % [str(scene.wiki_host.screen.state.stat_expanded), str(stat_cell["metric"])]):
		return false
	await _frames(2)
	var hub_pt := _wiki_stathub_door_point()
	if not _expect(hub_pt.x >= 0.0, "phase-b: VIEW LEADERBOARD stathub door not visible"):
		return false
	await _touch_tap(hub_pt)
	var st0 := _now_ms()
	while _now_ms() - st0 < 2500 and str(screen.mode) != LeagueScreen.MODE_STATS:
		await process_frame
	if not _expect(screen.mode == LeagueScreen.MODE_STATS, "phase-b: stat hub did not open (mode=%s)" % str(screen.mode)):
		return false
	if not _expect(not screen.state.stats_return.is_empty(), "phase-b: stat hub stats_return empty"):
		return false
	_case("phase-b-wiki-stathub")

	if not await _wait_not_busy(20000):
		return false
	await _ensure_search_collapsed()
	if not await _open_collapsed_search():
		return false
	await _type_text("Arsenal")
	await _frames(2)
	if not _expect(screen.search.state.query != "" and screen.search.state.open, "phase-b: stat hub search query did not open list"):
		return false
	var q_kept: String = str(screen.search.state.query)
	await _back()
	if not _expect(screen.search.state.open == false, "phase-b: Back #1 did not close search list"):
		return false
	if not _expect(screen.search.state.query == q_kept, "phase-b: Back #1 cleared query"):
		return false
	await _back()
	if not _expect(screen.search.focused == false, "phase-b: Back #2 did not blur search field"):
		return false
	if not _expect(screen.search.state.query == "", "phase-b: Back #2 did not clear query"):
		return false
	await _back()
	if not _expect(scene.wiki_host.is_showing(), "phase-b: Back #3 did not leave Stat Hub back to Wiki"):
		return false
	_case("phase-b-search-ladder")

	var wscr = scene.wiki_host.screen
	var depth: int = wscr.stack.size()
	while depth > 1:
		wscr.back()
		await _frames(2)
		depth = wscr.stack.size()
	if not _expect(depth == 1, "phase-b: wiki base depth %d != 1 before push" % depth):
		return false
	wscr.push(WikiModel.TEAM, str(club_ids[1]))
	await _frames(4)
	if not _expect(wscr.stack.size() == 2, "phase-b: wiki stack depth %d != 2 after push" % wscr.stack.size()):
		return false
	await _wait_ms(GUARD_MS + 10)
	scene._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	scene._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(3)
	if not _expect(scene.wiki_host.is_showing(), "phase-b: rapid double Back closed Wiki"):
		return false
	if not _expect(wscr.stack.size() == 1, "phase-b: rapid double Back popped %d pages (expected 1)" % (2 - wscr.stack.size())):
		return false
	_case("phase-b-double-back")

	await _back()
	if not _expect(not scene.wiki_host.is_showing(), "phase-b: Back did not close Wiki"):
		return false
	if not _expect(scene.menus.league.layer.visible, "phase-b: league layer not visible after closing Wiki"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_TABLE, "phase-b: closing Wiki did not restore League Table (mode=%s)" % str(screen.mode)):
		return false
	_case("phase-b-close-wiki")
	await _back()
	if not _expect(screen.mode == LeagueScreen.MODE_HUB, "phase-b: Back did not pop Table to Hub (mode=%s)" % str(screen.mode)):
		return false
	if not _expect(screen.nav.is_empty(), "phase-b: League nav stack not empty on Hub"):
		return false
	await _back()
	if not _expect(screen.mode == LeagueScreen.MODE_HUB and scene.menus.league.is_open(), "phase-b: Back on Hub closed league"):
		return false
	_case("phase-b-hub")

	if not await _nav_via_panel("nav:system"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_SYSTEM, "phase-b: system door did not open System (mode=%s)" % str(screen.mode)):
		return false
	var quit_btn := _find_button_entry(screen, "sys:quit", "")
	if not _expect(not quit_btn.is_empty(), "phase-b: sys:quit door missing"):
		return false
	await _touch_tap((quit_btn["rect"] as Rect2).get_center())
	await _frames(3)
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_CONFIRM, "phase-b: QUIT did not open Quit Confirm (shell=%s)" % scene.menus.shell.screen):
		return false
	if not _expect(scene.menus.league.is_open() and screen.season == season, "phase-b: league state lost under Quit Confirm"):
		return false
	await _back()
	if not _expect(scene.menus.shell.screen != AppShell.SCREEN_CONFIRM, "phase-b: Back did not cancel Quit Confirm"):
		return false
	if not _expect(scene.menus.league.is_open() and screen.mode == LeagueScreen.MODE_SYSTEM, "phase-b: cancel did not return to System with season open"):
		return false
	_case("phase-b-quit-cancel")

	var menu_btn := _find_button_entry(screen, "sys:menu", "")
	if not _expect(not menu_btn.is_empty(), "phase-b: sys:menu door missing"):
		return false
	await _touch_tap((menu_btn["rect"] as Rect2).get_center())
	await _frames(4)
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU and scene.menus.shell.active(), "phase-b: MAIN MENU did not open (shell=%s)" % scene.menus.shell.screen):
		return false
	season = null
	await _back()
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_CONFIRM, "phase-b: Back on Main Menu did not raise Quit Confirm (shell=%s)" % scene.menus.shell.screen):
		return false
	await _back()
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU, "phase-b: Back did not cancel Quit Confirm to Main Menu"):
		return false
	_case("phase-b-menu-cancel")
	return _check_gate("phase-b-stack")


func _menu_door_tap(id: String) -> bool:
	var r: Rect2 = scene.menus.shell.menu.rect_for(id)
	if not _expect(r.size.x > 0.0 and r.size.y > 0.0, "menu door %s missing (rect=%s)" % [id, str(r)]):
		return false
	await _touch_tap(r.get_center())
	await _frames(3)
	return true


func _selector_confirm_tap() -> bool:
	var v = scene.selector.view
	if not _expect(v != null, "selector view missing"):
		return false
	var r: Rect2 = v.rect_for("confirm")
	if not _expect(r.size.x > 0.0 and r.size.y > 0.0, "selector confirm rect missing (%s)" % str(r)):
		return false
	await _touch_tap(r.get_center())
	await _frames(3)
	return true


func _prematch_kick_tap() -> bool:
	var ps = scene.prematch.screen
	if not _expect(ps != null, "prematch screen missing"):
		return false
	var r: Rect2 = ps.rect_for("kick")
	if not _expect(r.size.x > 0.0 and r.size.y > 0.0, "prematch kick rect missing (%s)" % str(r)):
		return false
	await _touch_tap(r.get_center())
	await _frames(3)
	return true


func _start_standalone_live() -> bool:
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU and scene.menus.shell.active(), "start_standalone: Main Menu not active"):
		return false
	if not await _menu_door_tap("start"):
		return false
	if not _expect(scene.select_open, "start did not open fixture picker"):
		return false
	if not await _selector_confirm_tap():
		return false
	if not _expect(scene.prematch.is_open(), "confirm picker did not open prematch"):
		return false
	if not await _prematch_kick_tap():
		return false
	var t0 := _now_ms()
	while _now_ms() - t0 < 4000 and not scene.match_started:
		await process_frame
	if not _expect(scene.match_started, "kick did not start live match"):
		return false
	if not _expect(scene.engine != null, "live match has no engine"):
		return false
	await _frames(4)
	return true


func _go_main_menu_from_league() -> bool:
	if not _expect(scene.menus.league_active(), "go_main_menu: league not active"):
		return false
	if not await _nav_via_panel("nav:system"):
		return false
	var mb := _find_button_entry(screen, "sys:menu", "")
	if not _expect(not mb.is_empty(), "go_main_menu: sys:menu missing"):
		return false
	await _touch_tap((mb["rect"] as Rect2).get_center())
	await _frames(5)
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU and scene.menus.shell.active(), "go_main_menu: Main Menu not active"):
		return false
	season = null
	return true


func _phase_b_match() -> bool:
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU and scene.menus.shell.active(), "match stack: Main Menu not active"):
		return false
	if not await _menu_door_tap("start"):
		return false
	if not _expect(scene.select_open, "match stack: fixture picker did not open"):
		return false
	await _back()
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU and scene.menus.shell.active(), "match stack: Back did not return to Main Menu"):
		return false
	if not _expect(not scene.select_open and not scene.prematch.is_open(), "match stack: picker/prematch still open after Back"):
		return false
	_case("match-picker-back")
	if not await _menu_door_tap("start"):
		return false
	if not await _selector_confirm_tap():
		return false
	if not _expect(scene.prematch.is_open(), "match stack: KICK OFF picker did not open prematch briefing"):
		return false
	await _back()
	if not _expect(not scene.prematch.is_open(), "match stack: Back did not cancel prematch briefing"):
		return false
	if not _expect(not scene.match_started, "match stack: Back from briefing started the match"):
		return false
	if not _expect(scene.select_open, "match stack: Back from briefing did not reopen picker"):
		return false
	_case("match-prematch-back")
	if not await _selector_confirm_tap():
		return false
	if not _expect(scene.prematch.is_open(), "match stack: re-entered picker did not open prematch"):
		return false
	if not await _prematch_kick_tap():
		return false
	var t0 := _now_ms()
	while _now_ms() - t0 < 4000 and not scene.match_started:
		await process_frame
	if not _expect(scene.match_started and scene.engine != null, "match stack: KICK OFF did not enter live standalone match"):
		return false
	await _frames(4)
	await _back()
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU and scene.menus.shell.active(), "match stack: bare Back did not step to Main Menu"):
		return false
	if not _expect(scene.paused, "match stack: match not paused under Main Menu"):
		return false
	if not _expect(scene.match_started, "match stack: bare Back lost match"):
		return false
	var resume_rect: Rect2 = scene.menus.shell.menu.rect_for("resume")
	if not _expect(resume_rect.size.x > 0.0 and resume_rect.size.y > 0.0, "match stack: RESUME MATCH door missing"):
		return false
	_case("match-bare-back")
	await _back()
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_CONFIRM, "match stack: Back on Main Menu did not raise Quit Confirm"):
		return false
	await _back()
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU, "match stack: Back did not cancel Quit Confirm to Main Menu"):
		return false
	_case("match-quit-cancel")
	if not await _menu_door_tap("resume"):
		return false
	if not _expect(not scene.menus.shell.active(), "match stack: RESUME did not close Main Menu"):
		return false
	if not _expect(not scene.paused, "match stack: RESUME did not unpause match"):
		return false
	if not _expect(scene.match_started and scene.engine != null, "match stack: RESUME lost live match"):
		return false
	_case("match-resume")

	if not await _create_season("Mobile Watch"):
		return false
	if not await _advance_to_matchday():
		return false
	var watch_req: Dictionary = {}
	var plan: Array = season.plan()
	for fx in plan:
		watch_req = season.start_watch(str(fx.get("id", "")))
		if not watch_req.is_empty() and not bool(watch_req.get("short", false)):
			break
		watch_req = {}
	if not _expect(not watch_req.is_empty(), "watch: no playable fixture on hub"):
		return false
	LeagueSeasonAdvanceFlow.request_watch(screen, watch_req)
	var pw0 := _now_ms()
	while _now_ms() - pw0 < 2500 and not scene.prematch.is_open():
		await process_frame
	if not _expect(scene.prematch.is_open(), "watch: request_watch did not open prematch"):
		return false
	if not await _prematch_kick_tap():
		return false
	var mw0 := _now_ms()
	while _now_ms() - mw0 < 4000 and not scene.match_started:
		await process_frame
	if not _expect(scene.match_started and scene.engine != null, "watch: kick did not start watched match"):
		return false
	await _frames(4)
	await _back()
	if not _expect(scene.menus.league_active(), "watch: Back did not return to League Hub"):
		return false
	if not _expect(scene.menus.league.watch.settling(), "watch: league.watch.settling() false after Back"):
		return false
	screen = scene.menus.league.screen
	if not _expect(screen != null and screen.mode == LeagueScreen.MODE_HUB, "watch: returned not on Hub"):
		return false
	_case("watch-back")
	if not await _wait_not_busy(30000):
		return _expect(false, "watch: busy did not settle")
	await _wait_ms(200)
	if not _expect(scene.menus.league.layer.visible, "watch: league layer not visible after settling"):
		return false
	return _check_gate("phase-b-match")


func _hud_button(id: String) -> Dictionary:
	scene.hud.queue_redraw()
	await _frames(2)
	var arr: Array = scene.hud.buttons
	for i in range(arr.size() - 1, -1, -1):
		var e = arr[i]
		if e is Dictionary and str(e.get("id", "")) == id:
			return e
	return {}


func _pause_is_on() -> bool:
	return bool(scene.paused)


func _pitch_point(margin: float = 36.0) -> Vector2:
	var vp: Vector2 = scene.hud.design_vp()
	var band: Rect2 = HudLayout.pitch_band(vp, scene.touch)
	var cands := [band.get_center(), Vector2(band.position.x + band.size.x * 0.3, band.get_center().y),
		Vector2(band.position.x + band.size.x * 0.7, band.get_center().y),
		Vector2(band.get_center().x, band.position.y + band.size.y * 0.35),
		Vector2(band.get_center().x, band.position.y + band.size.y * 0.65)]
	for c in cands:
		if not band.grow(-margin).has_point(c):
			continue
		if scene.hud.chrome_claims(c):
			continue
		if scene.view.pick(_to_screen(c)) >= 0:
			continue
		return c
	return Vector2(-1.0, -1.0)


func _pause_guard(tag: String, before_pause: bool, pause_center: Vector2) -> bool:
	_emulated_click(pause_center)
	await _frames(2)
	if not _expect(_pause_is_on() == before_pause, "%s: emulated pause click toggled paused state" % tag):
		return false
	return true


func _phase_c_match_gestures() -> bool:
	if not _expect(scene.menus.league_active(), "phase-c: league not active for menu step"):
		return false
	if not await _go_main_menu_from_league():
		return false
	if not await _ui_start_live_match():
		return false
	await _resize_live(LAND)
	if not _expect_phone_vp(scene.hud.design_vp(), false, "phase-c hud landscape"):
		return false
	await _frames(2)
	var pause_btn := await _hud_button("pause")
	if not _expect(not pause_btn.is_empty(), "phase-c: pause button missing in HUD buttons"):
		return false
	var pause_center: Vector2 = (pause_btn["rect"] as Rect2).get_center()
	var paused_before: bool = scene.paused
	await _touch_tap(pause_center)
	await _frames(2)
	if not _expect(scene.paused != paused_before, "phase-c: touch tap pause did not toggle paused (was %s)" % str(paused_before)):
		return false
	var paused_now: bool = scene.paused
	_case("match-touch-pause")

	scene.fast_mode = false
	scene.skip_armed = false
	scene.camera.set_mode("follow")
	scene.camera.snap()
	await _frames(2)
	if not _expect(scene.camera.mode == "follow", "phase-c: camera mode %s != follow" % scene.camera.mode):
		return false
	var clear_pt := _pitch_point()
	if not _expect(clear_pt.x >= 0.0, "phase-c: no clear pitch point found"):
		return false
	var sc: float = scene.hud_scale
	var center_px := _to_screen(clear_pt)
	var before_zoom: float = scene.camera.user_zoom
	var before_focus: int = scene.focus_id
	var before_mode: String = scene.camera.mode
	var a_px := center_px - Vector2(22.0, 0.0) * sc
	var b_px := center_px + Vector2(22.0, 0.0) * sc
	_touch_px(0, a_px, true)
	_touch_px(1, b_px, true)
	await _frames(1)
	_drag_px(1, center_px + Vector2(80.0, 0.0) * sc, Vector2(42.0, 0.0) * sc)
	await _frames(1)
	if not await _pause_guard("phase-c-pinch", paused_now, pause_center):
		_touch_px(0, a_px, false)
		_touch_px(1, center_px + Vector2(80.0, 0.0) * sc, false)
		return false
	_touch_px(0, a_px, false)
	_touch_px(1, center_px + Vector2(80.0, 0.0) * sc, false)
	await _frames(2)
	if not _expect(scene.camera.user_zoom > before_zoom, "phase-c: pinch did not increase user_zoom (%f -> %f)" % [before_zoom, scene.camera.user_zoom]):
		return false
	if not _expect(scene.camera.mode == before_mode and before_mode == "follow", "phase-c: pinch changed camera mode (now %s)" % scene.camera.mode):
		return false
	if not _expect(scene.focus_id == before_focus, "phase-c: pinch changed focus_id (%d -> %d)" % [before_focus, scene.focus_id]):
		return false
	_case("match-pinch")

	scene.focus_id = -1
	scene.actors.focus_id = -1
	await _frames(1)
	var pan_start := _pitch_point()
	if not _expect(pan_start.x >= 0.0, "phase-c: no clear pitch point for pan"):
		return false
	var before_aim: Vector2 = scene.camera.aim
	var start_px := _to_screen(pan_start)
	_touch_px(0, start_px, true)
	await _frames(1)
	var pan_cur := start_px
	for i in range(3):
		var rel := Vector2(24.0, 0.0) * sc
		pan_cur += rel
		_drag_px(0, pan_cur, rel)
		await _frames(1)
	if not await _pause_guard("phase-c-pan", paused_now, pause_center):
		_touch_px(0, pan_cur, false)
		return false
	_touch_px(0, pan_cur, false)
	await _frames(2)
	if not _expect(scene.camera.mode == "free", "phase-c: pan did not enter free camera (mode=%s)" % scene.camera.mode):
		return false
	if not _expect(scene.camera.aim.distance_to(before_aim) > 0.01, "phase-c: pan did not move camera.aim"):
		return false
	if not _expect(scene.camera.aim.x < before_aim.x, "phase-c: right pan did not move aim right direction (aim %s -> %s)" % [str(before_aim), str(scene.camera.aim)]):
		return false
	if not _expect(scene.focus_id == -1, "phase-c: pan set focus_id %d" % scene.focus_id):
		return false
	_case("match-pan")

	scene.camera.set_mode("full")
	scene.camera.snap()
	scene.focus_id = -1
	scene.actors.focus_id = -1
	await _frames(3)
	if not _expect(scene.camera.mode == "full", "phase-c: recenter to full failed (mode=%s)" % scene.camera.mode):
		return false
	var token := _token_clear_point()
	if not _expect(not token.is_empty(), "phase-c: no on-pitch player token clear of HUD chrome"):
		return false
	var token_px := _to_screen(token["p"])
	_touch_px(0, token_px, true)
	_touch_px(0, token_px, false)
	await _frames(3)
	if not _expect(scene.focus_id == int(token["id"]), "phase-c: token tap focus_id=%d expected %d" % [scene.focus_id, int(token["id"])]):
		return false
	var profile_btn := await _hud_button("profile")
	if not _expect(not profile_btn.is_empty(), "phase-c: focused Player Card missing PROFILE button"):
		return false
	_case("match-token-focus")
	await _touch_tap((profile_btn["rect"] as Rect2).get_center())
	var wt0 := _now_ms()
	while _now_ms() - wt0 < 2500 and not scene.wiki_host.is_showing():
		await process_frame
	if not _expect(scene.wiki_host.is_showing(), "phase-c: PROFILE touch tap did not open player Wiki"):
		return false
	if not _expect(not scene.wiki_host.from_league, "phase-c: player Wiki opened from league instead of match"):
		return false
	var cur: Dictionary = scene.wiki_host.screen.current()
	var token_key := str(token.get("key", ""))
	if not _expect(str(cur.get("page", "")) == WikiModel.PLAYER and str(cur.get("id", "")) == token_key,
			"phase-c: Wiki page %s/%s != player/%s" % [str(cur.get("page", "")), str(cur.get("id", "")), token_key]):
		return false
	_case("match-profile-touch")
	await _back()
	if not _expect(not scene.wiki_host.is_showing(), "phase-c: Back did not close player Wiki"):
		return false
	if not _expect(scene.match_started and scene.engine != null, "phase-c: closing Wiki lost live match"):
		return false
	_case("match-wiki-back")

	var dug_btn := await _hud_button("dugout")
	if not _expect(not dug_btn.is_empty(), "phase-c: dugout HUD button missing"):
		return false
	if scene.hud.dugout.visible():
		await _touch_tap((dug_btn["rect"] as Rect2).get_center())
		await _frames(2)
	await _touch_tap((dug_btn["rect"] as Rect2).get_center())
	await _frames(3)
	if not _expect(scene.hud.dugout.visible(), "phase-c: tapping dugout did not open dugout"):
		return false
	var box: Rect2 = scene.hud.dugout.box
	if not _expect(box.size.x > 20.0 and box.size.y > 20.0, "phase-c: dugout box invalid %s" % str(box)):
		return false
	var before_dscroll: float = scene.hud.dugout.scroll
	var dp := Vector2(box.get_center().x, box.position.y + box.size.y * 0.5)
	var dpx := _to_screen(dp)
	_touch_px(0, dpx, true)
	await _frames(1)
	_emulated_mouse_px(dpx, true)
	await _frames(1)
	var dcur := dpx
	for i in range(3):
		var rel := Vector2(0.0, -30.0) * sc
		dcur += rel
		var mvev := InputEventMouseMotion.new()
		mvev.position = dcur
		mvev.global_position = dcur
		mvev.relative = rel
		mvev.button_mask = MOUSE_BUTTON_MASK_LEFT
		mvev.device = DEVICE_EMU
		scene._input(mvev)
		await _frames(1)
	_emulated_mouse_px(dcur, false)
	_touch_px(0, dcur, false)
	await _frames(2)
	var after_dscroll: float = scene.hud.dugout.scroll
	if after_dscroll <= before_dscroll:
		var content_h: float = 0.0
		if scene.hud.has_method("dugout_content_height"):
			content_h = scene.hud.dugout_content_height()
		if content_h > box.size.y + 2.0:
			return _expect(false, "phase-c: dugout touch drag did not scroll (%f -> %f, content %.1f > %.1f)" % [before_dscroll, after_dscroll, content_h, box.size.y])
	if not _expect(scene.hud.dugout.visible(), "phase-c: dugout drag closed dugout"):
		return false
	_case("match-dugout-drag")
	var close_btn := await _hud_button("dugout:close")
	if close_btn.is_empty():
		var inner := _find_button_entry(scene.hud, "", "dugout", Rect2(Vector2.ZERO, scene.hud.design_vp()))
		if not inner.is_empty():
			close_btn = inner
	if not _expect(not close_btn.is_empty(), "phase-c: dugout:close HUD button missing"):
		return false
	await _touch_tap((close_btn["rect"] as Rect2).get_center())
	await _frames(3)
	if not _expect(not scene.hud.dugout.visible(), "phase-c: dugout:close did not close dugout"):
		return false
	_case("match-dugout-close")

	await _resize_live(PHONE)
	if not _expect_phone_vp(scene.hud.design_vp(), true, "phase-c portrait hud"):
		return false
	await _frames(2)
	scene.camera.set_mode("follow")
	scene.camera.snap()
	var p_pause_btn := await _hud_button("pause")
	if not _expect(not p_pause_btn.is_empty(), "phase-c: portrait pause button missing"):
		return false
	var p_pause_center: Vector2 = (p_pause_btn["rect"] as Rect2).get_center()
	var p_paused_before: bool = scene.paused
	var p_clear := _pitch_point()
	if not _expect(p_clear.x >= 0.0, "phase-c: portrait no clear pitch point"):
		return false
	var p_center_px := _to_screen(p_clear)
	var p_before_zoom: float = scene.camera.user_zoom
	_touch_px(0, p_center_px - Vector2(20.0, 0.0) * sc, true)
	_touch_px(1, p_center_px + Vector2(20.0, 0.0) * sc, true)
	await _frames(1)
	_drag_px(1, p_center_px + Vector2(75.0, 0.0) * sc, Vector2(40.0, 0.0) * sc)
	await _frames(1)
	if not await _pause_guard("phase-c-portrait-pinch", p_paused_before, p_pause_center):
		_touch_px(0, p_center_px - Vector2(20.0, 0.0) * sc, false)
		_touch_px(1, p_center_px + Vector2(75.0, 0.0) * sc, false)
		return false
	_touch_px(0, p_center_px - Vector2(20.0, 0.0) * sc, false)
	_touch_px(1, p_center_px + Vector2(75.0, 0.0) * sc, false)
	await _frames(2)
	if not _expect(scene.camera.user_zoom > p_before_zoom, "phase-c: portrait pinch did not zoom"):
		return false
	if not _expect(scene.camera.mode == "follow", "phase-c: portrait pinch changed mode to %s" % scene.camera.mode):
		return false
	_case("match-portrait-pinch")
	await _resize_live(LAND)
	if not _expect_phone_vp(scene.hud.design_vp(), false, "phase-c return landscape"):
		return false
	return _check_gate("phase-c")


func _ui_start_live_match() -> bool:
	scene.menus.open_menu()
	await _frames(3)
	if not _expect(scene.menus.shell.screen == AppShell.SCREEN_MENU, "ui_start: menu did not open"):
		return false
	return await _start_standalone_live()


func _token_clear_point() -> Dictionary:
	var xf: Transform2D = scene.get_viewport().get_canvas_transform()
	var sc: float = scene.hud_scale
	var vp_px: Vector2 = Vector2(root.size)
	for p in scene.engine.players:
		var at: Vector2 = xf * p.pos
		if at.x < 8.0 or at.y < 8.0 or at.x > vp_px.x - 8.0 or at.y > vp_px.y - 8.0:
			continue
		var design := at / sc
		if scene.hud.chrome_claims(design):
			continue
		if scene.view.pick(at) != int(p.id):
			continue
		return {"p": design, "id": int(p.id), "key": str(p.key)}
	return {}


func _phase_d_resizes() -> bool:
	if not await _create_season("Mobile Resize"):
		return false
	if not await _advance_to_matchday():
		return false
	await _resize_live(LAND)
	var lvp: Vector2 = screen.design_vp()
	if not _expect_phone_vp(lvp, false, "phase-d hub landscape"):
		return false
	if not _expect(screen.touch, "phase-d: hub touch false landscape"):
		return false
	if not _expect(screen.ui_scale > 0.0 and is_equal_approx(screen.ui_scale, scene.chrome_scale), "phase-d: hub ui_scale %f not synced to chrome_scale %f" % [screen.ui_scale, scene.chrome_scale]):
		return false
	var tab_land: Rect2 = screen.panel.tab_rect(lvp)
	if not _expect(_rect_inside(tab_land, lvp), "phase-d: landscape panel tab outside vp"):
		return false
	if not _expect(not screen.panel.is_open(), "phase-d: panel unexpectedly open"):
		return false
	await _touch_tap(tab_land.get_center())
	await _frames(1)
	if not _expect(await _panel_wait(true), "phase-d: landscape panel did not open"):
		return false
	var lidx := _panel_index("nav:table")
	if not _expect(lidx >= 0, "phase-d: nav:table missing landscape"):
		return false
	var lir: Rect2 = screen.panel.item_rect(lvp, lidx)
	if not _expect(_rect_inside(lir, lvp), "phase-d: landscape nav:table rect outside vp"):
		return false
	screen.panel.close()
	await _frames(2)
	if not _expect(await _panel_wait(false), "phase-d: landscape panel did not close"):
		return false
	_case("phase-d-hub-landscape")
	await _resize_live(PHONE)
	var pvp: Vector2 = screen.design_vp()
	if not _expect_phone_vp(pvp, true, "phase-d hub portrait"):
		return false
	if not _expect(screen.touch, "phase-d: hub touch false portrait"):
		return false
	if not _expect(screen.ui_scale > 0.0 and is_equal_approx(screen.ui_scale, scene.chrome_scale), "phase-d: hub portrait ui_scale not synced"):
		return false
	var tab_port: Rect2 = screen.panel.tab_rect(pvp)
	if not _expect(_rect_inside(tab_port, pvp), "phase-d: portrait panel tab outside vp"):
		return false
	_case("phase-d-hub-portrait")
	if not await _nav_via_panel("nav:table"):
		return false
	if not _expect(screen.mode == LeagueScreen.MODE_TABLE, "phase-d: panel + nav:table did not open Table at post-resize coords"):
		return false
	_case("phase-d-hub-table")

	var club_ids: Array = _table_club_ids()
	var body_clip := Rect2(screen.body.position, screen.body.size)
	var opened := false
	for cid in club_ids:
		var entry := _find_button_entry(screen, "club:" + str(cid), "", body_clip)
		if entry.is_empty():
			continue
		await _touch_tap((entry["rect"] as Rect2).get_center())
		var wt0 := _now_ms()
		while _now_ms() - wt0 < 2000 and not scene.wiki_host.is_showing():
			await process_frame
		if scene.wiki_host.is_showing():
			opened = true
			break
	if not _expect(opened, "phase-d: could not open Wiki over table"):
		return false
	if not _expect(await _wiki_wait_body(), "phase-d: wiki body not ready"):
		return false
	await _resize_live(LAND)
	var wvp: Vector2 = scene.wiki_host.screen.design_vp()
	if not _expect_phone_vp(wvp, false, "phase-d wiki landscape"):
		return false
	scene.wiki_host.screen.queue_redraw()
	await _frames(3)
	var back_btn := _find_button_entry(scene.wiki_host.screen, "back", "")
	if not _expect(not back_btn.is_empty(), "phase-d: wiki back button missing after landscape resize"):
		return false
	var back_rect: Rect2 = back_btn["rect"]
	if not _expect(_rect_inside(back_rect, wvp), "phase-d: wiki back button rect %s outside landscape vp %s" % [str(back_rect), str(wvp)]):
		return false
	await _touch_tap(back_rect.get_center())
	await _frames(3)
	if not _expect(not scene.wiki_host.is_showing(), "phase-d: wiki Back tap failed post-resize"):
		return false
	if not _expect(scene.menus.league.layer.visible and screen.mode == LeagueScreen.MODE_TABLE, "phase-d: closing wiki did not restore League Table"):
		return false
	_case("phase-d-wiki-resize")

	if not await _go_main_menu_from_league():
		return false
	if not await _ui_start_live_match():
		return false
	await _resize_live(LAND)
	if not _expect_phone_vp(scene.hud.design_vp(), false, "phase-d live landscape hud"):
		return false
	if not _expect(_phone_vp(scene.camera.design_vp, false), "phase-d: live landscape camera design_vp %s not phone landscape" % str(scene.camera.design_vp)):
		return false
	await _frames(2)
	await _resize_live(PHONE)
	if not _expect_phone_vp(scene.hud.design_vp(), true, "phase-d live portrait hud"):
		return false
	if not _expect(_phone_vp(scene.camera.design_vp, true), "phase-d: live portrait camera design_vp %s not phone portrait" % str(scene.camera.design_vp)):
		return false
	await _frames(3)
	var p_pause := await _hud_button("pause")
	if not _expect(not p_pause.is_empty(), "phase-d: portrait pause button missing"):
		return false
	var pause_before: bool = scene.paused
	await _touch_tap((p_pause["rect"] as Rect2).get_center())
	await _frames(2)
	if not _expect(scene.paused != pause_before, "phase-d: portrait touch pause did not toggle"):
		return false
	_case("phase-d-match-portrait")

	await _resize_live(LAND)
	if not _expect_phone_vp(scene.hud.design_vp(), false, "phase-d live landscape return hud"):
		return false
	if not _expect(_phone_vp(scene.camera.design_vp, false), "phase-d: live landscape return camera design_vp %s not phone landscape" % str(scene.camera.design_vp)):
		return false
	await _frames(3)
	var d_btn := await _hud_button("dugout")
	if not _expect(not d_btn.is_empty(), "phase-d: landscape dugout button missing"):
		return false
	var dug_was: bool = scene.hud.dugout.visible()
	await _touch_tap((d_btn["rect"] as Rect2).get_center())
	await _frames(3)
	if not _expect(scene.hud.dugout.visible() != dug_was, "phase-d: landscape dugout button did not toggle"):
		return false
	if scene.hud.dugout.visible():
		var cb := await _hud_button("dugout:close")
		if cb.is_empty():
			cb = await _hud_button("dugout")
		if not _expect(not cb.is_empty(), "phase-d: dugout close button missing landscape"):
			return false
		await _touch_tap((cb["rect"] as Rect2).get_center())
		await _frames(3)
		if not _expect(not scene.hud.dugout.visible(), "phase-d: dugout did not close landscape"):
			return false
	_case("phase-d-match-landscape")
	return _check_gate("phase-d")
