class_name CustomCompetitionSteps
extends RefCounted

const KIND_NAMES := {"league": "League", "cup": "Cup", "supercup": "Supercup"}
const SPLIT_NAMES := {"full": "Carry full points", "halved": "Halve points"}
const CONTINENTAL := {"ucl_places": "Top continental places", "uel_places": "Second-tier places",
	"uecl_places": "Third-tier places", "europe_playoff_places": "Continental play-off places"}


static func rows(draft: CustomCompetitionDraft) -> Array:
	var out := CustomWizardRows.frame(draft)
	match draft.step_name():
		"Basics":
			out.append_array(_basics(draft))
		"Link":
			out.append_array(_link(draft))
		"Format":
			out.append_array(CustomCompetitionFormatRows.rows(draft))
		"Carryover":
			out.append_array(_carryover(draft))
		"Pro/Rel":
			out.append_array(CustomCompetitionProRelRows.rows(draft))
		"Clubs":
			out.append_array(CustomCompetitionClubRows.rows(draft))
		_:
			out.append_array(_review(draft))
	return out


static func _basics(draft: CustomCompetitionDraft) -> Array:
	var kinds: Array = []
	for id in CustomCompetitionSchema.KINDS:
		kinds.append(CustomWizardRows.option("act:kind=" + str(id), str(KIND_NAMES[id]), draft.kind() == id))
	var picks := CustomCompetitionEdits.templates(draft)
	var chosen := str(draft.ui["template"])
	var out: Array = [CustomWizardRows.text(draft, "identity/name", "Name"),
		CustomWizardRows.text(draft, "identity/short", "Short name"),
		CustomWizardRows.text(draft, "identity/code", "Code"),
		CustomWizardRows.colour(draft, "identity/accent", "Accent"),
		CustomWizardRows.cycle(draft, "identity/country", "Country", CustomCompetitionEdits.countries(draft)),
		CustomWizardRows.info("Region", draft.text_of("identity/region")),
		CustomWizardRows.segments("Kind", kinds), CustomWizardRows.head("START FROM TEMPLATE"),
		CustomWizardRows.cycle(draft, "ui/template", "Template", picks,
			CustomCompetitionEdits.template_name(draft, chosen))]
	if chosen != "":
		out.append(CustomWizardRows.note("Copies the format, calendar and rules of this competition. "
			+ "Your name, code and accent stay."))
		out.append(CustomWizardRows.action("act:template", "USE TEMPLATE"))
	return out


static func _link(draft: CustomCompetitionDraft) -> Array:
	if not draft.league():
		return _feeders(draft)
	var link: Dictionary = draft.club.get("link", {})
	var mode := str(link.get("mode", "standalone"))
	var modes: Array = []
	for id in CustomCompetitionLinks.MODES:
		modes.append(CustomWizardRows.option("act:link=" + str(id),
			str(CustomCompetitionPreview.MODE_NAMES[id]), mode == id))
	var out: Array = [CustomWizardRows.segments("Placement", modes)]
	for pair in [["attach_below", "link/parent", "Sits below"],
			["replace_tier", "link/replaces", "Replaces"]]:
		if mode == pair[0]:
			var choices := CustomCompetitionEdits.link_choices(draft, mode)
			out.append(CustomWizardRows.cycle(draft, str(pair[1]), str(pair[2]), choices,
				CustomCompetitionEdits.label_of(draft, draft.text_of(str(pair[1])))))
	out.append(CustomWizardRows.head("PYRAMID PREVIEW"))
	for line in CustomCompetitionPreview.pyramid(draft):
		out.append(CustomWizardRows.note(str(line), &"ok" if str(line).contains("◆") else &"dim"))
	return out


static func _feeders(draft: CustomCompetitionDraft) -> Array:
	var country := draft.text_of("identity/country")
	var out: Array = [CustomWizardRows.cycle(draft, "identity/country", "Country",
			CustomCompetitionEdits.countries(draft)),
		CustomWizardRows.note(CustomCompetitionPreview.pyramid(draft)[0]), CustomWizardRows.head("FEEDER LEAGUES")]
	var chain: Array = (draft.ctx["catalogue"]["chains"] as Dictionary).get(country, [])
	if chain.is_empty():
		out.append(CustomWizardRows.note("%s has no shipped pyramid; name clubs on the Clubs step." % country))
	for i in range(chain.size()):
		out.append(CustomWizardRows.note("Tier %d · %s" % [i + 1, CustomCompetitionEdits.label_of(draft,
			str(chain[i]))]))
	out.append(CustomWizardRows.note("Each round's entrant sources are set on the Format step."))
	out.append(CustomWizardRows.action("act:autofill", "FILL ENTRANTS FROM THIS PYRAMID"))
	return out


static func _carryover(draft: CustomCompetitionDraft) -> Array:
	var rules := draft.rules()
	var out: Array = [CustomWizardRows.head("SPLIT POINTS")]
	if rules.has("split_after"):
		out.append(CustomWizardRows.picks(draft, "rules/split_points", "After the split",
			CustomCompetitionLeagueRules.SPLIT_POINTS, SPLIT_NAMES))
	else:
		out.append(CustomWizardRows.note("Points carry into the bands only in a split season (Format step)."))
	out.append(CustomWizardRows.head("PROMEDIOS"))
	out.append(CustomWizardRows.stepper(draft, "rules/promedio_years", "Average over seasons", 0, 5))
	out.append(CustomWizardRows.note("0 relegates on this season's table; 2 to 5 averages points per game "
		+ "over that many seasons."))
	out.append(CustomWizardRows.head("NEXT-SEASON QUALIFICATION"))
	if str((draft.club.get("link", {}) as Dictionary).get("mode", "")) != "replace_tier":
		out.append(CustomWizardRows.note("Only a league that replaces a shipped tier keeps continental places."))
		return out
	var clubs := int(rules.get("clubs", 2))
	for key in CONTINENTAL:
		out.append(CustomWizardRows.stepper(draft, "rules/" + str(key), str(CONTINENTAL[key]), 0, clubs))
	return out


static func _review(draft: CustomCompetitionDraft) -> Array:
	var checked := draft.check()
	var out: Array = [CustomWizardRows.note(CustomCompetitionPreview.summary(draft), &"ok"),
		CustomWizardRows.info("Competition", "%s (%s)" % [draft.text_of("identity/name"),
			draft.text_of("identity/code")]),
		CustomWizardRows.info("Kind", str(KIND_NAMES.get(draft.kind(), draft.kind()))),
		CustomWizardRows.info("Format", CustomCompetitionPreview.format_line(draft)),
		CustomWizardRows.info("Clubs", CustomCompetitionPreview.clubs_line(draft)), CustomWizardRows.head("CHECKLIST")]
	var names := draft.steps()
	for i in range(names.size() - 1):
		var count := draft.errors_for(i).size()
		out.append(CustomWizardRows.note("%s · ready" % names[i] if count == 0 else "%s · %d to fix"
			% [names[i], count], &"ok" if count == 0 else &"danger"))
	for line in checked["warnings"]:
		out.append(CustomWizardRows.note("Note: " + str(line)))
	out.append(CustomWizardRows.action("save", "SAVE COMPETITION"))
	return out
