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
			return _identity(draft)
		1:
			return _colours(draft)
		2:
			return _stadium(draft)
		3:
			return _stature(draft)
		4:
			return CustomClubSquadRows.rows(draft)
		5:
			return _style(draft)
		6:
			return _manager(draft)
		7:
			return _academy(draft)
	return _review(draft)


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


static func _identity(draft: CustomClubDraft) -> Array:
	var raw := draft.text_of("identity/nation")
	var shown := raw if draft.focus == "identity/nation" else MarketNationalities.label(raw)
	return [text(draft, "identity/name", "Name"), text(draft, "identity/short", "Short name"),
		text(draft, "identity/abbr", "Abbreviation"), text(draft, "identity/nickname", "Nickname"),
		text(draft, "identity/city", "City"),
		cycle(draft, "identity/nation", "Nation", nation_codes(), shown)]


static func _colours(draft: CustomClubDraft) -> Array:
	var colours: Dictionary = draft.club.get("colours", {})
	var auto: bool = not colours.has("dark")
	var out: Array = [colour(draft, "colours/primary", "Primary"),
		colour(draft, "colours/shorts", "Shorts"), colour(draft, "colours/gk", "Keeper"),
		picks(draft, "colours/pattern", "Badge pattern", CustomClubSchema.PATTERNS),
		toggle("act:auto", "Auto dark / light / text", auto)]
	if not auto:
		for key in CustomClubSchema.OPTIONAL_COLOUR_KEYS:
			out.append(colour(draft, "colours/" + key, str(key).capitalize()))
	var kits := CustomClubAwayKits.list(colours)
	out.append(head("AWAY KITS (%d/3)" % kits.size()))
	if kits.is_empty():
		out.append(note("Away kits are optional and played in order (Away 1 to 3) in away "
			+ "matches with automatic clash fallback."))
	for i in range(kits.size()):
		var kit: Dictionary = kits[i]
		var is_open := draft.away_open == i
		out.append({"kind": "away_kit", "index": i,
			"label": "AWAY %d · %s" % [i + 1, str(kit["pattern"]).capitalize()],
			"shirt": kit["shirt"], "shorts": kit["shorts"], "pattern": kit["pattern"],
			"expanded": is_open})
		if not is_open:
			continue
		out.append(colour(draft, "colours/away_kits/%d/shirt" % i, "Shirt"))
		out.append(colour(draft, "colours/away_kits/%d/shorts" % i, "Shorts"))
		out.append(picks(draft, "colours/away_kits/%d/pattern" % i, "Pattern",
			CustomClubSchema.PATTERNS))
		if CustomClubAwayKits.clashes_with_home(colours, kit):
			out.append(note(("Away %d shirt clashes with your home shirt. Matches wear the "
				+ "first configured away kit that does not clash.") % [i + 1]))
		var actions: Array = []
		if i > 0:
			actions.append({"id": "act:away_up:%d" % i, "label": "MOVE UP"})
		actions.append({"id": "act:away_remove:%d" % i, "label": "REMOVE AWAY KIT",
			"danger": true})
		actions.append({"id": "act:away_done:%d" % i, "label": "DONE"})
		out.append({"kind": "actions_row", "options": actions})
	if kits.size() < CustomClubAwayKits.MAX:
		out.append(action("act:away_add", "+ ADD AWAY KIT"))
	return out


static func _stadium(draft: CustomClubDraft) -> Array:
	return [text(draft, "stadium/name", "Stadium name"),
		stepper(draft, "stadium/capacity", "Capacity", CustomClubSchema.MIN_CAPACITY,
			CustomClubSchema.MAX_CAPACITY, 1000, true)]


static func _stature(draft: CustomClubDraft) -> Array:
	var names := {}
	for id in CustomClubStature.ids():
		names[id] = CustomClubStature.label(str(id))
	var stature := str(draft.club.get("stature", ""))
	var out: Array = []
	if draft.legacy_overrides_cleared:
		out.append(note("Saved finance overrides were cleared — set overrides when placing this "
			+ "club in a league or custom competition."))
	out.append(picks(draft, "stature", "Stature", CustomClubStature.ids(), names))
	out.append(note("Exact money and reputation scale to the league you place this club in "
		+ "(using its %s-seat stadium). Set overrides when placing the club."
		% WikiTeamFinance.thousands(int(draft.read("stadium/capacity")))))
	out.append(info("Revenue scale", "%.2f×" % CustomClubStature.revenue_scale(stature)))
	out.append(info("Wage budget", "%d%% of revenue" % roundi(
		MarketRules.number("wage", "budget_share", 0.55) * 100.0)))
	out.append(info("Opening cash", "%d%% of revenue + league prize" % roundi(
		float(MarketRules.section("finance").get("opening_cash_share", 0.15)) * 100.0)))
	out.append(info("Squad strength", "%d OVR" % CustomClubStature.strength(stature)))
	var grades := CustomClubStature.academy_defaults(stature)
	out.append(info("Academy defaults", "%d / %d / %d" % [int(grades["facilities"]),
		int(grades["coaching"]), int(grades["mentoring"])]))
	if draft.squad_kept_notice:
		out.append(note("Custom squad kept — open Step 5 (Squad) to regenerate at %s strength (%d)."
			% [CustomClubStature.label(stature), CustomClubStature.strength(stature)]))
	return out


static func _style(draft: CustomClubDraft) -> Array:
	var shapes: Array = Formations.catalogue_ids().duplicate()
	shapes.sort()
	var second := draft.text_of("tactics/second_formation")
	var out: Array = [cycle(draft, "tactics/formation", "Formation", shapes, "", false),
		cycle(draft, "tactics/second_formation", "Second formation", [""] + shapes,
			second if second != "" else "None", false)]
	var options: Array = []
	for id in CustomClubPresets.ORDER:
		options.append(option("act:style=" + str(id), CustomClubPresets.label(str(id)), false))
	out.append(segments("Style preset", options))
	for key in CustomClubSchema.STYLE_KEYS:
		out.append(slider("tactics/" + key, str(key).trim_prefix("style_").capitalize(),
			float(draft.read("tactics/" + key))))
	return out


static func _manager(draft: CustomClubDraft) -> Array:
	var raw := draft.text_of("manager/nation")
	var shown := raw if draft.focus == "manager/nation" else MarketNationalities.label(raw)
	var manager: Dictionary = draft.club.get("manager", {}) if draft.club.get("manager") is Dictionary \
		else {}
	var out: Array = [text(draft, "manager/name", "Name"),
		cycle(draft, "manager/nation", "Nation", nation_codes(), shown),
		{"kind": "date", "path": "manager/date_of_birth", "label": "Date of birth",
			"raw": draft.text_of("manager/date_of_birth"),
			"value": CustomClubDatePicker.trigger_text(draft.text_of("manager/date_of_birth"),
				true, CustomClubSquad.REFERENCE_DATE),
			"expanded": draft.date_open, "year_focused": draft.date_year_focus,
			"year_text": draft.date_year_text, "min_year": 1900, "max_year": 2008,
			"show_age": true, "ref_date": CustomClubSquad.REFERENCE_DATE}]
	var active := ManagerProfileCopy.preset_match(manager)
	var options: Array = []
	for id in CustomClubPresets.ORDER:
		options.append(option("act:manager=" + str(id), CustomClubPresets.label(str(id)),
			str(id) == active))
	out.append(segments("Personality preset", options))
	out.append(note(ManagerProfileCopy.explain("personality")))
	var status := ManagerProfileCopy.preset_status(manager)
	out.append(note(str(status["text"]), status["tone"]))
	out.append(picks(draft, "manager/mentality", "Mentality", CustomClubSchema.MENTALITIES))
	out.append(note(ManagerProfileCopy.explain("mentality")))
	var levers: Array = draft.read("manager/levers") if draft.read("manager/levers") is Array else []
	var chips: Array = []
	for lever in CustomClubSchema.LEVERS:
		chips.append(option("act:lever=" + str(lever), ManagerProfileCopy.lever_label(str(lever)),
			levers.has(lever)))
	out.append(segments("Levers", chips))
	out.append(note(ManagerProfileCopy.explain("levers")))
	for line in ManagerProfileCopy.lever_guide(levers):
		out.append(note(str(line["text"]), line["tone"]))
	for key in CustomClubSchema.PERSONALITY_KEYS:
		var ends: Array = ManagerProfileCopy.slider_ends(str(key))
		out.append(slider("manager/" + key, str(key).replace("_", " ").capitalize(),
			float(draft.read("manager/" + key)), 0.0, 1.0, str(ends[0]), str(ends[1])))
		out.append(note(ManagerProfileCopy.slider_note(str(key), manager)))
	out.append(text(draft, "manager/trait", "Trait"))
	out.append(note(ManagerProfileCopy.explain("trait")))
	return out


static func _academy(draft: CustomClubDraft) -> Array:
	var grades: Dictionary = draft.club.get("academy", {})
	var players: Array = draft.club.get("players", []) if draft.club.get("players") is Array else []
	var club_id := str(draft.club.get("id", ""))
	if club_id == "":
		club_id = "draft"
	var out: Array = []
	for key in CustomClubSchema.ACADEMY_KEYS:
		out.append(stepper(draft, "academy/" + key, str(key).capitalize(), 1, 5, 1, false,
			AcademyGradeEffects.wizard_value(grades, key)))
		out.append(note(AcademyGradeEffects.description(key)))
	out.append(head("EFFECT AT THESE GRADES"))
	for row in AcademyGradeEffects.effect_rows(grades, players, true, "", club_id):
		var effect: Dictionary = row
		out.append(info(str(effect["label"]), str(effect["value"])))
	out.append(note(AcademyGradeEffects.mentor_note(true)))
	out.append(head("WHAT THESE DON'T CHANGE"))
	out.append(note(AcademyGradeEffects.WHAT_CHANGES))
	return out


static func _review(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var out: Array = [info("Club", "%s (%s)" % [draft.text_of("identity/name"),
			draft.text_of("identity/abbr")]),
		info("Nation", MarketNationalities.label(draft.text_of("identity/nation"))),
		info("Stadium", "%s · %s seats" % [draft.text_of("stadium/name"),
			draft.text_of("stadium/capacity")]),
		info("Stature", CustomClubStature.label(str(club.get("stature", "")))),
		info("Squad", CustomClubsFlow.detail(club)),
		info("Away kits", CustomClubAwayKits.review_label(club.get("colours", {}))),
		info("Formation", draft.text_of("tactics/formation")),
		info("Manager", draft.text_of("manager/name")), head("CHECKLIST")]
	for i in range(CustomClubDraft.STEPS.size() - 1):
		var count := draft.errors_for(i).size()
		var line: String = "%s · ready" % CustomClubDraft.STEPS[i] if count == 0 else \
			"%s · %d to fix" % [CustomClubDraft.STEPS[i], count]
		out.append(note(line, &"ok" if count == 0 else &"danger"))
	return out
