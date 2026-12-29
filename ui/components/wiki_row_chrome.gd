class_name WikiRowChrome
extends RefCounted


static func paint(parent: Control, kind: String, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary = {}) -> void:
	var pal := palette if not palette.is_empty() else WikiClubPalette.neutral()
	match kind:
		"section":
			_section(parent, row, pal)
		"note":
			_note(parent, row)
		"kv":
			_kv(parent, row, pal)
		"facts":
			_facts(parent, row)
		"fact":
			_facts(parent, row)
		"bar":
			_bar(parent, row, pal)
		"chip":
			_chip(parent, row, hovered, followed)
		"door":
			_door(parent, row, hovered, pal)


static func _section(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var h: float = WikiBody.SECTION_COMPACT_H if parent.size.y <= WikiBody.SECTION_COMPACT_H \
		else WikiBody.SECTION_H
	var themed := bool(palette.get("themed", false))
	var tick: Color = palette.get("ink", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	var rule: Color = Color(palette.get("bar", UiTokens.C_GOLD), 0.22) if themed \
		else Color(1, 1, 1, 0.07)
	WikiText.block(parent, "Accent", tick,
		Vector2(0.0, h * 0.4), Vector2(3.0, 12.0))
	WikiRowPaint.text(parent, "Label", 11, true, UiTheme.color(&"dim"),
		str(row["text"]), Vector2(12.0, h * 0.74), parent.size.x - 12.0)
	WikiText.block(parent, "Rule", rule,
		Vector2(0.0, h - 2.0), Vector2(parent.size.x, 1.0))


static func _wrapped(parent: Control, node_name: String, px: int, bold: bool, ink: Color,
		text: String, at: Vector2, extent: Vector2) -> Label:
	var label := WikiText.label(parent, node_name, px, bold, ink)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.clip_text = false
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.position = at
	label.size = extent
	label.text = text
	return label


static func _note(parent: Control, row: Dictionary) -> void:
	_wrapped(parent, "Label", 10, false, UiTheme.color(&"dim"), str(row["text"]),
		Vector2(0.0, 3.0), Vector2(parent.size.x, maxf(parent.size.y - 3.0, 1.0)))


static func _kv(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var themed := bool(palette.get("themed", false))
	var card := themed and bool(row.get("card", false))
	if card:
		var bar: Color = palette.get("bar", UiTokens.C_GOLD)
		var border := Color(bar, UiTokens.WIKI_BORDER_TINT)
		WikiText.block(parent, "CardBg", palette.get("surface", UiTokens.C_PANEL),
			Vector2.ZERO, parent.size)
		WikiText.block(parent, "CardLeft", border, Vector2.ZERO, Vector2(1.0, parent.size.y))
		WikiText.block(parent, "CardRight", border,
			Vector2(parent.size.x - 1.0, 0.0), Vector2(1.0, parent.size.y))
		if bool(row.get("card_first", false)):
			WikiText.block(parent, "CardTop", bar, Vector2.ZERO, Vector2(parent.size.x, 2.0))
		if bool(row.get("card_last", false)):
			WikiText.block(parent, "CardBottom", border,
				Vector2(0.0, parent.size.y - 1.0), Vector2(parent.size.x, 1.0))
	if bool(row.get("wrap", false)):
		_kv_wrap(parent, row)
		return
	var items: Array = row["items"]
	var cols := maxi(int(row["cols"]), 1)
	var gutter := float(row.get("gutter", ResponsiveGrid.GUTTER))
	var cw: float = ResponsiveGrid.cell_width(parent.size.x, cols, gutter)
	var big_ink: Color = palette.get("ink", UiTheme.color(&"text")) if card \
		else UiTheme.color(&"text")
	for i in range(items.size()):
		var item: Array = items[i]
		var x: float = ResponsiveGrid.cell_x(i, cols, cw, gutter, 0.0)
		var big: bool = item.size() > 2 and bool(item[2])
		WikiRowPaint.text(parent, "Key%d" % i, 10, true, UiTheme.color(&"dim"),
			str(item[0]), Vector2(x, WikiBodyLayout.KV_LABEL_BASE), cw - 4.0)
		WikiRowPaint.text(parent, "Val%d" % i, 17 if big else 13, true,
			big_ink if big else UiTheme.color(&"text"), str(item[1]),
			Vector2(x, WikiBodyLayout.KV_VALUE_BASE), cw - 4.0)


static func _kv_wrap(parent: Control, row: Dictionary) -> void:
	var items: Array = row["items"]
	var cols := maxi(int(row.get("cols", ResponsiveGrid.MAX_COLS)), 1)
	var gutter := float(row.get("gutter", ResponsiveGrid.GUTTER))
	var stack := bool(row.get("stack", false))
	var cw: float = ResponsiveGrid.cell_width(parent.size.x, cols, gutter)
	for i in range(items.size()):
		var item: Array = items[i]
		var label := str(item[0])
		var value := str(item[1])
		var big: bool = item.size() > 2 and bool(item[2])
		var desc := str(item[3]) if item.size() > 3 else ""
		var x: float = ResponsiveGrid.cell_x(i, cols, cw, gutter, 0.0)
		var room: float = maxf(cw - 4.0, 1.0)
		if stack:
			var title := "%s · %s" % [label, value]
			var title_lines := WikiWrap.lines(UiTheme.bold(), title, 10, room)
			var title_h := float(title_lines) * WikiBodyLayout.KV_LABEL_H
			_wrapped(parent, "Key%d" % i, 10, true, UiTheme.color(&"text"), title,
				Vector2(x, 0.0), Vector2(room, title_h))
			if desc != "":
				var desc_lines := WikiWrap.lines(UiTheme.medium(), desc, 10, room)
				_wrapped(parent, "Desc%d" % i, 10, false, UiTheme.color(&"dim"), desc,
					Vector2(x, title_h),
					Vector2(room, float(desc_lines) * WikiBodyLayout.KV_DESC_LINE))
			continue
		WikiRowPaint.text(parent, "Key%d" % i, 10, true, UiTheme.color(&"dim"), label,
			Vector2(x, WikiBodyLayout.KV_LABEL_BASE), room)
		var value_px := 17 if big else 13
		var value_lines := WikiWrap.lines(UiTheme.bold(), value, value_px, room)
		var value_h := float(value_lines) * WikiBodyLayout.KV_VALUE_LINE
		_wrapped(parent, "Val%d" % i, value_px, true, UiTheme.color(&"text"), value,
			Vector2(x, WikiBodyLayout.KV_LABEL_H), Vector2(room, value_h))
		if desc != "":
			var desc_lines := WikiWrap.lines(UiTheme.medium(), desc, 10, room)
			_wrapped(parent, "Desc%d" % i, 10, false, UiTheme.color(&"dim"), desc,
				Vector2(x, WikiBodyLayout.KV_LABEL_H + value_h),
				Vector2(room, float(desc_lines) * WikiBodyLayout.KV_DESC_LINE))


static func _facts(parent: Control, row: Dictionary) -> void:
	var label := str(row.get("label", ""))
	var value := str(row.get("value", ""))
	if bool(row.get("stack", false)):
		var label_lines := WikiWrap.lines(UiTheme.bold(), label, 10, parent.size.x)
		var label_h := float(label_lines) * WikiBodyLayout.FACT_LABEL_H
		_wrapped(parent, "Label", 10, true, UiTheme.color(&"dim"), label, Vector2.ZERO,
			Vector2(parent.size.x, label_h))
		_wrapped(parent, "Value", 12, true, UiTheme.color(&"text"), value,
			Vector2(0.0, label_h),
			Vector2(parent.size.x, maxf(parent.size.y - label_h, 1.0)))
		return
	var label_w := float(row.get("label_w", 0.0))
	_wrapped(parent, "Label", 10, true, UiTheme.color(&"dim"), label, Vector2.ZERO,
		Vector2(maxf(label_w, 1.0), parent.size.y))
	_wrapped(parent, "Value", 12, true, UiTheme.color(&"text"), value,
		Vector2(label_w + 8.0, 0.0),
		Vector2(maxf(parent.size.x - label_w - 8.0, 1.0), parent.size.y))


static func _bar(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var label := str(row["label"])
	var value := clampf(float(row["value"]), 0.0, 1.0)
	WikiRowPaint.text(parent, "Label", 10, true, UiTheme.color(&"dim"), label,
		Vector2(0.0, 16.0), minf(150.0, parent.size.x))
	var bar_x: float = minf(150.0, parent.size.x * 0.30)
	var fill_color: Color = palette.get("bar", WikiRowPaint.fill()) \
		if bool(palette.get("themed", false)) else WikiRowPaint.fill()
	var meta: Variant = row.get("meta", null)
	if meta is Dictionary and not (meta as Dictionary).is_empty():
		var items := WikiRowPaint.value_items(meta, str(int(round(value * 100.0))), 12)
		var right_w := WikiRowPaint.items_width(items)
		var track_end: float = maxf(parent.size.x - right_w - 10.0, bar_x + 1.0)
		var bar_w: float = maxf(track_end - bar_x, 1.0)
		WikiText.block(parent, "Track", Color(1, 1, 1, 0.07),
			Vector2(bar_x, 8.0), Vector2(bar_w, 6.0))
		WikiText.block(parent, "Fill", fill_color,
			Vector2(bar_x, 8.0), Vector2(bar_w * value, 6.0))
		WikiRowPaint.draw_items(parent, items, parent.size.x, 16.0, "", "")
		return
	var bar_w: float = maxf(parent.size.x - bar_x - 46.0, 1.0)
	WikiText.block(parent, "Track", Color(1, 1, 1, 0.07),
		Vector2(bar_x, 8.0), Vector2(bar_w, 6.0))
	WikiText.block(parent, "Fill", fill_color,
		Vector2(bar_x, 8.0), Vector2(bar_w * value, 6.0))
	WikiRowPaint.text_right(parent, "Value", 12, true, UiTheme.color(&"text"),
		str(int(round(value * 100.0))), bar_x + bar_w + 8.0, 16.0)


static func _chip(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary) -> void:
	var accent := WikiRowPaint.accent(row, WikiRowPaint.chip_accent())
	WikiText.block(parent, "Bg", WikiRowPaint.chip(hovered), Vector2.ZERO, parent.size)
	WikiText.block(parent, "Stripe", accent, Vector2.ZERO, Vector2(4.0, parent.size.y))
	var chip_id := str((row.get("target", {}) as Dictionary).get("id", ""))
	var ink: Color = UiTheme.color(&"gold") if followed.has(chip_id) \
		else UiTheme.color(&"text")
	var tex: Texture2D = row.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(parent, 0,
		Vector2(10.0, (parent.size.y - 12.0) * 0.5), 12.0, tex)
	EntityLabel.settle_flags(parent, 1 if tex != null else 0)
	var shown := WikiChrome.fit(UiTheme.bold(), str(row["text"]), 13,
		parent.size.x - 22.0 - lead)
	WikiRowPaint.text(parent, "Label", 13, true, ink, shown,
		Vector2(14.0 + lead, 19.0), parent.size.x - 22.0 - lead)


static func _door(parent: Control, row: Dictionary, hovered: bool,
		palette: Dictionary) -> void:
	var accent: Color = palette.get("active", WikiChrome.GOLD) \
		if bool(palette.get("themed", false)) else WikiRowPaint.accent(row, WikiChrome.GOLD)
	var on := bool(row.get("on", false))
	if on:
		WikiText.panel(parent, "Fill", Color(accent, 0.16), Vector2.ZERO, parent.size, 0,
			Color(accent, 0.55), 1)
	else:
		WikiText.panel(parent, "Fill", WikiRowPaint.chip(hovered), Vector2.ZERO,
			parent.size, 0, Color(1, 1, 1, 0.07), 1)
	var ink: Color = accent if on or hovered else Color(0.62, 0.71, 0.76)
	var font: Font = UiTheme.bold()
	var text := str(row.get("text", ""))
	var room: float = maxf(parent.size.x - 8.0, 1.0)
	var shown := WikiChrome.fit(font, text, 11, room)
	var w: float = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	w = minf(w, maxf(parent.size.x - 8.0, 1.0))
	var font_h: float = font.get_height(11)
	var label := WikiText.label(parent, "Label", 11, true, ink)
	label.text = shown
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.position = Vector2(clampf((parent.size.x - w) * 0.5, 0.0,
		maxf(parent.size.x - w, 0.0)), maxf((parent.size.y - font_h) * 0.5, 0.0))
	label.size = Vector2(w, font_h)
