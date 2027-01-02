class_name StyleProfileLive
extends RefCounted


static func track(form: CustomClubForm, draft: CustomClubDraft, path: String, unit: float) -> void:
	var rows: Array = form.rows
	var row := CustomClubActions.find(rows, path)
	CustomClubActions.track(draft, row, unit)
	if row.is_empty():
		return
	var bar := form.sliders.get(path) as VolumeSlider
	if bar != null:
		bar.set_value(unit)
	var raw: Variant = draft.read(path)
	var value := float(raw) if raw != null else unit
	var text := _tag(path, value)
	if text == "":
		return
	row["value"] = text
	var at := rows.find(row)
	if at < 0 or at >= form._holders.size():
		return
	var label := (form._holders[at] as Control).get_node_or_null("Value") as Label
	var tag_changed := false
	if label != null and label.text != text:
		label.text = text
		tag_changed = true
	var changed := false
	if path.begins_with("tactics/style_"):
		changed = _sync_style(form, draft, path)
	elif path.begins_with("manager/"):
		changed = _sync_manager(form, draft, path)
	if tag_changed or changed:
		form.settle()


static func _tag(path: String, value: float) -> String:
	if path.begins_with("tactics/style_"):
		return StyleProfileCopy.tag(path.trim_prefix("tactics/"), value)
	if path.begins_with("manager/"):
		return ManagerProfileCopy.tag(path.trim_prefix("manager/"), value)
	return ""


static func _sync_style(form: CustomClubForm, draft: CustomClubDraft, path: String) -> bool:
	var rows: Array = form.rows
	var active := StyleProfileCopy.preset_match(draft)
	for id in CustomClubPresets.ORDER:
		var seg := form.doors.get("act:style=" + str(id)) as SegmentButton
		if seg != null and seg.chosen != (str(id) == active):
			seg.setup(CustomClubPresets.label(str(id)), str(id) == active)
	var status := StyleProfileCopy.preset_status(draft)
	var changed := false
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var text := ""
		var tone: StringName = &"dim"
		if str(row.get("note_for", "")) == path:
			text = StyleProfileCopy.slider_note(path.trim_prefix("tactics/"), draft)
		elif str(row.get("status_id", "")) == "style_preset":
			text = str(status["text"])
			tone = status["tone"]
		else:
			continue
		if str(row.get("label", "")) == text and row.get("tone", &"dim") == tone:
			continue
		row["label"] = text
		row["tone"] = tone
		var note := (form._holders[i] as Control).get_node_or_null("Note") as Label
		if note != null:
			note.text = text
			note.set_meta("wrap_text", text)
			note.add_theme_color_override("font_color", UiTheme.color(tone))
		changed = true
	return changed


static func _sync_manager(form: CustomClubForm, draft: CustomClubDraft, path: String) -> bool:
	var manager: Dictionary = draft.club.get("manager", {}) \
		if draft.club.get("manager") is Dictionary else {}
	var changed := false
	for i in range(form.rows.size()):
		var row: Dictionary = form.rows[i]
		if str(row.get("note_for", "")) != path:
			continue
		var text := ManagerProfileCopy.slider_note(path.trim_prefix("manager/"), manager)
		if str(row.get("label", "")) == text:
			continue
		row["label"] = text
		var note := (form._holders[i] as Control).get_node_or_null("Note") as Label
		if note != null:
			note.text = text
			note.set_meta("wrap_text", text)
		changed = true
	return changed
