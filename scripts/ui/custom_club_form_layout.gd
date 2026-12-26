class_name CustomClubFormLayout
extends RefCounted


static func row_height(form: CustomClubForm, row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "head":
		return 30.0
	if kind == "note":
		return CustomClubFormParts.note_height(str(row["label"]), wide, form.theme)
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(CustomClubForm.per_line_segments(wide)))
		return CustomClubForm.CAPTION_H + float(lines) \
			* (CustomClubForm.ROW_H + CustomClubForm.GAP) - CustomClubForm.GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row",
			"inspector_bar"]:
		return CustomClubForm.ROW_H
	if kind == "info":
		return CustomClubFormParts.info_height(str(row["value"]), wide, form.narrow(),
			CustomClubForm.LABEL_SHARE, CustomClubForm.ROW_H, CustomClubForm.CAPTION_H)
	if kind == "colour":
		return (CustomClubForm.CAPTION_H if form.narrow() else 0.0) \
			+ ColourPickerPanel.row_height(row, form.narrow())
	if kind == "date":
		return CustomClubDatePicker.row_height(row, wide, form.narrow())
	var extra: float = CustomClubForm.END_H if kind == "slider" \
		and (str(row.get("low_text", "")) != "" or str(row.get("high_text", "")) != "") else 0.0
	if CustomClubForm.LABELLED.has(kind) and form.narrow():
		return CustomClubForm.CAPTION_H + CustomClubForm.ROW_H + extra
	return CustomClubForm.ROW_H + extra


static func lay_row(form: CustomClubForm, holder: Control, row: Dictionary, wide: float,
		tall: float) -> void:
	var kind := str(row.get("kind", ""))
	if kind == "summary":
		var value := holder.get_node("Value") as Label
		value.text = str(row.get("compact", row.get("value", ""))) \
			if form.narrow() else str(row.get("value", ""))
	if kind == "date":
		var date_picker := holder.get_node("DatePicker") as CustomClubDatePicker
		if date_picker != null:
			date_picker.settle(holder, wide, tall, form.narrow())
		return
	if CustomClubFormParts.lay_special(holder, kind, wide, 0.0):
		return
	var x0: float = 0.0 if form.narrow() \
		or not (CustomClubForm.LABELLED.has(kind) or kind == "segments") \
		else wide * CustomClubForm.LABEL_SHARE
	var y0: float = CustomClubForm.CAPTION_H if form.narrow() \
		and CustomClubForm.LABELLED.has(kind) else 0.0
	if kind == "colour":
		var colour_picker := holder.get_node("ColourPicker") as ColourPickerPanel
		CustomClubFormParts.place(colour_picker, Vector2(x0, y0),
			Vector2(maxf(wide - x0, 1.0), tall - y0))
		colour_picker.settle(maxf(wide - x0, 1.0))
	var cw := wide - x0
	var less_w := _nudge_width(holder, "Less")
	var more_w := _nudge_width(holder, "More")
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			node.position = Vector2.ZERO
			node.size = Vector2(x0 - CustomClubForm.GAP if x0 > 0.0 else wide,
				CustomClubForm.CAPTION_H if y0 > 0.0 or kind == "segments" or kind == "info" \
				else CustomClubForm.ROW_H)
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
			if node.name == "Note":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "Less":
			CustomClubFormParts.place(node, Vector2(x0, y0),
				Vector2(less_w, CustomClubForm.ROW_H))
		elif node.name == "More":
			CustomClubFormParts.place(node, Vector2(wide - more_w, y0),
				Vector2(more_w, CustomClubForm.ROW_H))
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + CustomClubForm.GAP if nudged else 0.0)
			CustomClubFormParts.place(node, Vector2(fx, y0),
				Vector2(maxf(wide - fx - (more_w + CustomClubForm.GAP if nudged
					else 0.0), 1.0), CustomClubForm.ROW_H))
			CustomClubFormParts.lay_field(node)
		elif node.name == "Bar":
			CustomClubFormParts.place(node, Vector2(x0, y0),
				Vector2(maxf(cw - CustomClubForm.VALUE_W - CustomClubForm.GAP, 1.0),
					CustomClubForm.ROW_H))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var vx: float = wide - CustomClubForm.VALUE_W if kind == "slider" else x0
			var vh: float = maxf(tall - y0, CustomClubForm.ROW_H) if kind == "info" \
				else CustomClubForm.ROW_H
			CustomClubFormParts.place(node, Vector2(vx, y0),
				Vector2(CustomClubForm.VALUE_W if kind == "slider" else cw, vh))
			if kind == "info":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "LowEnd" or node.name == "HighEnd":
			var bar := holder.get_node_or_null("Bar") as Control
			CustomClubFormParts.place(node, Vector2(x0, y0 + CustomClubForm.ROW_H),
				Vector2(bar.size.x if bar != null
					else maxf(cw - CustomClubForm.VALUE_W - CustomClubForm.GAP, 1.0),
					CustomClubForm.END_H))
		elif node.name == "Switch":
			CustomClubFormParts.place(node, Vector2(x0, y0),
				Vector2(SwitchButton.WIDTH, CustomClubForm.ROW_H))
		elif node.name.begins_with("Seg"):
			_lay_seg(node, wide)


static func _lay_seg(node: Control, wide: float) -> void:
	var per := CustomClubForm.per_line_segments(wide)
	var at := int(node.name.trim_prefix("Seg"))
	var each := (wide - CustomClubForm.GAP * float(per - 1)) / float(per)
	var line := floorf(float(at) / float(per))
	CustomClubFormParts.place(node,
		Vector2(float(at % per) * (each + CustomClubForm.GAP),
			CustomClubForm.CAPTION_H + line * (CustomClubForm.ROW_H + CustomClubForm.GAP)),
		Vector2(each, CustomClubForm.ROW_H))


static func _nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return CustomClubForm.NUDGE_W
	return maxf(CustomClubForm.NUDGE_W, node.get_combined_minimum_size().x)
