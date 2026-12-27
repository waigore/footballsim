class_name CustomClubFormParts
extends RefCounted

const INFO_CHAR_W := 6.6
const INFO_LINE_H := 18.0
const ROW_H := 44.0
const GAP := 8.0
const CAPTION_H := 22.0
const VALUE_W := 56.0
const END_H := 18.0
const NUDGE_W := 44.0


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


static func nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


static func lay_controls(holder: Control, kind: String, wide: float, tall: float,
		x0: float, y0: float, has_lock: bool) -> void:
	var cw := wide - x0
	var less_w := nudge_width(holder, "Less")
	var more_w := nudge_width(holder, "More")
	var edge := CustomClubLockParts.right_edge(wide, has_lock)
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			node.position = Vector2.ZERO
			node.size = Vector2(x0 - GAP if x0 > 0.0 else wide,
				CAPTION_H if y0 > 0.0 or kind == "segments" or kind == "info" else ROW_H)
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
			if node.name == "Note":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "Less":
			place(node, Vector2(x0, y0), Vector2(less_w, ROW_H))
		elif node.name == "More":
			place(node, Vector2(edge - more_w, y0), Vector2(more_w, ROW_H))
		elif node.name == "Lock":
			CustomClubLockParts.place(node, y0, wide)
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + GAP if nudged else 0.0)
			place(node, Vector2(fx, y0), Vector2(maxf(edge - fx - (more_w + GAP if nudged
				else 0.0), 1.0), ROW_H))
			lay_field(node)
		elif node.name == "Bar":
			place(node, Vector2(x0, y0), Vector2(maxf(cw - VALUE_W - GAP, 1.0), ROW_H))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var vx: float = wide - VALUE_W if kind == "slider" else x0
			var vh: float = maxf(tall - y0, ROW_H) if kind == "info" else ROW_H
			place(node, Vector2(vx, y0), Vector2(VALUE_W if kind == "slider" else cw, vh))
			if kind == "info":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "LowEnd" or node.name == "HighEnd":
			var bar := holder.get_node_or_null("Bar") as Control
			place(node, Vector2(x0, y0 + ROW_H),
				Vector2(bar.size.x if bar != null else maxf(cw - VALUE_W - GAP, 1.0), END_H))
		elif node.name == "Switch":
			place(node, Vector2(x0, y0), Vector2(SwitchButton.WIDTH, ROW_H))
		elif node.name.begins_with("Seg"):
			var per := CustomClubForm.per_line_segments(wide)
			var at := int(node.name.trim_prefix("Seg"))
			var each := (wide - GAP * float(per - 1)) / float(per)
			var line := floorf(float(at) / float(per))
			place(node, Vector2(float(at % per) * (each + GAP), CAPTION_H + line
				* (ROW_H + GAP)), Vector2(each, ROW_H))


static func lay_field(panel: Control) -> void:
	var inset := 0.0
	if panel.has_node("Swatch"):
		var chip := panel.get_node("Swatch") as Control
		place(chip, Vector2(8.0, 8.0), Vector2(28.0, panel.size.y - 16.0))
		inset = 40.0
	place(panel.get_node("Value") as Control, Vector2(inset, 0.0),
		Vector2(maxf(panel.size.x - inset, 1.0), panel.size.y))


static func fill_special(holder: Control, form: Control, row: Dictionary) -> bool:
	if row.has("lock"):
		CustomClubLockParts.attach(holder, form, row)
	var kind := str(row.get("kind", ""))
	if kind == "date":
		caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
		var picker := CustomClubDatePicker.new()
		holder.add_child(picker)
		picker.configure(form, row)
		return true
	if kind == "colour":
		caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
		var colour_picker := ColourPickerPanel.new()
		holder.add_child(colour_picker)
		colour_picker.configure(form, row)
		return true
	if kind == "away_kit":
		_kit_row(holder, form, row)
		return true
	if kind == "summary":
		caption(holder, "Value", str(row.get("value", "")), &"text", 13)
		return true
	if kind == "actions_row":
		var options: Array = row.get("options", [])
		for i in range(options.size()):
			var spec: Dictionary = options[i]
			var door := DoorButton.new()
			door.name = "Act%d" % i
			door.setup(str(spec["label"]), DoorButton.DANGER if bool(spec.get("danger", false)) \
				else DoorButton.PLAIN)
			door.add_theme_font_size_override("font_size", 13)
			holder.add_child(door)
			form.doors[str(spec["id"])] = door
		return true
	if kind == "filter_row":
		var options: Array = row.get("options", [])
		for i in range(options.size()):
			var spec: Dictionary = options[i]
			var seg := SegmentButton.new()
			seg.name = "Chip%d" % i
			seg.setup(str(spec["label"]), bool(spec["chosen"]))
			holder.add_child(seg)
			form.doors[str(spec["id"])] = seg
		return true
	if kind == "column_header":
		var columns: Array = row.get("columns", [])
		for i in range(columns.size()):
			var col: Dictionary = columns[i]
			var door := _column_door(col, i)
			holder.add_child(door)
			form.doors[str(col["id"])] = door
		return true
	if kind == "player_row":
		var pick := CustomClubSquadRow.new()
		pick.name = "Pick"
		pick.setup(row.get("cells", []) as Array, bool(row.get("chosen", false)))
		holder.add_child(pick)
		form.doors[str(row["id"])] = pick
		return true
	if kind == "inspector_bar":
		holder.set_meta("mobile", bool(row.get("mobile", false)))
		var title := caption(holder, "Title", str(row.get("title", "")), &"gold", 14)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var close := DoorButton.new()
		close.name = "Close"
		close.setup(str(row.get("label", "CLOSE")), DoorButton.PLAIN)
		close.add_theme_font_size_override("font_size", 12)
		close.clip_text = true
		holder.add_child(close)
		form.doors[str(row["id"])] = close
		return true
	return false


static func _column_door(col: Dictionary, i: int) -> DoorButton:
	var door := DoorButton.new()
	door.name = "Col%d" % i
	door.setup(str(col["label"]), DoorButton.PLAIN)
	door.add_theme_font_size_override("font_size", 12)
	door.clip_text = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := door.get_theme_stylebox(state)
		if box == null:
			continue
		var snug := box.duplicate() as StyleBoxFlat
		if snug == null:
			continue
		snug.content_margin_left = 4.0
		snug.content_margin_right = 4.0
		door.add_theme_stylebox_override(state, snug)
	if bool(col.get("active", false)):
		door.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		door.add_theme_font_override("font", UiTheme.bold())
	return door


static func _kit_row(holder: Control, form: Control, row: Dictionary) -> void:
	var panel := Panel.new()
	panel.name = "KitRow"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := UiTheme.box(&"Panel", &"panel")
	if base != null:
		var box := base.duplicate() as StyleBoxFlat
		box.border_color = UiTheme.color(&"border")
		panel.add_theme_stylebox_override("panel", box)
	holder.add_child(panel)
	var expanded := bool(row.get("expanded", false))
	for pair in [["ShirtSwatch", str(row.get("shirt", "#c8102e"))],
			["ShortsSwatch", str(row.get("shorts", "#ffffff"))]]:
		var chip := ColorRect.new()
		chip.name = str(pair[0])
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.color = Color.from_string(str(pair[1]), UiTheme.color(&"dim"))
		panel.add_child(chip)
	var label := caption(panel, "KitLabel", str(row.get("label", "")), &"text", 13)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var arrow := caption(panel, "Arrow", "▾" if expanded else "▸", &"dim", 13)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	form.doors["away:toggle:%d" % int(row.get("index", 0))] = panel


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


static func picker_at(form: Control, p: Vector2) -> Dictionary:
	if form == null or not form.get_global_rect().has_point(p):
		return {}
	var clip := form.get("_scroll_clip") as Control
	for raw in form.get("_holders"):
		var picker := (raw as Control).get_node_or_null("ColourPicker") as ColourPickerPanel
		if picker == null or not is_instance_valid(picker):
			continue
		if clip != null and clip.is_ancestor_of(picker) \
				and not clip.get_global_rect().has_point(p):
			continue
		var hit := picker.pad_at(p)
		if not hit.is_empty():
			return hit
	return {}
