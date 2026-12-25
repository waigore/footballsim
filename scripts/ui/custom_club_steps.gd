class_name CustomClubSteps
extends RefCounted

const PALETTE := ["#c8102e", "#e03a3e", "#f47a20", "#fdb913", "#ffffff", "#d9d9d6",
	"#141a1f", "#1d428a", "#6cabdd", "#00a650", "#1f7a4c", "#7a263a", "#5a2d82"]
static var _codes: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	var out := frame(draft)
	out.append_array(_body(draft))
	return out


static func frame(draft: CustomClubDraft) -> Array:
	var names := draft.steps()
	var out: Array = [head("%d · %s" % [draft.step + 1, str(names[draft.step]).to_upper()])]
	if draft.save_error != "":
		out.append(note(draft.save_error, &"danger"))
	if draft.step < names.size() - 1 and draft.step != 4:
		for line in draft.errors_for(draft.step):
			out.append(note(str(line), &"danger"))
	if draft.step == 4:
		for row in out:
			(row as Dictionary)["pin"] = true
	return out


static func _body(draft: CustomClubDraft) -> Array:
	match draft.step:
		0:
			return CustomClubStepSections.identity(draft)
		1:
			return CustomClubStepSections.colours(draft)
		2:
			return CustomClubStepSections.stadium(draft)
		3:
			return CustomClubStepSections.stature(draft)
		4:
			return CustomClubSquadRows.rows(draft)
		5:
			return CustomClubStepSections.style(draft)
		6:
			return CustomClubStepSections.manager(draft)
		7:
			return CustomClubStepSections.academy(draft)
	return CustomClubStepSections.review(draft)


static func nation_codes() -> Array:
	if not _codes.is_empty():
		return _codes
	for row in MarketNationalities.rows():
		var code := str((row as Dictionary).get("code", ""))
		if CustomClubSchema.nation_ok(code):
			_codes.append(code)
	return _codes


static func head(text: String) -> Dictionary:
	return {"kind": "head", "label": text}


static func note(text: String, tone: StringName = &"dim") -> Dictionary:
	return {"kind": "note", "label": text, "tone": tone}


static func text(draft: CustomClubDraft, path: String, label: String,
		placeholder: String = "") -> Dictionary:
	return {"kind": "text", "path": path, "label": label, "value": draft.text_of(path),
		"placeholder": placeholder, "focused": draft.focus == path}


static func cycle(draft: CustomClubDraft, path: String, label: String, choices: Array,
		shown: String = "", editable: bool = true) -> Dictionary:
	var value := draft.text_of(path)
	return {"kind": "cycle", "path": path, "label": label, "choices": choices,
		"value": shown if shown != "" else value, "editable": editable,
		"focused": draft.focus == path}


static func colour(draft: CustomClubDraft, path: String, label: String) -> Dictionary:
	var value := draft.text_of(path)
	var normal := ColourPickerPanel.normal_hex(value)
	return {"kind": "colour", "path": path, "label": label,
		"value": normal if normal != "" else value,
		"expanded": draft.colour_open == path,
		"hex_focused": draft.colour_hex_path == path,
		"hex_text": draft.colour_hex_text, "hue": draft.colour_hue}


static func segments(label: String, options: Array) -> Dictionary:
	return {"kind": "segments", "label": label, "options": options}


static func option(id: String, label: String, chosen: bool) -> Dictionary:
	return {"id": id, "label": label, "chosen": chosen}


static func picks(draft: CustomClubDraft, path: String, label: String, values: Array,
		names: Dictionary = {}) -> Dictionary:
	var options: Array = []
	for value in values:
		options.append(option("pick:%s=%s" % [path, value], str(names.get(value,
			str(value).capitalize())), draft.text_of(path) == str(value)))
	return segments(label, options)


static func stepper(draft: CustomClubDraft, path: String, label: String, low: int, high: int,
		step: int = 1, editable: bool = false, shown: String = "") -> Dictionary:
	return {"kind": "stepper", "path": path, "label": label,
		"value": shown if shown != "" else draft.text_of(path),
		"low": low, "high": high, "step": step, "editable": editable,
		"focused": draft.focus == path}


static func slider(path: String, label: String, value: float, low: float = 0.0,
		high: float = 1.0, low_text: String = "", high_text: String = "") -> Dictionary:
	var unit := clampf((value - low) / maxf(high - low, 0.001), 0.0, 1.0)
	var shown: String = "%d" % roundi(value) if high > 1.0 else "%.2f" % value
	return {"kind": "slider", "path": path, "label": label, "unit": unit, "value": shown,
		"low": low, "high": high, "low_text": low_text, "high_text": high_text}


static func toggle(id: String, label: String, on: bool) -> Dictionary:
	return {"kind": "toggle", "id": id, "label": label, "on": on}


static func info(label: String, value: String) -> Dictionary:
	return {"kind": "info", "label": label, "value": value}


static func action(id: String, label: String, danger: bool = false) -> Dictionary:
	return {"kind": "action", "id": id, "label": label, "danger": danger}
