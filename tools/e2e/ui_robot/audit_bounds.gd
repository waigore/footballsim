class_name UiRobotAuditBounds
extends RefCounted

const BOUNDS_EPS := 1.5
const OUTER_MARGIN := 24.0
const BAND_CLEARANCE := 8.0
const BAND_WIDTH_SHARE := 0.6
const CROWD_EPS := 0.5
const CROWD_PAD_SINGLE := 2.0
const CROWD_PAD_MULTI := 4.0
const BASELINE_TOL := 4.0
const HUD_SCREENS := ["match-hud", "match-hud-hidden", "match-hud-active"]


static func check_row_containment(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var controls := UiRobotAuditGeom.visible_controls(root_control)
	for raw in controls:
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if not UiRobotAuditGeom.label_auditable(root_control, lbl):
			continue
		var plate := UiRobotAuditGeom.nearest_plate(lbl)
		if plate == null:
			continue
		if plate is Panel or plate is PanelContainer:
			continue
		if not _is_row_plate(plate):
			continue
		var plate_rect := plate.get_global_rect()
		if plate_rect.size.x <= 0.5 or plate_rect.size.y <= 0.5:
			continue
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if not bool(ink.get("ok", false)):
			continue
		var ir: Rect2 = ink["rect"]
		if ir.position.y < plate_rect.position.y - BOUNDS_EPS \
				or ir.end.y > plate_rect.end.y + BOUNDS_EPS:
			out.append(UiRobotAudit.spatial_finding(
				screen_id, "label_overflows_parent",
				"%s/%s" % [str(plate.name), str(lbl.name)],
				"label '%s' vertical ink [%.1f..%.1f] exceeds '%s' [%.1f..%.1f]" % [
					lbl.text.left(32), ir.position.y, ir.end.y, str(plate.name),
					plate_rect.position.y, plate_rect.end.y],
				ir, plate_rect, "parent_outer"))
			continue
		if ir.position.x < plate_rect.position.x - BOUNDS_EPS \
				or ir.end.x > plate_rect.end.x + BOUNDS_EPS:
			out.append(UiRobotAudit.spatial_finding(
				screen_id, "label_overflows_parent",
				"%s/%s" % [str(plate.name), str(lbl.name)],
				"label '%s' horizontal ink [%.1f..%.1f] exceeds '%s' [%.1f..%.1f]" % [
					lbl.text.left(32), ir.position.x, ir.end.x, str(plate.name),
					plate_rect.position.x, plate_rect.end.x],
				ir, plate_rect, "parent_outer"))
	for raw in controls:
		if not _is_row_node(raw):
			continue
		var row := raw as Control
		var band := row.get_parent()
		if band == null or not (band is Control):
			continue
		var band_ctrl := band as Control
		if _skip_band_node(band_ctrl):
			continue
		var br := band_ctrl.get_global_rect()
		if br.size.x <= 0.5 or br.size.y <= 0.5:
			continue
		var rr := row.get_global_rect()
		if rr.size.x <= 0.5 or rr.size.y <= 0.5:
			continue
		if rr.position.y < br.position.y - BOUNDS_EPS or rr.end.y > br.end.y + BOUNDS_EPS \
				or rr.position.x < br.position.x - BOUNDS_EPS \
				or rr.end.x > br.end.x + BOUNDS_EPS:
			out.append(UiRobotAudit.spatial_finding(
				screen_id, "row_overflows_parent",
				"%s/%s" % [str(band_ctrl.name), str(row.name)],
				"row %s escapes parent '%s' %s" % [
					str(rr), str(band_ctrl.name), str(br)],
				rr, br, "parent_outer"))
	return out


static func check_outer_margins(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null or HUD_SCREENS.has(screen_id):
		return out
	var vp := root_control.get_global_rect()
	if vp.size.x <= 0.5 or vp.size.y <= 0.5:
		return out
	var layers := UiRobotAuditGeom.active_scrim_layers(root_control)
	var margin_rect := Rect2(
		vp.position + Vector2(OUTER_MARGIN, OUTER_MARGIN),
		Vector2(maxf(vp.size.x - 2.0 * OUTER_MARGIN, 0.0),
			maxf(vp.size.y - 2.0 * OUTER_MARGIN, 0.0)))
	var left := INF
	var right := -INF
	var left_id := ""
	var right_id := ""
	var left_rect := Rect2()
	var right_rect := Rect2()
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if raw == root_control:
			continue
		if UiRobotAuditGeom.in_layer(raw as Node, layers):
			continue
		var rect := _content_rect(root_control, raw as Control)
		if rect.size.x <= 0.5 or rect.size.y <= 0.5:
			continue
		if rect.position.x < left:
			left = rect.position.x
			left_id = str((raw as Control).name)
			left_rect = rect
		if rect.end.x > right:
			right = rect.end.x
			right_id = str((raw as Control).name)
			right_rect = rect
	if left == INF:
		return out
	if left - vp.position.x < OUTER_MARGIN - BOUNDS_EPS:
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "outer_margin", left_id,
			"leftmost content '%.32s' leaves %.1f units from the left edge, floor %.1f" % [
				left_id, left - vp.position.x, OUTER_MARGIN],
			left_rect, margin_rect, "viewport"))
	if vp.end.x - right < OUTER_MARGIN - BOUNDS_EPS:
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "outer_margin", right_id,
			"rightmost content '%.32s' leaves %.1f units from the right edge, floor %.1f" % [
				right_id, vp.end.x - right, OUTER_MARGIN],
			right_rect, margin_rect, "viewport"))
	return out


static func check_band_clearance(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null or HUD_SCREENS.has(screen_id):
		return out
	var layers := UiRobotAuditGeom.active_scrim_layers(root_control)
	var parents: Array = [root_control]
	for child in root_control.get_children():
		if not (child is Control):
			continue
		if layers.has(child):
			continue
		if _skip_band_node(child as Control):
			continue
		parents.append(child)
	for raw in parents:
		out.append_array(_band_parent_findings(screen_id, raw as Control, layers))
	return out


static func _band_parent_findings(screen_id: String, parent: Control,
		skip: Array = []) -> Array:
	var out: Array = []
	var pr := parent.get_global_rect()
	if pr.size.x <= 0.5 or pr.size.y <= 0.5:
		return out
	var bands: Array = []
	for child in parent.get_children():
		if not (child is Control):
			continue
		var ctrl := child as Control
		if skip.has(ctrl):
			continue
		if not ctrl.is_visible_in_tree():
			continue
		if ctrl is Label or ctrl is ColorRect:
			continue
		if ctrl.size.x <= 0.5 or ctrl.size.y <= 0.5:
			continue
		if ctrl.size.x < pr.size.x * BAND_WIDTH_SHARE:
			continue
		if UiRobotAuditGeom.effective_alpha(ctrl) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		bands.append(ctrl)
	if bands.size() < 2:
		return out
	bands.sort_custom(func(a: Control, b: Control) -> bool:
		return a.get_global_rect().position.y < b.get_global_rect().position.y)
	for i in range(bands.size() - 1):
		var a := bands[i] as Control
		var b := bands[i + 1] as Control
		var ra := a.get_global_rect()
		var rb := b.get_global_rect()
		if ra.end.x <= rb.position.x or rb.end.x <= ra.position.x:
			continue
		if rb.position.y < ra.end.y - BOUNDS_EPS:
			continue
		var gap := rb.position.y - ra.end.y
		if gap >= BAND_CLEARANCE - BOUNDS_EPS:
			continue
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "band_clearance",
			"%s/%s+%s" % [str(parent.name), str(a.name), str(b.name)],
			"bands sit %.1f apart vertically, floor %.1f" % [gap, BAND_CLEARANCE],
			rb, ra, "sibling"))
	return out


static func _content_rect(root_control: Control, node: Control) -> Rect2:
	if node is Label:
		var lbl := node as Label
		if lbl.text.strip_edges().is_empty():
			return Rect2()
		if UiRobotAuditGeom.effective_alpha(lbl) <= UiRobotAuditGeom.ALPHA_FLOOR:
			return Rect2()
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if not bool(ink.get("ok", false)):
			return Rect2()
		return UiRobotAuditGeom.clip_rect_for(root_control, lbl).intersection(ink["rect"] as Rect2)
	if node is BaseButton:
		if UiRobotAuditGeom.effective_alpha(node) <= UiRobotAuditGeom.ALPHA_FLOOR:
			return Rect2()
		return UiRobotAuditGeom.clip_rect_for(root_control, node)
	return Rect2()


static func check_label_border_crowded(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var pad_cache: Dictionary = {}
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if not UiRobotAuditGeom.label_auditable(root_control, lbl):
			continue
		var plate := UiRobotAuditGeom.nearest_plate(lbl)
		if plate == null:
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
		if _escapes_outer(ir, pr):
			continue
		var key := plate.get_instance_id()
		if not pad_cache.has(key):
			pad_cache[key] = _pad_floor(plate)
		var pad := float(pad_cache[key])
		var inner := _inset_rect(plate, pr, pad)
		var too_small := inner.size.x <= 0.0 or inner.size.y <= 0.0
		var past := too_small \
			or ir.position.x < inner.position.x - CROWD_EPS \
			or ir.end.x > inner.end.x + CROWD_EPS \
			or ir.position.y < inner.position.y - CROWD_EPS \
			or ir.end.y > inner.end.y + CROWD_EPS
		if not past:
			continue
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "label_border_crowded",
			"%s/%s" % [str(plate.name), str(lbl.name)],
			"label '%s' ink %s crowds '%s' inner %s (pad %.1f)" % [
				lbl.text.left(32), str(ir), str(plate.name), str(inner), pad],
			ir, inner, "parent_inner"))
	return out


static func check_label_box_overflow(screen_id: String, root_control: Control) -> Array:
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
		if plate == null:
			continue
		var pr := plate.get_global_rect()
		if pr.size.x <= 0.5 or pr.size.y <= 0.5:
			continue
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if not bool(ink.get("ok", false)):
			continue
		if UiRobotAuditGeom.floats_above(ink["rect"] as Rect2, pr, plate):
			continue
		if plate.clip_contents or _intermediate_clip(lbl, plate):
			continue
		var lr := lbl.get_global_rect()
		if lr.position.x >= pr.position.x - BOUNDS_EPS \
				and lr.end.x <= pr.end.x + BOUNDS_EPS \
				and lr.position.y >= pr.position.y - BOUNDS_EPS \
				and lr.end.y <= pr.end.y + BOUNDS_EPS:
			continue
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "label_box_overflows_parent",
			"%s/%s" % [str(plate.name), str(lbl.name)],
			"label '%s' box %s protrudes beyond '%s' %s" % [
				lbl.text.left(32), str(lr), str(plate.name), str(pr)],
			lr, pr, "parent_outer"))
	return out


static func _escapes_outer(ink: Rect2, pr: Rect2) -> bool:
	return ink.position.x < pr.position.x - BOUNDS_EPS \
		or ink.end.x > pr.end.x + BOUNDS_EPS \
		or ink.position.y < pr.position.y - BOUNDS_EPS \
		or ink.end.y > pr.end.y + BOUNDS_EPS


static func _inset_rect(plate: Control, pr: Rect2, pad: float) -> Rect2:
	var bw := UiRobotAuditGeom.plate_border_widths(plate)
	var left := float(bw["left"]) + pad
	var top := float(bw["top"]) + pad
	var right := float(bw["right"]) + pad
	var bottom := float(bw["bottom"]) + pad
	return Rect2(pr.position + Vector2(left, top),
		Vector2(pr.size.x - left - right, pr.size.y - top - bottom))


static func _pad_floor(plate: Control) -> float:
	var centers: Array = []
	for raw in UiRobotAuditGeom.visible_controls(plate):
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if lbl.text.strip_edges().is_empty():
			continue
		if lbl.size.x <= 0.5 or lbl.size.y <= 0.5:
			continue
		if UiRobotAuditGeom.effective_alpha(lbl) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if bool(ink.get("ok", false)):
			centers.append((ink["rect"] as Rect2).get_center().y)
		else:
			centers.append(lbl.get_global_rect().get_center().y)
	if centers.size() <= 1:
		return CROWD_PAD_SINGLE
	centers.sort()
	var anchor := float(centers[0])
	for i in range(1, centers.size()):
		if float(centers[i]) - anchor > BASELINE_TOL:
			return CROWD_PAD_MULTI
	return CROWD_PAD_SINGLE


static func _intermediate_clip(lbl: Label, plate: Control) -> bool:
	var cur := lbl.get_parent()
	while cur != null and cur != plate:
		if cur is Control and (cur as Control).clip_contents:
			return true
		cur = cur.get_parent()
	return false


static func _is_row_plate(plate: Control) -> bool:
	return UiRobotAuditGeom.is_row_plate(plate)


static func _is_row_node(node: Node) -> bool:
	return UiRobotAuditGeom.is_row_node(node)


static func _skip_band_node(node: Control) -> bool:
	if _is_row_node(node):
		return true
	var nm := str(node.name)
	if nm == "Rows" or nm == "Heads":
		return true
	var cur: Node = node
	while cur != null:
		if cur is Control and UiRobotAuditGeom.is_scroll_body(cur):
			return true
		cur = cur.get_parent()
	return false
