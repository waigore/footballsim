class_name TableBoard
extends Control

const CHIP_SIZE := &"label"
const CAPTION_SIZE := &"caption"
const HEAD_SIZE := &"label"
const TAP_HEAD_SIZE := &"label"
const RULE_H := 1.0
const CHIP_RADIUS := 5

var _rows: Array = []
var _heads: Array = []
var _captions: Array = []
var _chips: Array = []
var _dividers: Array = []
var _scroll: Control = null
var _fixed: Control = null
var _band: ColorRect = null


func _init() -> void:
	name = "TableBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scroll = _layer("Scrolling")
	_fixed = _layer("Heads")
	_band = ColorRect.new()
	_band.name = "Band"
	_band.color = UiChrome.C_BG
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.visible = false
	_fixed.add_child(_band)


func _layer(node_name: String) -> Control:
	var node := Control.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(node)
	return node


func sync_sticky(scroll: float, hscroll: float) -> void:
	_fixed.position = Vector2(-hscroll, scroll)


func sticky_rects() -> Array:
	var out: Array = []
	for head in _heads:
		var node := head as Control
		if node.visible:
			out.append(Rect2(node.position + _fixed.position, node.size))
	return out


func settle(items: Array, reading: String) -> void:
	var used := {"row": 0, "head": 0, "caption": 0, "chip": 0, "divider": 0}
	var compact: bool = reading == LeagueTableLayout.COMPACT
	var full: bool = reading == LeagueTableLayout.FULL
	var band := Rect2()
	for item in items:
		var kind := str(item.get("kind", ""))
		var rect: Rect2 = item["rect"]
		match kind:
			"table_row":
				var row: TableRow = _row(used["row"])
				used["row"] += 1
				row.position = rect.position
				row.size = rect.size
				row.visible = true
				row.show_row(item, reading)
			"head":
				var head: Control = _head(used["head"])
				used["head"] += 1
				head.position = rect.position
				head.size = rect.size
				_show_head(head, item, compact, full)
				band = band.merge(rect) if band.size != Vector2.ZERO else rect
			"caption":
				var caption: Label = _caption(used["caption"])
				used["caption"] += 1
				_show_caption(caption, rect, item, full)
				band = band.merge(rect) if band.size != Vector2.ZERO else rect
			"chip":
				var chip: Panel = _chip(used["chip"])
				used["chip"] += 1
				_show_chip(chip, rect, item)
				band = band.merge(rect) if band.size != Vector2.ZERO else rect
			"divider":
				var line: Control = _divider(used["divider"])
				used["divider"] += 1
				_show_divider(line, rect, item, full)
	BoardPool.hide_tail(_rows, used["row"])
	BoardPool.hide_tail(_heads, used["head"])
	BoardPool.hide_tail(_captions, used["caption"])
	BoardPool.hide_tail(_chips, used["chip"])
	BoardPool.hide_tail(_dividers, used["divider"])
	_band.visible = band.size != Vector2.ZERO
	if _band.visible:
		_band.position = Vector2(20.0, band.position.y - 2.0)
		_band.size = Vector2(maxf(band.end.x - 20.0 + 24.0, 0.0), band.size.y + 4.0)


func name_zones() -> Array:
	var out: Array = []
	for row in _rows:
		var node := row as TableRow
		if not node.visible:
			continue
		var zone := node.name_zone()
		if not zone.is_empty():
			out.append(zone)
	return out


func _show_head(head: Control, item: Dictionary, _compact: bool, full: bool) -> void:
	head.visible = true
	var label := head.get_node("Text") as Label
	var arrow := head.get_node("Arrow") as Label
	var sorted := bool(item.get("sorted", false))
	var sortable := bool(item.get("sortable", false))
	var touch := bool(item.get("touch", false))
	var size_px: Variant = TAP_HEAD_SIZE if touch else HEAD_SIZE
	var px: int = UiTypography.apply(label, StringName(size_px))
	label.add_theme_font_override("font", UiTheme.bold())
	var font := UiTheme.bold()
	var ink := &"gold" if sorted else (&"soft" if full else &"dim")
	label.add_theme_color_override("font_color", UiTheme.color(ink))
	var base: float = head.size.y * 0.5 + float(px) * 0.36 if touch \
		else WikiText.ascent(label, px)
	var text := str(item.get("label", ""))
	var glyph := str(item.get("arrow_glyph", ""))
	var below := bool(item.get("arrow_below", false))
	var right := bool(item.get("align_right", false))
	arrow.visible = glyph != "" and below
	if arrow.visible:
		base = WikiText.ascent(label, px)
		UiTypography.apply(arrow, StringName(size_px))
		arrow.add_theme_font_override("font", font)
		arrow.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		if right:
			WikiText.right(arrow, glyph, head.size.x, base + float(px) + 2.0)
		else:
			WikiText.fill(arrow, glyph, Vector2(0.0, base + float(px) + 2.0), head.size.x)
	var composed := text if glyph == "" or below else "%s %s" % [text, glyph]
	if right:
		WikiText.right(label, composed, head.size.x, base)
	else:
		WikiText.fill(label, composed, Vector2(0.0, base), head.size.x)
	label.position = Vector2(label.position.x, maxf(label.position.y, 0.0))
	label.size = Vector2(label.size.x, maxf(head.size.y - label.position.y, 1.0))
	var rule := head.get_node("Rule") as ColorRect
	rule.visible = sortable
	if sortable:
		var text_w: float = ChromeRhythm.width(font, composed, size_px)
		var rule_w: float = minf(maxf(text_w, 6.0), head.size.x)
		var rule_x: float = clampf(head.size.x - text_w, 0.0, maxf(head.size.x - rule_w, 0.0)) \
			if right else 0.0
		rule.position = Vector2(rule_x, minf(base + 3.0, head.size.y - RULE_H))
		rule.size = Vector2(rule_w, RULE_H)
		rule.color = UiTheme.color(&"gold") if sorted else Color(UiTheme.color(&"text"), 0.18)


func _show_caption(caption: Label, rect: Rect2, item: Dictionary, full: bool) -> void:
	caption.visible = true
	UiTypography.apply(caption, CAPTION_SIZE)
	caption.add_theme_font_override("font", UiTheme.bold())
	caption.add_theme_color_override("font_color", UiTheme.color(&"soft" if full else &"dim"))
	caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	caption.text = str(item.get("label", ""))
	if item.has("right"):
		caption.position = rect.position
		caption.size = Vector2(maxf(float(item["right"]) - rect.position.x, 0.0), rect.size.y)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		caption.position = rect.position + Vector2(2.0, 0.0)
		caption.size = Vector2(maxf(rect.size.x - 2.0, 0.0), rect.size.y)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _show_chip(chip: Panel, rect: Rect2, item: Dictionary) -> void:
	chip.visible = true
	chip.position = rect.position
	chip.size = rect.size
	var on := bool(item.get("selected", false))
	chip.add_theme_stylebox_override("panel", BoardPool.plate(
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel"), CHIP_RADIUS,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border")))
	var label := chip.get_node("Text") as Label
	var bold := UiTheme.bold()
	label.text = ChromeRhythm.chip(str(item.get("label", "")), bold, CHIP_SIZE, rect)
	label.position = Vector2.ZERO
	label.size = rect.size
	UiTypography.apply(label, CHIP_SIZE)
	WikiText.fill_color(label, UiTheme.color(&"ink") if on else UiTheme.color(&"soft"))


func _row(index: int) -> TableRow:
	return WikiNodePool.borrow(_rows, _scroll, "Row", index,
		func() -> Control: return TableRow.new()) as TableRow


func _head(index: int) -> Control:
	return WikiNodePool.borrow(_heads, _fixed, "Head", index, func() -> Control:
		var head := Control.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.name = "Text"
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UiTheme.bold())
		label.add_theme_constant_override("line_spacing", 0)
		head.add_child(label)
		var arrow := Label.new()
		arrow.name = "Arrow"
		arrow.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		arrow.clip_text = true
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.add_theme_font_override("font", UiTheme.bold())
		arrow.add_theme_constant_override("line_spacing", 0)
		arrow.visible = false
		head.add_child(arrow)
		var rule := ColorRect.new()
		rule.name = "Rule"
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rule.color = UiTheme.color(&"gold")
		rule.visible = false
		head.add_child(rule)
		return head) as Control


func _caption(index: int) -> Label:
	return WikiNodePool.borrow(_captions, _fixed, "Caption", index, func() -> Control:
		var label := Label.new()
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UiTheme.bold())
		label.add_theme_constant_override("line_spacing", 0)
		label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		return label) as Label


func _chip(index: int) -> Panel:
	return WikiNodePool.borrow(_chips, _fixed, "Chip", index, func() -> Control:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.name = "Text"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UiTheme.bold())
		panel.add_child(label)
		return panel) as Panel


func _divider(index: int) -> Control:
	return WikiNodePool.borrow(_dividers, _scroll, "Divider", index, func() -> Control:
		var node := Control.new()
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.name = "Text"
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UiTheme.bold())
		node.add_child(label)
		var rule := ColorRect.new()
		rule.name = "Rule"
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(rule)
		return node) as Control


func _show_divider(node: Control, rect: Rect2, item: Dictionary, full: bool) -> void:
	node.visible = true
	node.position = rect.position
	node.size = rect.size
	var locked := bool(item.get("locked", false))
	var label := node.get_node("Text") as Label
	label.visible = str(item.get("label", "")) != ""
	label.position = Vector2(2.0, 0.0)
	label.size = Vector2(maxf(rect.size.x - 2.0, 0.0),
		maxf(rect.size.y - 1.0, 0.0))
	label.text = str(item.get("label", ""))
	UiTypography.apply(label, CAPTION_SIZE)
	label.add_theme_font_override("font", UiTheme.bold())
	var ink := &"gold" if locked else (&"soft" if full else &"dim")
	label.add_theme_color_override("font_color", UiTheme.color(ink))
	var rule := node.get_node("Rule") as ColorRect
	rule.position = Vector2(0.0, maxf(rect.size.y - 1.0, 0.0))
	rule.size = Vector2(rect.size.x, RULE_H)
	rule.color = UiTheme.color(&"gold") if locked else UiTheme.color(&"border")
