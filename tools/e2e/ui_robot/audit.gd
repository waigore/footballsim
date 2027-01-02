class_name UiRobotAudit
extends RefCounted

const TAP_H := 44.0
const MIN_BTN_W := 28.0
const SCROLL_DELTA_MIN := 8.0
const OVERLAP_EPS := 1.5
const BAND_CLEARANCE_FLOOR := 8.0
const INNER_INSET_SIDE := 8.0
const INNER_INSET_VERTICAL := 4.0
const KNOWN_FINDINGS_PATH := "res://tools/e2e/ui_robot/known_findings.json"

const LEAGUE_MODE_MAP := {
	"hub": "league-hub",
	"wizard": "new-league",
	"setup": "league-setup",
	"place": "league-placement",
	"load": "load-league",
	"report": "match-report",
	"podium": "league-podium",
	"system": "league-system",
	"stats": "league-stats",
	"interest": "league-interest",
	"interest_news": "league-interest-news",
	"player_interest": "league-player-interest",
	"player_brief": "league-player-interest",
	"europe": "league-europe",
	"europe_stage": "league-europe",
	"europe_draw": "league-europe",
	"conmebol": "league-conmebol",
	"conmebol_stage": "league-conmebol",
	"afc": "league-afc",
	"afc_stage": "league-afc-stage",
	"cups": "league-cups",
	"cup": "league-cups",
	"bracket": "league-cups",
	"cup_draw": "league-cups",
	"transfers": "league-transfers",
	"deal": "league-transfers",
	"war": "league-transfers",
	"news": "league-news",
	"news_hub": "league-news-hub",
	"news_article": "league-news-article",
	"networks": "league-networks",
	"jobs": "league-jobs",
	"job": "league-jobs",
	"job_pick": "league-jobs-pick",
	"pulse": "league-pulse",
	"rules": "league-rules",
	"table": "league-table",
	"calendar": "league-calendar",
	"detail": "league-detail",
}


static func make_finding(screen_id: String, rule: String, locator: String, detail: String,
		viewport: String = "", seed_val: int = 0,
		actual_rect: Rect2 = Rect2(), allowed_rect: Rect2 = Rect2(),
		allowed_kind: String = "none") -> Dictionary:
	return {
		"viewport": viewport,
		"viewport_size": "",
		"seed": seed_val,
		"screen_id": screen_id,
		"parent_screen_id": screen_id,
		"rule": rule,
		"locator": locator,
		"detail": detail,
		"density": "",
		"actual_rect": UiRobotAuditReport.rect_dict(actual_rect),
		"allowed_rect": UiRobotAuditReport.rect_dict(allowed_rect),
		"allowed_kind": allowed_kind if allowed_kind != "" else "none",
		"crop_path": "",
		"replay_cmd": "",
	}


static func spatial_finding(screen_id: String, rule: String, locator: String, detail: String,
		actual_rect: Rect2, allowed_rect: Rect2, allowed_kind: String) -> Dictionary:
	return make_finding(screen_id, rule, locator, detail, "", 0,
		actual_rect, allowed_rect, allowed_kind)


static func load_screens_yaml(path: String = "res://tools/ux_vlm/screens.yaml") -> Dictionary:
	var ids: Array = []
	var script_to_ids: Dictionary = {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ids": ids, "script_to_ids": script_to_ids}
	var in_screens := false
	var in_scripts := false
	var cur_id := ""
	while not f.eof_reached():
		var raw := f.get_line()
		var trimmed := raw.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		if raw.begins_with("screens:"):
			in_screens = true
			in_scripts = false
			continue
		if not in_screens:
			continue
		if raw.begins_with("- id:"):
			cur_id = trimmed.substr(5).strip_edges()
			if not cur_id.is_empty():
				ids.append(cur_id)
			in_scripts = false
			continue
		if trimmed == "scripts:":
			in_scripts = true
			continue
		if in_scripts:
			if raw.begins_with("  - "):
				var sp := raw.substr(4).strip_edges()
				if not sp.is_empty() and not cur_id.is_empty():
					if not script_to_ids.has(sp):
						script_to_ids[sp] = []
					if not script_to_ids[sp].has(cur_id):
						script_to_ids[sp].append(cur_id)
			else:
				in_scripts = false
	f.close()
	return {"ids": ids, "script_to_ids": script_to_ids}


static func load_coverage_yaml(path: String = "res://tools/e2e/ui_robot/coverage.yaml") -> Dictionary:
	var out: Dictionary = {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var in_off := false
	while not f.eof_reached():
		var raw := f.get_line()
		var trimmed := raw.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		if raw.begins_with("off_main_path:"):
			in_off = true
			continue
		if in_off:
			if not raw.begins_with("  "):
				in_off = false
				continue
			var idx := trimmed.find(":")
			if idx > 0:
				var sid := trimmed.substr(0, idx).strip_edges()
				var reason := trimmed.substr(idx + 1).strip_edges()
				if not sid.is_empty():
					out[sid] = reason
	f.close()
	return out


static func reconcile_coverage(catalogue_ids: Array, visited: Dictionary,
		off_main_path: Dictionary) -> Array:
	var findings: Array = []
	var cat_set: Dictionary = {}
	for sid in catalogue_ids:
		var s := str(sid)
		cat_set[s] = true
		if not visited.has(s) and not off_main_path.has(s):
			findings.append(make_finding(
				s, "coverage_unmapped", "tools/ux_vlm/screens.yaml",
				"screen id '%s' was neither visited by the robot nor listed in coverage.yaml" % s))
	for off_id in off_main_path.keys():
		var s := str(off_id)
		if not cat_set.has(s):
			findings.append(make_finding(
				s, "coverage_stale", "tools/e2e/ui_robot/coverage.yaml",
				"off_main_path id '%s' no longer exists in screens.yaml" % s))
	return findings


static func load_known_findings(path: String = KNOWN_FINDINGS_PATH) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed is Array:
		return parsed
	return []


static func normalize_locator(locator: String) -> String:
	if locator.contains("+"):
		var parts := locator.split("+")
		var norm_parts: Array = []
		for p in parts:
			norm_parts.append(normalize_locator(p))
		return "+".join(norm_parts)
	for prefix in ["player:", "club:", "setup:follow:", "cal:", "league:", "match:", "fixture:", "transfer:window:",
			"@Label@"]:
		if locator.begins_with(prefix):
			return prefix + "*"
	if locator.contains("/"):
		var segs := locator.split("/")
		for i in range(segs.size()):
			if segs[i].begins_with("@Label@"):
				segs[i] = "@Label@*"
		return "/".join(segs)
	return locator


static func finding_key(row: Dictionary) -> String:
	return "%s|%s|%s" % [
		str(row.get("screen_id", "")),
		str(row.get("rule", "")),
		normalize_locator(str(row.get("locator", ""))),
	]


static func baseline_row_applies(row: Dictionary, tool: String,
		viewport: String = "") -> bool:
	if tool != "":
		var tag := str(row.get("tool", ""))
		if tag != "" and tag != tool:
			return false
	if viewport != "":
		var vp := str(row.get("viewport", ""))
		if vp != "" and vp != viewport:
			return false
	return true


static func reconcile_baseline(findings: Array, baseline: Array, tool: String = "",
		viewport: String = "") -> Dictionary:
	var base_keys: Dictionary = {}
	for b in baseline:
		if not (b is Dictionary):
			continue
		if str((b as Dictionary).get("rule", "")) == "pose_unpopulated":
			continue
		if baseline_row_applies(b as Dictionary, tool, viewport):
			base_keys[finding_key(b as Dictionary)] = b
	var seen_base: Dictionary = {}
	var new_findings: Array = []
	for f in findings:
		if not (f is Dictionary):
			continue
		if str((f as Dictionary).get("rule", "")) == "pose_unpopulated":
			new_findings.append(f)
			continue
		var k := finding_key(f as Dictionary)
		if base_keys.has(k):
			seen_base[k] = true
		else:
			new_findings.append(f)
	var stale: Array = []
	for k in base_keys.keys():
		if not seen_base.has(k):
			var b: Dictionary = base_keys[k]
			stale.append(make_finding(
				str(b.get("screen_id", "")),
				"stale_baseline",
				str(b.get("locator", "")),
				"known_findings.json entry (%s) no longer reproduces; remove it" % str(b.get("rule", ""))))
	return {"new_findings": new_findings, "stale_baseline": stale}


static func resolve_screen_id(scene: Node, script_to_ids: Dictionary = {}) -> String:
	var where := DebugScreens.current(scene)
	if where == "prematch":
		return "pre-match"
	if where == "wiki":
		return "encyclopedia"
	if where == "fixture_select":
		return "fixture-picker"
	if where == "match":
		var hud = scene.get("hud")
		if hud != null and not bool(hud.get("hud_visible")):
			return "match-hud-hidden"
		return "match-hud"
	if where.begins_with("shell:"):
		var s := where.substr(6)
		if s == "menu":
			return "main-menu"
		if s == "settings":
			return "settings"
		if s == "confirm":
			return "quit-confirm"
		if s == AppShell.SCREEN_CLUBS:
			return "custom-clubs"
		if s == AppShell.SCREEN_COMPETITIONS:
			return "custom-competitions"
		if s == AppShell.SCREEN_CLUB_EDIT:
			return "custom-club-editor"
		if s == AppShell.SCREEN_COMP_EDIT:
			return "custom-competition-editor"
		return "main-menu"
	if where.begins_with("league:"):
		var mode := where.substr(7)
		if LEAGUE_MODE_MAP.has(mode):
			return str(LEAGUE_MODE_MAP[mode])
		return _resolve_league_fallback(scene, mode, script_to_ids)
	return where


static func _resolve_league_fallback(scene: Node, mode: String, script_to_ids: Dictionary) -> String:
	var menus = scene.get("menus")
	if menus == null or menus.league == null or menus.league.screen == null:
		return "league-" + mode
	var ls = menus.league.screen
	var poses = ls.get("poses")
	if poses == null or not poses.has_method("of"):
		return "league-" + mode
	var pose = poses.of(mode)
	if pose == null:
		return "league-" + mode
	var candidates: Array = []
	var sheet = pose.get("sheet") if pose is Object else null
	if sheet != null and sheet.get_script() != null:
		candidates.append(str(sheet.get_script().resource_path).trim_prefix("res://"))
	if pose is Object and pose.has_method("layer_control"):
		var lc = pose.layer_control()
		if lc != null and lc.get_script() != null:
			candidates.append(str(lc.get_script().resource_path).trim_prefix("res://"))
	for sp in candidates:
		if script_to_ids.has(sp):
			var ids: Array = script_to_ids[sp]
			if ids.size() == 1:
				return str(ids[0])
			if not ids.is_empty():
				return str(ids[0])
	return "league-" + mode


static func check_occlusion(screen_id: String, doors: Array, hit_fn: Callable,
		root_control: Control = null, scale: float = 1.0) -> Array:
	var out: Array = []
	for d in doors:
		if not (d is Dictionary):
			continue
		if bool(d.get("disabled", false)) or not bool(d.get("visible", true)):
			continue
		var rect: Rect2 = d.get("rect", Rect2())
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		var id := str(d.get("id", ""))
		if id.is_empty():
			continue
		var center := rect.get_center()
		if hit_fn.is_valid():
			var got := str(hit_fn.call(center))
			if got != id:
				var nested := false
				if not got.is_empty():
					for other in doors:
						if other is Dictionary and str(other.get("id", "")) == got:
							var orect: Rect2 = other.get("rect", Rect2())
							if rect.encloses(orect):
								nested = true
								break
				if not nested:
					out.append(spatial_finding(
						screen_id, "occluded_control", id,
						"hit router at %s returned '%s' instead of '%s'" % [str(center), got, id],
						rect, Rect2(), "none"))
					continue
		if root_control != null:
			var door_node: Control = d.get("node", null)
			var screen_pt := center * maxf(scale, 0.001)
			var blocker := _find_opaque_blocker(root_control, screen_pt, door_node)
			if blocker != null:
				out.append(spatial_finding(
					screen_id, "occluded_control", id,
					"opaque sibling control '%s' covers center %s" % [blocker.name, str(center)],
					rect, blocker.get_global_rect(), "sibling"))
	return out


static func _find_opaque_blocker(root: Control, pt: Vector2, target: Control) -> Control:
	var stack: Array = []
	_collect_controls(root, stack)
	var target_idx := -1
	if target != null:
		target_idx = stack.find(target)
	for i in range(stack.size() - 1, -1, -1):
		if target_idx >= 0 and i <= target_idx:
			break
		var c: Control = stack[i]
		if c == target or not c.is_visible_in_tree():
			continue
		if target != null and (c.is_ancestor_of(target) or target.is_ancestor_of(c)):
			continue
		if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if c.modulate.a <= 0.05:
			continue
		if not c.get_global_rect().has_point(pt):
			continue
		if _is_opaque_blocking_control(c):
			return c
	return null


static func _collect_controls(node: Node, out: Array) -> void:
	if node is Control:
		if not node.visible:
			return
		out.append(node)
	for ch in node.get_children():
		_collect_controls(ch, out)


static func _is_opaque_blocking_control(c: Control) -> bool:
	if c is DoorButton or c is LeagueScrollCue:
		return false
	if c is ColorRect:
		return c.color.a > 0.2
	if c is Panel or c is PanelContainer:
		return true
	if c.mouse_filter == Control.MOUSE_FILTER_STOP:
		return true
	return false


static func collect_sibling_labels(root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var controls: Array = []
	_collect_controls(root_control, controls)
	for c in controls:
		if not (c is Label):
			continue
		var lbl: Label = c
		var txt := lbl.text.strip_edges()
		if txt.is_empty() or UiRobotAuditOverlap._skipped_ancestry(lbl):
			continue
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if not bool(ink.get("ok", false)):
			continue
		var text_rect: Rect2 = ink["rect"]
		if text_rect.size.x <= 0.5 or text_rect.size.y <= 0.5:
			continue
		out.append({
			"id": str(lbl.name),
			"rect": text_rect,
			"parent": lbl.get_parent(),
			"node": lbl,
		})
	return out


static func check_dead_control(screen_id: String, locator: String,
		before_state: Dictionary, after_state: Dictionary) -> Array:
	if str(before_state.get("screen", "")) != str(after_state.get("screen", "")):
		return []
	if str(before_state.get("mode", "")) != str(after_state.get("mode", "")):
		return []
	var s0 := float(before_state.get("scroll", 0.0))
	var s1 := float(after_state.get("scroll", 0.0))
	if absf(s1 - s0) >= SCROLL_DELTA_MIN:
		return []
	var h0 := float(before_state.get("hscroll", 0.0))
	var h1 := float(after_state.get("hscroll", 0.0))
	if absf(h1 - h0) >= SCROLL_DELTA_MIN:
		return []
	if str(before_state.get("fingerprint", "")) != str(after_state.get("fingerprint", "")):
		return []
	return [make_finding(
		screen_id, "dead_control", locator,
		"exercising '%s' produced no observable screen, scroll, or state change" % locator)]


static func check_scroll_surface(screen_id: String, locator: String, surface: Dictionary) -> Array:
	var out: Array = []
	var overflow_v := bool(surface.get("overflow_v", false))
	var overflow_h := bool(surface.get("overflow_h", false))
	if overflow_v:
		if not bool(surface.get("can_scroll_v", false)):
			out.append(make_finding(
				screen_id, "unscrollable_panel", locator,
				"vertical content exceeds window but vertical scrolling is disabled"))
		elif float(surface.get("moved_v", 0.0)) < SCROLL_DELTA_MIN:
			out.append(make_finding(
				screen_id, "unscrollable_panel", locator,
				"vertical scroll input moved offset by %.1f (< %.1f)" % [
					float(surface.get("moved_v", 0.0)), SCROLL_DELTA_MIN]))
		if surface.has("cue_overflow") and not bool(surface.get("cue_overflow", true)):
			out.append(make_finding(
				screen_id, "scroll_cue_missing", locator,
				"scroll cue did not appear when panel overflowed vertically"))
		if surface.has("cue_at_end") and bool(surface.get("cue_at_end", false)):
			out.append(make_finding(
				screen_id, "scroll_cue_stuck", locator,
				"scroll cue remained visible at the bottom of the panel"))
		if surface.has("end_clear_v"):
			var clear_v := float(surface.get("end_clear_v", 0.0))
			var reserve := float(surface.get("reserve", 0.0))
			var expected_clear: float = ChromeRhythm.SCROLL_END_PAD + reserve
			if absf(clear_v - expected_clear) > 0.5:
				out.append(make_finding(
					screen_id, "scroll_end_gap", locator,
					"at maximum scroll the last item cleared the body edge by %.1f, expected %.1f"
					% [clear_v, expected_clear]))
	if overflow_h:
		if not bool(surface.get("can_scroll_h", false)):
			out.append(make_finding(
				screen_id, "unscrollable_panel", locator,
				"horizontal content exceeds window but horizontal scrolling is disabled"))
		elif float(surface.get("moved_h", 0.0)) < SCROLL_DELTA_MIN:
			out.append(make_finding(
				screen_id, "unscrollable_panel", locator,
				"horizontal scroll input moved offset by %.1f (< %.1f)" % [
					float(surface.get("moved_h", 0.0)), SCROLL_DELTA_MIN]))
	return out


static func check_wizard_band_clearance(screen_id: String, wizard: Control) -> Array:
	var out: Array = []
	if wizard == null or not wizard.is_visible_in_tree():
		return out
	var sheet := wizard.get("_sheet") as Control
	var pane := wizard.get("_pane") as Control
	var form := wizard.get("form") as Control
	var rail := wizard.get("_rail_box") as Control
	var prev := wizard.get("_prev") as Control
	var next := wizard.get("_next") as Control
	if sheet == null or form == null or rail == null or prev == null or next == null:
		return out
	var s := sheet.get_global_rect()
	var r := rail.get_global_rect()
	var f := form.get_global_rect()
	var foot_top := minf(prev.get_global_rect().position.y, next.get_global_rect().position.y)
	var foot_rect := prev.get_global_rect().merge(next.get_global_rect())
	var rail_gap := s.position.y - r.end.y
	if rail_gap < BAND_CLEARANCE_FLOOR - 0.5:
		out.append(spatial_finding(screen_id, "band_clearance", "sheet_rail",
			"form sheet sits %.1f below the step rail, floor %.1f" % [
				rail_gap, BAND_CLEARANCE_FLOOR],
			s, r, "sibling"))
	var foot_gap := foot_top - s.end.y
	if foot_gap < BAND_CLEARANCE_FLOOR - 0.5:
		out.append(spatial_finding(screen_id, "band_clearance", "sheet_footer",
			"form sheet ends %.1f above the footer doors, floor %.1f" % [
				foot_gap, BAND_CLEARANCE_FLOOR],
			s, foot_rect, "sibling"))
	var wide := bool(wizard.call("wide_layout"))
	if pane != null and pane.visible:
		var p := pane.get_global_rect()
		if not wide and s.position.y - p.end.y < BAND_CLEARANCE_FLOOR - 0.5:
			out.append(spatial_finding(screen_id, "band_clearance", "sheet_preview",
				"form sheet sits %.1f below the preview strip, floor %.1f" % [
					s.position.y - p.end.y, BAND_CLEARANCE_FLOOR],
				s, p, "sibling"))
		if wide and absf(s.position.y - p.position.y) > 1.0:
			out.append(spatial_finding(screen_id, "band_clearance", "pane_top",
				"form sheet top %.1f does not align with preview pane top %.1f" % [
					s.position.y, p.position.y],
				s, p, "sibling"))
		if wide and absf(s.end.y - p.end.y) > 1.0:
			out.append(spatial_finding(screen_id, "band_clearance", "pane_bottom",
				"form sheet bottom %.1f does not align with preview pane bottom %.1f" % [
					s.end.y, p.end.y],
				s, p, "sibling"))
	if s.position.x < 24.0 - 0.5 or s.end.x > wizard.size.x - 24.0 + 0.5:
		out.append(spatial_finding(screen_id, "band_clearance", "sheet_margin",
			"form sheet %.1f..%.1f escapes the 24-unit outer margin on %.1f" % [
				s.position.x, s.end.x, wizard.size.x],
			s, Rect2(Vector2.ZERO, wizard.size), "viewport"))
	var side_gap := minf(f.position.x - s.position.x, s.end.x - f.end.x)
	if side_gap < INNER_INSET_SIDE - 0.5:
		out.append(spatial_finding(screen_id, "band_clearance", "form_inset_side",
			"form sits %.1f inside the sheet left/right, floor %.1f" % [
				side_gap, INNER_INSET_SIDE],
			f, s, "parent_outer"))
	var vert_gap := minf(f.position.y - s.position.y, s.end.y - f.end.y)
	if vert_gap < INNER_INSET_VERTICAL - 0.5:
		out.append(spatial_finding(screen_id, "band_clearance", "form_inset_vertical",
			"form sits %.1f inside the sheet top/bottom, floor %.1f" % [
				vert_gap, INNER_INSET_VERTICAL],
			f, s, "parent_outer"))
	return out


static func check_scroll_end_gap(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var bodies: Array = []
	_collect_scroll_bodies(root_control, bodies)
	for body in bodies:
		var metrics: Dictionary = body.get("scroll_metrics")
		var body_name := str(metrics.get("name", "ScrollBody"))
		var axes: Dictionary = metrics.get("axes", {})
		for axis in ["v", "h"]:
			if not axes.has(axis):
				continue
			var axis_data: Dictionary = axes[axis]
			var raw := float(axis_data.get("raw", 0.0))
			var view := float(axis_data.get("view", 0.0))
			var extent := float(axis_data.get("extent", 0.0))
			var max_val := float(axis_data.get("max", 0.0))
			var reserve := float(axis_data.get("reserve", 0.0))
			if view <= 0.0:
				continue
			var locator := "%s:%s" % [body_name, axis]
			var usable_view := maxf(view - reserve, 0.0)
			var expected_pad: float = ChromeRhythm.SCROLL_END_PAD + reserve
			if raw > usable_view + 0.01:
				var gap := extent - raw
				if absf(gap - expected_pad) > 0.05:
					out.append(make_finding(screen_id, "scroll_end_gap", locator,
						"overflowing %s axis trailing extent is %.1f past raw %.1f, expected %.1f"
						% [axis, gap, raw, expected_pad]))
				var expected_max := maxf(0.0, extent - view)
				if absf(max_val - expected_max) > 0.5:
					out.append(make_finding(screen_id, "scroll_end_range", locator,
						"overflowing %s axis max scroll %.1f, expected %.1f"
						% [axis, max_val, expected_max]))
			else:
				if max_val > 0.01:
					out.append(make_finding(screen_id, "scroll_end_overflow", locator,
						"fitting %s axis still scrolls by %.1f" % [axis, max_val]))
				if extent - raw > 0.05:
					out.append(make_finding(screen_id, "scroll_end_extra", locator,
						"fitting %s axis added %.1f trailing extent" % [axis, extent - raw]))
	return out


static func _collect_scroll_bodies(node: Node, out: Array) -> void:
	if node is Control and not (node as Control).is_visible_in_tree():
		return
	if node is Control and _has_scroll_metrics(node):
		var ctrl := node as Control
		var metrics: Dictionary = node.get("scroll_metrics")
		if not metrics.is_empty() and ctrl.size.x > 0.0 and ctrl.size.y > 0.0:
			out.append(node)
	for child in node.get_children():
		_collect_scroll_bodies(child, out)


static func _has_scroll_metrics(node: Node) -> bool:
	for prop in node.get_property_list():
		if str(prop.get("name", "")) == "scroll_metrics":
			return true
	return false


static func check_clipped_controls(screen_id: String, doors: Array, bounds: Rect2,
		scrollable_v: bool = false, scrollable_h: bool = false) -> Array:
	var out: Array = []
	for d in doors:
		if not (d is Dictionary) or not bool(d.get("visible", true)):
			continue
		var id := str(d.get("id", ""))
		var rect: Rect2 = d.get("rect", Rect2())
		if rect.size.x <= 0.5 or rect.size.y <= 0.5:
			out.append(spatial_finding(
				screen_id, "clipped_control", id,
				"interactive control collapsed to %s" % str(rect.size),
				rect, bounds, "viewport"))
			continue
		if not scrollable_h and (rect.position.x < bounds.position.x - 2.0
				or rect.end.x > bounds.end.x + 2.0):
			out.append(spatial_finding(
				screen_id, "clipped_control", id,
				"control %s overflows horizontal bounds %s" % [str(rect), str(bounds)],
				rect, bounds, "viewport"))
		if not scrollable_v and (rect.position.y < bounds.position.y - 2.0
				or rect.end.y > bounds.end.y + 2.0):
			out.append(spatial_finding(
				screen_id, "clipped_control", id,
				"control %s overflows vertical bounds %s" % [str(rect), str(bounds)],
				rect, bounds, "viewport"))
	return out


static func _label_ink_rect(lbl: Label) -> Dictionary:
	return UiRobotAuditGeom.label_ink_rect(lbl)


static func label_ink_rect(lbl: Label) -> Dictionary:
	return UiRobotAuditGeom.label_ink_rect(lbl)


static func visible_controls(root_control: Control) -> Array:
	return UiRobotAuditGeom.visible_controls(root_control)


static func effective_alpha(node: Node) -> float:
	return UiRobotAuditGeom.effective_alpha(node)


static func clip_rect_for(root_control: Control, node: Control) -> Rect2:
	return UiRobotAuditGeom.clip_rect_for(root_control, node)


static func is_scroll_body(node: Node) -> bool:
	return UiRobotAuditGeom.is_scroll_body(node)


static func check_track_alignment(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditAlignment.check_track_alignment(screen_id, root_control)


static func check_column_alignment(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditAlignment.check_column_alignment(screen_id, root_control)


static func check_global_overlaps(screen_id: String, root_control: Control,
		doors: Array = []) -> Array:
	return UiRobotAuditOverlap.check_global_overlaps(screen_id, root_control, doors)


static func check_row_containment(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditBounds.check_row_containment(screen_id, root_control)


static func check_label_border_crowded(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditBounds.check_label_border_crowded(screen_id, root_control)


static func check_label_box_overflow(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditBounds.check_label_box_overflow(screen_id, root_control)


static func check_font_metrics(screen_id: String, root_control: Control,
		surface: StringName = &"chrome") -> Array:
	return UiRobotAuditMetrics.check_font_metrics(screen_id, root_control, surface)


static func check_outer_margins(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditBounds.check_outer_margins(screen_id, root_control)


static func check_band_clearance(screen_id: String, root_control: Control) -> Array:
	return UiRobotAuditBounds.check_band_clearance(screen_id, root_control)


static func check_clipped_labels(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var controls: Array = []
	_collect_controls(root_control, controls)
	for c in controls:
		if not (c is Label):
			continue
		var lbl: Label = c
		if lbl.text.strip_edges().is_empty():
			continue
		if lbl.autowrap_mode != TextServer.AUTOWRAP_OFF:
			continue
		if lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			continue
		if lbl.size.x <= 0.0:
			continue
		var box := lbl.get_global_rect()
		var min_w := lbl.get_minimum_size().x
		var font := lbl.get_theme_font("font")
		if font != null:
			var fsize := lbl.get_theme_font_size("font_size")
			if fsize <= 0:
				fsize = 16
			min_w = maxf(min_w, font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x)
			if lbl.size.y > 0.5:
				var font_h := font.get_height(fsize)
				if font_h > lbl.size.y + OVERLAP_EPS:
					var need_h := Rect2(box.position, Vector2(box.size.x, font_h))
					out.append(spatial_finding(
						screen_id, "clipped_text", str(lbl.name),
						"label '%s' needs %.1fpx height but box is %.1fpx" % [
							lbl.text.left(32), font_h, lbl.size.y],
						need_h, box, "control_box"))
		if min_w > lbl.size.x + 2.0:
			var need_w := Rect2(box.position, Vector2(min_w, box.size.y))
			out.append(spatial_finding(
				screen_id, "clipped_text", str(lbl.name),
				"label '%s' needs %.1fpx width but box is %.1fpx" % [
					lbl.text.left(32), min_w, lbl.size.x],
				need_w, box, "control_box"))
	return out


static func check_label_containment(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if not UiRobotAuditGeom.label_auditable(root_control, lbl):
			continue
		var plate := UiRobotAuditGeom.nearest_plate(lbl)
		if plate == null or not (plate is Panel or plate is PanelContainer):
			continue
		if not plate.visible:
			continue
		var pr := plate.get_global_rect()
		if pr.size.x <= 0.5 or pr.size.y <= 0.5:
			continue
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if not bool(ink.get("ok", false)):
			continue
		var ir: Rect2 = ink["rect"]
		if UiRobotAuditGeom.floats_above(ir, pr, plate):
			continue
		var loc := "%s/%s" % [str(plate.name), str(lbl.name)]
		if ir.position.y < pr.position.y - OVERLAP_EPS or ir.end.y > pr.end.y + OVERLAP_EPS:
			out.append(spatial_finding(
				screen_id, "label_overflows_parent", loc,
				"label '%s' vertical ink [%.1f..%.1f] exceeds parent '%s' [%.1f..%.1f]" % [
					lbl.text.left(32), ir.position.y, ir.end.y,
					str(plate.name), pr.position.y, pr.end.y],
				ir, pr, "parent_outer"))
		elif ir.position.x < pr.position.x - OVERLAP_EPS or ir.end.x > pr.end.x + OVERLAP_EPS:
			out.append(spatial_finding(
				screen_id, "label_overflows_parent", loc,
				"label '%s' horizontal ink [%.1f..%.1f] exceeds parent '%s' [%.1f..%.1f]" % [
					lbl.text.left(32), ir.position.x, ir.end.x,
					str(plate.name), pr.position.x, pr.end.x],
				ir, pr, "parent_outer"))
	return out


static func _mostly_covers(host: Rect2, guest: Rect2) -> bool:
	var guest_area := guest.get_area()
	if guest_area <= 0.0:
		return false
	return host.intersection(guest).get_area() >= guest_area * 0.9


static func check_overlaps(screen_id: String, doors: Array, labels: Array = []) -> Array:
	var out: Array = []
	var vis_doors: Array = []
	for d in doors:
		if d is Dictionary and bool(d.get("visible", true)):
			var r: Rect2 = d.get("rect", Rect2())
			var clip: Variant = d.get("clip", null)
			if clip is Rect2:
				r = r.intersection(clip as Rect2)
			if r.size.x > 0.5 and r.size.y > 0.5:
				var door: Dictionary = d.duplicate()
				door["rect"] = r
				vis_doors.append(door)
	for i in range(vis_doors.size()):
		var a: Dictionary = vis_doors[i]
		var ra: Rect2 = a["rect"]
		for j in range(i + 1, vis_doors.size()):
			var b: Dictionary = vis_doors[j]
			var rb: Rect2 = b["rect"]
			if ra.encloses(rb) or rb.encloses(ra):
				continue
			if bool(a.get("nested", false)) and _mostly_covers(rb, ra):
				continue
			if bool(b.get("nested", false)) and _mostly_covers(ra, rb):
				continue
			var inter := ra.intersection(rb)
			if inter.size.x > OVERLAP_EPS and inter.size.y > OVERLAP_EPS:
				out.append(spatial_finding(
					screen_id, "overlapping_controls",
					"%s+%s" % [str(a.get("id", "")), str(b.get("id", ""))],
					"doors intersect by %s" % str(inter.size),
					ra, rb, "sibling"))
	for i in range(labels.size()):
		var la: Dictionary = labels[i]
		var ra: Rect2 = la.get("rect", Rect2())
		for j in range(i + 1, labels.size()):
			var lb: Dictionary = labels[j]
			if la.get("parent", null) != lb.get("parent", null):
				continue
			var na: Variant = la.get("node", null)
			var nb: Variant = lb.get("node", null)
			if na is Node and nb is Node and (
					UiRobotAuditOverlap._sticky_header_pair(na as Node, nb as Node) \
					or UiRobotAuditOverlap._painted_pin_duplicate(na as Node, nb as Node) \
					or UiRobotAuditOverlap._pinned_over_scroll(na as Node, nb as Node)):
				continue
			var rb: Rect2 = lb.get("rect", Rect2())
			var inter := ra.intersection(rb)
			if inter.size.x > OVERLAP_EPS and inter.size.y > OVERLAP_EPS:
				out.append(spatial_finding(
					screen_id, "overlapping_labels",
					"%s+%s" % [str(la.get("id", "")), str(lb.get("id", ""))],
					"sibling labels collide by %s" % str(inter.size),
					ra, rb, "sibling"))
	return out


static func check_touch_ergonomics(screen_id: String, doors: Array, is_touch: bool,
		is_match_hud: bool = false) -> Array:
	if not is_touch:
		return []
	var out: Array = []
	for d in doors:
		if not (d is Dictionary) or not bool(d.get("visible", true)) or bool(d.get("disabled", false)):
			continue
		var id := str(d.get("id", ""))
		var rect: Rect2 = d.get("rect", Rect2())
		var raw: Rect2 = d.get("raw_rect", rect)
		if is_match_hud:
			if id == "hud_toggle" or id == "hide_hud" or id == "show_hud":
				if raw.size.y < TAP_H - 0.5:
					out.append(spatial_finding(
						screen_id, "touch_target_small", id,
						"HUD toggle height %.1f < %.1f" % [raw.size.y, TAP_H],
						raw, Rect2(), "none"))
			continue
		if raw.size.y < TAP_H - 0.5:
			out.append(spatial_finding(
				screen_id, "touch_target_small", id,
				"touch target height %.1f < %.1f" % [raw.size.y, TAP_H],
				raw, Rect2(), "none"))
		var is_cal := bool(d.get("calendar_cell", false)) or id.begins_with("cal:")
		if not is_cal and raw.size.x < MIN_BTN_W - 0.5:
			out.append(spatial_finding(
				screen_id, "touch_target_small", id,
				"standalone button width %.1f < %.1f" % [raw.size.x, MIN_BTN_W],
				raw, Rect2(), "none"))
	return out


static func check_flow_health(screen_id: String, busy_stuck: bool, detail: String = "") -> Array:
	if not busy_stuck:
		return []
	return [make_finding(
		screen_id, "flow_stall", screen_id,
		detail if not detail.is_empty() else "screen stalled in busy/loading state")]


static func check_pose_manifest(screen_id: String, root: Control,
		manifest: Dictionary, state: Dictionary = {}) -> Array:
	var out: Array = []
	for miss in UiRobotAuditManifest.check(root, manifest, state):
		var row: Dictionary = miss
		out.append(make_finding(screen_id, "pose_unpopulated",
			str(row.get("locator", "")), str(row.get("detail", ""))))
	return out


static var _typo_exempt: Dictionary = {}
static var _typo_exempt_loaded := false


static func load_typography_exempt() -> Dictionary:
	if _typo_exempt_loaded:
		return _typo_exempt
	_typo_exempt_loaded = true
	var f := FileAccess.open("res://data/typography_allowlist.json", FileAccess.READ)
	if f == null:
		return _typo_exempt
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var list = parsed.get("runtime_screens", [])
		if list is Array:
			for sid in list:
				_typo_exempt[str(sid)] = true
	return _typo_exempt


static func is_typography_exempt(screen_id: String) -> bool:
	return load_typography_exempt().has(screen_id)


static func reset_typography_exempt_for_tests() -> void:
	_typo_exempt = {}
	_typo_exempt_loaded = false


static func _is_text_control(c: Control) -> bool:
	return c is Label or c is Button or c is LinkButton or c is LineEdit \
		or c is TextEdit or c is RichTextLabel


static func _control_text(c: Control) -> String:
	if c is LineEdit:
		var le: LineEdit = c
		return (le.text + le.placeholder_text).strip_edges()
	if c is TextEdit:
		var te: TextEdit = c
		return (te.text + te.placeholder_text).strip_edges()
	if c is RichTextLabel:
		return (c as RichTextLabel).text.strip_edges()
	if c is Label:
		return (c as Label).text.strip_edges()
	if c is Button:
		return (c as Button).text.strip_edges()
	if c is LinkButton:
		return (c as LinkButton).text.strip_edges()
	return ""


static func _control_ink_rect(c: Control) -> Dictionary:
	var r := c.get_global_rect()
	var txt := _control_text(c)
	if txt.is_empty() or r.size.x <= 0.5 or r.size.y <= 0.5:
		return {"ok": false, "rect": Rect2()}
	if c is Label:
		var lbl: Label = c
		if lbl.autowrap_mode != TextServer.AUTOWRAP_OFF:
			return {"ok": true, "rect": r}
		var font := lbl.get_theme_font(&"font")
		var fsize := lbl.get_theme_font_size(&"font_size")
		if fsize <= 0:
			fsize = 16
		if font == null:
			return {"ok": true, "rect": r}
		var font_w := font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var font_h := font.get_height(fsize)
		var clipped := lbl.clip_text
		if lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			clipped = true
		var tw := minf(r.size.x, font_w) if clipped else font_w
		var x0 := r.position.x
		if lbl.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			x0 = r.end.x - tw
		elif lbl.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			x0 = r.position.x + (r.size.x - tw) * 0.5
		var y0 := r.position.y
		if lbl.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
			y0 = r.end.y - font_h
		elif lbl.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
			y0 = r.position.y + (r.size.y - font_h) * 0.5
		return {"ok": true, "rect": Rect2(Vector2(x0, y0), Vector2(tw, font_h))}
	return {"ok": true, "rect": r}


static func _nearest_panel_rect(c: Control) -> Rect2:
	var p := c.get_parent()
	while p != null:
		if p is Panel or p is PanelContainer:
			var pc: Control = p
			if pc.visible:
				return pc.get_global_rect()
			return Rect2()
		p = p.get_parent()
	return Rect2()


static func _control_locator(c: Control) -> String:
	return "%s/%s" % [str(c.get_parent().name) if c.get_parent() != null else "", str(c.name)]


static func check_typography(screen_id: String, root_control: Control,
		surface: StringName = &"chrome") -> Array:
	var out: Array = []
	if root_control == null or is_typography_exempt(screen_id):
		return out
	var hud: bool = surface == &"hud"
	var allowed: Array = UiTypography.allowed_hud_sizes() if hud else UiTypography.allowed_sizes()
	var floor_px: int = ChromeDensity.hud_min_units() if hud else ChromeDensity.min_units()
	var controls: Array = []
	_collect_controls(root_control, controls)
	var ink_rows: Array = []
	var pairs: Dictionary = {}
	for c in controls:
		if not (c is Control) or not _is_text_control(c):
			continue
		if c is Label and UiRobotAuditMetrics.is_art_text(c as Label):
			continue
		var ctrl: Control = c
		if _control_text(ctrl).is_empty():
			continue
		var loc := _control_locator(ctrl)
		var px: int = ctrl.get_theme_font_size(&"font_size")
		if px <= 0 or px < floor_px or not allowed.has(px):
			out.append(make_finding(screen_id, "typography_size", loc,
				"font size %d is outside the allowed set (floor %d)" % [px, floor_px]))
		var role: StringName = &""
		if ctrl.has_meta(&"typography_role"):
			role = StringName(ctrl.get_meta(&"typography_role"))
		var paired: bool = ctrl.has_meta(&"typography_pair_id")
		if role == &"" or not UiTypography.has_role(role):
			out.append(make_finding(screen_id, "typography_role", loc,
				"text control is missing a known typography role"))
		elif not paired:
			var want: int = UiTypography.hud_size(role) if hud else UiTypography.size(role)
			if want != px:
				out.append(make_finding(screen_id, "typography_role", loc,
					"role %s resolves to %d but the control paints %d" % [str(role), want, px]))
		if paired:
			var pid := str(ctrl.get_meta(&"typography_pair_id"))
			var side := str(ctrl.get_meta(&"typography_pair_side"))
			if not pairs.has(pid):
				pairs[pid] = {}
			(pairs[pid] as Dictionary)[side] = {"px": px, "loc": loc}
		var ink := _control_ink_rect(ctrl)
		if bool(ink.get("ok", false)):
			var ir: Rect2 = ink["rect"]
			var cr := ctrl.get_global_rect()
			if ir.position.x < cr.position.x - OVERLAP_EPS or ir.end.x > cr.end.x + OVERLAP_EPS \
					or ir.position.y < cr.position.y - OVERLAP_EPS \
					or ir.end.y > cr.end.y + OVERLAP_EPS:
				out.append(spatial_finding(screen_id, "typography_clipped", loc,
					"text ink %s leaves its control box %s" % [str(ir), str(cr)],
					ir, cr, "control_box"))
			var pr := _nearest_panel_rect(ctrl)
			if pr.size.x > 0.5 and pr.size.y > 0.5:
				if ir.position.x < pr.position.x - OVERLAP_EPS \
						or ir.end.x > pr.end.x + OVERLAP_EPS \
						or ir.position.y < pr.position.y - OVERLAP_EPS \
						or ir.end.y > pr.end.y + OVERLAP_EPS:
					out.append(spatial_finding(screen_id, "typography_clipped", loc,
						"text ink %s leaves its panel %s" % [str(ir), str(pr)],
						ir, pr, "parent_outer"))
			ink_rows.append({"loc": loc, "rect": ir, "parent": ctrl.get_parent()})
	for pid in pairs.keys():
		var group: Dictionary = pairs[pid]
		if not group.has("primary") or not group.has("secondary"):
			out.append(make_finding(screen_id, "typography_pair", str(pid),
				"a stepped pair is missing one of its two controls"))
			continue
		var hi := int((group["primary"] as Dictionary)["px"])
		var lo := int((group["secondary"] as Dictionary)["px"])
		if hi < lo + UiTypography.MIN_STEP:
			out.append(make_finding(screen_id, "typography_pair",
				"%s+%s" % [str((group["primary"] as Dictionary)["loc"]),
					str((group["secondary"] as Dictionary)["loc"])],
				"primary line %d keeps less than the %d-unit step over secondary %d"
				% [hi, UiTypography.MIN_STEP, lo]))
	for i in range(ink_rows.size()):
		var a: Dictionary = ink_rows[i]
		for j in range(i + 1, ink_rows.size()):
			var b: Dictionary = ink_rows[j]
			if a.get("parent") != b.get("parent"):
				continue
			var ra: Rect2 = a["rect"]
			var rb: Rect2 = b["rect"]
			var inter := ra.intersection(rb)
			if inter.size.x > OVERLAP_EPS and inter.size.y > OVERLAP_EPS:
				out.append(spatial_finding(screen_id, "typography_overlap",
					"%s+%s" % [str(a["loc"]), str(b["loc"])],
					"sibling text controls overlap by %s" % str(inter.size),
					ra, rb, "sibling"))
	return out


static func check_typography_records(screen_id: String, viewport: Rect2,
		surface: StringName = &"chrome") -> Array:
	var out: Array = []
	if is_typography_exempt(screen_id):
		return out
	var hud: bool = surface == &"hud"
	var allowed: Array = UiTypography.allowed_hud_sizes() if hud else UiTypography.allowed_sizes()
	var floor_px: int = ChromeDensity.hud_min_units() if hud else ChromeDensity.min_units()
	var recs: Array = []
	for rec in UiTypography.records():
		if rec is Dictionary:
			var rec_surface := StringName(rec.get("surface", &""))
			if rec_surface == surface or rec_surface == &"*":
				recs.append(rec)
	if hud and screen_id.begins_with("match-hud") and recs.is_empty():
		out.append(make_finding(screen_id, "typography_hud_missing", screen_id,
			"match HUD painted no typography records"))
	var clip_rule := "typography_hud_clipped" if hud else "typography_clipped"
	var overlap_rule := "typography_hud_overlap" if hud else "typography_overlap"
	for rec in recs:
		var px := int(rec.get("px", 0))
		var role := StringName(rec.get("role", &""))
		var rect: Rect2 = rec.get("rect", Rect2())
		if not UiTypography.has_role(role):
			out.append(make_finding(screen_id, "typography_unknown_role", str(role),
				"painted text uses an unknown typography role '%s'" % str(role)))
		if px <= 0 or px < floor_px or not allowed.has(px):
			out.append(make_finding(screen_id, "typography_size", str(role),
				"painted font size %d is outside the allowed set (floor %d)"
				% [px, floor_px]))
		if rect.position.x < -OVERLAP_EPS or rect.position.y < -OVERLAP_EPS \
				or rect.end.x > viewport.end.x + OVERLAP_EPS \
				or rect.end.y > viewport.end.y + OVERLAP_EPS:
			out.append(spatial_finding(screen_id, clip_rule, str(role),
				"painted text rect %s leaves the viewport %s" % [str(rect), str(viewport)],
				rect, viewport, "viewport"))
	for i in range(recs.size()):
		var ra: Rect2 = (recs[i] as Dictionary).get("rect", Rect2())
		for j in range(i + 1, recs.size()):
			var rb: Rect2 = (recs[j] as Dictionary).get("rect", Rect2())
			var inter := ra.intersection(rb)
			if inter.size.x > OVERLAP_EPS and inter.size.y > OVERLAP_EPS:
				out.append(spatial_finding(screen_id, overlap_rule,
					"%s+%s" % [str((recs[i] as Dictionary).get("role", "")),
						str((recs[j] as Dictionary).get("role", ""))],
					"painted text rects overlap by %s" % str(inter.size),
					ra, rb, "sibling"))
	return out
