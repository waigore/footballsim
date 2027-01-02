class_name UiRobotAuditMetrics
extends RefCounted

const GLYPH_EPS := 1.5
const ART_ROOTS := ["Pitch", "WorldCanvas", "PitchCanvas"]


static func check_font_metrics(screen_id: String, root_control: Control,
		surface: StringName = &"chrome") -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var hud := surface == &"hud"
	var floor_px: int = ChromeDensity.hud_min_units() if hud else ChromeDensity.min_units()
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if not UiRobotAuditGeom.label_auditable(root_control, lbl):
			continue
		if is_art_text(lbl):
			continue
		var font := lbl.get_theme_font(&"font")
		var fsize := lbl.get_theme_font_size(&"font_size")
		var reasons: Array = []
		var box := lbl.get_global_rect()
		var actual_rect := box
		if fsize <= 0 or fsize < floor_px:
			reasons.append("font size %d below %s floor %d" % [
				fsize, "HUD" if hud else "chrome", floor_px])
		if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF and font != null and fsize > 0:
			var glyph_h := UiRobotAuditGeom.line_height(font, fsize)
			if glyph_h > lbl.size.y + GLYPH_EPS:
				reasons.append("glyph height %.1f exceeds box %.1f" % [glyph_h, lbl.size.y])
				actual_rect = actual_rect.merge(Rect2(box.position, Vector2(box.size.x, glyph_h)))
		if reasons.is_empty():
			continue
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "font_metric_mismatch", str(lbl.name),
			"label '%s' %s" % [lbl.text.left(32), "; ".join(reasons)],
			actual_rect, box, "control_box"))
	if hud and UiTypography.audit_enabled():
		var seen: Dictionary = {}
		for rec in UiTypography.records():
			if not (rec is Dictionary):
				continue
			var rec_surface := StringName(rec.get("surface", &""))
			if rec_surface != &"hud" and rec_surface != &"*":
				continue
			var px := int(rec.get("px", 0))
			if px > 0 and px >= floor_px:
				continue
			var role := str(rec.get("role", ""))
			var loc := "painted/%s/%d" % [role, px]
			if seen.has(loc):
				continue
			seen[loc] = true
			var rec_rect: Rect2 = rec.get("rect", Rect2())
			out.append(UiRobotAudit.spatial_finding(
				screen_id, "font_metric_mismatch", loc,
				"painted HUD text role '%s' font size %d below HUD floor %d" % [
					role, px, floor_px],
				rec_rect, rec_rect, "control_box"))
	return out


static func is_art_text(lbl: Label) -> bool:
	var cur: Node = lbl
	while cur != null:
		if cur is CustomClubCrest or cur is VectorLogo:
			return true
		if cur is Control and ART_ROOTS.has(str(cur.name)):
			return true
		cur = cur.get_parent()
	return false
