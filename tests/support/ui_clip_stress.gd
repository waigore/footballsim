class_name UiClipStress
extends RefCounted

const SCALES: Array[float] = [1.0, 1.25, 1.6, 2.0]
const WIDTHS: Array[float] = [411.0, 913.0, 1280.0, 1600.0]
const MODES: Array[bool] = [false, true]
const EPS := 0.5
const BOX_TOL := 1.5
const SINGLE_FLOOR := 2.0
const MULTI_FLOOR := 4.0


class CaptureChrome extends HudChrome:
	var panels: Array = []
	var texts: Array = []

	func panel(_c: CanvasItem, fill: Color, r: Rect2, radius: int = 10,
			border: Color = BORDER) -> void:
		panels.append({"fill": fill, "rect": r, "radius": radius, "border": border})

	func text(_c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color,
			font: Font, _outline: int = 0,
			_outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
		texts.append({"pos": pos, "text": s, "size": size, "color": color, "font": font})


class HudStub extends RefCounted:
	var engine: MatchEngine = null
	var mode := "goals"
	var fast_mode := true
	var paused := false
	var match_time := 12.0
	var skip_armed := false
	var result_hold := false
	var focus_id := -1
	var hover_id := -1
	var billing: MatchBilling = null
	var in_highlight := false
	var narrative_context: Dictionary = {}
	var names_visible := true
	var token_scale := 1.0
	var replay_banner := 8.0


static func viewport_for(width: float) -> Vector2:
	match int(width):
		411:
			return Vector2(411.0, 913.0)
		913:
			return Vector2(913.0, 411.0)
		1280:
			return Vector2(1280.0, 800.0)
		_:
			return Vector2(1600.0, 900.0)


static func configure(root: Control, vp: Vector2, density: float) -> void:
	ChromeDensity.sync(ChromeDensity.scale_for(vp), null, density)
	root.theme = UiTheme.theme()
	root.position = Vector2.ZERO
	root.size = vp


static func reset_state() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	UiTypography.set_audit(false)
	UiTypography.clear_records()


static func hud_stub_seed(seed: int) -> HudStub:
	var stub := HudStub.new()
	stub.engine = MatchEngine.new(seed)
	stub.billing = MatchBilling.new()
	return stub


static func bold_font() -> Font:
	return load("res://fonts/BarlowCondensed-SemiBold.ttf") as Font


static func medium_font() -> Font:
	return load("res://fonts/BarlowCondensed-Medium.ttf") as Font


static func finding(screen: String, rule: String, locator: String, detail: String) -> Dictionary:
	return UiRobotAudit.make_finding(screen, rule, locator, detail)


static func audit(screen: String, root: Control) -> Array:
	var out: Array = []
	out.append_array(UiRobotAudit.check_label_containment(screen, root))
	out.append_array(UiRobotAudit.check_clipped_labels(screen, root))
	out.append_array(UiRobotAudit.check_global_overlaps(screen, root, []))
	out.append_array(_border_crowded(screen, root))
	out.append_array(_box_overflow(screen, root))
	out.append_array(_font_metrics(screen, root))
	return out


static func audit_rects(screen: String, named: Dictionary, vp: Vector2,
		children: Dictionary = {}) -> Array:
	var out: Array = []
	var view := Rect2(Vector2.ZERO, vp)
	var keys: Array = named.keys()
	for key in keys:
		var r: Rect2 = named[key]
		if r.size.x <= 0.5 or r.size.y <= 0.5:
			out.append(UiRobotAudit.make_finding(screen, "clipped_control", str(key),
				"rect %s collapsed" % str(r)))
			continue
		if not view.grow(EPS).encloses(r):
			out.append(UiRobotAudit.make_finding(screen, "clipped_control", str(key),
				"rect %s leaves viewport %s" % [str(r), str(view)]))
	for i in range(keys.size()):
		var ka := str(keys[i])
		var ra: Rect2 = named[keys[i]]
		if ra.size.x <= 0.5 or ra.size.y <= 0.5:
			continue
		for j in range(i + 1, keys.size()):
			var kb := str(keys[j])
			var rb: Rect2 = named[keys[j]]
			if rb.size.x <= 0.5 or rb.size.y <= 0.5:
				continue
			if str(children.get(ka, "")) == kb or str(children.get(kb, "")) == ka:
				continue
			var inter := ra.intersection(rb)
			if inter.size.x <= BOX_TOL or inter.size.y <= BOX_TOL:
				continue
			out.append(UiRobotAudit.make_finding(screen, "overlapping_plates",
				"%s+%s" % [ka, kb], "rects overlap by %s" % str(inter.size)))
	return out


static func audit_painted(screen: String, calls: Array, bounds: Rect2, vp: Vector2,
		component: String) -> Array:
	var out: Array = []
	var view := Rect2(Vector2.ZERO, vp)
	for raw in calls:
		var call: Dictionary = raw
		var text := str(call.get("text", ""))
		if text.strip_edges().is_empty():
			continue
		var font_v: Variant = call.get("font", null)
		if not (font_v is Font):
			continue
		var font := font_v as Font
		var px := hud_px(call.get("size", 0))
		if px <= 0:
			continue
		var pos: Vector2 = call.get("pos", Vector2.ZERO)
		var ascent := font.get_ascent(px)
		var descent := font.get_descent(px)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var ink := Rect2(pos.x, pos.y - ascent, w, ascent + descent)
		var loc := "%s/%s" % [component, text.left(24)]
		if not bounds.grow(EPS).encloses(ink):
			out.append(UiRobotAudit.make_finding(screen, "label_overflows_parent", loc,
				"ink %s leaves component rect %s" % [str(ink), str(bounds)]))
		if not view.grow(EPS).encloses(ink):
			out.append(UiRobotAudit.make_finding(screen, "clipped_text", loc,
				"ink %s leaves viewport %s" % [str(ink), str(view)]))
	return out


static func hud_px(size: Variant) -> int:
	if size is StringName or size is String:
		return UiTypography.hud_size(StringName(size))
	if size is int or size is float:
		return int(size)
	return 0


static func fits_text(rect: Rect2, text: String, role: StringName) -> bool:
	var font: Font = UiTypography.font(role)
	var box_h: float = ChromeRhythm.box_h(font, role)
	if box_h > rect.size.y + EPS:
		return false
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.size(role)).x
	return w <= rect.size.x + EPS


static func _visible_labels(root: Control) -> Array:
	var out: Array = []
	for raw in UiRobotAuditGeom.visible_controls(root):
		if not (raw is Label):
			continue
		var lbl := raw as Label
		if lbl.text.strip_edges().is_empty():
			continue
		if lbl.size.x <= 0.5 or lbl.size.y <= 0.5:
			continue
		if UiRobotAuditGeom.effective_alpha(lbl) <= UiRobotAuditGeom.ALPHA_FLOOR:
			continue
		out.append(lbl)
	return out


static func _nearest_panel(node: Node, stop: Node) -> Control:
	var cur: Node = node
	while cur != null:
		if cur is Panel or cur is PanelContainer:
			return cur as Control
		if cur == stop:
			return null
		cur = cur.get_parent()
	return null


static func _baseline(lbl: Label, ink: Rect2) -> float:
	var font := lbl.get_theme_font("font")
	var px := lbl.get_theme_font_size("font_size")
	if px <= 0:
		px = 16
	if font == null:
		return ink.position.y
	return ink.position.y + font.get_ascent(px)


static func _is_multiline(panel: Control) -> bool:
	var low := INF
	var high := -INF
	for raw in _visible_labels(panel):
		var lbl := raw as Label
		if _nearest_panel(lbl, panel) != panel:
			continue
		var ink := _full_ink(lbl)
		if ink.size.y <= 0.0:
			continue
		var base := _baseline(lbl, ink)
		low = minf(low, base)
		high = maxf(high, base)
	return high - low > 2.0


static func _full_ink(lbl: Label) -> Rect2:
	var r := lbl.get_global_rect()
	var font := lbl.get_theme_font("font")
	var px := lbl.get_theme_font_size("font_size")
	if px <= 0:
		px = 16
	if font == null:
		return r
	var text := lbl.text
	var wrapped := lbl.autowrap_mode != TextServer.AUTOWRAP_OFF or text.contains("\n")
	var ascent := font.get_ascent(px)
	var descent := font.get_descent(px)
	var w := 0.0
	var h := 0.0
	if wrapped:
		var m := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
			maxf(r.size.x, 1.0), px)
		w = minf(r.size.x, m.x)
		h = minf(r.size.y, m.y)
	else:
		var full_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		w = minf(r.size.x, full_w)
		h = ascent + descent
	var x := r.position.x
	if lbl.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x = r.position.x + (r.size.x - w) * 0.5
	elif lbl.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x = r.end.x - w
	var y := r.position.y
	if lbl.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
		y = r.position.y + (r.size.y - h) * 0.5
	elif lbl.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		y = r.end.y - h
	return Rect2(x, y, maxf(w, 0.0), maxf(h, 0.0))


static func _border_crowded(screen: String, root: Control) -> Array:
	var out: Array = []
	for raw in _visible_labels(root):
		var lbl := raw as Label
		var panel := _nearest_panel(lbl, root)
		if panel == null:
			continue
		var pr := panel.get_global_rect()
		if pr.size.x <= 0.5 or pr.size.y <= 0.5:
			continue
		var bl := 0.0
		var br := 0.0
		var bt := 0.0
		var bb := 0.0
		var sb := panel.get_theme_stylebox(&"panel")
		if sb is StyleBoxFlat:
			var flat := sb as StyleBoxFlat
			bl = flat.border_width_left
			br = flat.border_width_right
			bt = flat.border_width_top
			bb = flat.border_width_bottom
		var pad := MULTI_FLOOR if _is_multiline(panel) else SINGLE_FLOOR
		var inner := Rect2(pr.position.x + bl + pad, pr.position.y + bt + pad,
			pr.size.x - bl - br - 2.0 * pad, pr.size.y - bt - bb - 2.0 * pad)
		var ink := _full_ink(lbl)
		if ink.size.x <= 0.0 or ink.size.y <= 0.0:
			continue
		if inner.position.x - ink.position.x > EPS or ink.end.x - inner.end.x > EPS \
				or inner.position.y - ink.position.y > EPS or ink.end.y - inner.end.y > EPS:
			var loc := "%s/%s" % [str(panel.name), str(lbl.name)]
			out.append(UiRobotAudit.make_finding(screen, "label_border_crowded", loc,
				"label '%s' ink %s crowds inner rect %s" % [lbl.text.left(24), str(ink),
					str(inner)]))
	return out


static func _box_overflow(screen: String, root: Control) -> Array:
	var out: Array = []
	for raw in _visible_labels(root):
		var lbl := raw as Label
		if lbl.clip_text:
			continue
		var panel := _nearest_panel(lbl, root)
		if panel == null or panel.clip_contents:
			continue
		var lr := lbl.get_global_rect()
		var pr := panel.get_global_rect()
		if not pr.grow(BOX_TOL).encloses(lr):
			var loc := "%s/%s" % [str(panel.name), str(lbl.name)]
			out.append(UiRobotAudit.make_finding(screen, "label_box_overflows_parent", loc,
				"label box %s leaves panel %s" % [str(lr), str(pr)]))
	return out


static func _font_metrics(screen: String, root: Control) -> Array:
	var out: Array = []
	var floor_px := ChromeDensity.min_units()
	for raw in _visible_labels(root):
		var lbl := raw as Label
		var font := lbl.get_theme_font("font")
		var px := lbl.get_theme_font_size("font_size")
		if px <= 0:
			px = 16
		var parent := lbl.get_parent()
		var pname := str(parent.name) if parent != null else ""
		var loc := "%s/%s" % [pname, str(lbl.name)]
		if px < floor_px:
			out.append(UiRobotAudit.make_finding(screen, "font_metric_mismatch", loc,
				"label '%s' size %d is below density floor %d" % [lbl.text.left(24), px,
					floor_px]))
		if font == null:
			continue
		var text := lbl.text
		var wrapped := lbl.autowrap_mode != TextServer.AUTOWRAP_OFF or text.contains("\n")
		if wrapped:
			var m := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
				maxf(lbl.size.x, 1.0), px)
			if m.y > lbl.size.y + BOX_TOL:
				out.append(UiRobotAudit.make_finding(screen, "font_metric_mismatch", loc,
					"wrapped text height %.1f exceeds box %.1f" % [m.y, lbl.size.y]))
			continue
		var box_h := font.get_ascent(px) + font.get_descent(px)
		if box_h > lbl.size.y + BOX_TOL:
			out.append(UiRobotAudit.make_finding(screen, "font_metric_mismatch", loc,
				"label '%s' glyph box %.1f exceeds box %.1f" % [text.left(24), box_h,
					lbl.size.y]))
	return out
