class_name CustomCompetitionRoundRows
extends RefCounted

const HOST_NAMES := {"draw": "Drawn", "lower": "Lower tier hosts",
	"lower_two": "Lower tier, two-tier gap", "higher": "Higher tier hosts",
	"champion": "Champion hosts", "neutral": "Neutral venue"}


static func rows(draft: CustomCompetitionDraft) -> Array:
	var rules := draft.rules()
	var out: Array = []
	if draft.kind() == "supercup":
		var size := 4 if (rules.get("rounds", []) as Array).size() == 2 else 2
		out.append(CustomWizardRows.segments("Format", [CustomWizardRows.option("act:super=2", "2-club final", size == 2),
			CustomWizardRows.option("act:super=4", "4-club mini-tournament", size == 4)]))
	else:
		var groups := CustomCompetitionCupEdits.first_knockout(rules) == 1
		out.append(CustomWizardRows.toggle("act:groups", "Group stage", groups))
		if groups:
			var cap := int((rules["group_stage"] as Dictionary).get("size", 4)) - 1
			out.append(CustomWizardRows.stepper(draft, "rules/group_stage/groups", "Groups", 1, 16))
			out.append(CustomWizardRows.stepper(draft, "rules/group_stage/size", "Clubs per group", 3, 6))
			out.append(CustomWizardRows.stepper(draft, "rules/group_stage/advance", "Go through", 1, cap))
	out.append(CustomWizardRows.info("Season 1 field", "%d clubs" % CustomCompetitionPreview.field(draft)))
	for line in CustomCompetitionPreview.bracket(rules):
		out.append(CustomWizardRows.note(str(line)))
	var rounds: Array = rules.get("rounds", [])
	for i in range(rounds.size()):
		out.append_array(_round(draft, i))
	if draft.kind() == "cup":
		out.append(CustomWizardRows.action("act:add_round", "ADD AN EARLIER ROUND"))
		if rounds.size() - CustomCompetitionCupEdits.first_knockout(rules) > 1:
			out.append(CustomWizardRows.action("act:drop_round", "DROP THE FIRST ROUND", true))
	out.append_array(CustomCompetitionFormatRows.calendar(draft))
	return out


static func _round(draft: CustomCompetitionDraft, i: int) -> Array:
	var row: Dictionary = draft.rules()["rounds"][i]
	var id := str(row.get("id", ""))
	var base := "rules/rounds/%d/" % i
	var out: Array = [CustomWizardRows.head("%s · %s" % [id, str(row.get("name", "")).to_upper()]),
		CustomWizardRows.text(draft, base + "name", "Name"), CustomWizardRows.text(draft, base + "date", "Date")]
	if id != CustomCompetitionCupEdits.GS:
		out.append(CustomWizardRows.stepper(draft, base + "legs", "Legs", 1, 2))
		out.append(CustomWizardRows.cycle(draft, base + "host", "Hosting",
			CustomCompetitionCupRules.HOSTS,
			str(HOST_NAMES.get(str(row.get("host", "")), "Drawn"))))
		if str(row.get("host", "")) == "neutral":
			out.append(CustomWizardRows.text(draft, base + "venue", "Venue"))
		out.append(CustomWizardRows.toggle("act:flag=%d/extra_time" % i, "Extra time and penalties",
			bool(row.get("extra_time", false))))
		if int(row.get("legs", 1)) == 2:
			out.append(CustomWizardRows.toggle("act:flag=%d/away_goals" % i, "Away goals",
				bool(row.get("away_goals", false))))
	out.append(CustomWizardRows.stepper(draft, "rules/entrants/" + id, "New entrants", 0, 1024))
	var sources: Array = draft.club.get("entrant_sources", [])
	for j in range(sources.size()):
		if str((sources[j] as Dictionary).get("round", "")) == id:
			out.append_array(_source(draft, j))
	var kinds: Array = []
	for kind in CustomCompetitionCupEdits.SOURCE_KINDS:
		kinds.append(CustomWizardRows.option("act:source=%s/%s" % [id, kind],
			"+ " + str(CustomCompetitionCupEdits.SOURCE_NAMES[kind]), false))
	out.append(CustomWizardRows.segments("Add entrant source", kinds))
	return out


static func _source(draft: CustomCompetitionDraft, j: int) -> Array:
	var source: Dictionary = draft.club["entrant_sources"][j]
	var kind := str(source.get("kind", ""))
	var base := "entrant_sources/%d/" % j
	var out: Array = [CustomWizardRows.info("Source", "%s · %d clubs" % [str(CustomCompetitionCupEdits.SOURCE_NAMES.get(kind,
		kind)), CustomCompetitionPreview.count(source, draft.ctx)])]
	var leagues := CustomCompetitionEdits.leagues(draft)
	match kind:
		"all_of_league":
			out.append(_ref(draft, base + "competitions/0", "League", leagues))
		"top_n_of_league":
			out.append(_ref(draft, base + "competition", "League", leagues))
			out.append(CustomWizardRows.stepper(draft, base + "n", "Top", 1, maxi(CustomCompetitionSchema
				.club_count(str(source.get("competition", "")), draft.ctx), 1)))
		"tier_range":
			var size := ((draft.ctx["catalogue"]["chains"] as Dictionary).get(str(source.get(
				"country", "")), []) as Array).size()
			out.append(CustomWizardRows.cycle(draft, base + "country", "Country",
				CustomCompetitionEdits.countries(draft)))
			out.append(CustomWizardRows.stepper(draft, base + "from", "From tier", 1, maxi(size, 1)))
			out.append(CustomWizardRows.stepper(draft, base + "to", "To tier", 1, maxi(size, 1)))
		"explicit_clubs":
			out.append(CustomWizardRows.note("Named clubs come from the Clubs step."))
		"cup_winner":
			out.append(_ref(draft, base + "competition", "Cup", CustomCompetitionEdits.cups(draft)))
			out.append(_ref(draft, base + "fallback/competition", "Season 1 stand-in", leagues))
			out.append(CustomWizardRows.stepper(draft, base + "fallback/rank", "Finishing place", 1, 40))
		"stub_pool":
			var stubs: Array = (draft.ctx["catalogue"]["stubs"] as Dictionary).keys()
			stubs.sort()
			out.append(CustomWizardRows.cycle(draft, base + "nation", "Stub nation", stubs))
			out.append(CustomWizardRows.stepper(draft, base + "count", "Count", 1, maxi(int((draft.ctx[
				"catalogue"]["stubs"] as Dictionary).get(str(source.get("nation", "")), 1)), 1)))
	out.append(CustomWizardRows.action("act:unsource=%d" % j, "REMOVE SOURCE", true))
	return out


static func _ref(draft: CustomCompetitionDraft, path: String, label: String,
		choices: Array) -> Dictionary:
	return CustomWizardRows.cycle(draft, path, label, choices, CustomCompetitionEdits.label_of(draft,
		draft.text_of(path)))
