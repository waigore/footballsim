class_name UiRobotAuditGeom
extends RefCounted

const ALPHA_FLOOR := 0.05
const FLOAT_EPS := 1.5
const BG_NAMES := ["Bg", "Plate", "Zebra", "Fill", "Backdrop", "Scrim"]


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


static func is_scroll_content(node: Node) -> bool:
	if node == null:
		return false
	var parent := node.get_parent()
	return parent is Control and is_scroll_body(parent)


static func has_scroll_metrics(node: Node) -> bool:
	for prop in node.get_property_list():
		if str(prop.get("name", "")) == "scroll_metrics":
			return true
	return false


static func line_height(font: Font, fsize: int) -> float:
	if font == null:
		return 0.0
	return maxf(font.get_height(fsize), font.get_ascent(fsize) + font.get_descent(fsize))


static func label_auditable(root_control: Control, lbl: Label) -> bool:
	if lbl == null:
		return false
	if lbl.text.strip_edges().is_empty():
		return false
	if lbl.size.x <= 0.5 or lbl.size.y <= 0.5:
		return false
	if effective_alpha(lbl) <= ALPHA_FLOOR:
		return false
	var rect := lbl.get_global_rect()
	if root_control != null:
		var rr := root_control.get_global_rect()
		if rr.size.x > 0.5 and rr.size.y > 0.5:
			rect = rect.intersection(rr)
	var cur := lbl.get_parent()
	while cur != null:
		if cur is Control and (cur as Control).clip_contents:
			rect = rect.intersection((cur as Control).get_global_rect())
		if cur == root_control:
			break
		cur = cur.get_parent()
	return rect.size.x > 0.5 and rect.size.y > 0.5


static func is_row_node(node: Node) -> bool:
	return node is WikiRow or node is TableRow or node is SheetRow


static func is_row_plate(plate: Control) -> bool:
	if plate == null:
		return false
	if is_row_node(plate) or plate is ColorRect:
		return true
	for child in plate.get_children():
		if not (child is Control):
			continue
		if not (child is ColorRect or child is Panel or child is PanelContainer):
			continue
		if BG_NAMES.has(str(child.name)):
			return true
	var pr := plate.get_global_rect()
	if pr.size.x <= 0.5 or pr.size.y <= 0.5:
		return false
	for child in plate.get_children():
		if not (child is Control):
			continue
		if not (child is ColorRect or child is Panel or child is PanelContainer):
			continue
		var cr := (child as Control).get_global_rect()
		if cr.size.x >= pr.size.x * 0.8 and cr.size.y >= pr.size.y * 0.8:
			return true
	return false


static func nearest_plate(lbl: Control) -> Control:
	if lbl == null:
		return null
	var cur := lbl.get_parent()
	while cur != null:
		if cur is Control:
			var c := cur as Control
			if is_scroll_body(c):
				return null
			if is_scroll_content(c):
				cur = cur.get_parent()
				continue
			if c.visible and (c is Panel or c is PanelContainer or is_row_plate(c)):
				return c
		cur = cur.get_parent()
	return null


static func floats_above(ink: Rect2, plate_rect: Rect2, plate: Control) -> bool:
	if not (plate is Panel or plate is PanelContainer):
		return false
	return ink.end.y <= plate_rect.position.y + FLOAT_EPS \
		and ink.position.x >= plate_rect.position.x - FLOAT_EPS \
		and ink.end.x <= plate_rect.end.x + FLOAT_EPS


static func plate_border_widths(plate: Control) -> Dictionary:
	var out := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if plate == null:
		return out
	var style: StyleBox = null
	if plate is Panel or plate is PanelContainer:
		style = plate.get_theme_stylebox(&"panel")
	else:
		var pr := plate.get_global_rect()
		if pr.size.x <= 0.5 or pr.size.y <= 0.5:
			return out
		for child in plate.get_children():
			if not (child is Control):
				continue
			var cc := child as Control
			if not (cc is Panel or cc is PanelContainer):
				continue
			if not cc.visible:
				continue
			var cr := cc.get_global_rect()
			if cr.size.x >= pr.size.x * 0.8 and cr.size.y >= pr.size.y * 0.8:
				style = cc.get_theme_stylebox(&"panel")
				break
	if style is StyleBoxFlat:
		var flat := style as StyleBoxFlat
		out["left"] = float(flat.border_width_left)
		out["top"] = float(flat.border_width_top)
		out["right"] = float(flat.border_width_right)
		out["bottom"] = float(flat.border_width_bottom)
	return out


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
		var font_h := line_height(font, fsize)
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
		var line_h := line_height(font, fsize)
		var measured := font.get_multiline_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT,
			maxf(r.size.x, 1.0), fsize)
		var font_w := measured.x
		var vis_lines := lbl.get_visible_line_count()
		var block_h := 0.0
		if vis_lines > 0:
			block_h = float(vis_lines) * line_h
		else:
			block_h = lbl.get_minimum_size().y
		block_h = maxf(block_h, line_h)
		if lbl.clip_text:
			block_h = minf(block_h, r.size.y)
		var font_h := block_h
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


static func root_span(root_control: Control) -> Rect2:
	var root_rect := root_control.get_global_rect()
	if root_rect.size.x <= 0.5 or root_rect.size.y <= 0.5:
		root_rect = Rect2(root_rect.position, root_control.size)
	var scale: Variant = root_control.get("ui_scale")
	if (scale is float or scale is int) and float(scale) > 0.0:
		return Rect2(root_rect.position, root_rect.size / float(scale))
	return root_rect


static func active_scrim_layers(root_control: Control) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	var span := root_span(root_control)
	var span_area := span.get_area()
	if span_area <= 0.0:
		return out
	for raw in visible_controls(root_control):
		if not (raw is ColorRect):
			continue
		if str(raw.name) != "Scrim":
			continue
		var sc := raw as ColorRect
		var alpha := effective_alpha(sc) * sc.color.a
		if alpha <= ALPHA_FLOOR:
			continue
		var inter := sc.get_global_rect().intersection(span)
		if inter.get_area() < span_area * 0.8:
			continue
		var layer: Node = sc
		while layer.get_parent() != null and layer.get_parent() != root_control:
			layer = layer.get_parent()
		if layer != root_control and not out.has(layer):
			out.append(layer)
	return out


static func in_layer(node: Node, layers: Array) -> bool:
	for raw in layers:
		if not (raw is Node):
			continue
		var layer := raw as Node
		if layer == node or layer.is_ancestor_of(node):
			return true
	return false


static func scrim_separates(a: Variant, b: Variant, layers: Array) -> bool:
	if layers.is_empty() or not (a is Node) or not (b is Node):
		return false
	var na := a as Node
	var nb := b as Node
	for raw in layers:
		if not (raw is Node):
			continue
		var layer := raw as Node
		var ina: bool = layer.is_ancestor_of(na) or layer == na
		var inb: bool = layer.is_ancestor_of(nb) or layer == nb
		if ina != inb:
			return true
	return false
