class_name CustomClubFormLayout
extends RefCounted

const ROW_H := CustomClubFormRows.ROW_H
const GAP := CustomClubFormRows.GAP
const LABEL_SHARE := CustomClubFormRows.LABEL_SHARE
const NARROW := 420.0
const CAPTION_H := CustomClubFormRows.CAPTION_H
const END_H := CustomClubFormRows.END_H
const HEAD_H := 30.0
const SEG_MIN := CustomClubFormRows.SEG_MIN
const PIN_MIN_H := 360.0
const LABELLED := CustomClubFormRows.LABELLED
const SCROLL_GUTTER := 13.0
const SCROLL_THUMB_W := 3.0
const SCROLL_THUMB_RIGHT := 2.0

var view = null


func _init(host: Control) -> void:
	view = host


static func row_h() -> float:
	return ChromeRhythm.pitch(ROW_H, UiTypography.font(&"body"), &"body",
		ChromeRhythm.INSET_Y * 2.0)


static func caption_h() -> float:
	return maxf(CAPTION_H, ChromeRhythm.box_h(UiTypography.font(&"body"), &"body")
		+ ChromeRhythm.CLEAR)


static func head_h() -> float:
	return ChromeRhythm.pitch(HEAD_H, UiTypography.font(&"lead"), &"lead")


static func end_h() -> float:
	return maxf(END_H, ChromeRhythm.box_h(UiTypography.font(&"meta"), &"meta"))


func row_height(row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	var base_h := row_h()
	var band_h := caption_h()
	if kind == "head":
		return head_h()
	if kind == "note":
		return note_height(str(row["label"]), wide, view.theme)
	if kind == "segments":
		var options: Array = row.get("options", [])
		var count: int = options.size()
		var lines := ceili(float(count) / float(per_line_segments(wide, options)))
		return band_h + float(lines) * (base_h + GAP) - GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row",
			"inspector_bar"]:
		return base_h
	if kind == "info":
		return info_height(str(row["value"]), wide, view.narrow(),
			LABEL_SHARE, base_h, band_h)
	if kind == "colour":
		return (band_h if view.narrow() else 0.0) \
			+ ColourPickerLayout.row_height(row, view.narrow())
	if kind == "date":
		return CustomClubDatePicker.row_height(row, wide, view.narrow())
	var extra: float = 0.0
	if kind == "slider" and (str(row.get("low_text", "")) != ""
			or str(row.get("high_text", "")) != ""):
		extra = end_h()
	if LABELLED.has(kind) and view.narrow():
		return band_h + base_h + extra
	return base_h + extra


static func per_line_segments(wide: float, options: Array = []) -> int:
	var cols := maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)
	if options.is_empty():
		return cols
	var font := UiTypography.font(&"meta")
	var widest := SEG_MIN
	for raw in options:
		if not raw is Dictionary:
			continue
		var label := str((raw as Dictionary).get("label", ""))
		widest = maxf(widest, ChromeRhythm.plate_w(label, font, &"meta", SEG_MIN) + 2.0)
	cols = maxi(int(floorf((wide + GAP) / (widest + GAP))), 1)
	return clampi(cols, 1, maxi(options.size(), 1))


func settle() -> void:
	var wide: float = view.size.x
	var narrow: bool = view.narrow()
	_lay_rows(wide, narrow)
	if view._content_h > view.size.y:
		_lay_rows(maxf(wide - SCROLL_GUTTER, 1.0), narrow)
	view.scroll = clampf(view.scroll, 0.0, view.max_scroll())
	view._shift()


func _lay_rows(wide: float, narrow: bool) -> void:
	var pin_mode: bool = view.size.y >= PIN_MIN_H \
		and view.rows.any(func(row): return bool((row as Dictionary).get("pin", false)))
	var pin_y := 0.0
	var scroll_y := 0.0
	var scroll_bottom := 0.0
	for i in range(view.rows.size()):
		var row: Dictionary = view.rows[i]
		var holder := view._holders[i] as Control
		var tall := row_height(row, wide)
		var pin := pin_mode and bool(row.get("pin", false))
		var target: Node = (view as Node) if pin else view._scroll_clip
		if holder.get_parent() != target:
			holder.get_parent().remove_child(holder)
			target.add_child(holder)
		holder.z_index = 10 if pin else 0
		var rest := pin_y if pin else scroll_y
		if pin:
			pin_y += tall + GAP
		else:
			scroll_y += tall + GAP
			scroll_bottom = maxf(scroll_bottom, rest + tall)
		holder.set_meta("rest_y", rest)
		holder.set_meta("pinned", pin)
		holder.position = Vector2(0.0, rest)
		holder.size = Vector2(wide, tall)
		lay_row(holder, row, wide, tall, narrow)
	view._pin_h = pin_y if pin_mode else 0.0
	view._scroll_clip.position = Vector2(0.0, view._pin_h)
	view._scroll_clip.size = Vector2(wide, maxf(view.size.y - view._pin_h, 1.0))
	view._content_h = view._pin_h + scroll_bottom


static func _line_spacing(loaded: Theme, type_name: StringName) -> float:
	if loaded != null:
		if loaded.has_constant(&"line_spacing", type_name):
			return float(loaded.get_constant(&"line_spacing", type_name))
		if loaded.has_constant(&"line_spacing", &"Label"):
			return float(loaded.get_constant(&"line_spacing", &"Label"))
	return 3.0


static func wrapped_height(text: String, width: float, font: Font, px: int,
		spacing: float) -> float:
	if font == null:
		font = ThemeDB.fallback_font
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
		maxf(width, 1.0), px, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	var line_h := maxf(font.get_height(px), 1.0)
	var lines := maxf(1.0, roundf(measured.y / line_h))
	return ceilf(measured.y + (lines - 1.0) * spacing)


static func note_height(text: String, wide: float, loaded: Theme) -> float:
	var measured := wrapped_height(text, wide, UiTypography.font(&"meta"),
		UiTypography.size(&"meta"), _line_spacing(loaded, &"TypeMeta"))
	return measured + ChromeRhythm.CLEAR


static func info_height(value: String, wide: float, is_narrow: bool, label_share: float,
		base_h: float, band_h: float) -> float:
	var field_w: float = wide if is_narrow else maxf(wide * (1.0 - label_share), 1.0)
	var measured := wrapped_height(value, field_w, UiTypography.font(&"body"),
		UiTypography.size(&"body"), _line_spacing(UiTheme.theme(), &"TypeBody"))
	var value_h := maxf(measured + ChromeRhythm.CLEAR, base_h)
	return (band_h if is_narrow else 0.0) + value_h


static func lay_field(panel: Control) -> void:
	if panel is FloorSelect:
		var trigger := panel as FloorSelect
		trigger.set_flag(trigger.flag)
		return
	var inset := 0.0
	if panel.has_node("Swatch"):
		var chip := panel.get_node("Swatch") as Control
		place(chip, Vector2(8.0, 8.0), Vector2(28.0, panel.size.y - 16.0))
		inset = 40.0
	place(panel.get_node("Value") as Control, Vector2(inset, 0.0),
		Vector2(maxf(panel.size.x - inset, 1.0), panel.size.y))


static func lay_row(holder: Control, row: Dictionary, wide: float, tall: float,
		narrow: bool) -> void:
	var kind := str(row.get("kind", ""))
	if kind == "summary":
		var value := holder.get_node("Value") as Label
		value.text = str(row.get("compact", row.get("value", ""))) if narrow \
			else str(row.get("value", ""))
	if kind == "date":
		var picker := holder.get_node("DatePicker") as CustomClubDatePicker
		if picker != null:
			picker.settle(holder, wide, tall, narrow)
		return
	if lay_special(holder, kind, wide, 0.0):
		return
	var x0: float = 0.0 if narrow or not (LABELLED.has(kind) or kind == "segments") \
		else wide * LABEL_SHARE
	var locked := holder.has_node("Lock")
	x0 = CustomClubLockParts.label_x(wide, x0, locked)
	var y0: float = caption_h() if narrow and LABELLED.has(kind) else 0.0
	if kind == "colour":
		var picker := holder.get_node("ColourPicker") as ColourPickerPanel
		place(picker, Vector2(x0, y0), Vector2(maxf(wide - x0, 1.0), tall - y0))
		picker.settle(maxf(wide - x0, 1.0))
	CustomClubLockParts.lay_controls(holder, kind, wide, tall, x0, y0, locked, narrow,
		row.get("options", []))


static func lay_special(holder: Control, kind: String, wide: float, y0: float) -> bool:
	var base_h := row_h()
	if kind == "away_kit":
		var panel := holder.get_node("KitRow") as Control
		place(panel, Vector2(0.0, y0), Vector2(wide, base_h))
		var chip_y := maxf((base_h - 24.0) * 0.5, 0.0)
		place(panel.get_node("ShirtSwatch") as Control, Vector2(10.0, chip_y),
			Vector2(24.0, 24.0))
		place(panel.get_node("ShortsSwatch") as Control, Vector2(38.0, chip_y),
			Vector2(24.0, 24.0))
		place(panel.get_node("KitLabel") as Control, Vector2(72.0, 0.0),
			Vector2(maxf(wide - 104.0, 1.0), base_h))
		place(panel.get_node("Arrow") as Control, Vector2(maxf(wide - 28.0, 0.0), 0.0),
			Vector2(20.0, base_h))
		return true
	if kind == "summary":
		place(holder.get_node("Value") as Control, Vector2(0.0, y0), Vector2(wide, base_h))
		return true
	if kind == "actions_row":
		var count := holder.get_child_count()
		if count <= 0:
			return true
		var each := (wide - 8.0 * float(count - 1)) / float(count)
		for i in range(count):
			place(holder.get_child(i) as Control, Vector2(float(i) * (each + 8.0), y0),
				Vector2(each, base_h))
		return true
	if kind == "filter_row":
		var count := holder.get_child_count()
		if count <= 0:
			return true
		var each := (wide - 8.0 * float(count - 1)) / float(count)
		for i in range(count):
			place(holder.get_child(i) as Control, Vector2(float(i) * (each + 8.0), y0),
				Vector2(each, base_h))
		return true
	if kind == "column_header":
		var columns := CustomClubSquadTable.columns(wide)
		for i in range(holder.get_child_count()):
			if i >= columns.size():
				break
			var col: Dictionary = columns[i]
			place(holder.get_child(i) as Control, Vector2(float(col["x"]), y0),
				Vector2(float(col["w"]), base_h))
		return true
	if kind == "player_row":
		var pick := holder.get_node("Pick") as CustomClubSquadRow
		place(pick, Vector2(0.0, y0), Vector2(wide, base_h))
		pick.lay(wide)
		return true
	if kind == "inspector_bar":
		var close := holder.get_node("Close") as Control
		var title := holder.get_node("Title") as Control
		var mobile := bool(holder.get_meta("mobile", false))
		var want := close.get_combined_minimum_size().x
		var close_w: float = clampf(maxf(want, 152.0 if mobile else 96.0),
			44.0, maxf(wide * (0.58 if mobile else 0.4), 44.0))
		if mobile:
			place(close, Vector2(0.0, y0), Vector2(close_w, base_h))
			place(title, Vector2(close_w + 8.0, y0),
				Vector2(maxf(wide - close_w - 8.0, 1.0), base_h))
		else:
			place(title, Vector2(0.0, y0), Vector2(maxf(wide - close_w - 8.0, 1.0), base_h))
			place(close, Vector2(wide - close_w, y0), Vector2(close_w, base_h))
		return true
	return false


static func place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent


func update_thumb() -> void:
	var thumb := view._thumb as ColorRect
	if thumb == null:
		return
	var max_scroll: float = view.max_scroll()
	if max_scroll <= 0.0:
		thumb.visible = false
		return
	var view_h := maxf(view.size.y - view._pin_h, 1.0)
	var raw := maxf(view._content_h - view._pin_h, view_h)
	var track_y: float = view._pin_h + 4.0
	var track_h := maxf(view.size.y - view._pin_h - 8.0, 1.0)
	var thumb_h := clampf(track_h * view_h / raw, 18.0, track_h)
	thumb.visible = true
	thumb.position = Vector2(
		maxf(view.size.x - SCROLL_THUMB_RIGHT - SCROLL_THUMB_W, 0.0),
		track_y + (track_h - thumb_h) * (view.scroll / max_scroll))
	thumb.size = Vector2(SCROLL_THUMB_W, thumb_h)
