class_name CustomClubStepPages
extends RefCounted


static func rows(draft: CustomClubDraft) -> Array:
	var out := CustomClubSteps.frame(draft)
	out.append_array(_body(draft))
	return out


static func _body(draft: CustomClubDraft) -> Array:
	match draft.step:
		0:
			return identity(draft)
		1:
			return colours(draft)
		2:
			return stadium(draft)
		3:
			return stature(draft)
		4:
			return CustomClubSquadRows.rows(draft)
		5:
			return style(draft)
		6:
			return manager(draft)
		7:
			return academy(draft)
	return review(draft)


static func identity(draft: CustomClubDraft) -> Array:
	var raw := draft.text_of("identity/nation")
	var shown := raw if draft.focus == "identity/nation" else MarketNationalities.label(raw)
	return [CustomClubSteps.text(draft, "identity/name", "Name"),
		CustomClubSteps.text(draft, "identity/short", "Short name"),
		CustomClubSteps.text(draft, "identity/abbr", "Abbreviation"),
		CustomClubSteps.text(draft, "identity/nickname", "Nickname"),
		CustomClubSteps.text(draft, "identity/city", "City"),
		CustomClubSteps.cycle(draft, "identity/nation", "Nation",
			CustomClubSteps.nation_codes(), shown)]


static func colours(draft: CustomClubDraft) -> Array:
	var colours: Dictionary = draft.club.get("colours", {})
	var auto: bool = not colours.has("dark")
	var out: Array = [CustomClubSteps.colour(draft, "colours/primary", "Primary"),
		CustomClubSteps.colour(draft, "colours/shorts", "Shorts"),
		CustomClubSteps.colour(draft, "colours/gk", "Keeper"),
		CustomClubSteps.picks(draft, "colours/pattern", "Badge pattern", CustomClubSchema.PATTERNS),
		CustomClubSteps.toggle("act:auto", "Auto dark / light / text", auto)]
	if not auto:
		for key in CustomClubSchema.OPTIONAL_COLOUR_KEYS:
			out.append(CustomClubSteps.colour(draft, "colours/" + key, str(key).capitalize()))
	var kits := CustomClubAwayKits.list(colours)
	out.append(CustomClubSteps.head("AWAY KITS (%d/3)" % kits.size()))
	if kits.is_empty():
		out.append(CustomClubSteps.note("Away kits are optional and played in order (Away 1 to 3) "
			+ "in away matches with automatic clash fallback."))
	for i in range(kits.size()):
		var kit: Dictionary = kits[i]
		var is_open := draft.away_open == i
		out.append({"kind": "away_kit", "index": i,
			"label": "AWAY %d · %s" % [i + 1, str(kit["pattern"]).capitalize()],
			"shirt": kit["shirt"], "shorts": kit["shorts"], "pattern": kit["pattern"],
			"expanded": is_open})
		if not is_open:
			continue
		out.append(CustomClubSteps.colour(draft, "colours/away_kits/%d/shirt" % i, "Shirt"))
		out.append(CustomClubSteps.colour(draft, "colours/away_kits/%d/shorts" % i, "Shorts"))
		out.append(CustomClubSteps.picks(draft, "colours/away_kits/%d/pattern" % i, "Pattern",
			CustomClubSchema.PATTERNS))
		if CustomClubAwayKits.clashes_with_home(colours, kit):
			out.append(CustomClubSteps.note(("Away %d shirt clashes with your home shirt. Matches "
				+ "wear the first configured away kit that does not clash.") % [i + 1]))
		var actions: Array = []
		if i > 0:
			actions.append({"id": "act:away_up:%d" % i, "label": "MOVE UP"})
		actions.append({"id": "act:away_remove:%d" % i, "label": "REMOVE AWAY KIT",
			"danger": true})
		actions.append({"id": "act:away_done:%d" % i, "label": "DONE"})
		out.append({"kind": "actions_row", "options": actions})
	if kits.size() < CustomClubAwayKits.MAX:
		out.append(CustomClubSteps.action("act:away_add", "+ ADD AWAY KIT"))
	return out


static func stadium(draft: CustomClubDraft) -> Array:
	return [CustomClubSteps.text(draft, "stadium/name", "Stadium name"),
		CustomClubSteps.stepper(draft, "stadium/capacity", "Capacity",
			CustomClubSchema.MIN_CAPACITY, CustomClubSchema.MAX_CAPACITY, 1000, true)]


static func stature(draft: CustomClubDraft) -> Array:
	var names := {}
	for id in CustomClubStature.ids():
		names[id] = CustomClubStature.label(str(id))
	var chosen := str(draft.club.get("stature", ""))
	var out: Array = []
	if draft.legacy_overrides_cleared:
		out.append(CustomClubSteps.note("Saved finance overrides were cleared — set overrides "
			+ "when placing this club in a league or custom competition."))
	out.append(CustomClubSteps.picks(draft, "stature", "Stature", CustomClubStature.ids(), names))
	out.append(CustomClubSteps.note("Exact money and reputation scale to the league you place "
		+ "this club in (using its %s-seat stadium). Set overrides when placing the club."
		% WikiTeamFinance.thousands(int(draft.read("stadium/capacity")))))
	out.append(CustomClubSteps.info("Revenue scale", "%.2f×"
		% CustomClubStature.revenue_scale(chosen)))
	out.append(CustomClubSteps.info("Wage budget", "%d%% of revenue" % roundi(
		MarketRules.number("wage", "budget_share", 0.55) * 100.0)))
	out.append(CustomClubSteps.info("Opening cash", "%d%% of revenue + league prize" % roundi(
		float(MarketRules.section("finance").get("opening_cash_share", 0.15)) * 100.0)))
	out.append(CustomClubSteps.info("Squad strength", "%d OVR"
		% CustomClubStature.strength(chosen)))
	var grades := CustomClubStature.academy_defaults(chosen)
	out.append(CustomClubSteps.info("Academy defaults", "%d / %d / %d" % [int(grades["facilities"]),
		int(grades["coaching"]), int(grades["mentoring"])]))
	if draft.squad_kept_notice:
		out.append(CustomClubSteps.note("Custom squad kept — open Step 5 (Squad) to regenerate "
			+ "at %s strength (%d)." % [CustomClubStature.label(chosen),
				CustomClubStature.strength(chosen)]))
	return out


static func style(draft: CustomClubDraft) -> Array:
	var shapes: Array = Formations.catalogue_ids().duplicate()
	shapes.sort()
	var second := draft.text_of("tactics/second_formation")
	var out: Array = [CustomClubSteps.cycle(draft, "tactics/formation", "Formation", shapes,
			"", false),
		CustomClubSteps.cycle(draft, "tactics/second_formation", "Second formation",
			[""] + shapes, second if second != "" else "None", false)]
	var options: Array = []
	for id in CustomClubPresets.ORDER:
		options.append(CustomClubSteps.option("act:style=" + str(id),
			CustomClubPresets.label(str(id)), false))
	out.append(CustomClubSteps.segments("Style preset", options))
	for key in CustomClubSchema.STYLE_KEYS:
		out.append(CustomClubSteps.slider("tactics/" + key,
			str(key).trim_prefix("style_").capitalize(),
			float(draft.read("tactics/" + key))))
	return out


static func manager(draft: CustomClubDraft) -> Array:
	var raw := draft.text_of("manager/nation")
	var shown := raw if draft.focus == "manager/nation" else MarketNationalities.label(raw)
	var manager: Dictionary = draft.club.get("manager", {}) \
		if draft.club.get("manager") is Dictionary else {}
	var out: Array = [CustomClubSteps.text(draft, "manager/name", "Name"),
		CustomClubSteps.cycle(draft, "manager/nation", "Nation",
			CustomClubSteps.nation_codes(), shown),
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
		options.append(CustomClubSteps.option("act:manager=" + str(id),
			CustomClubPresets.label(str(id)), str(id) == active))
	out.append(CustomClubSteps.segments("Personality preset", options))
	out.append(CustomClubSteps.note(ManagerProfileCopy.explain("personality")))
	var status := ManagerProfileCopy.preset_status(manager)
	out.append(CustomClubSteps.note(str(status["text"]), status["tone"]))
	out.append(CustomClubSteps.picks(draft, "manager/mentality", "Mentality",
		CustomClubSchema.MENTALITIES))
	out.append(CustomClubSteps.note(ManagerProfileCopy.explain("mentality")))
	var levers: Array = draft.read("manager/levers") \
		if draft.read("manager/levers") is Array else []
	var chips: Array = []
	for lever in CustomClubSchema.LEVERS:
		chips.append(CustomClubSteps.option("act:lever=" + str(lever),
			ManagerProfileCopy.lever_label(str(lever)), levers.has(lever)))
	out.append(CustomClubSteps.segments("Levers", chips))
	out.append(CustomClubSteps.note(ManagerProfileCopy.explain("levers")))
	for line in ManagerProfileCopy.lever_guide(levers):
		out.append(CustomClubSteps.note(str(line["text"]), line["tone"]))
	for key in CustomClubSchema.PERSONALITY_KEYS:
		var ends: Array = ManagerProfileCopy.slider_ends(str(key))
		out.append(CustomClubSteps.slider("manager/" + key,
			str(key).replace("_", " ").capitalize(),
			float(draft.read("manager/" + key)), 0.0, 1.0, str(ends[0]), str(ends[1])))
		out.append(CustomClubSteps.note(ManagerProfileCopy.slider_note(str(key), manager)))
	out.append(CustomClubSteps.text(draft, "manager/trait", "Trait"))
	out.append(CustomClubSteps.note(ManagerProfileCopy.explain("trait")))
	return out


static func academy(draft: CustomClubDraft) -> Array:
	var grades: Dictionary = draft.club.get("academy", {})
	var players: Array = draft.club.get("players", []) \
		if draft.club.get("players") is Array else []
	var club_id := str(draft.club.get("id", ""))
	if club_id == "":
		club_id = "draft"
	var out: Array = []
	for key in CustomClubSchema.ACADEMY_KEYS:
		out.append(CustomClubSteps.stepper(draft, "academy/" + key, str(key).capitalize(), 1, 5, 1,
			false, AcademyGradeEffects.wizard_value(grades, key)))
		out.append(CustomClubSteps.note(AcademyGradeEffects.description(key)))
	out.append(CustomClubSteps.head("EFFECT AT THESE GRADES"))
	for row in AcademyGradeEffects.effect_rows(grades, players, true, "", club_id):
		var effect: Dictionary = row
		out.append(CustomClubSteps.info(str(effect["label"]), str(effect["value"])))
	out.append(CustomClubSteps.note(AcademyGradeEffects.mentor_note(true)))
	out.append(CustomClubSteps.head("WHAT THESE DON'T CHANGE"))
	out.append(CustomClubSteps.note(AcademyGradeEffects.WHAT_CHANGES))
	return out


static func review(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var out: Array = [CustomClubSteps.info("Club", "%s (%s)" % [draft.text_of("identity/name"),
			draft.text_of("identity/abbr")]),
		CustomClubSteps.info("Nation",
			MarketNationalities.label(draft.text_of("identity/nation"))),
		CustomClubSteps.info("Stadium", "%s · %s seats" % [draft.text_of("stadium/name"),
			draft.text_of("stadium/capacity")]),
		CustomClubSteps.info("Stature", CustomClubStature.label(str(club.get("stature", "")))),
		CustomClubSteps.info("Squad", CustomClubsFlow.detail(club)),
		CustomClubSteps.info("Away kits",
			CustomClubAwayKits.review_label(club.get("colours", {}))),
		CustomClubSteps.info("Formation", draft.text_of("tactics/formation")),
		CustomClubSteps.info("Manager", draft.text_of("manager/name")),
		CustomClubSteps.head("CHECKLIST")]
	for i in range(CustomClubDraft.STEPS.size() - 1):
		var count := draft.errors_for(i).size()
		var line: String = "%s · ready" % CustomClubDraft.STEPS[i] if count == 0 else \
			"%s · %d to fix" % [CustomClubDraft.STEPS[i], count]
		out.append(CustomClubSteps.note(line, &"ok" if count == 0 else &"danger"))
	return out
