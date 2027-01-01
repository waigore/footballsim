class_name UiRobotAuditAlignment
extends RefCounted

const ALIGN_EPS := 1.5
const READOUT_NAMES := ["Tag", "Cue", "Glyph", "Value", "Val", "Cmp", "Delta"]
const SKIP_COLUMN_NAMES := ["Club", "Mark"]


static func check_track_alignment(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	for group in _bar_groups(root_control):
		out.append_array(_track_group_findings(screen_id, group["group"], group["rows"]))
	return out


static func check_column_alignment(screen_id: String, root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	for group in _bar_groups(root_control):
		out.append_array(_pole_group_findings(screen_id, group["group"], group["rows"]))
	out.append_array(_row_column_findings(screen_id, root_control, "table"))
	out.append_array(_row_column_findings(screen_id, root_control, "sheet"))
	return out


static func _bar_groups(root_control: Control) -> Array:
	var by_band: Dictionary = {}
	var order: Array = []
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is Control):
			continue
		var ctrl := raw as Control
		var nm := str(ctrl.name)
		if nm != "Track" and nm != "High" and nm != "Low":
			continue
		var row := ctrl.get_parent()
		if row == null or not (row is Control):
			continue
		if UiRobotAuditGeom.effective_alpha(row) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		var band := row.get_parent()
		if band == null:
			continue
		var key := band.get_instance_id()
		if not by_band.has(key):
			by_band[key] = {"group": band, "rows": []}
			order.append(key)
		var rows: Array = (by_band[key] as Dictionary)["rows"]
		if not rows.has(row):
			rows.append(row)
	var out: Array = []
	for key in order:
		var entry: Dictionary = by_band[key]
		if (entry["rows"] as Array).size() >= 2:
			out.append(entry)
	return out


static func _track_group_findings(screen_id: String, group: Node, rows: Array) -> Array:
	var out: Array = []
	var pairs: Array = []
	for raw in rows:
		var row := raw as Control
		var track := _child_track(row)
		if track == null:
			continue
		var rect := track.get_global_rect()
		if rect.size.x <= 0.5 or rect.size.y <= 0.5:
			continue
		pairs.append({"row": row, "start": rect.position.x, "end": rect.end.x, "rect": rect})
	if pairs.size() < 2:
		return out
	var starts: Array = []
	var ends: Array = []
	for p in pairs:
		starts.append(float(p["start"]))
		ends.append(float(p["end"]))
	var ref_start := _consensus(starts)
	var ref_end := _consensus(ends)
	for p in pairs:
		var start := float(p["start"])
		var end := float(p["end"])
		if absf(start - ref_start) <= ALIGN_EPS and absf(end - ref_end) <= ALIGN_EPS:
			continue
		var row := p["row"] as Control
		var track_rect: Rect2 = p["rect"]
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "track_misaligned",
			"%s/%s" % [str(group.name), str(row.name)],
			"track %.0f..%.0f vs group %.0f..%.0f" % [start, end, ref_start, ref_end],
			track_rect, Rect2(), "none"))
	return out


static func _pole_group_findings(screen_id: String, group: Node, rows: Array) -> Array:
	var out: Array = []
	var high_entries: Array = []
	var low_entries: Array = []
	var lane_entries: Array = []
	for raw in rows:
		var row := raw as Control
		var high := _child_label(row, "High")
		if high != null:
			high_entries.append({"row": row, "value": high.get_global_rect().end.x})
		var low := _child_label(row, "Low")
		if low != null:
			low_entries.append({"row": row, "value": low.get_global_rect().position.x})
		var lane := -1.0
		for child in row.get_children():
			if not (child is Label) or not READOUT_NAMES.has(str(child.name)):
				continue
			var label_ctrl := child as Control
			if not label_ctrl.is_visible_in_tree():
				continue
			lane = maxf(lane, label_ctrl.get_global_rect().end.x)
		if lane > 0.0:
			lane_entries.append({"row": row, "value": lane})
	out.append_array(_flag_metric(screen_id, group, high_entries, "High right edge"))
	out.append_array(_flag_metric(screen_id, group, low_entries, "Low left edge"))
	out.append_array(_flag_metric(screen_id, group, lane_entries, "readout right edge"))
	return out


static func _flag_metric(screen_id: String, group: Node, entries: Array, what: String) -> Array:
	var out: Array = []
	if entries.size() < 2:
		return out
	var values: Array = []
	for e in entries:
		values.append(float(e["value"]))
	var ref := _consensus(values)
	for e in entries:
		var value := float(e["value"])
		if absf(value - ref) <= ALIGN_EPS:
			continue
		var row := e["row"] as Control
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "column_misaligned",
			"%s/%s" % [str(group.name), str(row.name)],
			"%s %.0f vs group %.0f" % [what, value, ref],
			row.get_global_rect(), Rect2(), "none"))
	return out


static func _row_column_findings(screen_id: String, root_control: Control,
		kind: String) -> Array:
	var by_band: Dictionary = {}
	var order: Array = []
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not _is_row_kind(raw, kind):
			continue
		var row := raw as Control
		if UiRobotAuditGeom.effective_alpha(row) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		var band := row.get_parent()
		if band == null:
			continue
		var key := "%d|%s" % [band.get_instance_id(), _row_profile(row)]
		if not by_band.has(key):
			by_band[key] = {"group": band, "lanes": []}
			order.append(key)
		var entry: Dictionary = by_band[key]
		var lane := _lane_entry(entry["lanes"] as Array, row)
		(lane["rows"] as Array).append(row)
	var out: Array = []
	for key in order:
		var entry: Dictionary = by_band[key]
		for raw_lane in entry["lanes"]:
			var rows: Array = (raw_lane as Dictionary)["rows"]
			if rows.size() < 2:
				continue
			out.append_array(_column_findings(screen_id, entry["group"], rows))
	return out


static func _row_profile(row: Control) -> String:
	var icon := row.get_node_or_null("Icon") as Control
	var mark := row.get_node_or_null("Mark") as Control
	var body := row.get("body")
	var lead := row.get("lead_inset")
	var trailing := row.get("trailing_inset")
	return "%s|%s|%s|%s|%s" % [
		str(body),
		str(icon != null and icon.visible and icon.is_visible_in_tree()),
		str(mark != null and mark.visible and mark.is_visible_in_tree()),
		str(lead),
		str(trailing),
	]


static func _lane_entry(lanes: Array, row: Control) -> Dictionary:
	var rect := row.get_global_rect()
	for raw in lanes:
		var lane := raw as Dictionary
		var anchor: Rect2 = lane["rect"]
		if absf(rect.size.x - anchor.size.x) > ALIGN_EPS:
			continue
		var span := minf(rect.end.x, anchor.end.x) - maxf(rect.position.x, anchor.position.x)
		var room := maxf(rect.size.x, anchor.size.x)
		if room > 0.5 and span >= room * 0.5:
			return lane
	var out := {"rect": rect, "rows": []}
	lanes.append(out)
	return out


static func _is_row_kind(node: Node, kind: String) -> bool:
	if kind == "table":
		return node is TableRow
	if kind == "sheet":
		return node is SheetRow
	return false


static func _column_findings(screen_id: String, group: Node, rows: Array) -> Array:
	var out: Array = []
	var by_name: Dictionary = {}
	var names: Array = []
	for raw in rows:
		var row := raw as Control
		for child in row.get_children():
			if not (child is Label):
				continue
			var lbl := child as Label
			if not lbl.is_visible_in_tree() or lbl.text.strip_edges().is_empty():
				continue
			var nm := str(lbl.name)
			if SKIP_COLUMN_NAMES.has(nm):
				continue
			if not by_name.has(nm):
				by_name[nm] = []
				names.append(nm)
			(by_name[nm] as Array).append(lbl)
	for nm in names:
		var labels: Array = by_name[nm]
		if labels.size() < 2:
			continue
		out.append_array(_flag_column(screen_id, group, labels, str(nm)))
	return out


static func _flag_column(screen_id: String, group: Node, labels: Array, nm: String) -> Array:
	var out: Array = []
	var lefts: Array = []
	var rights: Array = []
	for raw in labels:
		var rect := (raw as Label).get_global_rect()
		lefts.append(rect.position.x)
		rights.append(rect.end.x)
	var left_spread := _spread(lefts)
	var right_spread := _spread(rights)
	var use_left := left_spread <= right_spread
	var ref := _consensus(lefts) if use_left else _consensus(rights)
	var values: Array = lefts if use_left else rights
	var what := "left" if use_left else "right"
	for i in range(labels.size()):
		var value := float(values[i])
		if absf(value - ref) <= ALIGN_EPS:
			continue
		var lbl := labels[i] as Label
		out.append(UiRobotAudit.spatial_finding(
			screen_id, "column_misaligned",
			"%s/%s/%s" % [str(group.name), str(lbl.name), nm],
			"column %s edge %.0f vs group %.0f" % [what, value, ref],
			lbl.get_global_rect(), Rect2(), "none"))
	return out


static func _spread(values: Array) -> float:
	var lo := INF
	var hi := -INF
	for v in values:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	if lo == INF:
		return 0.0
	return hi - lo


static func _consensus(values: Array) -> float:
	var best_idx := 0
	var best_count := 0
	for i in range(values.size()):
		var count := 0
		var vi := float(values[i])
		for j in range(values.size()):
			if absf(float(values[j]) - vi) <= ALIGN_EPS:
				count += 1
		if count > best_count:
			best_count = count
			best_idx = i
	return float(values[best_idx])


static func _child_track(row: Control) -> Control:
	for child in row.get_children():
		if not (child is ColorRect) or str(child.name) != "Track":
			continue
		var ctrl := child as Control
		if ctrl.is_visible_in_tree() and ctrl.size.x > 0.5 and ctrl.size.y > 0.5:
			return ctrl
	return null


static func _child_label(row: Control, nm: String) -> Label:
	for child in row.get_children():
		if not (child is Label) or str(child.name) != nm:
			continue
		var lbl := child as Label
		if not lbl.is_visible_in_tree():
			continue
		if lbl.get_global_rect().size.x <= 0.5:
			continue
		return lbl
	return null
