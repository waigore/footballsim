class_name CustomClubFormLayout
extends RefCounted

const ROW_H := CustomClubFormRows.ROW_H
const GAP := CustomClubFormRows.GAP
const LABEL_SHARE := CustomClubFormRows.LABEL_SHARE
const NARROW := 420.0
const CAPTION_H := CustomClubFormRows.CAPTION_H
const SEG_MIN := CustomClubFormRows.SEG_MIN
const PIN_MIN_H := 360.0
const LABELLED := CustomClubFormRows.LABELLED

var view = null


func _init(host: Control) -> void:
	view = host


func row_height(row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "head":
		return 30.0
	if kind == "note":
		return note_height(str(row["label"]), wide, view.theme)
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(per_line_segments(wide)))
		return CAPTION_H + float(lines) * (ROW_H + GAP) - GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row",
			"inspector_bar"]:
		return ROW_H
	if kind == "info":
		return info_height(str(row["value"]), wide, view.narrow(),
			LABEL_SHARE, ROW_H, CAPTION_H)
	if kind == "colour":
		return (CAPTION_H if view.narrow() else 0.0) \
			+ ColourPickerLayout.row_height(row, view.narrow())
	if kind == "date":
		return CustomClubDatePicker.row_height(row, wide, view.narrow())
	var extra: float = 0.0
	if kind == "slider" and (str(row.get("low_text", "")) != ""
			or str(row.get("high_text", "")) != ""):
		extra = CustomClubFormRows.END_H
	if LABELLED.has(kind) and view.narrow():
		return CAPTION_H + ROW_H + extra
	return ROW_H + extra


static func per_line_segments(wide: float) -> int:
	return maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)


func settle() -> void:
	var wide: float = view.size.x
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
		lay_row(holder, row, wide, tall, view.narrow())
	view._pin_h = pin_y if pin_mode else 0.0
	view._scroll_clip.position = Vector2(0.0, view._pin_h)
	view._scroll_clip.size = Vector2(wide, maxf(view.size.y - view._pin_h, 1.0))
	view._content_h = view._pin_h + scroll_bottom
	view.scroll = clampf(view.scroll, 0.0, view.max_scroll())
	view._shift()


static func note_height(text: String, wide: float, loaded: Theme) -> float:
	var font := UiTheme.body()
	if font == null:
		font = ThemeDB.fallback_font
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wide,
		12, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	var line_h := maxf(font.get_height(12), 1.0)
	var lines := maxf(1.0, roundf(measured.y / line_h))
	var spacing := 3.0
	if loaded != null and loaded.has_constant(&"line_spacing", &"Label"):
		spacing = float(loaded.get_constant(&"line_spacing", &"Label"))
	return measured.y + (lines - 1.0) * spacing + 6.0


static func info_height(value: String, wide: float, is_narrow: bool, label_share: float,
		row_h: float, caption_h: float) -> float:
	var field_w: float = wide if is_narrow else maxf(wide * (1.0 - label_share), 1.0)
	var font := UiTypography.font(&"body")
	if font == null:
		font = ThemeDB.fallback_font
	var px := UiTypography.size(&"body")
	var measured := font.get_multiline_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, field_w,
		px, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	var line_h := maxf(font.get_height(px), 1.0)
	var lines := maxf(1.0, roundf(measured.y / line_h))
	var spacing := 3.0
	var loaded := UiTheme.theme()
	if loaded != null and loaded.has_constant(&"line_spacing", &"Label"):
		spacing = float(loaded.get_constant(&"line_spacing", &"Label"))
	var value_h := maxf(measured.y + (lines - 1.0) * spacing + 8.0, row_h)
	return (caption_h if is_narrow else 0.0) + value_h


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
	if panel.has_meta("edit_shown"):
		_fit_field_tail(panel, panel.get_node("Value") as Label, inset)

static func _fit_field_tail(panel: Control, value: Label, inset: float) -> void:
	var shown := str(panel.get_meta("edit_shown", ""))
	var focused := bool(panel.get_meta("edit_focused", false))
	var room := maxf(panel.size.x - inset, 1.0)
	value.text = shown
	if not focused:
		return
	var font := value.get_theme_font("font")
	var px := value.get_theme_font_size("font_size")
	if font == null or font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
		return
	var cut := shown
	while cut.length() > 1 \
			and font.get_string_size("…" + cut, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		cut = cut.substr(1)
	value.text = "…" + cut if cut != shown and \
		font.get_string_size("…" + cut, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room else cut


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
	var reserved: bool = locked or bool(row.get("lock_reserve", false))
	x0 = CustomClubLockParts.label_x(wide, x0, reserved)
	var y0: float = CAPTION_H if narrow and LABELLED.has(kind) else 0.0
	if kind == "colour":
		var picker := holder.get_node("ColourPicker") as ColourPickerPanel
		place(picker, Vector2(x0, y0), Vector2(maxf(wide - x0, 1.0), tall - y0))
		picker.settle(maxf(wide - x0, 1.0))
	CustomClubLockParts.lay_controls(holder, kind, wide, tall, x0, y0, reserved, narrow)


static func lay_special(holder: Control, kind: String, wide: float, y0: float) -> bool:
	if kind == "away_kit":
		var panel := holder.get_node("KitRow") as Control
		place(panel, Vector2(0.0, y0), Vector2(wide, 44.0))
		place(panel.get_node("ShirtSwatch") as Control, Vector2(10.0, 10.0),
			Vector2(24.0, 24.0))
		place(panel.get_node("ShortsSwatch") as Control, Vector2(38.0, 10.0),
			Vector2(24.0, 24.0))
		place(panel.get_node("KitLabel") as Control, Vector2(72.0, 0.0),
			Vector2(maxf(wide - 104.0, 1.0), 44.0))
		place(panel.get_node("Arrow") as Control, Vector2(maxf(wide - 28.0, 0.0), 0.0),
			Vector2(20.0, 44.0))
		return true
	if kind == "summary":
		place(holder.get_node("Value") as Control, Vector2(0.0, y0), Vector2(wide, 44.0))
		return true
	if kind == "actions_row":
		var count := holder.get_child_count()
		if count <= 0:
			return true
		var each := (wide - 8.0 * float(count - 1)) / float(count)
		for i in range(count):
			place(holder.get_child(i) as Control, Vector2(float(i) * (each + 8.0), y0),
				Vector2(each, 44.0))
		return true
	if kind == "filter_row":
		var count := holder.get_child_count()
		if count <= 0:
			return true
		var each := (wide - 8.0 * float(count - 1)) / float(count)
		for i in range(count):
			place(holder.get_child(i) as Control, Vector2(float(i) * (each + 8.0), y0),
				Vector2(each, 44.0))
		return true
	if kind == "column_header":
		var columns := CustomClubSquadTable.columns(wide)
		for i in range(holder.get_child_count()):
			if i >= columns.size():
				break
			var col: Dictionary = columns[i]
			place(holder.get_child(i) as Control, Vector2(float(col["x"]), y0),
				Vector2(float(col["w"]), 44.0))
		return true
	if kind == "player_row":
		var pick := holder.get_node("Pick") as CustomClubSquadRow
		place(pick, Vector2(0.0, y0), Vector2(wide, 44.0))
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
			place(close, Vector2(0.0, y0), Vector2(close_w, 44.0))
			place(title, Vector2(close_w + 8.0, y0),
				Vector2(maxf(wide - close_w - 8.0, 1.0), 44.0))
		else:
			place(title, Vector2(0.0, y0), Vector2(maxf(wide - close_w - 8.0, 1.0), 44.0))
			place(close, Vector2(wide - close_w, y0), Vector2(close_w, 44.0))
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
	thumb.position = Vector2(maxf(view.size.x - 5.0, 0.0),
		track_y + (track_h - thumb_h) * (view.scroll / max_scroll))
	thumb.size = Vector2(3.0, thumb_h)
