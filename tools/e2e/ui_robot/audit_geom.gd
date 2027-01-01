class_name UiRobotAuditGeom
extends RefCounted

const ALPHA_FLOOR := 0.05


static func visible_controls(root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	_collect(root_control, out)
	return out


static func _collect(node: Node, out: Array) -> void:
	if node is Control:
		if not (node as Control).visible:
			return
		out.append(node)
	for ch in node.get_children():
		_collect(ch, out)


static func effective_alpha(node: Node) -> float:
	var alpha := 1.0
	var cur := node
	while cur != null:
		if cur is CanvasItem:
			var ci := cur as CanvasItem
			alpha *= ci.modulate.a * ci.self_modulate.a
		cur = cur.get_parent()
	return alpha


static func clip_rect_for(root_control: Control, node: Control) -> Rect2:
	var rect := node.get_global_rect()
	if root_control != null:
		rect = rect.intersection(root_control.get_global_rect())
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return rect
	var cur := node.get_parent()
	while cur != null:
		if cur is Control and (cur as Control).clip_contents:
			rect = rect.intersection((cur as Control).get_global_rect())
			if rect.size.x <= 0.0 or rect.size.y <= 0.0:
				return rect
		if cur == root_control:
			break
		cur = cur.get_parent()
	return rect


static func is_scroll_body(node: Node) -> bool:
	if node == null:
		return false
	if node is ScrollContainer or node is Tree or node is ItemList:
		return true
	return has_scroll_metrics(node)


static func has_scroll_metrics(node: Node) -> bool:
	for prop in node.get_property_list():
		if str(prop.get("name", "")) == "scroll_metrics":
			return true
	return false


static func label_ink_rect(lbl: Label) -> Dictionary:
	var r := lbl.get_global_rect()
	var txt := lbl.text.strip_edges()
	if txt.is_empty() or r.size.x <= 0.5 or r.size.y <= 0.5:
		return {"ok": false, "rect": Rect2(), "font_h": 0.0, "font_w": 0.0}
	var font := lbl.get_theme_font("font")
	var fsize := lbl.get_theme_font_size("font_size")
	if fsize <= 0:
		fsize = 16
	if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF and font != null:
		var font_w := font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var font_h := font.get_height(fsize)
		var tw := minf(r.size.x, font_w) if (lbl.clip_text \
			or lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) else font_w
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
		return {"ok": true, "rect": Rect2(Vector2(x0, y0), Vector2(tw, font_h)),
			"font_h": font_h, "font_w": font_w}
	if font != null:
		var line_h := maxf(font.get_height(fsize), 1.0)
		var measured := font.get_multiline_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT,
			maxf(r.size.x, 1.0), fsize)
		var font_w := measured.x
		var lines := maxf(1.0, roundf(measured.y / line_h))
		var spacing := maxf(float(lbl.get_theme_constant(&"line_spacing")), 0.0)
		var font_h := maxf(measured.y + maxf(lines - 1.0, 0.0) * spacing, line_h)
		var tw := minf(r.size.x, font_w) if (lbl.clip_text \
			or lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) else font_w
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
		return {"ok": true, "rect": Rect2(Vector2(x0, y0), Vector2(tw, font_h)),
			"font_h": font_h, "font_w": font_w}
	return {"ok": true, "rect": r, "font_h": r.size.y, "font_w": r.size.x}
