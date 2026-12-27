class_name CustomCompetitionFormatRows
extends RefCounted

const SPLITS := {"0": "No split", "2": "Split in 2", "3": "Split in 3"}


static func rows(draft: CustomCompetitionDraft) -> Array:
	return _league(draft) if draft.league() else CustomCompetitionRoundRows.rows(draft)


static func _league(draft: CustomCompetitionDraft) -> Array:
	var rules := draft.rules()
	var shape := CustomCompetitionFormats.shape(rules)
	var out: Array = [CustomWizardRows.cycle(draft, "ui/preset", "Archetype", CustomCompetitionFormats.PRESET_NAMES.keys(),
			str(CustomCompetitionFormats.PRESET_NAMES.get(str(draft.ui["preset"]), ""))),
		CustomWizardRows.stepper(draft, "rules/clubs", "Clubs per table", 2,
			CustomCompetitionLeagueRules.MAX_CLUBS)]
	var shapes: Array = []
	for id in CustomCompetitionFormats.SHAPES:
		shapes.append(CustomWizardRows.option("act:shape=" + str(id), str(CustomCompetitionFormats.SHAPE_NAMES[id]),
			shape == id))
	out.append(CustomWizardRows.segments("Shape", shapes))
	out.append(CustomWizardRows.stepper(draft, "ui/meetings", "Times each pair meets", 1,
		CustomCompetitionLeagueRules.MAX_MEETINGS))
	if shape == "groups":
		out.append(CustomWizardRows.stepper(draft, "rules/groups", "Regional groups", 2,
			CustomCompetitionLeagueRules.MAX_GROUPS))
		out.append(CustomWizardRows.note("Each group is a table of %d clubs; the league fields %d in all."
			% [int(rules.get("clubs", 0)), CustomCompetitionLeagueRules.total(rules)]))
	elif shape == "zoned" or shape == "zoned_ac":
		out.append(CustomWizardRows.stepper(draft, "rules/zones", "Zones", 2, 4))
		out.append(CustomWizardRows.info("Zone size", "%d clubs" % int(rules.get("zone_size", 0))))
	out.append(CustomWizardRows.info("Matchdays", draft.text_of("rules/matchdays")))
	out.append(CustomWizardRows.toggle("act:more", "Show advanced options", bool(draft.ui["more"])))
	if bool(draft.ui["more"]):
		out.append_array(_advanced(draft))
	return out


static func _advanced(draft: CustomCompetitionDraft) -> Array:
	var rules := draft.rules()
	var splits: Array = []
	for id in SPLITS:
		splits.append(CustomWizardRows.option("act:split=" + str(id), str(SPLITS[id]),
			CustomCompetitionFormats.bands(rules) == int(id)))
	var finals: bool = rules.get("finals") is Dictionary
	var out: Array = [CustomWizardRows.head("SPLIT AND FINALS"), CustomWizardRows.segments("Split", splits),
		CustomWizardRows.toggle("act:finals", "Finals series", finals)]
	if finals:
		out.append(CustomWizardRows.stepper(draft, "rules/finals/qualifiers", "Finals qualifiers", 2,
			int(rules.get("clubs", 2))))
	out.append(CustomWizardRows.text(draft, "rules/period_rounds", "Period rounds"))
	out.append(CustomWizardRows.head("POINTS AND TIEBREAK"))
	out.append(CustomWizardRows.stepper(draft, "rules/win_points", "Points for a win", 1, 5))
	out.append(CustomWizardRows.stepper(draft, "rules/draw_points", "Points for a draw", 0,
		int(rules.get("win_points", 3))))
	var breaks: Array = []
	var now := CustomCompetitionFormats.tiebreak(rules)
	for id in CustomCompetitionFormats.TIEBREAKS:
		breaks.append(CustomWizardRows.option("act:tiebreak=" + str(id), str(CustomCompetitionFormats.TIEBREAK_NAMES[id]),
			now == id))
	out.append(CustomWizardRows.segments("Tiebreak", breaks))
	out.append_array(calendar(draft))
	out.append(CustomWizardRows.stepper(draft, "rules/midweek_matchdays", "Midweek matchdays", 0,
		int(rules.get("matchdays", 0))))
	return out


static func calendar(draft: CustomCompetitionDraft) -> Array:
	var rules := draft.rules()
	var cycles := CustomCompetitionLeagueRules.cycles(draft.ctx["catalogue"])
	var cycle := draft.text_of("rules/cycle")
	var out: Array = [CustomWizardRows.head("CALENDAR"), CustomWizardRows.cycle(draft, "rules/cycle", "Calendar cycle",
			cycles, cycle.capitalize() if cycle != "" else "Region default"),
		CustomWizardRows.text(draft, "rules/season_start", "Season start"),
		CustomWizardRows.text(draft, "rules/season_end", "Season end")]
	var winter: bool = rules.get("winter_break") is Dictionary
	out.append(CustomWizardRows.toggle("act:winter", "Winter break", winter))
	if winter:
		out.append(CustomWizardRows.text(draft, "rules/winter_break/from", "Break from"))
		out.append(CustomWizardRows.text(draft, "rules/winter_break/to", "Break to"))
	out.append(CustomWizardRows.head("BENCH"))
	out.append(CustomWizardRows.stepper(draft, "rules/bench/named", "Named substitutes", 0, 15))
	out.append(CustomWizardRows.stepper(draft, "rules/bench/changes", "Changes allowed", 0, 6))
	return out
