class_name WikiBarChrome
extends RefCounted


static func paint(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	if row.has("tag"):
		if bool(row.get("stack", false)):
			_stack(parent, row, palette)
		else:
			_wide(parent, row, palette)
		return
	_plain(parent, row, palette)


static func _plain(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var width: float = parent.size.x
	var value := clampf(float(row.get("value", 0.0)), 0.0, 1.0)
	var bar_x: float = minf(WikiBarLayout.PLAIN_BAR_MAX, width * WikiBarLayout.PLAIN_BAR_SHARE)
	var plain_inset: float = WikiBarLayout.plain_inset()
	var label_room: float = maxf(bar_x - WikiBarLayout.PLAIN_LABEL_GAP - plain_inset, 1.0)
	var plain_y: float = float(WikiBarLayout.plain_metrics(parent.size.y)["base"])
	WikiRowPaint.text(parent, "Label", &"body", true, UiTheme.color(&"dim"), str(row["label"]),
		Vector2(plain_inset, plain_y), label_room)
	var fill_color: Color = palette.get("bar", WikiRowPaint.fill()) \
		if bool(palette.get("themed", false)) else WikiRowPaint.fill()
	var meta_raw: Variant = row.get("meta", null)
	var meta: Dictionary = meta_raw if meta_raw is Dictionary else {}
	var cols_raw: Variant = row.get("bar_cols", null)
	var cols: Dictionary = cols_raw if cols_raw is Dictionary else {}
	if not meta.is_empty() and cols.is_empty():
		cols = WikiBarLayout.plain_cols([row])
	if not cols.is_empty():
		_plain_cols(parent, row, cols, bar_x, fill_color)
		return
	var bar_w: float = maxf(width - bar_x - WikiBarLayout.LEGACY_RIGHT, 1.0)
	_bars(parent, fill_color, bar_x, bar_w, value)
	WikiRowPaint.text_right(parent, "Value", &"body", true, UiTheme.color(&"text"),
		str(int(round(value * 100.0))), bar_x + bar_w + 8.0, plain_y)


static func _plain_cols(parent: Control, row: Dictionary, cols: Dictionary,
		bar_x: float, fill_color: Color) -> void:
	var width: float = parent.size.x
	var value := clampf(float(row.get("value", 0.0)), 0.0, 1.0)
	var right_w: float = float(cols.get("right_w", 0.0))
	var inset: float = WikiBarLayout.plain_inset()
	var track_end: float = maxf(width - right_w - inset - WikiBarLayout.PLAIN_TRACK_GAP,
		bar_x + 1.0)
	_bars(parent, fill_color, bar_x, maxf(track_end - bar_x, 1.0), value)
	var meta_raw: Variant = row.get("meta", null)
	var meta: Dictionary = meta_raw if meta_raw is Dictionary else {}
	var widths: Dictionary = cols.get("widths", {})
	var present: Array = cols.get("present", [])
	var x := width - right_w - inset
	for raw_kind in present:
		var kind := str(raw_kind)
		var cw := float(widths.get(kind, 0.0))
		_plain_column(parent, meta, kind, x, cw, value)
		x += cw + WikiBarLayout.COL_GAP


static func _plain_column(parent: Control, meta: Dictionary, kind: String,
		x: float, cw: float, value: float) -> void:
	if kind == "val":
		var val_text: String = str(int(round(value * 100.0)))
		var val_ink: Color = UiTheme.color(&"text")
		if not meta.is_empty() and meta.has("value"):
			val_text = str(int(meta.get("value", 0)))
			val_ink = WikiRowPaint.band_colour(int(meta.get("value", 0)))
		WikiRowPaint.text(parent, "Val", &"body", true, val_ink, val_text,
			Vector2(x, float(WikiBarLayout.plain_metrics(parent.size.y)["base"])),
			maxf(cw, 1.0))
		return
	if meta.is_empty():
		return
	if kind == "cmp":
		if not meta.has("compared"):
			return
		WikiRowPaint.text(parent, "Cmp", &"meta", false, UiTheme.color(&"soft"),
			"vs %d" % int(meta.get("compared", 0)),
			Vector2(x, float(WikiBarLayout.plain_metrics(parent.size.y)["base"])),
			maxf(cw, 1.0))
		return
	if kind == "delta":
		if not meta.has("compared"):
			return
		var delta := int(meta.get("delta", 0))
		WikiRowPaint.text_right(parent, "Delta", &"meta", true, WikiRowPaint.delta_colour(delta),
			AttrView.delta_text(delta), x + cw, float(WikiBarLayout.plain_metrics(parent.size.y)["base"]))
		return
	if kind == "cue":
		var cue := WikiBarLayout.cue_display(meta)
		if cue == "":
			return
		var ink: Color = UiTheme.color(&"gold") if bool(meta.get("cue_open", false)) \
			else UiTheme.color(&"dim")
		WikiRowPaint.text(parent, "Cue", WikiBarLayout.CUE_PX, true, ink, cue,
			Vector2(x, float(WikiBarLayout.plain_metrics(parent.size.y)["base"])), maxf(cw, 1.0))


static func _bars(parent: Control, fill_color: Color, x: float, w: float,
		value: float) -> void:
	var track_y: float = float(WikiBarLayout.plain_metrics(parent.size.y)["track"])
	WikiText.block(parent, "Track", Color(1, 1, 1, 0.07), Vector2(x, track_y),
		Vector2(w, WikiBarLayout.TRACK_H))
	WikiText.block(parent, "Fill", fill_color, Vector2(x, track_y),
		Vector2(w * value, WikiBarLayout.TRACK_H))


static func _cols(row: Dictionary) -> Dictionary:
	var raw: Variant = row.get("bar_cols", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return WikiBarLayout.wide_cols([row])


static func _glyph_w(row: Dictionary) -> float:
	var raw: Variant = row.get("bar_cols", null)
	if raw is Dictionary:
		var width := float((raw as Dictionary).get("glyph_w", 0.0))
		if width > 0.0:
			return width
	return WikiBarLayout.glyph_width()




static func _wide(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var inset: float = WikiBarLayout.inner_inset()
	var left: float = inset
	var width: float = maxf(parent.size.x - inset * 2.0, 1.0)
	var right: float = left + width
	var cols := _cols(row)
	var wm := WikiBarLayout.wide_metrics()
	var label_w: float = minf(WikiBarLayout.LABEL_MAX, width * WikiBarLayout.LABEL_SHARE)
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")), &"body", label_w)
	WikiRowPaint.text(parent, "Label", &"body", true, UiTheme.color(&"dim"), label,
		Vector2(left, float(wm["label"])), label_w)
	var readout_w: float = float(cols.get("readout_w", 0.0))
	var track_x: float = left + label_w + WikiBarLayout.TRACK_OFFSET
	var track_end: float = maxf(right - readout_w - WikiBarLayout.TRACK_GAP, track_x + 1.0)
	_track(parent, row, palette, track_x, float(wm["track"]), track_end - track_x)
	var half: float = maxf((track_end - track_x) * 0.5 - WikiBarLayout.POLE_GAP, 1.0)
	var low := WikiChrome.fit(UiTheme.medium(), str(row.get("low", "")), &"caption", half)
	WikiRowPaint.text(parent, "Low", &"caption", false, UiTheme.color(&"dim"), low,
		Vector2(track_x, float(wm["low"])), half)
	var high := WikiChrome.fit(UiTheme.medium(), str(row.get("high", "")), &"caption", half)
	WikiRowPaint.text_right(parent, "High", &"caption", false, UiTheme.color(&"dim"), high,
		track_end, float(wm["low"]))
	_wide_readout(parent, row, palette, right, cols, float(wm["label"]))


static func _wide_readout(parent: Control, row: Dictionary, palette: Dictionary,
		right: float, cols: Dictionary, top_base: float) -> void:
	var open := bool(row.get("open", false))
	var themed := bool(palette.get("themed", false))
	var open_ink: Color = palette.get("active", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	var glyph_w: float = float(cols.get("glyph_w", 0.0))
	var cue_w: float = float(cols.get("cue_w", 0.0))
	WikiRowPaint.text_right(parent, "Glyph", WikiBarLayout.GLYPH_PX, true,
		open_ink if open else UiTheme.color(&"dim"), "▴" if open else "▾", right, top_base)
	var cue_left: float = right - glyph_w - WikiBarLayout.READOUT_GAP - cue_w
	var tag_right: float = cue_left - WikiBarLayout.READOUT_GAP \
		if cue_w > 0.0 else right - glyph_w - WikiBarLayout.READOUT_GAP
	var meta_raw: Variant = row.get("meta", null)
	var cue := WikiBarLayout.cue_display(meta_raw)
	if cue != "" and cue_w > 0.0:
		var cue_open: bool = meta_raw is Dictionary \
			and bool((meta_raw as Dictionary).get("cue_open", false))
		WikiRowPaint.text(parent, "Cue", WikiBarLayout.CUE_PX, true,
			UiTheme.color(&"gold") if cue_open else UiTheme.color(&"dim"),
			cue, Vector2(cue_left, top_base), maxf(cue_w, 1.0))
	WikiRowPaint.text_right(parent, "Tag", WikiBarLayout.TAG_PX, true,
		UiTheme.color(&"text"), WikiBarLayout.tag_text(row), tag_right, top_base)


static func _stack(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var inset: float = WikiBarLayout.inner_inset()
	var left: float = inset
	var width: float = maxf(parent.size.x - inset * 2.0, 1.0)
	var right: float = left + width
	var sm := WikiBarLayout.stack_metrics()
	var readout_left := _stack_readout(parent, row, palette, right, float(sm["label"]))
	var label_room: float = maxf(readout_left - left - 8.0, 20.0)
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")), &"body", label_room)
	WikiRowPaint.text(parent, "Label", &"body", true, UiTheme.color(&"dim"), label,
		Vector2(left, float(sm["label"])), label_room)
	_track(parent, row, palette, left, float(sm["track"]), width)
	var half: float = maxf(width * 0.5 - WikiBarLayout.POLE_GAP, 1.0)
	var low := WikiChrome.fit(UiTheme.medium(), str(row.get("low", "")), &"caption", half)
	WikiRowPaint.text(parent, "Low", &"caption", false, UiTheme.color(&"dim"), low,
		Vector2(left, float(sm["low"])), half)
	var high := WikiChrome.fit(UiTheme.medium(), str(row.get("high", "")), &"caption", half)
	WikiRowPaint.text_right(parent, "High", &"caption", false, UiTheme.color(&"dim"), high,
		right, float(sm["low"]))


static func _stack_readout(parent: Control, row: Dictionary, palette: Dictionary,
		right_x: float, top_base: float) -> float:
	var open := bool(row.get("open", false))
	var themed := bool(palette.get("themed", false))
	var open_ink: Color = palette.get("active", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	WikiRowPaint.text_right(parent, "Glyph", WikiBarLayout.GLYPH_PX, true,
		open_ink if open else UiTheme.color(&"dim"), "▴" if open else "▾", right_x, top_base)
	var right: float = right_x - _glyph_w(row) - WikiBarLayout.READOUT_GAP
	var meta_raw: Variant = row.get("meta", null)
	var cue := WikiBarLayout.cue_display(meta_raw)
	if cue != "":
		var cue_open: bool = meta_raw is Dictionary \
			and bool((meta_raw as Dictionary).get("cue_open", false))
		var cue_w := WikiBarLayout.text_width(UiTheme.bold(), cue, WikiBarLayout.CUE_PX)
		WikiRowPaint.text_right(parent, "Cue", WikiBarLayout.CUE_PX, true,
			UiTheme.color(&"gold") if cue_open else UiTheme.color(&"dim"),
			cue, right, top_base)
		right -= cue_w + WikiBarLayout.READOUT_GAP
	var tag := WikiBarLayout.tag_text(row)
	WikiRowPaint.text_right(parent, "Tag", WikiBarLayout.STACK_TAG_PX, true,
		UiTheme.color(&"text"), tag, right, top_base)
	return right - WikiBarLayout.text_width(UiTheme.bold(), tag, WikiBarLayout.STACK_TAG_PX)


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
		Vector2(header_room, float(header_lines) * WikiBarLayout.header_line()))
	var detail_top: float = WikiBarLayout.DRAWER_PAD_Y + header_h + WikiBarLayout.DRAWER_GAP
	var detail_room: float = maxf(parent.size.x - left - WikiBarLayout.DRAWER_PAD_X, 20.0)
	var detail_text := str(row.get("detail", ""))
	var detail_lines := WikiWrap.lines(UiTheme.medium(), detail_text,
		WikiBarLayout.DETAIL_PX, detail_room)
	WikiText.wrapped(parent, "Detail", WikiBarLayout.DETAIL_PX, false,
		UiTheme.color(&"soft"), detail_text, Vector2(left, detail_top),
		Vector2(detail_room, maxf(detail_h, float(detail_lines) * WikiBarLayout.detail_line())))
	WikiText.panel(parent, "CloseBg", WikiRowPaint.chip(0.45), close.position, close.size,
		6, Color(1.0, 1.0, 1.0, 0.10), 1)
	var glyph := WikiText.label(parent, "Close", &"label", true, UiTheme.color(&"soft"))
	glyph.text = "✕"
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.position = close.position
	glyph.size = close.size
