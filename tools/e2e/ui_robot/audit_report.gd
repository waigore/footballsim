class_name UiRobotAuditReport
extends RefCounted

const CATALOGUE_VIEWPORT_SIZES := {
	"desktop": "1600x900",
	"phone_landscape": "913x411",
	"phone_portrait": "411x914",
}
const PLAYTEST_VIEWPORT_SIZES := {
	"desktop": "1600x900",
	"phone_landscape": "913x411",
	"phone_portrait": "411x914",
}
const ALLOWED_KINDS := ["parent_outer", "parent_inner", "sibling", "control_box", "viewport", "none"]


static func rect_dict(r: Rect2) -> Dictionary:
	if r.size.x <= 0.0 and r.size.y <= 0.0:
		return {}
	return {
		"x": _round1(r.position.x),
		"y": _round1(r.position.y),
		"w": _round1(r.size.x),
		"h": _round1(r.size.y),
	}


static func rect_from_dict(d: Variant) -> Rect2:
	if not (d is Dictionary):
		return Rect2()
	var dd: Dictionary = d
	if dd.is_empty():
		return Rect2()
	return Rect2(float(dd.get("x", 0.0)), float(dd.get("y", 0.0)),
		float(dd.get("w", 0.0)), float(dd.get("h", 0.0)))


static func has_bounds(f: Dictionary) -> bool:
	var actual: Variant = f.get("actual_rect", {})
	if actual is Dictionary and not (actual as Dictionary).is_empty():
		return true
	var allowed: Variant = f.get("allowed_rect", {})
	return allowed is Dictionary and not (allowed as Dictionary).is_empty()


static func ensure_defaults(f: Dictionary) -> Dictionary:
	if not f.has("viewport") or f["viewport"] == null:
		f["viewport"] = ""
	if not f.has("viewport_size") or f["viewport_size"] == null:
		f["viewport_size"] = ""
	if not f.has("density") or f["density"] == null:
		f["density"] = ""
	if not f.has("seed"):
		f["seed"] = 0
	if not f.has("parent_screen_id") or str(f["parent_screen_id"]) == "":
		f["parent_screen_id"] = str(f.get("screen_id", ""))
	for key in ["actual_rect", "allowed_rect"]:
		if not f.has(key) or not (f[key] is Dictionary):
			f[key] = {}
	if not f.has("allowed_kind") or str(f["allowed_kind"]) == "":
		f["allowed_kind"] = "none"
	if not f.has("crop_path") or f["crop_path"] == null:
		f["crop_path"] = ""
	if not f.has("replay_cmd") or f["replay_cmd"] == null:
		f["replay_cmd"] = ""
	return f


static func stamp_catalogue(f: Dictionary, viewport: String, viewport_size: String,
		density: String, parent_target: String, baseline_path: String) -> Dictionary:
	ensure_defaults(f)
	f["viewport"] = viewport
	f["viewport_size"] = viewport_size
	f["density"] = density
	f["parent_screen_id"] = parent_target if parent_target != "" else str(f.get("screen_id", ""))
	f["replay_cmd"] = catalogue_replay(f, parent_target, baseline_path)
	return f


static func stamp_playtest(f: Dictionary, viewport: String, density: String,
		seed_value: int) -> Dictionary:
	ensure_defaults(f)
	f["viewport"] = viewport
	f["density"] = density
	f["seed"] = seed_value
	f["viewport_size"] = str(PLAYTEST_VIEWPORT_SIZES.get(viewport, ""))
	f["parent_screen_id"] = str(f.get("screen_id", ""))
	f["replay_cmd"] = playtest_replay(f)
	return f


static func finish_playtest(f: Dictionary) -> Dictionary:
	ensure_defaults(f)
	var vp := str(f.get("viewport", ""))
	if str(f.get("viewport_size", "")) == "":
		f["viewport_size"] = str(PLAYTEST_VIEWPORT_SIZES.get(vp, ""))
	if str(f.get("replay_cmd", "")) == "":
		f["replay_cmd"] = playtest_replay(f)
	return f


static func catalogue_replay(f: Dictionary, parent_target: String, baseline_path: String) -> String:
	var vp := str(f.get("viewport", ""))
	var res := str(f.get("viewport_size", ""))
	if res == "":
		res = str(CATALOGUE_VIEWPORT_SIZES.get(vp, "1600x900"))
	var cmd := "godot --path . --resolution %s --script res://tools/shots/run.gd -- --theme=ux_catalogue_shots" % res
	if parent_target != "":
		cmd += " --screens=%s" % parent_target
	cmd += " --audit-only"
	if vp == "phone_portrait" or vp == "phone_landscape":
		cmd += " --audit-viewport=%s" % vp
	if baseline_path != "":
		cmd += " --audit-baseline=%s" % baseline_path
	return cmd


static func playtest_replay(f: Dictionary) -> String:
	var vp := str(f.get("viewport", ""))
	var cmd := "godot --headless --path . --script res://tools/e2e/ui_playtest.gd"
	if vp == "":
		return cmd
	return "%s -- --viewport=%s --seed=%d" % [cmd, vp, int(f.get("seed", 0))]


static func console_lines(f: Dictionary) -> Array:
	ensure_defaults(f)
	var lines: Array = []
	lines.append("[viewport=%s (%s) density=%s] screen=%s rule=%s locator=%s" % [
		str(f.get("viewport", "")), str(f.get("viewport_size", "")),
		str(f.get("density", "")), str(f.get("screen_id", "")),
		str(f.get("rule", "")), str(f.get("locator", ""))])
	lines.append("detail: %s" % str(f.get("detail", "")))
	if has_bounds(f):
		var actual := rect_from_dict(f.get("actual_rect", {}))
		var allowed := rect_from_dict(f.get("allowed_rect", {}))
		lines.append("bounds: actual=%s allowed[%s]=%s" % [
			_rect_text(actual), str(f.get("allowed_kind", "none")), _rect_text(allowed)])
	var crop := str(f.get("crop_path", ""))
	if crop != "":
		lines.append("crop: %s" % crop)
	var replay := str(f.get("replay_cmd", ""))
	if replay != "":
		lines.append("replay: %s" % replay)
	return lines


static func _rect_text(r: Rect2) -> String:
	return "(%.1f,%.1f,%.1f,%.1f)" % [r.position.x, r.position.y, r.size.x, r.size.y]


static func _round1(v: float) -> float:
	return round(v * 10.0) / 10.0
