class_name UiRobotAuditOverlap
extends RefCounted

const OVERLAP_EPS := 1.5
const SKIP_NAME_PARTS := ["ScrollBar", "ScrollCue", "StripCue", "HeadBg"]


static func check_global_overlaps(screen_id: String, root_control: Control,
		doors: Array = []) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var scrims := _active_scrims(root_control)
	out.append_array(_label_pairs(screen_id, _label_items(root_control), scrims))
	out.append_array(_control_pairs(screen_id, _control_items(root_control, doors), scrims))
	return out


static func _active_scrims(root_control: Control) -> Array:
	var out: Array = []
	var root_rect := root_control.get_global_rect()
	if root_rect.size.x <= 0.5 or root_rect.size.y <= 0.5:
		root_rect = Rect2(root_rect.position, root_control.size)
	var root_area := root_rect.get_area()
	if root_area <= 0.0:
		return out
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is ColorRect):
			continue
		if str(raw.name) != "Scrim":
			continue
		var sc := raw as ColorRect
		var alpha := UiRobotAuditGeom.effective_alpha(sc) * sc.color.a
		if alpha <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		var rr := sc.get_global_rect()
		var inter := rr.intersection(root_rect)
		if inter.get_area() < root_area * 0.8:
			continue
		var layer: Node = sc
		while layer.get_parent() != null and layer.get_parent() != root_control:
			layer = layer.get_parent()
		out.append(layer)
	return out


static func _scrim_separates(a: Variant, b: Variant, scrims: Array) -> bool:
	if scrims.is_empty() or not (a is Node) or not (b is Node):
		return false
	var aa := a as Node
	var bb := b as Node
	for layer in scrims:
		if not (layer is Node):
			continue
		var na := layer as Node
		var ina: bool = na.is_ancestor_of(aa) or na == aa
		var inb: bool = na.is_ancestor_of(bb) or na == bb
		if ina != inb:
			return true
	return false


static func _label_items(root_control: Control) -> Array:
	var out: Array = []
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if lbl.text.strip_edges().is_empty():
			continue
		if _skipped_ancestry(lbl):
			continue
		if lbl.size.x <= 0.5 or lbl.size.y <= 0.5:
			continue
		if UiRobotAuditGeom.effective_alpha(lbl) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		var ink := UiRobotAuditGeom.label_ink_rect(lbl)
		if not bool(ink.get("ok", false)):
			continue
		var rect := _clipped(UiRobotAuditGeom.clip_rect_for(root_control, lbl), ink["rect"] as Rect2)
		if rect.size.x <= OVERLAP_EPS or rect.size.y <= OVERLAP_EPS:
			continue
		out.append({"id": str(lbl.name), "rect": rect, "node": lbl})
	return out


static func _control_items(root_control: Control, doors: Array) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for raw in doors:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		if not bool(d.get("visible", true)):
			continue
		var rect := Rect2()
		var node: Variant = d.get("node", null)
		var node_id := 0
		if node is Control:
			var nc := node as Control
			if not nc.is_visible_in_tree():
				continue
			if UiRobotAuditGeom.effective_alpha(nc) <= UiRobotAuditGeom.ALPHA_FLOOR:
				continue
			node_id = nc.get_instance_id()
			rect = UiRobotAuditGeom.clip_rect_for(root_control, nc)
		else:
			rect = d.get("rect", Rect2())
			var clip: Variant = d.get("clip", null)
			if clip is Rect2:
				rect = rect.intersection(clip as Rect2)
		if rect.size.x <= OVERLAP_EPS or rect.size.y <= OVERLAP_EPS:
			continue
		if node_id != 0:
			if seen.has(node_id):
				continue
			seen[node_id] = true
		out.append({"id": str(d.get("id", "")), "rect": rect,
			"node": node if node is Control else null})
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not (raw is BaseButton):
			continue
		var btn := raw as BaseButton
		var nm := str(btn.name)
		if _skipped_name(nm):
			continue
		if UiRobotAuditGeom.effective_alpha(btn) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		var id := btn.get_instance_id()
		if seen.has(id):
			continue
		var rect := UiRobotAuditGeom.clip_rect_for(root_control, btn)
		if rect.size.x <= OVERLAP_EPS or rect.size.y <= OVERLAP_EPS:
			continue
		seen[id] = true
		out.append({"id": nm, "rect": rect, "node": btn})
	return out


static func _skipped_name(nm: String) -> bool:
	for part in SKIP_NAME_PARTS:
		if nm.contains(str(part)):
			return true
	return false


static func _skipped_ancestry(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if _skipped_name(str(cur.name)):
			return true
		cur = cur.get_parent()
	return false


static func _label_pairs(screen_id: String, items: Array, scrims: Array = []) -> Array:
	var out: Array = []
	for i in range(items.size()):
		var a: Dictionary = items[i]
		var ra: Rect2 = a["rect"]
		var na: Node = a["node"]
		for j in range(i + 1, items.size()):
			var b: Dictionary = items[j]
			var nb: Node = b["node"]
			if na.is_ancestor_of(nb) or nb.is_ancestor_of(na):
				continue
			if _scrim_separates(na, nb, scrims):
				continue
			var rb: Rect2 = b["rect"]
			var inter := ra.intersection(rb)
			if inter.size.x <= OVERLAP_EPS or inter.size.y <= OVERLAP_EPS:
				continue
			if _sticky_header_pair(na, nb) or _painted_pin_duplicate(na, nb) \
					or _pinned_over_scroll(na, nb):
				continue
			out.append(UiRobotAudit.spatial_finding(
				screen_id, "overlapping_labels",
				"%s+%s" % [str(a["id"]), str(b["id"])],
				"labels collide by %s" % str(inter.size),
				ra, rb, "sibling"))
	return out


static func _sticky_header_pair(a: Node, b: Node) -> bool:
	var board := _sync_board(a)
	if board == null or board != _sync_board(b):
		return false
	return _is_sticky_node(a) != _is_sticky_node(b)


static func _sync_board(node: Node) -> Node:
	var cur := node
	while cur != null:
		if cur.has_method("sync_sticky"):
			return cur
		cur = cur.get_parent()
	return null


static func _is_sticky_node(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is Control and str((cur as Control).name) == "Heads":
			return true
		cur = cur.get_parent()
	var parent := node.get_parent()
	if parent == null or not parent.has_method("head_rect"):
		return false
	return str(node.name).begins_with("Head")


static func _painted_pin_duplicate(a: Node, b: Node) -> bool:
	if not (a is Label) or not (b is Label):
		return false
	if (a as Label).text != (b as Label).text:
		return false
	return (_inside_chrome_view(a) and _inside_pinned_strip(b)) \
		or (_inside_chrome_view(b) and _inside_pinned_strip(a))


static func _pinned_over_scroll(a: Node, b: Node) -> bool:
	if _inside_pinned_strip(a) and _inside_scroll_body(b):
		return true
	if _inside_pinned_strip(b) and _inside_scroll_body(a):
		return true
	return false


static func _inside_scroll_body(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is Control and UiRobotAuditGeom.is_scroll_body(cur):
			return true
		cur = cur.get_parent()
	return false


static func _inside_chrome_view(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur is LeagueChromeView:
			return true
		cur = cur.get_parent()
	return false


static func _inside_pinned_strip(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur is PinnedStrip:
			return true
		cur = cur.get_parent()
	return false


static func _control_pairs(screen_id: String, items: Array, scrims: Array = []) -> Array:
	var out: Array = []
	for i in range(items.size()):
		var a: Dictionary = items[i]
		var ra: Rect2 = a["rect"]
		for j in range(i + 1, items.size()):
			var b: Dictionary = items[j]
			if _related(a.get("node", null), b.get("node", null)):
				continue
			if _scrim_separates(a.get("node", null), b.get("node", null), scrims):
				continue
			var rb: Rect2 = b["rect"]
			if ra.encloses(rb) or rb.encloses(ra):
				continue
			var inter := ra.intersection(rb)
			if inter.size.x <= OVERLAP_EPS or inter.size.y <= OVERLAP_EPS:
				continue
			out.append(UiRobotAudit.spatial_finding(
				screen_id, "overlapping_controls",
				"%s+%s" % [str(a["id"]), str(b["id"])],
				"controls intersect by %s" % str(inter.size),
				ra, rb, "sibling"))
	return out


static func _related(a: Variant, b: Variant) -> bool:
	if not (a is Node) or not (b is Node):
		return false
	var na := a as Node
	var nb := b as Node
	return na.is_ancestor_of(nb) or nb.is_ancestor_of(na)


static func _clipped(clip: Rect2, rect: Rect2) -> Rect2:
	if clip.size.x <= 0.0 or clip.size.y <= 0.0:
		return Rect2()
	return rect.intersection(clip)
