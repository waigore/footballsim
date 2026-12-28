class_name LeagueWizardCycles
extends RefCounted


const CALENDAR_CYCLES := [SeasonHemisphere.SOUTH_AMERICA, SeasonHemisphere.KOREA,
	SeasonHemisphere.NORWAY, SeasonHemisphere.SWEDEN]


static func default_start(floors: Dictionary, competitions: Array = []) -> String:
	var active := competitions
	if active.is_empty():
		active = LeagueWizardCustom.competitions_for(
			{"floors": floors, "custom_selected": []}, floors)
	var calendar := 0
	var split := 0
	for raw in active:
		var cycle := cycle_of(str(raw))
		if cycle == "":
			continue
		if CALENDAR_CYCLES.has(cycle):
			calendar += 1
		else:
			split += 1
	return SeasonStart.default_start(calendar, split)


static func cycle_of(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var own := CustomCompetitionSchema.custom_id(competition_id)
	if own != "":
		var docs := LeagueWizardCustom.docs()
		var doc: Dictionary = docs.get(own, {})
		if doc.is_empty() or str(doc.get("kind", "")) != "league":
			return ""
		var anchor := CustomCompetitionLinks.anchor(doc, LeagueWizardCustom.context(docs))
		if anchor == "":
			return ""
		return SeasonHemisphere.of(anchor)
	if CompetitionRules.kind(competition_id) != "league":
		return ""
	return SeasonHemisphere.of(competition_id)
