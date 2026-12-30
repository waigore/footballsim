class_name WikiBarChrome
extends RefCounted


static func paint(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	if row.has("tag"):
		if bool(row.get("stack", false)):
			_stack(parent, row, palette)
		else:
			_wide(parent, row, palette)
		return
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


static func _wide(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var width: float = parent.size.x
	var label_w: float = minf(WikiBarLayout.LABEL_MAX, width * WikiBarLayout.LABEL_SHARE)
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")), 10, label_w)
	WikiRowPaint.text(parent, "Label", 10, true, UiTheme.color(&"dim"), label,
		Vector2(0.0, 16.0), label_w)
	var readout_left := _right(parent, row, palette, width, 16.0, 12)
	var track_x: float = label_w + 12.0
	var track_end: float = maxf(readout_left - 10.0, track_x + 1.0)
	_track(parent, row, palette, track_x, 8.0, track_end - track_x)
	var half: float = maxf((track_end - track_x) * 0.5 - 6.0, 1.0)
	var low := WikiChrome.fit(UiTheme.medium(), str(row.get("low", "")), 10, half)
	WikiRowPaint.text(parent, "Low", 10, false, UiTheme.color(&"dim"), low,
		Vector2(track_x, 26.0), half)
	var high := WikiChrome.fit(UiTheme.medium(), str(row.get("high", "")), 10, half)
	WikiRowPaint.text_right(parent, "High", 10, false, UiTheme.color(&"dim"), high,
		track_end, 26.0)


static func _stack(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var width: float = parent.size.x
	var readout_left := _right(parent, row, palette, width, 16.0, 11)
	var label_room: float = maxf(readout_left - 8.0, 20.0)
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")), 10, label_room)
	WikiRowPaint.text(parent, "Label", 10, true, UiTheme.color(&"dim"), label,
		Vector2(0.0, 16.0), label_room)
	_track(parent, row, palette, 0.0, 22.0, width)
	var half: float = maxf(width * 0.5 - 6.0, 1.0)
	var low := WikiChrome.fit(UiTheme.medium(), str(row.get("low", "")), 10, half)
	WikiRowPaint.text(parent, "Low", 10, false, UiTheme.color(&"dim"), low,
		Vector2(0.0, 40.0), half)
	var high := WikiChrome.fit(UiTheme.medium(), str(row.get("high", "")), 10, half)
	WikiRowPaint.text_right(parent, "High", 10, false, UiTheme.color(&"dim"), high,
		width, 40.0)


static func _right(parent: Control, row: Dictionary, palette: Dictionary,
		x_right: float, baseline: float, tag_px: int) -> float:
	var open := bool(row.get("open", false))
	var themed := bool(palette.get("themed", false))
	var open_ink: Color = palette.get("active", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	var meta: Variant = row.get("meta", null)
	var cue := ""
	var cue_open := false
	if meta is Dictionary:
		cue = str((meta as Dictionary).get("cue", ""))
		cue_open = bool((meta as Dictionary).get("cue_open", false))
	var tag_text := "%s · %d" % [str(row.get("tag", "")),
		roundi(float(row.get("value", 0.0)) * 100.0)]
	var items: Array = [{"name": "Tag", "text": tag_text, "px": tag_px, "bold": true,
		"ink": UiTheme.color(&"text")}]
	if cue != "":
		items.append({"name": "Cue", "text": "· " + cue, "px": 10, "bold": true,
			"ink": UiTheme.color(&"gold") if cue_open else UiTheme.color(&"dim")})
	items.append({"name": "Glyph", "text": "▴" if open else "▾", "px": 11, "bold": true,
		"ink": open_ink if open else UiTheme.color(&"dim")})
	var right := x_right
	for i in range(items.size() - 1, -1, -1):
		var item: Dictionary = items[i]
		var bold: bool = bool(item["bold"])
		var font: Font = UiTheme.bold() if bold else UiTheme.medium()
		var px: int = int(item["px"])
		var w: float = WikiText.width(font, str(item["text"]), px)
		WikiRowPaint.text_right(parent, str(item["name"]), px, bold, item["ink"],
			str(item["text"]), right, baseline)
		right -= w + 6.0
	return right


static func _track(parent: Control, row: Dictionary, palette: Dictionary,
		x: float, y: float, w: float) -> void:
	var value := clampf(float(row.get("value", 0.0)), 0.0, 1.0)
	var fill_color: Color = palette.get("bar", WikiRowPaint.fill()) \
		if bool(palette.get("themed", false)) else WikiRowPaint.fill()
	WikiText.block(parent, "Track", Color(1, 1, 1, 0.07), Vector2(x, y),
		Vector2(w, WikiBarLayout.TRACK_H))
	WikiText.block(parent, "Fill", fill_color, Vector2(x, y),
		Vector2(w * value, WikiBarLayout.TRACK_H))


static func drawer(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var themed := bool(palette.get("themed", false))
	var accent: Color = palette.get("active", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	WikiText.block(parent, "Plate", UiTheme.color(&"panel_light"), Vector2.ZERO,
		parent.size)
	WikiText.block(parent, "Accent", accent, Vector2.ZERO,
		Vector2(WikiBarLayout.DRAWER_ACCENT, parent.size.y))
	var left: float = WikiBarLayout.DRAWER_PAD_X + WikiBarLayout.DRAWER_ACCENT + 2.0
	var close: Rect2 = row["close"]
	var header_h: float = float(row.get("header_h", 0.0))
	var detail_h: float = float(row.get("detail_h", 0.0))
	var header_room: float = maxf(close.position.x - left - 8.0, 40.0)
	var header_text := str(row.get("header", ""))
	var header_lines := WikiWrap.lines(UiTheme.bold(), header_text,
		WikiBarLayout.HEADER_PX, header_room)
	WikiText.wrapped(parent, "Header", WikiBarLayout.HEADER_PX, true, UiTheme.color(&"text"),
		header_text, Vector2(left, WikiBarLayout.DRAWER_PAD_Y),
		Vector2(header_room, float(header_lines) * WikiBarLayout.HEADER_LINE))
	var detail_top: float = WikiBarLayout.DRAWER_PAD_Y + header_h + WikiBarLayout.DRAWER_GAP
	var detail_room: float = maxf(parent.size.x - left - WikiBarLayout.DRAWER_PAD_X, 20.0)
	var detail_text := str(row.get("detail", ""))
	var detail_lines := WikiWrap.lines(UiTheme.medium(), detail_text,
		WikiBarLayout.DETAIL_PX, detail_room)
	WikiText.wrapped(parent, "Detail", WikiBarLayout.DETAIL_PX, false,
		UiTheme.color(&"soft"), detail_text, Vector2(left, detail_top),
		Vector2(detail_room, maxf(detail_h, float(detail_lines) * WikiBarLayout.DETAIL_LINE)))
	WikiText.panel(parent, "CloseBg", WikiRowPaint.chip(0.45), close.position, close.size,
		6, Color(1.0, 1.0, 1.0, 0.10), 1)
	var glyph := WikiText.label(parent, "Close", 11, true, UiTheme.color(&"soft"))
	glyph.text = "✕"
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.position = close.position
	glyph.size = close.size
