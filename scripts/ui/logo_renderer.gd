class_name LogoRenderer
extends RefCounted


static var _geometry_cache := {}


static func clear_cache() -> void:
	_geometry_cache.clear()


static func cache_size() -> int:
	return _geometry_cache.size()


static func render_into(host: Control, spec: Dictionary, box: Vector2) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()
	if box.x <= 0.0 or box.y <= 0.0 or spec.is_empty():
		return
	var layers: Array = spec.get("layers", [])
	var side := minf(box.x, box.y)
	var ox := (box.x - side) * 0.5
	var oy := (box.y - side) * 0.5
	var cache_key := "%s:%s:%d:%d" % [
		str(spec.get("kind", "")),
		str(spec.get("id", "")),
		int(round(box.x)),
		int(round(box.y)),
	]
	var cached: Array = _geometry_cache.get(cache_key, [])
	if cached.is_empty():
		cached = _compile_layers(layers, box, side, ox, oy)
		if str(spec.get("id", "")) != "":
			_geometry_cache[cache_key] = cached
	for item_v in cached:
		var item: Dictionary = item_v
		_spawn_node(host, item)


static func _compile_layers(layers: Array, box: Vector2, side: float, ox: float, oy: float) -> Array:
	var compiled: Array = []
	for layer_v in layers:
		var layer: Dictionary = layer_v
		var t := str(layer.get("t", "poly"))
		if t == "poly":
			_compile_poly(compiled, layer, box, side)
		elif t == "line":
			var pts := LogoGeometry.scale_points(layer.get("pts", []), box)
			if pts.size() >= 2:
				compiled.append({
					"node": "line",
					"pts": pts,
					"color": _color(layer.get("color", "#ffffff"), float(layer.get("alpha", 1.0))),
					"width": maxf(1.0, float(layer.get("width", 0.02)) * side),
					"closed": bool(layer.get("closed", false)),
				})
		elif t == "text":
			var text := str(layer.get("text", ""))
			if text != "":
				var w := float(layer.get("w", 0.7)) * side
				var h := float(layer.get("h", 0.22)) * side
				var cx := ox + float(layer.get("cx", 0.5)) * side
				var cy := oy + float(layer.get("cy", 0.5)) * side
				var outline_col := str(layer.get("outline_color", ""))
				compiled.append({
					"node": "text",
					"text": text,
					"pos": Vector2(cx - w * 0.5, cy - h * 0.5),
					"size": Vector2(w, h),
					"px": maxi(6, int(round(float(layer.get("size", 0.16)) * side))),
					"color": _color(layer.get("color", "#ffffff"), float(layer.get("alpha", 1.0))),
					"bold": bool(layer.get("bold", true)),
					"rot": deg_to_rad(float(layer.get("rot", 0.0))),
					"outline_color": _color(outline_col) if outline_col != "" else Color(0, 0, 0, 0),
					"outline_px": maxi(0, int(round(float(layer.get("outline_w", 0.0)) * side))) if outline_col != "" else 0,
				})
		elif t == "arc_text":
			_compile_arc_text(compiled, layer, side, ox, oy)
	return compiled


static func _char_advance(ch: String) -> float:
	if ch == "I" or ch == "J" or ch == "1" or ch == " ":
		return 0.55
	if ch == "M" or ch == "W":
		return 1.22
	if ch == "L" or ch == "T" or ch == "F" or ch == "E" or ch == "S":
		return 0.90
	return 1.0


static func _compile_arc_text(compiled: Array, layer: Dictionary, side: float, ox: float, oy: float) -> void:
	var text := str(layer.get("text", ""))
	var count := text.length()
	if count == 0:
		return
	var cx := ox + float(layer.get("cx", 0.5)) * side
	var cy := oy + float(layer.get("cy", 0.5)) * side
	var r := float(layer.get("r", 0.36)) * side
	var start_deg := float(layer.get("start_deg", -140.0))
	var end_deg := float(layer.get("end_deg", -40.0))
	var inward := bool(layer.get("inward", false))
	var px := maxi(6, int(round(float(layer.get("size", 0.09)) * side)))
	var color := _color(layer.get("color", "#ffffff"), float(layer.get("alpha", 1.0)))
	var bold := bool(layer.get("bold", true))
	var glyph_box := Vector2(float(px) * 1.35, float(px) * 1.35)
	var advances: Array[float] = []
	var total := 0.0
	for i in range(count):
		var adv := _char_advance(text.substr(i, 1).to_upper())
		advances.append(adv)
		total += adv
	var span := total - 0.5 * advances[0] - 0.5 * advances[count - 1]
	var cur := 0.0
	for i in range(count):
		var frac: float = 0.5
		if count > 1 and span > 0.0001:
			frac = (cur + 0.5 * advances[i] - 0.5 * advances[0]) / span
		cur += advances[i]
		var deg := lerpf(start_deg, end_deg, frac)
		var rad := deg_to_rad(deg)
		var gx := cx + cos(rad) * r
		var gy := cy + sin(rad) * r
		var rot: float = rad + (PI * 0.5 if not inward else -PI * 0.5)
		compiled.append({
			"node": "text",
			"text": text.substr(i, 1),
			"pos": Vector2(gx - glyph_box.x * 0.5, gy - glyph_box.y * 0.5),
			"size": glyph_box,
			"px": px,
			"color": color,
			"bold": bold,
			"rot": rot,
		})


static func _compile_poly(compiled: Array, layer: Dictionary, box: Vector2, side: float) -> void:
	var raw_pts: Array = layer.get("pts", [])
	if raw_pts.size() < 3:
		return
	var pts := LogoGeometry.scale_points(raw_pts, box)
	var fill := _color(layer.get("fill", "#ffffff"), float(layer.get("alpha", 1.0)))
	var clip_raw: Array = layer.get("clip", [])
	if not clip_raw.is_empty():
		var clip_pts := LogoGeometry.scale_points(clip_raw, box)
		for cut in Geometry2D.intersect_polygons(clip_pts, pts):
			if (cut as PackedVector2Array).size() >= 3:
				compiled.append({"node": "poly", "pts": cut, "color": fill})
	else:
		compiled.append({"node": "poly", "pts": pts, "color": fill})
	var stroke := str(layer.get("stroke", ""))
	if stroke != "":
		compiled.append({
			"node": "line",
			"pts": pts,
			"color": _color(stroke, float(layer.get("stroke_alpha", 1.0))),
			"width": maxf(1.0, float(layer.get("stroke_w", 0.015)) * side),
			"closed": true,
		})


static func _spawn_node(host: Control, item: Dictionary) -> void:
	var kind := str(item["node"])
	var idx := host.get_child_count()
	if kind == "poly":
		var poly := Polygon2D.new()
		poly.name = "Poly%d" % idx
		poly.polygon = item["pts"]
		poly.color = item["color"]
		host.add_child(poly)
	elif kind == "line":
		var line := Line2D.new()
		line.name = "Line%d" % idx
		line.points = item["pts"]
		line.closed = bool(item["closed"])
		line.width = float(item["width"])
		line.default_color = item["color"]
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		host.add_child(line)
	elif kind == "text":
		var lbl := Label.new()
		lbl.name = "Text%d" % idx
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = str(item["text"])
		lbl.position = item["pos"]
		lbl.size = item["size"]
		lbl.pivot_offset = (item["size"] as Vector2) * 0.5
		lbl.rotation = float(item["rot"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.clip_text = false
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.add_theme_font_override("font", UiTheme.bold() if bool(item["bold"]) else UiTheme.medium())
		lbl.add_theme_font_size_override("font_size", int(item["px"]))
		lbl.add_theme_color_override("font_color", item["color"])
		var outline_px := int(item.get("outline_px", 0))
		if outline_px > 0:
			lbl.add_theme_color_override("font_outline_color", item["outline_color"])
			lbl.add_theme_constant_override("outline_size", outline_px)
		host.add_child(lbl)


static func _color(val: Variant, alpha: float = 1.0) -> Color:
	var c := val as Color if val is Color else Color.from_string(str(val), Color.WHITE)
	c.a *= clampf(alpha, 0.0, 1.0)
	return c
