class_name CustomClubFormLayout
extends RefCounted

const ROW_H := CustomClubFormRows.ROW_H
const GAP := CustomClubFormRows.GAP
const LABEL_SHARE := CustomClubFormRows.LABEL_SHARE
const NARROW := 420.0
const CAPTION_H := CustomClubFormRows.CAPTION_H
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
		return CustomClubFormParts.note_height(str(row["label"]), wide, view.theme)
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(CustomClubFormRows.per_line_segments(wide)))
		return CAPTION_H + float(lines) * (ROW_H + GAP) - GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row",
			"inspector_bar"]:
		return ROW_H
	if kind == "info":
		return CustomClubFormParts.info_height(str(row["value"]), wide, view.narrow(),
			LABEL_SHARE, ROW_H, CAPTION_H)
	if kind == "colour":
		return (CAPTION_H if view.narrow() else 0.0) \
			+ ColourPickerPanel.row_height(row, view.narrow())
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
	return CustomClubFormRows.per_line_segments(wide)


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
		CustomClubFormRows.lay_row(holder, row, wide, tall, view.narrow())
	view._pin_h = pin_y if pin_mode else 0.0
	view._scroll_clip.position = Vector2(0.0, view._pin_h)
	view._scroll_clip.size = Vector2(wide, maxf(view.size.y - view._pin_h, 1.0))
	view._content_h = view._pin_h + scroll_bottom
	view.scroll = clampf(view.scroll, 0.0, view.max_scroll())
	view._shift()
