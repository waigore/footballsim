class_name LeagueWizardCustoms
extends RefCounted


const CAPTION_SIZE := 10
const LINE_SIZE := 10
const BLOCK_GAP := 6.0
const SEC_GAP := 10.0


static func decorate(_screen: Object, view: Dictionary) -> void:
	var lib := CustomCompetitionSetup.library()
	var data := CustomCompetitionSetup.offers(lib)
	var floors: Dictionary = view.get("floors", {})
	var replacements := CustomCompetitionSetup.refs(view.get("replacements", []))
	var customs := CustomCompetitionSetup.refs(view.get("customs", []))
	view["floor_options"] = CustomCompetitionSetup.floor_options_map(lib, data)
	view["custom_section"] = entries(lib, data, replacements, customs)
	var checked := CustomCompetitionSetup.review(floors, replacements, customs, lib, data)
	var errors: Array = []
	for raw in (checked.get("errors", []) as Array):
		var line := str(raw)
		if line != "" and not errors.has(line):
			errors.append(line)
	var warnings: Array = []
	for raw2 in (checked.get("warnings", []) as Array):
		var line2 := str(raw2)
		if line2 != "" and not warnings.has(line2) and not errors.has(line2):
			warnings.append(line2)
	view["custom_errors"] = errors
	view["custom_warnings"] = warnings


static func entries(lib: Dictionary, data: Dictionary, replacements: Array,
		customs: Array) -> Array:
	var out: Array = []
	var ctx := CustomCompetitionSchema.context({"library": lib})
	for country in LeagueTiers.countries():
		for raw in (data["replacements"].get(str(country), []) as Array):
			var info: Dictionary = data["info"][str(raw)]
			var doc: Dictionary = lib[str(raw)]
			var target := str(info.get("target", ""))
			var ref := CustomCompetitionSetup.ref_for(str(raw))
			var label := "REPLACE %s · %s" % [LeagueFloors.competition_label(target),
				CustomCompetitionSetup.title(doc).to_upper()]
			out.append({"id": "wreplace:" + str(raw), "ref": ref, "action": "replace",
				"label": label, "reason": CustomCompetitionsFlow.summary(doc, ctx).to_upper(),
				"selected": replacements.has(ref)})
	for raw2 in (data["custom"] as Array):
		var doc2: Dictionary = lib[str(raw2)]
		var ref2 := CustomCompetitionSetup.ref_for(str(raw2))
		out.append({"id": "wcustom:" + str(raw2), "ref": ref2, "action": "custom",
			"label": CustomCompetitionSetup.title(doc2).to_upper(),
			"reason": CustomCompetitionsFlow.summary(doc2, ctx).to_upper(),
			"selected": customs.has(ref2)})
	return out


static func layout(view: Dictionary, x: float, y: float, room: float,
		touch: bool) -> Dictionary:
	var items: Array = []
	var entries_list: Array = view.get("custom_section", [])
	var errors: Array = view.get("custom_errors", [])
	var warnings: Array = view.get("custom_warnings", [])
	if entries_list.is_empty() and errors.is_empty() and warnings.is_empty():
		return {"items": items, "y": y}
	var head_h := LeagueWizardNations.head_h()
	items.append({"id": "", "kind": "caption", "label": "CUSTOM COMPETITIONS",
		"rect": Rect2(x, y, room, head_h)})
	y += head_h + LeagueWizardNations.HEAD_GAP
	if not entries_list.is_empty():
		var cols := LeagueWizardNations.columns(room, LeagueWizardNations.ROW_MIN)
		var cell_w := LeagueWizardNations.row_width(room, cols)
		var row_h := LeagueWizardNations.nation_row_h(touch)
		for i in range(entries_list.size()):
			var entry: Dictionary = entries_list[i]
			var row := int(i / cols)
			var col := i % cols
			items.append({"id": str(entry["id"]), "kind": "tick",
				"label": str(entry["label"]), "reason": str(entry["reason"]),
				"selected": bool(entry["selected"]),
				"rect": Rect2(x + float(col) * (cell_w + LeagueWizardNations.GUTTER),
					y + float(row) * (row_h + LeagueWizardNations.ROW_GAP), cell_w, row_h)})
		var rows := int(ceil(float(entries_list.size()) / float(cols)))
		y += float(rows) * row_h + float(maxi(rows - 1, 0)) * LeagueWizardNations.ROW_GAP
	var lines: Array = []
	for raw in errors:
		for line in wrap_lines("! " + str(raw), room, LINE_SIZE):
			lines.append({"text": str(line), "tone": "danger"})
	for raw2 in warnings:
		for line2 in wrap_lines("i " + str(raw2), room, LINE_SIZE):
			lines.append({"text": str(line2), "tone": "gold"})
	var line_h := float(ChromeDensity.read_size(LINE_SIZE)) * 1.4 + 2.0
	for row2 in lines:
		items.append({"id": "", "kind": "inline", "label": str(row2["text"]),
			"tone": str(row2["tone"]), "rect": Rect2(x, y, room, line_h)})
		y += line_h
	if not lines.is_empty():
		y += BLOCK_GAP
	return {"items": items, "y": y + SEC_GAP - LeagueWizardNations.HEAD_GAP}


static func wrap_lines(text: String, room: float, size: int) -> Array:
	var out: Array = []
	var font := UiTheme.bold()
	var current := ""
	for word in text.split(" ", false):
		var candidate := str(word) if current == "" else current + " " + str(word)
		var width := font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if width <= room or current == "":
			current = candidate
		else:
			out.append(current)
			current = str(word)
	if current != "":
		out.append(current)
	if out.is_empty():
		return [""]
	return out
