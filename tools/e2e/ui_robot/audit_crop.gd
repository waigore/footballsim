class_name UiRobotAuditCrop
extends RefCounted

const MAX_CROPS_PER_RUN := 30
const PAD_UNITS := 24.0
const OUTLINE_WIDTH := 2.0
const DEFAULT_DIR := ".gd-tools/layout-audit-crops"
const OUTLINE_RED := Color("#FF2B2B")
const OUTLINE_CYAN := Color("#00D9FF")
const OUTLINE_AMBER := Color("#FFB800")

var crops_dir := DEFAULT_DIR
var saved_count := 0
var cap_notice_logged := false


func configure(dir: String) -> void:
	var trimmed := dir.strip_edges()
	crops_dir = DEFAULT_DIR if trimmed == "" else trimmed


func clear_stale() -> void:
	var abs_dir := _abs_dir()
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for name in DirAccess.get_files_at(abs_dir):
		if name.ends_with(".png"):
			DirAccess.remove_absolute(abs_dir.path_join(name))


func note_cap() -> void:
	if cap_notice_logged:
		return
	cap_notice_logged = true
	print("AUDIT_CROPS cap reached (%d); further failure crops skipped" % MAX_CROPS_PER_RUN)


func crop(img: Image, actual: Rect2, allowed: Rect2, allowed_kind: String,
		design_vp: Vector2) -> Image:
	if img == null or img.is_empty() or design_vp.x <= 0.0 or design_vp.y <= 0.0:
		return null
	var img_size := img.get_size()
	var scale := Vector2(img_size) / design_vp
	var px_actual := _to_pixels(actual, scale)
	var px_allowed := _to_pixels(allowed, scale)
	var union := Rect2()
	var has_union := false
	for raw in [px_actual, px_allowed]:
		var r: Rect2 = raw
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		union = r if not has_union else union.merge(r)
		has_union = true
	if not has_union:
		return null
	var pad := PAD_UNITS * maxf(scale.x, scale.y)
	var x0 := clampi(floori(union.position.x - pad), 0, img_size.x)
	var y0 := clampi(floori(union.position.y - pad), 0, img_size.y)
	var x1 := clampi(ceili(union.end.x + pad), 0, img_size.x)
	var y1 := clampi(ceili(union.end.y + pad), 0, img_size.y)
	if x1 <= x0 or y1 <= y0:
		return null
	var region := Rect2i(x0, y0, x1 - x0, y1 - y0)
	var src := img
	if img.get_format() != Image.FORMAT_RGBA8:
		src = img.duplicate()
		src.convert(Image.FORMAT_RGBA8)
	var out := src.get_region(region)
	out.convert(Image.FORMAT_RGBA8)
	var thickness := maxi(2, roundi(OUTLINE_WIDTH * maxf(scale.x, scale.y)))
	var local_allowed := _local_rect(px_allowed, region)
	if local_allowed.size.x > 0.0 and local_allowed.size.y > 0.0:
		var allowed_color := OUTLINE_AMBER if allowed_kind == "sibling" else OUTLINE_CYAN
		_draw_outline(out, local_allowed, allowed_color, thickness)
	var local_actual := _local_rect(px_actual, region)
	if local_actual.size.x > 0.0 and local_actual.size.y > 0.0:
		_draw_outline(out, local_actual, OUTLINE_RED, thickness)
	return out


func crop_and_save(img: Image, screen_id: String, density: String, actual: Rect2,
		allowed: Rect2, allowed_kind: String, design_vp: Vector2) -> String:
	if img == null or img.is_empty():
		return ""
	if saved_count >= MAX_CROPS_PER_RUN:
		note_cap()
		return ""
	var out := crop(img, actual, allowed, allowed_kind, design_vp)
	if out == null:
		return ""
	var file_name := "%s_%s_%02d.png" % [sanitize(screen_id), sanitize(density), saved_count]
	var abs_dir := _abs_dir()
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var abs_path := abs_dir.path_join(file_name)
	var err := out.save_png(abs_path)
	if err != OK:
		return ""
	saved_count += 1
	return _repo_path(file_name)


func apply_findings(img: Image, density: String, findings: Array,
		design_vp: Vector2) -> int:
	var written := 0
	if img == null or img.is_empty():
		return 0
	for raw in findings:
		if not (raw is Dictionary):
			continue
		var f: Dictionary = raw
		if saved_count >= MAX_CROPS_PER_RUN:
			note_cap()
			break
		var actual := UiRobotAuditReport.rect_from_dict(f.get("actual_rect", {}))
		var allowed := UiRobotAuditReport.rect_from_dict(f.get("allowed_rect", {}))
		if (actual.size.x <= 0.0 and actual.size.y <= 0.0) \
				and (allowed.size.x <= 0.0 and allowed.size.y <= 0.0):
			continue
		var path := crop_and_save(img, str(f.get("screen_id", "")), density, actual,
			allowed, str(f.get("allowed_kind", "none")), design_vp)
		if path != "":
			f["crop_path"] = path
			written += 1
	return written


static func sanitize(text: String) -> String:
	var out := ""
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") \
				or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		else:
			out += "_"
	return out


static func _to_pixels(r: Rect2, scale: Vector2) -> Rect2:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return Rect2()
	return Rect2(r.position * scale, r.size * scale)


static func _local_rect(px: Rect2, region: Rect2i) -> Rect2:
	if px.size.x <= 0.0 or px.size.y <= 0.0:
		return Rect2()
	return Rect2(px.position - Vector2(region.position), px.size)


static func _draw_outline(img: Image, rect: Rect2, color: Color, thickness: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return
	var x0 := clampi(floori(rect.position.x), 0, w - 1)
	var y0 := clampi(floori(rect.position.y), 0, h - 1)
	var x1 := clampi(ceili(rect.end.x) - 1, 0, w - 1)
	var y1 := clampi(ceili(rect.end.y) - 1, 0, h - 1)
	if x1 < x0 or y1 < y0:
		return
	var t := maxi(1, thickness)
	for i in range(t):
		var top := clampi(y0 + i, 0, h - 1)
		var bottom := clampi(y1 - i, 0, h - 1)
		var left := clampi(x0 + i, 0, w - 1)
		var right := clampi(x1 - i, 0, w - 1)
		img.fill_rect(Rect2i(x0, top, x1 - x0 + 1, 1), color)
		img.fill_rect(Rect2i(x0, bottom, x1 - x0 + 1, 1), color)
		img.fill_rect(Rect2i(left, y0, 1, y1 - y0 + 1), color)
		img.fill_rect(Rect2i(right, y0, 1, y1 - y0 + 1), color)


func _abs_dir() -> String:
	if crops_dir.begins_with("res://") or crops_dir.begins_with("user://"):
		return ProjectSettings.globalize_path(crops_dir)
	if crops_dir.is_absolute_path():
		return crops_dir
	return ProjectSettings.globalize_path("res://" + crops_dir)


func _repo_path(file_name: String) -> String:
	var base := crops_dir.trim_suffix("/")
	if base.begins_with("res://"):
		base = base.trim_prefix("res://")
	return base.path_join(file_name)
