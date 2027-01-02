class_name UiRobotRoute
extends RefCounted

const MAX_CONTINUE_STEPS := 14
const POPULATED_MANIFESTS := {
	"league-hub-banner": {"labels": ["DISMISS", "Robot Rovers"], "min_labels": 2},
	"league-hub-drawer": {"labels": ["LEAGUE", "NAVIGATION", "TODAY'S FIXTURES"],
		"min_labels": 5},
	"league-hub-modal": {"labels": ["STOP WATCHING?", "CONFIRM", "CANCEL"],
		"min_labels": 4},
	"league-hub-headlines": {"labels": ["TODAY'S HEADLINES", "SUGGEST WATCHES"],
		"min_labels": 6},
	"match-report-stories": {"labels": ["TODAY'S STORIES"], "min_labels": 4},
	"match-hud-active": {"state": ["hud_visible", "dugout_visible", "ticker_active",
		"added_time"], "min_hud_records": 4},
}

var driver: UiRobotDriver = null
var script_to_ids: Dictionary = {}
var visited: Dictionary = {}
var findings: Array = []
var wall_deadline_msec := 0
var density_2x_done: Dictionary = {}
var only_screens: Dictionary = {}


func _init(driver_in: UiRobotDriver, script_map: Dictionary, deadline_msec: int,
		only_screens_in: Dictionary = {}) -> void:
	driver = driver_in
	script_to_ids = script_map
	wall_deadline_msec = deadline_msec
	only_screens = only_screens_in


func run_full_route() -> bool:
	if not await _run_shell():
		return false
	if not await _run_season_start():
		return false
	if not await _run_league_loop():
		return false
	if not await _run_encyclopedia():
		return false
	if not await _run_match_loop():
		return false
	return true


func _wall_ok() -> bool:
	return wall_deadline_msec <= 0 or Time.get_ticks_msec() < wall_deadline_msec


func _record(list: Array) -> void:
	for f in list:
		var row: Dictionary = f.duplicate()
		UiRobotAuditReport.stamp_playtest(row, driver.viewport_name, driver.density_tag,
			driver.seed_value)
		findings.append(row)


func _audit_current_surface() -> String:
	var sid := UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids)
	if not sid.is_empty():
		visited[sid] = true
	var surface := _collect_surface_doors()
	var doors: Array = surface.get("doors", [])
	var hit_fn: Callable = surface.get("hit_fn", Callable())
	var root_ctrl: Control = surface.get("root", null)
	var is_match := sid == "match-hud" or sid == "match-hud-hidden"
	var dvp := driver.active_design_vp()
	var bounds := Rect2(Vector2.ZERO, dvp)
	_record(UiRobotAudit.check_occlusion(sid, doors, hit_fn, root_ctrl, driver.active_scale()))
	_record(UiRobotAudit.check_clipped_controls(
		sid, doors, bounds, bool(surface.get("scroll_v", false)), bool(surface.get("scroll_h", false))))
	_record(UiRobotAudit.check_clipped_labels(sid, root_ctrl))
	_record(UiRobotAudit.check_label_containment(sid, root_ctrl))
	_record(UiRobotAudit.check_overlaps(sid, doors, UiRobotAudit.collect_sibling_labels(root_ctrl)))
	_record(UiRobotAudit.check_touch_ergonomics(sid, doors, driver.is_touch, is_match))
	var type_surface: StringName = &"hud" if is_match else &"chrome"
	_record(UiRobotAudit.check_typography(sid, root_ctrl, type_surface))
	_record(UiRobotAudit.check_typography_records(sid, Rect2(Vector2.ZERO, dvp), type_surface))
	_record(UiRobotAudit.check_font_metrics(sid, root_ctrl, type_surface))
	UiTypography.clear_records()
	await _audit_scroll_if_overflowed(sid, surface)
	if root_ctrl != null:
		await _audit_layout_rules(sid, root_ctrl)
	return sid


func _layout_findings(sid: String, root_ctrl: Control) -> Array:
	var out: Array = []
	out.append_array(UiRobotAudit.check_track_alignment(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_column_alignment(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_global_overlaps(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_row_containment(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_label_border_crowded(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_label_box_overflow(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_outer_margins(sid, root_ctrl))
	out.append_array(UiRobotAudit.check_band_clearance(sid, root_ctrl))
	return out


func _audit_layout_rules(sid: String, root_ctrl: Control) -> void:
	_record(_layout_findings(sid, root_ctrl))
	var swept := await UiRobotAuditScroll.sweep(sid, root_ctrl,
		func() -> Array: return _layout_findings(sid, root_ctrl))
	_record(swept)
	if sid.is_empty() or density_2x_done.has(sid):
		return
	density_2x_done[sid] = true
	var base_scale := driver.active_scale()
	await _density_pass(sid, base_scale, 2.0, "2x_retina")
	await _restore_density(base_scale, 1.0)


func _density_pass(sid: String, base_scale: float, density: float, tag: String) -> void:
	ChromeDensity.sync(base_scale, null, density)
	_refresh_surface()
	await driver.frames(2)
	driver.density_tag = tag
	var surface := _collect_surface_doors()
	var root_ctrl: Control = surface.get("root", null)
	if root_ctrl == null:
		return
	_record(_layout_findings(sid, root_ctrl))
	var font_surface: StringName = &"hud" if (sid == "match-hud" or sid == "match-hud-hidden") else &"chrome"
	_record(UiRobotAudit.check_font_metrics(sid, root_ctrl, font_surface))
	var swept := await UiRobotAuditScroll.sweep(sid, root_ctrl,
		func() -> Array: return _layout_findings(sid, root_ctrl))
	_record(swept)


func _restore_density(base_scale: float, density: float) -> void:
	ChromeDensity.sync(base_scale, null, density)
	_refresh_surface()
	await driver.frames(2)
	driver.density_tag = "1x"


func _refresh_surface() -> void:
	var surface := _collect_surface_doors()
	var root_ctrl: Control = surface.get("root", null)
	if root_ctrl != null and root_ctrl.has_method("refresh"):
		root_ctrl.call("refresh")


func _audit_scroll_if_overflowed(sid: String, surface: Dictionary) -> void:
	_record(UiRobotAudit.check_scroll_end_gap(sid, surface.get("root", null)))
	var ls = surface.get("league_screen", null)
	var body = surface.get("league_body", null)
	if body != null and body.can_scroll() and float(body.max_scroll()) > 8.0:
		var before := float(body.scroll)
		var pt := Vector2(body.position.x + body.size.x * 0.5, body.position.y + body.size.y * 0.5)
		var cue_node = body.get("_cue")
		var wants_cue := ls != null and LeagueView.scroll_cue(str(ls.mode)) and cue_node is Control
		var cue_overflow := bool(cue_node.visible) if wants_cue else true
		if driver.is_touch:
			await driver.drag_design(pt + Vector2(0, 60), pt - Vector2(0, 60))
		else:
			await driver.wheel_design(pt, 4, true)
		var after := float(body.scroll)
		var moved := absf(after - before)
		var metrics: Dictionary = body.get("scroll_metrics")
		var vbar: Dictionary = (metrics.get("axes", {}) as Dictionary).get("v", {})
		body.scroll_to(body.max_scroll())
		await driver.frames(1)
		var cue_at_end := bool(cue_node.visible) if wants_cue else false
		var end_clear := float(vbar.get("view", 0.0)) \
			- (float(vbar.get("raw", 0.0)) - float(body.scroll))
		body.scroll_to(before)
		await driver.frames(1)
		var spec := {
			"overflow_v": true,
			"can_scroll_v": body.can_scroll(),
			"moved_v": moved,
			"end_clear_v": end_clear,
			"reserve": float(vbar.get("reserve", 0.0)),
		}
		if wants_cue:
			spec["cue_overflow"] = cue_overflow
			spec["cue_at_end"] = cue_at_end
		_record(UiRobotAudit.check_scroll_surface(sid, "LeagueBody", spec))
	if body != null and float(body.max_hscroll()) > 8.0:
		var hbefore := float(body.hscroll)
		var hpt := Vector2(body.position.x + body.size.x * 0.5, body.position.y + body.size.y * 0.5)
		await driver.drag_design(hpt + Vector2(80, 0), hpt - Vector2(80, 0))
		var hafter := float(body.hscroll)
		var hmoved := absf(hafter - hbefore)
		body.hscroll_to(hbefore)
		await driver.frames(1)
		_record(UiRobotAudit.check_scroll_surface(sid, "LeagueBody:H", {
			"overflow_h": true,
			"can_scroll_h": true,
			"moved_h": hmoved,
		}))
	if ls != null and ls.get("sheets") != null:
		var sheets = ls.sheets
		if sid == "league-hub" and sheets.get("hub") != null and sheets.hub.get("filter_band") is Rect2:
			var fb: Rect2 = sheets.hub.filter_band
			var fmax = sheets.hub.get("filter_max_scroll")
			if fb.size.x > 0.0 and fb.size.y > 0.0 and fmax != null and float(fmax) > 8.0:
				var f0 := float(sheets.hub.get("filter_scroll"))
				var fpt := fb.get_center()
				await driver.drag_design(fpt + Vector2(60, 0), fpt - Vector2(60, 0))
				var f1 := float(sheets.hub.get("filter_scroll"))
				_record(UiRobotAudit.check_scroll_surface(sid, "LeagueSheet.filter_band", {
					"overflow_h": true,
					"can_scroll_h": true,
					"moved_h": absf(f1 - f0),
				}))
		if sid == "league-table" and sheets.get("table") != null and sheets.table.strips.get("tab_band") is Rect2:
			var tb: Rect2 = sheets.table.strips.tab_band
			var tmax = sheets.table.strips.get("tab_max_scroll")
			if tb.size.x > 0.0 and tb.size.y > 0.0 and tmax != null and float(tmax) > 8.0:
				var t0 := float(sheets.table.strips.get("tab_scroll"))
				var tpt := tb.get_center()
				await driver.drag_design(tpt + Vector2(60, 0), tpt - Vector2(60, 0))
				var t1 := float(sheets.table.strips.get("tab_scroll"))
				_record(UiRobotAudit.check_scroll_surface(sid, "LeagueTableView.tab_band", {
					"overflow_h": true,
					"can_scroll_h": true,
					"moved_h": absf(t1 - t0),
				}))
	var wbody = surface.get("wiki_body", null)
	if wbody != null and wbody.has_method("max_scroll") and float(wbody.max_scroll()) > 8.0:
		var before := float(wbody.scroll)
		var pt := Vector2(driver.active_design_vp().x * 0.5, driver.active_design_vp().y * 0.5)
		if driver.is_touch:
			await driver.drag_design(pt + Vector2(0, 60), pt - Vector2(0, 60))
		else:
			await driver.wheel_design(pt, 4, true)
		var after := float(wbody.scroll)
		var moved := absf(after - before)
		var wmetrics: Dictionary = wbody.get("scroll_metrics")
		var wbar: Dictionary = (wmetrics.get("axes", {}) as Dictionary).get("v", {})
		wbody.scroll_to(wbody.max_scroll())
		await driver.frames(1)
		var wclear := float(wbar.get("view", 0.0)) \
			- (float(wbar.get("raw", 0.0)) - float(wbody.scroll))
		wbody.scroll_to(before)
		await driver.frames(1)
		_record(UiRobotAudit.check_scroll_surface(sid, "WikiBody", {
			"overflow_v": true,
			"can_scroll_v": true,
			"moved_v": moved,
			"end_clear_v": wclear,
			"reserve": float(wbar.get("reserve", 0.0)),
		}))


func _collect_surface_doors() -> Dictionary:
	var where := DebugScreens.current(driver.scene)
	if where.begins_with("shell:") and driver.scene.menus != null and driver.scene.menus.shell != null:
		var sh = driver.scene.menus.shell
		var doors: Array = []
		if sh.screen == AppShell.SCREEN_MENU and sh.menu != null:
			var by_id = sh.menu.get("_by_id")
			if by_id is Dictionary:
				for k in by_id.keys():
					var ctrl: Control = by_id[k]
					if ctrl != null and ctrl.visible:
						doors.append({
							"id": str(k),
							"rect": Rect2(ctrl.position, ctrl.size),
							"visible": true,
							"disabled": false,
							"node": ctrl,
						})
		elif sh.screen == AppShell.SCREEN_SETTINGS and sh.settings != null:
			var back_btn = sh.settings.get("_back")
			if back_btn is Control and back_btn.visible:
				doors.append({
					"id": "back",
					"rect": Rect2(back_btn.position, back_btn.size),
					"visible": true,
					"disabled": false,
					"node": back_btn,
				})
		elif sh.input.shelf() != null:
			for entry in sh.input.shelf().view.all_doors():
				var node: Control = entry["node"]
				doors.append({"id": str(entry["id"]), "rect": node.get_global_rect(),
					"visible": true, "disabled": false, "node": node})
		elif sh.input.editor() != null:
			for entry in sh.input.editor().wizard.all_doors():
				var node: Control = entry["node"]
				doors.append({"id": str(entry["id"]), "rect": node.get_global_rect(),
					"visible": true, "disabled": false, "node": node})
		elif sh.screen == AppShell.SCREEN_CONFIRM and sh.confirm != null:
			doors = _collect_confirm_doors(sh.confirm)
		return {
			"doors": doors,
			"hit_fn": Callable(sh, "button_at"),
			"root": sh,
			"scroll_v": false,
			"scroll_h": false,
		}
	if where.begins_with("league:") and driver.scene.menus != null and driver.scene.menus.league != null:
		var ls = driver.scene.menus.league.screen
		var body = ls.body
		var scroll_v: bool = body != null and bool(body.can_scroll())
		var scroll_h: bool = body != null and float(body.max_hscroll()) > 0.0
		return {
			"doors": _visible_league_doors(ls),
			"hit_fn": Callable(ls, "button_at") if ls.has_method("button_at") else Callable(),
			"root": ls,
			"scroll_v": scroll_v,
			"scroll_h": scroll_h,
			"league_body": body,
			"league_screen": ls,
		}
	if where == "wiki" and driver.scene.wiki_host != null and driver.scene.wiki_host.screen != null:
		var ws = driver.scene.wiki_host.screen
		return {
			"doors": _norm_doors(ws.buttons if ws.get("buttons") != null else []),
			"hit_fn": Callable(),
			"root": ws,
			"scroll_v": true,
			"scroll_h": false,
			"wiki_body": ws.get("body"),
		}
	if where == "fixture_select" and driver.scene.selector != null:
		var sel = driver.scene.selector
		return {
			"doors": _norm_doors(sel.buttons if sel.get("buttons") != null else []),
			"hit_fn": Callable(sel, "button_at") if sel.has_method("button_at") else Callable(),
			"root": sel,
			"scroll_v": false,
			"scroll_h": false,
		}
	if where == "prematch" and driver.scene.prematch != null and driver.scene.prematch.screen != null:
		var pm = driver.scene.prematch.screen
		return {
			"doors": _norm_doors(pm.buttons if pm.get("buttons") != null else []),
			"hit_fn": Callable(pm, "button_at") if pm.has_method("button_at") else Callable(),
			"root": pm,
			"scroll_v": false,
			"scroll_h": false,
		}
	if where == "match" and driver.scene.hud != null:
		var h = driver.scene.hud
		return {
			"doors": _norm_doors(h.buttons if h.get("buttons") != null else []),
			"hit_fn": Callable(),
			"root": h,
			"scroll_v": false,
			"scroll_h": false,
		}
	return {"doors": [], "hit_fn": Callable(), "root": null}


func _collect_confirm_doors(confirm: Control) -> Array:
	var out: Array = []
	var stack: Array = [confirm]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is DoorButton and n.visible:
			var ctrl: Control = n
			var r: Rect2 = ctrl.get_global_rect()
			var txt := str(n.text).to_upper()
			var id := "cancel" if txt.contains("CANCEL") or txt.contains("NO") else "confirm"
			out.append({
				"id": id,
				"rect": r,
				"visible": true,
				"disabled": false,
				"node": n,
			})
		for ch in n.get_children():
			stack.append(ch)
	return out


func _visible_league_doors(ls) -> Array:
	var out: Array = []
	var dvp: Vector2 = ls.design_vp()
	var vp_rect := Rect2(Vector2.ZERO, dvp)
	var body_rect := Rect2(ls.body.position, ls.body.size) if ls.body != null else vp_rect
	var raw: Array = ls.buttons if ls.get("buttons") != null else []
	for item in raw:
		if not (item is Dictionary):
			continue
		var id := str(item.get("id", ""))
		if id.is_empty() or id == "search:field":
			continue
		var rect: Rect2 = item.get("rect", Rect2())
		var is_pinned := bool(item.get("pinned", false))
		var in_body := not is_pinned and ls.body != null \
			and not bool(item.get("overlay", false)) \
			and str(item.get("kind", "")) != "search"
		if not is_pinned and ls.body != null:
			if not body_rect.has_point(rect.get_center()):
				continue
		elif not vp_rect.has_point(rect.get_center()):
			continue
		var door := {
			"id": id,
			"rect": rect,
			"raw_rect": item.get("raw_rect", rect),
			"nested": bool(item.get("nested", false)),
			"visible": true,
			"disabled": bool(item.get("disabled", false)),
			"calendar_cell": id.begins_with("cal:"),
		}
		if in_body:
			door["clip"] = body_rect
		out.append(door)
	return out


func _norm_doors(raw: Array) -> Array:
	var out: Array = []
	for item in raw:
		if not (item is Dictionary):
			continue
		var id := str(item.get("id", ""))
		if id.is_empty():
			continue
		out.append({
			"id": id,
			"rect": item.get("rect", Rect2()),
			"visible": bool(item.get("visible", true)),
			"disabled": bool(item.get("disabled", false)),
		})
	return out


func _find_door(doors: Array, id_exact: String = "", id_prefix: String = "") -> Dictionary:
	for d in doors:
		var id := str(d.get("id", ""))
		if not id_exact.is_empty() and id == id_exact:
			return d
		if not id_prefix.is_empty() and id.begins_with(id_prefix):
			return d
	return {}


func _capture_state() -> Dictionary:
	var where := DebugScreens.current(driver.scene)
	var mode := ""
	var scroll := 0.0
	var hscroll := 0.0
	var fp_parts: Array = [where]
	var ls = driver._league_screen()
	if where.begins_with("league:") and ls != null:
		mode = str(ls.mode)
		if ls.body != null:
			scroll = float(ls.body.scroll)
			hscroll = float(ls.body.hscroll)
		fp_parts.append(str(ls.buttons.size()))
		if ls.get("busy") != null:
			fp_parts.append("busy:" + str(ls.busy))
		var season = ls.get("season")
		if season != null:
			var save = season.get("save")
			if save != null and save.has_method("current_date"):
				fp_parts.append("d:" + str(save.call("current_date")))
		if mode == LeagueModes.MODE_PLACE:
			fp_parts.append(_place_print(ls))
	elif where == "match" and driver.scene.get("hud") != null:
		var h = driver.scene.hud
		fp_parts.append("hv:" + str(h.get("hud_visible")))
		fp_parts.append("p:" + str(driver.scene.get("paused")))
		fp_parts.append("sp:" + str(driver.scene.get("speed")))
		fp_parts.append("m:" + str(driver.scene.get("mode")))
		if h.get("dugout") != null:
			fp_parts.append("dg:" + str(h.dugout.visible()))
	elif where == "shell:" + AppShell.SCREEN_CLUBS:
		fp_parts.append("clubs:%d:%s" % [driver.scene.menus.shell.clubs.doors.size(),
			driver.scene.menus.shell.clubs.banner_text])
	elif where == "shell:" + AppShell.SCREEN_COMPETITIONS:
		fp_parts.append("comps:%d:%s" % [driver.scene.menus.shell.comps.doors.size(),
			driver.scene.menus.shell.comps.banner_text])
	elif where == "shell:" + AppShell.SCREEN_CLUB_EDIT or where == "shell:" + AppShell.SCREEN_COMP_EDIT:
		var draft: CustomClubDraft = driver.scene.menus.shell.input.editor().draft
		fp_parts.append("wiz:%d:%s:%d:%d:%s:%s" % [draft.step, draft.focus, draft.player,
			draft.club.hash(), str(draft.show_subs), str(draft.dirty())])
	elif where == "fixture_select" and driver.scene.get("selector") != null:
		var sel = driver.scene.selector
		fp_parts.append("h:" + str(sel.get("home_idx")) + ",a:" + str(sel.get("away_idx")))
	return {
		"screen": where,
		"mode": mode,
		"scroll": scroll,
		"hscroll": hscroll,
		"fingerprint": "|".join(fp_parts),
	}


func _click_door_by_id(id_exact: String, id_prefix: String = "", check_dead: bool = true) -> bool:
	var surface := _collect_surface_doors()
	var d := _find_door(surface.get("doors", []), id_exact, id_prefix)
	if d.is_empty():
		return false
	var sid := UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids)
	var before := _capture_state()
	var rect: Rect2 = d["rect"]
	await driver.click_design(rect.get_center())
	await driver.frames(3)
	if check_dead:
		var after := _capture_state()
		_record(UiRobotAudit.check_dead_control(sid, str(d.get("id", id_exact)), before, after))
	return true


func _run_shell() -> bool:
	if not _wall_ok():
		return false
	await _audit_current_surface()
	if await _click_door_by_id("settings"):
		await _audit_current_surface()
		await _click_door_by_id("back")
	if await _click_door_by_id("custom_clubs"):
		await _audit_current_surface()
		if await _click_door_by_id("new"):
			await _audit_current_surface()
			await _click_door_by_id("step:1")
			await _click_door_by_id("step:4")
			await _audit_current_surface()
			if await _click_door_by_id("player:0"):
				await _audit_current_surface()
				await _click_door_by_id("act:close")
			elif await _click_door_by_id("act:add"):
				await _audit_current_surface()
				await _click_door_by_id("act:close")
			await _click_door_by_id("save")
		await _audit_current_surface()
		if await _click_door_by_id("banner:dismiss"):
			await _audit_current_surface()
		if await _click_door_by_id("", "del:"):
			await _click_door_by_id("cancel")
		await _click_door_by_id("back")
	if await _click_door_by_id("custom_competitions"):
		await _audit_current_surface()
		if await _click_door_by_id("new"):
			await _audit_current_surface()
			if not await _click_door_by_id("cancel"):
				await _click_door_by_id("back")
				if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "quit-confirm":
					await _click_door_by_id("confirm")
		await _click_door_by_id("back")
	if await _click_door_by_id("quit"):
		await _audit_current_surface()
		await _click_door_by_id("cancel")
		if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "quit-confirm":
			await driver.key_press(KEY_ESCAPE)
	return true


func _run_season_start() -> bool:
	if not _wall_ok():
		return false
	if await _click_door_by_id("load_league"):
		await driver.wait_not_busy()
		await _audit_current_surface()
		if not await _click_door_by_id("back"):
			await driver.key_press(KEY_ESCAPE)
	_seed_custom_club()
	if await _click_door_by_id("new_league"):
		await driver.wait_not_busy()
		await _audit_current_surface()
		if not await _click_door_by_id("start:create"):
			await _click_door_by_id("", "create")
		var ok := await driver.wait_not_busy()
		_record(UiRobotAudit.check_flow_health("new-league", not ok, "Create Season stalled"))
		await driver.frames(4)
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "league-placement":
		await _run_placement()
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "league-setup":
		await _audit_current_surface()
		await _click_door_by_id("", "setup:follow:")
		if not await _click_door_by_id("setup:start"):
			await _click_door_by_id("setup:skip")
		var ok := await driver.wait_not_busy()
		_record(UiRobotAudit.check_flow_health("league-setup", not ok, "Start Season stalled"))
		await driver.frames(4)
	return true


func _seed_custom_club() -> void:
	# Placement only appears when a valid custom club exists; the scratch
	# store (ui_playtest._setup_scratch) keeps this off the player's folder.
	if CustomClubStore.dir == CustomClubStore.DEFAULT_DIR:
		return
	if not (CustomClubStore.list().get("clubs", []) as Array).is_empty():
		return
	CustomClubStore.write(CustomClubDefaults.build("Robot Rovers", "modest"))


func _run_placement() -> void:
	await _audit_current_surface()
	if not await _click_door_by_id("", "place:pick:"):
		await _click_door_by_id("place:tab:customs")
		await _click_door_by_id("", "place:pick:")
	await _click_door_by_id("", "place:swap:")
	await _audit_current_surface()
	await _click_door_by_id(LeagueBusy.CREATE)
	var ok := await driver.wait_not_busy()
	_record(UiRobotAudit.check_flow_health("league-placement", not ok, "Create Season stalled"))
	await driver.frames(4)


func _place_print(ls: Object) -> String:
	var sheet := LeaguePlaceSheet.sheet_of(ls)
	var picked := "" if sheet == null else "%s:%s" % [sheet.picked, sheet.tab]
	return "pl:%d:%s" % [LeaguePlaceDoors.placements_of(ls).size(), picked]


func _ensure_robot_news(screen) -> bool:
	if screen == null or screen.season == null:
		return false
	var save: LeagueSave = screen.season.save
	if save == null or not save.ensure_open() or not NewsStore.available():
		return false
	var existing := PLDatabase.row(
		"SELECT id FROM news_article ORDER BY date DESC, id DESC LIMIT 1;")
	if not existing.is_empty():
		return false
	if save.actives.is_empty():
		return false
	var teams: Array = TeamData.team_ids(str(save.actives[0]))
	if teams.is_empty():
		return false
	var club := str(teams[0])
	var other := str(teams[1]) if teams.size() > 1 else club
	var player := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [other])
	var facts := NewsIngestFacts.blank()
	facts["club_id"] = club
	NewsIngestFacts.club(facts, "club_", club)
	facts["from_club_id"] = other
	NewsIngestFacts.club(facts, "from_club_", other)
	facts["to_club_id"] = club
	NewsIngestFacts.club(facts, "to_club_", club)
	NewsIngestFacts.player(facts, str(player.get("id", "")))
	facts["fee"] = 25000000
	facts["state"] = "signed"
	var date := save.current_date()
	NewsIngestFacts.seal(facts, "transfers", "signed", date)
	var id := NewsStore.ingest({"category": "transfers", "kind": "signed", "date": date,
		"dedupe": "robot|news-hub", "saga_key": "robot|news-hub", "facts": facts,
		"ref_kind": "club", "ref_id": club, "visual_kind": "transfer",
		"season_index": save.season_index()}, save)
	if id <= 0:
		return false
	if screen.has_method("refresh"):
		screen.refresh()
	return true


func _run_league_loop() -> bool:
	if not _wall_ok():
		return false
	await _audit_current_surface()
	var saw_report := false
	for step in range(MAX_CONTINUE_STEPS):
		if not _wall_ok():
			return false
		var sid := UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids)
		if sid == "match-report":
			saw_report = true
			await _audit_current_surface()
			break
		if sid == "league-interest-news":
			await _audit_current_surface()
		if not await _click_door_by_id("continue"):
			if not await _click_door_by_id("", "continue"):
				break
		var ok := await driver.wait_not_busy()
		_record(UiRobotAudit.check_flow_health(sid, not ok, "CONTINUE stalled"))
		await driver.frames(3)
		if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "match-report":
			saw_report = true
			await _audit_current_surface()
			break
	var ls = driver._league_screen()
	if ls != null and ls.get("panel") != null:
		var items: Array = ls.panel.items()
		for idx in range(items.size()):
			if not _wall_ok():
				return false
			var nav_id := str(items[idx].get("id", ""))
			if nav_id.is_empty():
				continue
			ls.panel.open()
			ls.panel.settle()
			ls.queue_redraw()
			await driver.frames(2)
			var prect: Rect2 = ls.panel.item_rect(ls.design_vp(), idx)
			await driver.click_design(prect.get_center())
			ls.panel.close()
			ls.panel.settle()
			await driver.frames(3)
			await driver.wait_not_busy()
			var cur := await _audit_current_surface()
			if cur == "league-table":
				if await _click_door_by_id("rules") or await _click_door_by_id("", "rules"):
					await _audit_current_surface()
					await _click_door_by_id("back")
				if not visited.has("league-detail") and await _click_door_by_id("detail:open"):
					await driver.frames(3)
					await _audit_current_surface()
					await _click_door_by_id("back")
				if not visited.has("encyclopedia"):
					await _run_encyclopedia()
			elif cur == "league-news" or cur == "league-news-hub":
				if _ensure_robot_news(ls):
					await driver.frames(3)
				if await _click_door_by_id("", "news:open:"):
					await driver.frames(3)
					await _audit_current_surface()
					await _click_door_by_id("back")
			elif cur == "league-transfers":
				_scroll_league_door_into_view(ls, "transfer:news")
				await driver.frames(2)
				if await _click_door_by_id("transfer:news") or await _click_door_by_id("", "transfer:news"):
					await _audit_current_surface()
					await _click_door_by_id("back")
				_scroll_league_door_into_view(ls, "transfer:networks")
				await driver.frames(2)
				if await _click_door_by_id("transfer:networks") or await _click_door_by_id("", "transfer:networks"):
					await _audit_current_surface()
					await _click_door_by_id("back")
	if only_screens.is_empty():
		var populated = driver._league_screen()
		await _run_populated_hub(populated)
		await _run_populated_reports(populated)
	return true


func _scroll_league_door_into_view(ls, target_id: String) -> void:
	if ls == null or ls.body == null:
		return
	var raw: Array = ls.buttons if ls.get("buttons") != null else []
	for item in raw:
		if item is Dictionary and str(item.get("id", "")) == target_id:
			var rect: Rect2 = item.get("rect", Rect2())
			var target_y := maxf(0.0, rect.position.y - ls.body.position.y - ls.body.size.y * 0.4)
			ls.body.scroll_to(target_y)
			return


func _run_encyclopedia() -> bool:
	if not _wall_ok():
		return false
	if await _click_door_by_id("", "club:"):
		await driver.frames(4)
		await _audit_current_surface()
		if await _click_door_by_id("", "player:"):
			await driver.frames(4)
			await _audit_current_surface()
		await driver.key_press(KEY_ESCAPE)
		await driver.frames(3)
		if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "encyclopedia":
			await driver.key_press(KEY_ESCAPE)
			await driver.frames(3)
	return true


func _run_match_loop() -> bool:
	if not _wall_ok():
		return false
	if driver.scene.menus != null:
		if driver.scene.menus.league != null and driver.scene.menus.league.has_method("close"):
			driver.scene.menus.league.close()
		driver.scene.menus.open_menu()
		await driver.frames(3)
	if not await _click_door_by_id("start"):
		driver.scene.open_select(true)
	await driver.frames(4)
	await _audit_current_surface()
	if not await _click_door_by_id("confirm"):
		await driver.key_press(KEY_ENTER)
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "fixture-picker":
		await driver.key_press(KEY_ENTER)
	await driver.frames(4)
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "pre-match":
		await _audit_current_surface()
		if not await _click_door_by_id("kick"):
			await driver.key_press(KEY_ENTER)
		if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "pre-match":
			await driver.key_press(KEY_ENTER)
		await driver.frames(5)
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "match-hud":
		await _audit_current_surface()
		if driver.scene.hud != null and driver.scene.hud.get("dugout") != null:
			var dg = driver.scene.hud.dugout
			dg.show()
			await driver.frames(2)
			var dg_rect := HudDugout.rect(driver.active_design_vp(), driver.is_touch)
			if driver.is_touch:
				await driver.drag_design(dg_rect.get_center() + Vector2(0, 40), dg_rect.get_center() - Vector2(0, 40))
			else:
				await driver.wheel_design(dg_rect.get_center(), 3, true)
			if only_screens.is_empty():
				await _run_populated_hud_active()
			dg.dismiss()
			await driver.frames(2)
		if not await _click_door_by_id("hud"):
			await driver.key_press(KEY_H)
		await driver.frames(3)
		await _audit_current_surface()
		if not await _click_door_by_id("hud"):
			await driver.key_press(KEY_H)
		await driver.frames(3)
		if driver.scene.get("playback") != null:
			driver.scene.playback.skip()
			await driver.frames(6)
			await _audit_current_surface()
	if driver.scene.menus != null:
		driver.scene.menus.open_menu()
		await driver.frames(3)
	return true


func _populated_subpose_audit(sub_id: String, state: Dictionary = {}) -> void:
	if not _wall_ok():
		return
	var surface := _collect_surface_doors()
	var root_ctrl: Control = surface.get("root", null)
	var manifest: Dictionary = POPULATED_MANIFESTS.get(sub_id, {})
	_record(UiRobotAudit.check_pose_manifest(sub_id, root_ctrl, manifest, state))
	var sid := UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids)
	if sid.is_empty():
		return
	var font_surface: StringName = &"hud" if sid == "match-hud" else &"chrome"
	_record(UiRobotAudit.check_clipped_labels(sid, root_ctrl))
	_record(UiRobotAudit.check_label_containment(sid, root_ctrl))
	_record(UiRobotAudit.check_font_metrics(sid, root_ctrl, font_surface))
	_record(_layout_findings(sid, root_ctrl))


func _run_populated_hub(ls) -> void:
	if ls == null or ls.season == null or ls.season.save == null:
		return
	var save: LeagueSave = ls.season.save
	LeagueDoors.go(ls, LeagueScreen.MODE_HUB)
	ls.refresh()
	await driver.frames(3)
	CustomClubLoadCheck.remember(save, ["Robot Rovers"])
	ls.refresh()
	await driver.frames(2)
	await _populated_subpose_audit("league-hub-banner")
	CustomClubLoadCheck.dismiss(save)
	ls.refresh()
	await driver.frames(2)
	ls.panel.open()
	ls.panel.settle()
	ls.refresh()
	ls.overlay.queue_redraw()
	await driver.frames(3)
	await _populated_subpose_audit("league-hub-drawer")
	ls.panel.close()
	ls.panel.settle()
	ls.refresh()
	ls.overlay.queue_redraw()
	await driver.frames(2)
	await _populated_watch_confirm(ls)
	await _populated_headlines(ls)


func _populated_watch_confirm(ls) -> void:
	if ls.season == null or ls.season.record == null:
		return
	var fx := {}
	for raw in ls.season.record.fixtures.all():
		var row: Dictionary = raw
		if str(row.get("status", "")) != "played":
			fx = row
			break
	if fx.is_empty():
		await _populated_subpose_audit("league-hub-modal")
		return
	var confirm = ls.input.watch_confirm
	if confirm == null:
		return
	var sides := [
		{"id": str(fx.get("home_club_id", "")), "abbr": str(fx.get("home_abbr", "")),
			"name": str(fx.get("home_name", "")), "watch": true},
		{"id": str(fx.get("away_club_id", "")), "abbr": str(fx.get("away_abbr", "")),
			"name": str(fx.get("away_name", "")), "watch": true},
	]
	confirm.ask(ls, fx, sides)
	ls.refresh()
	await driver.frames(3)
	await _populated_subpose_audit("league-hub-modal")
	confirm.cancel(ls)
	await driver.frames(2)


func _populated_headlines(ls) -> void:
	var season: LeagueSeason = ls.season
	if season == null or season.save == null:
		return
	var original := str(season.save.current_date())
	if not _scan_headline_dates(season):
		_advance_to_headline_day(season)
	ls.refresh()
	await driver.frames(3)
	await _populated_subpose_audit("league-hub-headlines")
	_set_season_date(season, original)
	ls.refresh()
	await driver.frames(2)


func _scan_headline_dates(season: LeagueSeason) -> bool:
	var mk := _active_competition_marks(season)
	if (mk["binds"] as Array).is_empty():
		return false
	var original := str(season.save.current_date())
	var sql := "SELECT DISTINCT substr(kickoff, 1, 10) AS d FROM league_fixture " \
		+ "WHERE status <> 'played' AND competition_id IN (" + str(mk["marks"]) \
		+ ") ORDER BY kickoff LIMIT 40;"
	var dates: Array = []
	for raw in PLDatabase.rows(sql, mk["binds"] as Array):
		var d := str((raw as Dictionary).get("d", ""))
		if d != "":
			dates.append(d)
	for raw in dates:
		var date := str(raw)
		_set_season_date(season, date)
		MatchStorylines.clear_cache()
		var day := MatchStorylines.day(date)
		if bool(day.get("has_suggestions", false)) \
				and not (day.get("headlines", []) as Array).is_empty():
			return true
	_set_season_date(season, original)
	return false


func _advance_to_headline_day(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.save.actives.is_empty():
		return false
	for i in range(4):
		var next := _next_competitive_kickoff(season, str(season.save.current_date()))
		if next == "":
			return false
		_set_season_date(season, next)
		season.advance()
		if _scan_headline_dates(season):
			return true
	return false


func _next_competitive_kickoff(season: LeagueSeason, after_date: String) -> String:
	var mk := _active_competition_marks(season)
	if (mk["binds"] as Array).is_empty():
		return ""
	var binds: Array = [str(after_date), TieReports.STAGE]
	binds.append_array(mk["binds"] as Array)
	var sql := "SELECT MIN(substr(kickoff, 1, 10)) AS d FROM league_fixture " \
		+ "WHERE substr(kickoff, 1, 10) > ? AND stage <> ? " \
		+ "AND status <> 'played' AND competition_id IN (" + str(mk["marks"]) + ");"
	return str(PLDatabase.row(sql, binds).get("d", ""))


func _set_season_date(season: LeagueSeason, date: String) -> void:
	if date == "" or season == null or season.save == null:
		return
	season.save.set_date(date)
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules


func _run_populated_reports(ls) -> void:
	if ls == null or ls.season == null or ls.season.save == null:
		return
	var season: LeagueSeason = ls.season
	var played := _played_competitive(season)
	if played.is_empty():
		var first := _first_competitive_kickoff(season)
		if first != "" and str(season.save.current_date()) < first:
			_set_season_date(season, first)
		season.advance()
		played = _played_competitive(season)
	LeagueDoors.open_hub(ls)
	await driver.frames(2)
	var reports := _story_reports(season, played)
	if not reports.is_empty():
		ls.pages.show_roundup(reports)
		await driver.frames(4)
	await _populated_subpose_audit("match-report-stories")
	LeagueDoors.go(ls, LeagueScreen.MODE_HUB)
	ls.refresh()
	await driver.frames(2)


func _active_competition_marks(season: LeagueSeason) -> Dictionary:
	var marks := PackedStringArray()
	var binds: Array = []
	if season != null and season.save != null:
		for raw in season.save.actives:
			marks.append("?")
			binds.append(str(raw))
	return {"marks": ",".join(marks), "binds": binds}


func _first_competitive_kickoff(season: LeagueSeason) -> String:
	if season == null or season.save == null or season.save.actives.is_empty():
		return ""
	var mk := _active_competition_marks(season)
	var binds: Array = [TieReports.STAGE]
	binds.append_array(mk["binds"] as Array)
	var sql := "SELECT MIN(kickoff) AS d FROM league_fixture WHERE stage <> ? " \
		+ "AND competition_id IN (" + str(mk["marks"]) + ");"
	return str(PLDatabase.row(sql, binds).get("d", ""))


func _played_competitive(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.record == null:
		return out
	for raw in season.record.fixtures.all():
		var fx: Dictionary = raw
		if str(fx.get("status", "")) == "played" and MatchStorylinesScore.competitive(fx):
			out.append(fx)
	return out


func _story_reports(season: LeagueSeason, played: Array) -> Array:
	if played.is_empty():
		return []
	var day := ""
	for raw in played:
		var kick := str((raw as Dictionary).get("kickoff", "")).substr(0, 10)
		if kick > day:
			day = kick
	var picked: Array = []
	for raw in played:
		var fx: Dictionary = raw
		if str(fx.get("kickoff", "")).substr(0, 10) == day:
			picked.append(fx)
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", "")))
	var reports: Array = []
	for raw in picked:
		var fx: Dictionary = raw
		var rep := season.report(str(fx.get("id", "")))
		if not rep.is_empty():
			reports.append(rep)
	MatchStorylines.clear_cache()
	if not (MatchStorylines.roundup(reports).get("headlines", []) as Array).is_empty():
		return reports
	for raw in reports:
		var rep: Dictionary = raw
		var fx: Dictionary = rep.get("fixture", {})
		var hg := int(fx.get("home_goals", 0))
		var ag := int(fx.get("away_goals", 0))
		if hg == ag:
			continue
		var winner := str(fx.get("home_club_id", "")) if hg > ag \
			else str(fx.get("away_club_id", ""))
		if winner == "":
			continue
		var events: Array = (rep.get("events", []) as Array).duplicate(true)
		events.append({"kind": "red", "club_id": winner, "minute": 65,
			"player_id": "", "player_name": str(fx.get("home_name", ""))})
		rep["events"] = events
		MatchStorylines.clear_cache()
		if not (MatchStorylines.roundup(reports).get("headlines", []) as Array).is_empty():
			return reports
	return reports


func _run_populated_hud_active() -> void:
	var eng = driver.scene.engine
	var hud = driver.scene.hud
	if eng != null:
		eng.clock = 5585.0
		eng.half = 2
		if eng.manager != null:
			var choices := [
				{"mentality_shift": 1, "press_delta": 0.06},
				{"mentality_shift": -1, "press_delta": -0.06},
				{"press_delta": 0.08, "line_delta": 0.06, "tempo_delta": 0.05},
			]
			for t in range(2):
				for raw in choices:
					if MatchManagerTactics.apply(eng.manager, t,
							(raw as Dictionary).duplicate(), "manual"):
						break
	if hud != null:
		var ticker = hud.ticker
		if ticker != null:
			ticker.hold = 99.0
			ticker.text = "Added time pressure builds across the pitch."
		hud.set_hud_visible(true, true)
		hud.open_dugout()
		hud.queue_redraw()
	var prev := UiTypography.audit_enabled()
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	if hud != null:
		hud.queue_redraw()
	await driver.frames(2)
	RenderingServer.force_draw(false)
	var state: Dictionary = {
		"hud_visible": hud != null and bool(hud.hud_visible) and float(hud.slide) >= 0.99,
		"dugout_visible": hud != null and hud.dugout != null and bool(hud.dugout.visible()),
		"ticker_active": hud != null and hud.ticker != null
			and float(hud.ticker.hold) > 0.0 and str(hud.ticker.text) != "",
		"added_time": eng != null and str(eng.display_clock()).contains("+"),
		"hud_records": UiRobotAuditManifest.surface_record_count(&"hud"),
	}
	UiTypography.set_audit(prev)
	await _populated_subpose_audit("match-hud-active", state)
	if hud != null:
		hud.close_dugout()
		hud.queue_redraw()
