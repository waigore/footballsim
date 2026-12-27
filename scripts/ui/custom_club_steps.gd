class_name CustomClubSteps
extends RefCounted

static var _codes: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	var out := CustomWizardRows.frame(draft)
	out.append_array(_body(draft))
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


static func _identity(draft: CustomClubDraft) -> Array:
	return [CustomWizardRows.text(draft, "identity/name", "Name"),
		CustomWizardRows.note("Required. The club's full name, shown on club pages, news and honours."),
		CustomWizardRows.text(draft, "identity/short", "Short name"),
		CustomWizardRows.note("Required. A shorter name used in league tables, fixtures and headlines."),
		CustomWizardRows.text(draft, "identity/abbr", "Abbreviation"),
		CustomWizardRows.note("Required. 2 to 4 capital letters, shown on the badge and in match scores."),
		CustomWizardRows.text(draft, "identity/nickname", "Nickname",
			"Optional, e.g. The Wanderers"),
		CustomWizardRows.note("Optional. A friendly name used on club pages and in commentary."),
		CustomWizardRows.text(draft, "identity/city", "City", "Optional, e.g. Bristol"),
		CustomWizardRows.note("Optional. The home city shown on the club profile."),
		CustomWizardRows.nation(draft, "identity/nation"),
		CustomWizardRows.note("Required. The club's home country. It sets the default country "
			+ "and the name pool for about 70% of the squad when the squad is generated or "
			+ "regenerated.")]


static func _colours(draft: CustomClubDraft) -> Array:
	var colours: Dictionary = draft.club.get("colours", {})
	var auto: bool = not colours.has("dark")
	var out: Array = [CustomWizardRows.colour(draft, "colours/primary", "Primary"),
		CustomWizardRows.colour(draft, "colours/shorts", "Shorts"),
		CustomWizardRows.colour(draft, "colours/gk", "Keeper"),
		CustomWizardRows.picks(draft, "colours/pattern", "Badge pattern", CustomClubSchema.PATTERNS),
		CustomWizardRows.toggle("act:auto", "Auto dark / light / text", auto)]
	if not auto:
		for key in CustomClubSchema.OPTIONAL_COLOUR_KEYS:
			out.append(CustomWizardRows.colour(draft, "colours/" + key, str(key).capitalize()))
	var kits := CustomClubAwayKits.list(colours)
	out.append(CustomWizardRows.head("AWAY KITS (%d/3)" % kits.size()))
	if kits.is_empty():
		out.append(CustomWizardRows.note(
			"Away kits are optional and played in order (Away 1 to 3) in away "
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
		out.append(CustomWizardRows.colour(draft, "colours/away_kits/%d/shirt" % i, "Shirt"))
		out.append(CustomWizardRows.colour(draft, "colours/away_kits/%d/shorts" % i, "Shorts"))
		out.append(CustomWizardRows.picks(draft, "colours/away_kits/%d/pattern" % i, "Pattern",
			CustomClubSchema.PATTERNS))
		if CustomClubAwayKits.clashes_with_home(colours, kit):
			out.append(CustomWizardRows.note(("Away %d shirt clashes with your home shirt. Matches wear the "
				+ "first configured away kit that does not clash.") % [i + 1]))
		var actions: Array = []
		if i > 0:
			actions.append({"id": "act:away_up:%d" % i, "label": "MOVE UP"})
		actions.append({"id": "act:away_remove:%d" % i, "label": "REMOVE AWAY KIT",
			"danger": true})
		actions.append({"id": "act:away_done:%d" % i, "label": "DONE"})
		out.append({"kind": "actions_row", "options": actions})
	if kits.size() < CustomClubAwayKits.MAX:
		out.append(CustomWizardRows.action("act:away_add", "+ ADD AWAY KIT"))
	return out


static func _stadium(draft: CustomClubDraft) -> Array:
	return [CustomWizardRows.text(draft, "stadium/name", "Stadium name"),
		CustomWizardRows.stepper(draft, "stadium/capacity", "Capacity", CustomClubSchema.MIN_CAPACITY,
			CustomClubSchema.MAX_CAPACITY, 1000, true)]


static func _stature(draft: CustomClubDraft) -> Array:
	var names := {}
	for id in CustomClubStature.ids():
		names[id] = CustomClubStature.label(str(id))
	var stature := str(draft.club.get("stature", ""))
	var out: Array = []
	if draft.legacy_overrides_cleared:
		out.append(CustomWizardRows.note(
			"Saved finance overrides were cleared — set overrides when placing this "
			+ "club in a league or custom competition."))
	out.append(CustomWizardRows.picks(draft, "stature", "Stature", CustomClubStature.ids(), names))
	out.append(CustomWizardRows.note(
		"Exact money and reputation scale to the league you place this club in "
		+ "(using its %s-seat stadium). Set overrides when placing the club."
		% WikiTeamFinance.thousands(int(draft.read("stadium/capacity")))))
	out.append(CustomWizardRows.info("Revenue scale",
		"%.2f×" % CustomClubStature.revenue_scale(stature)))
	out.append(CustomWizardRows.info("Wage budget", "%d%% of revenue" % roundi(
		MarketRules.number("wage", "budget_share", 0.55) * 100.0)))
	out.append(CustomWizardRows.info("Opening cash", "%d%% of revenue + league prize" % roundi(
		float(MarketRules.section("finance").get("opening_cash_share", 0.15)) * 100.0)))
	out.append(CustomWizardRows.info("Squad strength",
		"%d OVR" % CustomClubStature.strength(stature)))
	var grades := CustomClubStature.academy_defaults(stature)
	out.append(CustomWizardRows.info("Academy defaults", "%d / %d / %d" % [int(grades["facilities"]),
		int(grades["coaching"]), int(grades["mentoring"])]))
	if draft.squad_kept_notice:
		out.append(CustomWizardRows.note(
			"Custom squad kept — open Step 5 (Squad) to regenerate at %s strength (%d)."
			% [CustomClubStature.label(stature), CustomClubStature.strength(stature)]))
	return out


static func _style(draft: CustomClubDraft) -> Array:
	var shapes: Array = Formations.catalogue_ids().duplicate()
	shapes.sort()
	var second := draft.text_of("tactics/second_formation")
	var out: Array = [CustomWizardRows.cycle(draft, "tactics/formation", "Formation", shapes,
			"", false),
		CustomWizardRows.note(StyleProfileCopy.explain("formation")),
		CustomWizardRows.cycle(draft, "tactics/second_formation", "Second formation",
			[""] + shapes, second if second != "" else "None", false),
		CustomWizardRows.note(StyleProfileCopy.explain("second_formation"))]
	var active := StyleProfileCopy.preset_match(draft)
	var options: Array = []
	for id in CustomClubPresets.ORDER:
		options.append(CustomWizardRows.option("act:style=" + str(id),
			CustomClubPresets.label(str(id)), str(id) == active))
	out.append(CustomWizardRows.segments("Style preset", options))
	out.append(CustomWizardRows.note(StyleProfileCopy.explain("preset")))
	var status := StyleProfileCopy.preset_status(draft)
	out.append(CustomWizardRows.note(str(status["text"]), status["tone"]))
	for raw_key in CustomClubSchema.STYLE_KEYS:
		var style_key := str(raw_key)
		var key := style_key.trim_prefix("style_")
		var value := float(draft.read("tactics/" + style_key))
		var ends := StyleProfileCopy.slider_ends(key)
		out.append(CustomWizardRows.slider("tactics/" + style_key, key.capitalize(), value,
			0.0, 1.0, str(ends[0]), str(ends[1]), StyleProfileCopy.tag(key, value)))
		out.append(CustomWizardRows.note(StyleProfileCopy.slider_note(key, draft)))
	return out


static func _manager(draft: CustomClubDraft) -> Array:
	var manager: Dictionary = draft.club.get("manager", {}) if draft.club.get("manager") is Dictionary \
		else {}
	var out: Array = [CustomWizardRows.text(draft, "manager/name", "Name"),
		CustomWizardRows.nation(draft, "manager/nation"),
		{"kind": "date", "path": "manager/date_of_birth", "label": "Date of birth",
			"raw": draft.text_of("manager/date_of_birth"),
			"value": CustomClubDatePickerActions.trigger_text(
				draft.text_of("manager/date_of_birth"), true, CustomClubSquad.REFERENCE_DATE),
			"expanded": draft.date_open, "year_focused": draft.date_year_focus,
			"year_text": draft.date_year_text, "min_year": 1900, "max_year": 2008,
			"show_age": true, "ref_date": CustomClubSquad.REFERENCE_DATE}]
	var active := ManagerProfileCopy.preset_match(manager)
	var options: Array = []
	for id in CustomClubPresets.ORDER:
		options.append(CustomWizardRows.option("act:manager=" + str(id), CustomClubPresets.label(str(id)),
			str(id) == active))
	out.append(CustomWizardRows.segments("Personality preset", options))
	out.append(CustomWizardRows.note(ManagerProfileCopy.explain("personality")))
	var status := ManagerProfileCopy.preset_status(manager)
	out.append(CustomWizardRows.note(str(status["text"]), status["tone"]))
	out.append(CustomWizardRows.picks(draft, "manager/mentality", "Mentality",
		CustomClubSchema.MENTALITIES))
	out.append(CustomWizardRows.note(ManagerProfileCopy.explain("mentality")))
	var levers: Array = draft.read("manager/levers") if draft.read("manager/levers") is Array else []
	var chips: Array = []
	for lever in CustomClubSchema.LEVERS:
		chips.append(CustomWizardRows.option("act:lever=" + str(lever),
			ManagerProfileCopy.lever_label(str(lever)), levers.has(lever)))
	out.append(CustomWizardRows.segments("Levers", chips))
	out.append(CustomWizardRows.note(ManagerProfileCopy.explain("levers")))
	for line in ManagerProfileCopy.lever_guide(levers):
		out.append(CustomWizardRows.note(str(line["text"]), line["tone"]))
	for key in CustomClubSchema.PERSONALITY_KEYS:
		var copy_key := str(key)
		var ends: Array = ManagerProfileCopy.slider_ends(copy_key)
		var value := float(draft.read("manager/" + copy_key))
		out.append(CustomWizardRows.slider("manager/" + copy_key,
			copy_key.replace("_", " ").capitalize(), value, 0.0, 1.0, str(ends[0]), str(ends[1]),
			ManagerProfileCopy.tag(copy_key, value)))
		out.append(CustomWizardRows.note(ManagerProfileCopy.slider_note(copy_key, manager)))
	out.append(CustomWizardRows.text(draft, "manager/trait", "Trait"))
	out.append(CustomWizardRows.note(ManagerProfileCopy.explain("trait")))
	return out


static func track(draft: CustomClubDraft, form: CustomClubForm, path: String,
		p: Vector2) -> void:
	var bar := form.sliders.get(path, null) as VolumeSlider
	if bar == null:
		return
	var bounds := bar.bar_rect()
	var unit := clampf((p.x - bounds.position.x) / maxf(bounds.size.x, 1.0), 0.0, 1.0)
	CustomClubActions.track(draft, CustomClubActions.find(form.rows, path), unit)
	bar.set_value(unit)
	sync_live(draft, form, path)


static func sync_live(draft: CustomClubDraft, form: CustomClubForm, path: String) -> void:
	if form == null:
		return
	var slider_at := -1
	for i in range(form.rows.size()):
		var row: Dictionary = form.rows[i]
		if str(row.get("kind", "")) == "slider" and str(row.get("path", "")) == path:
			slider_at = i
			break
	if slider_at < 0:
		return
	var style_side := path.begins_with("tactics/style_")
	var manager_side := path.begins_with("manager/")
	if not style_side and not manager_side:
		return
	var value := float(draft.read(path))
	var tag_text := ""
	var note_text := ""
	if style_side:
		var style_key := path.trim_prefix("tactics/style_")
		tag_text = StyleProfileCopy.tag(style_key, value)
		note_text = StyleProfileCopy.slider_note(style_key, draft)
	else:
		var manager_key := path.trim_prefix("manager/")
		var manager: Dictionary = draft.club.get("manager", {}) \
			if draft.club.get("manager") is Dictionary else {}
		tag_text = ManagerProfileCopy.tag(manager_key, value)
		note_text = ManagerProfileCopy.slider_note(manager_key, manager)
	(form.rows[slider_at] as Dictionary)["value"] = tag_text
	var value_label := (form._holders[slider_at] as Control).get_node_or_null("Value") as Label
	if value_label != null:
		value_label.text = tag_text
	_note_set(form, slider_at + 1, note_text, &"")
	_preset_sync(draft, form, style_side)
	form.settle()


static func _preset_sync(draft: CustomClubDraft, form: CustomClubForm, style_side: bool) -> void:
	var label_text := "Style preset" if style_side else "Personality preset"
	var verb := "style" if style_side else "manager"
	var active := ""
	var status: Dictionary = {}
	if style_side:
		active = StyleProfileCopy.preset_match(draft)
		status = StyleProfileCopy.preset_status(draft)
	else:
		var manager: Dictionary = draft.club.get("manager", {}) \
			if draft.club.get("manager") is Dictionary else {}
		active = ManagerProfileCopy.preset_match(manager)
		status = ManagerProfileCopy.preset_status(manager)
	var at := -1
	for i in range(form.rows.size()):
		var row: Dictionary = form.rows[i]
		if str(row.get("kind", "")) == "segments" and str(row.get("label", "")) == label_text:
			at = i
			break
	if at < 0:
		return
	for raw in (form.rows[at] as Dictionary).get("options", []):
		var spec: Dictionary = raw
		var chosen: bool = str(spec["id"]) == "act:%s=%s" % [verb, active]
		spec["chosen"] = chosen
		var seg := form.doors.get(str(spec["id"]), null) as SegmentButton
		if seg != null:
			seg.setup(str(spec["label"]), chosen)
	_note_set(form, at + 2, str(status["text"]), status["tone"])


static func _note_set(form: CustomClubForm, index: int, text: String,
		tone: StringName) -> void:
	if text == "" or index < 0 or index >= form.rows.size():
		return
	var row: Dictionary = form.rows[index]
	if str(row.get("kind", "")) != "note":
		return
	row["label"] = text
	if tone != &"":
		row["tone"] = tone
	var label := (form._holders[index] as Control).get_node_or_null("Note") as Label
	if label == null:
		return
	label.text = text
	label.set_meta("wrap_text", text)
	if tone != &"":
		label.add_theme_color_override("font_color", UiTheme.color(tone))


static func _academy(draft: CustomClubDraft) -> Array:
	var grades: Dictionary = draft.club.get("academy", {})
	var players: Array = draft.club.get("players", []) if draft.club.get("players") is Array else []
	var club_id := str(draft.club.get("id", ""))
	if club_id == "":
		club_id = "draft"
	var out: Array = []
	for key in CustomClubSchema.ACADEMY_KEYS:
		out.append(CustomWizardRows.stepper(draft, "academy/" + key, str(key).capitalize(), 1, 5,
			1, false, AcademyGradeEffects.wizard_value(grades, key)))
		out.append(CustomWizardRows.note(AcademyGradeEffects.description(key)))
	out.append(CustomWizardRows.head("EFFECT AT THESE GRADES"))
	for row in AcademyGradeEffects.effect_rows(grades, players, true, "", club_id):
		var effect: Dictionary = row
		out.append(CustomWizardRows.info(str(effect["label"]), str(effect["value"])))
	out.append(CustomWizardRows.note(AcademyGradeEffects.mentor_note(true)))
	out.append(CustomWizardRows.head("WHAT THESE DON'T CHANGE"))
	out.append(CustomWizardRows.note(AcademyGradeEffects.WHAT_CHANGES))
	return out


static func _review(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var out: Array = [CustomWizardRows.info("Club", "%s (%s)" % [draft.text_of("identity/name"),
			draft.text_of("identity/abbr")]),
		CustomWizardRows.info("Nation", MarketNationalities.label(draft.text_of("identity/nation"))),
		CustomWizardRows.info("Stadium", "%s · %s seats" % [draft.text_of("stadium/name"),
			draft.text_of("stadium/capacity")]),
		CustomWizardRows.info("Stature", CustomClubStature.label(str(club.get("stature", "")))),
		CustomWizardRows.info("Squad", CustomClubsFlow.detail(club)),
		CustomWizardRows.info("Away kits", CustomClubAwayKits.review_label(club.get("colours", {}))),
		CustomWizardRows.info("Formation", draft.text_of("tactics/formation")),
		CustomWizardRows.info("Manager", draft.text_of("manager/name")),
		CustomWizardRows.head("CHECKLIST")]
	for i in range(CustomClubDraft.STEPS.size() - 1):
		var count := draft.errors_for(i).size()
		var line: String = "%s · ready" % CustomClubDraft.STEPS[i] if count == 0 else \
			"%s · %d to fix" % [CustomClubDraft.STEPS[i], count]
		out.append(CustomWizardRows.note(line, &"ok" if count == 0 else &"danger"))
	return out
