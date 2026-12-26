class_name CustomClubFormParts
extends RefCounted

const INFO_CHAR_W := 6.6
const INFO_LINE_H := 18.0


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


static func slider_ends(holder: Control, row: Dictionary) -> void:
	if str(row.get("low_text", "")) == "" and str(row.get("high_text", "")) == "":
		return
	var low := caption(holder, "LowEnd", str(row.get("low_text", "")), &"dim", 12)
	low.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	low.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var high := caption(holder, "HighEnd", str(row.get("high_text", "")), &"dim", 12)
	high.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	high.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING


static func caption(holder: Control, node_name: String, text: String, tone: StringName,
		px: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", UiTheme.color(tone))
	if tone == &"gold":
		label.add_theme_font_override("font", UiTheme.bold())
	holder.add_child(label)
	return label


static func nudge(holder: Control, doors: Dictionary, node_name: String, text: String,
		id: String) -> void:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.set_compact(true)
	holder.add_child(door)
	doors[id] = door


static func field(holder: Control, doors: Dictionary, row: Dictionary, id: String) -> void:
	var focused := bool(row.get("focused", false))
	var panel := Panel.new()
	panel.name = "Field"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := UiTheme.box(&"Panel", &"panel")
	if base != null:
		var box := base.duplicate() as StyleBoxFlat
		box.set_border_width_all(2 if focused else 1)
		box.border_color = UiTheme.color(&"gold") if focused else UiTheme.color(&"border")
		panel.add_theme_stylebox_override("panel", box)
	holder.add_child(panel)
	if row.has("swatch"):
		var chip := ColorRect.new()
		chip.name = "Swatch"
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.color = Color.from_string(str(row["swatch"]), UiTheme.color(&"dim"))
		panel.add_child(chip)
	var raw: String = str(row.get("value", ""))
	var shown: String = raw + ("▏" if focused else "")
	var tone: StringName = &"text"
	if not focused and raw == "" and str(row.get("placeholder", "")) != "":
		shown = str(row["placeholder"])
		tone = &"dim"
	var value := caption(panel, "Value", shown, tone, 14)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if id != "":
		doors[id] = panel


static func lay_field(panel: Control) -> void:
	var inset := 0.0
	if panel.has_node("Swatch"):
		var chip := panel.get_node("Swatch") as Control
		place(chip, Vector2(8.0, 8.0), Vector2(28.0, panel.size.y - 16.0))
		inset = 40.0
	place(panel.get_node("Value") as Control, Vector2(inset, 0.0),
		Vector2(maxf(panel.size.x - inset, 1.0), panel.size.y))


static func place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent


static func info_height(value: String, wide: float, is_narrow: bool, label_share: float,
		row_h: float, caption_h: float) -> float:
	var field_w: float = wide if is_narrow else maxf(wide * (1.0 - label_share), 1.0)
	var per_line := maxf(floorf(field_w / INFO_CHAR_W), 1.0)
	var value_lines := maxf(ceilf(float(value.length()) / per_line), 1.0)
	var value_h := maxf(value_lines * INFO_LINE_H + 8.0, row_h)
	return (caption_h if is_narrow else 0.0) + value_h


static func update_thumb(thumb: ColorRect, size: Vector2, pin_h: float, content_h: float,
		scroll: float, max_scroll: float) -> void:
	if thumb == null:
		return
	if max_scroll <= 0.0:
		thumb.visible = false
		return
	var view_h := maxf(size.y - pin_h, 1.0)
	var raw := maxf(content_h - pin_h, view_h)
	var track_y := pin_h + 4.0
	var track_h := maxf(size.y - pin_h - 8.0, 1.0)
	var thumb_h := clampf(track_h * view_h / raw, 18.0, track_h)
	thumb.visible = true
	thumb.position = Vector2(maxf(size.x - 5.0, 0.0),
		track_y + (track_h - thumb_h) * (scroll / max_scroll))
	thumb.size = Vector2(3.0, thumb_h)
