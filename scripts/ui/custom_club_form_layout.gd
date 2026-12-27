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
		var lines := ceili(float(count) / float(CustomClubFormRows.per_line_segments(wide)))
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
	var extra: float = 0.0
	if kind == "slider" and (str(row.get("low_text", "")) != ""
			or str(row.get("high_text", "")) != ""):
		extra = CustomClubFormRows.END_H
	if CustomClubFormRows.LABELLED.has(kind) and form.narrow():
		return CustomClubForm.CAPTION_H + CustomClubForm.ROW_H + extra
	return CustomClubForm.ROW_H + extra


static func lay_row(form: CustomClubForm, holder: Control, row: Dictionary, wide: float,
		tall: float) -> void:
	CustomClubFormRows.lay_row(holder, row, wide, tall, form.narrow())
