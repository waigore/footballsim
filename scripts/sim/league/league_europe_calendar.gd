class_name LeagueEuropeCalendar
extends RefCounted


static func calendar(league: String) -> bool:
	return SeasonHemisphere.CALENDAR_LEAGUES.has(league)


static func live(save: LeagueSave, league: String) -> bool:
	if save == null or not calendar(league):
		return true
	var year := int(SeasonHemisphere.label(save, SeasonHemisphere.of(league)).left(4))
	var europe_end := int(SeasonHemisphere.label(save, SeasonHemisphere.EUROPE).left(4)) + 1
	return year < europe_end


static func archived(league: String) -> Array:
	var row := PLDatabase.row(
		"SELECT MAX(season_index) AS latest FROM season_archive WHERE competition_id = ?;",
		[league])
	if row.is_empty() or row.get("latest") == null:
		return []
	return SeasonArchive.table(int(row["latest"]), league)


static func source_note(save: LeagueSave, iso: String) -> String:
	var league := str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))
	if save == null or not calendar(league):
		return ""
	var year := int(SeasonHemisphere.label(save, SeasonHemisphere.of(league)).left(4))
	var feed := year if live(save, league) else year - 1
	var cups: Dictionary = LeagueEuropePicks.CUP_BY_ASSOCIATION.get(iso, {})
	var parts: Array = ["SOURCE · %s %d FINAL TABLE" % [league, feed]]
	for cid in cups.values():
		parts.append("%s %s WINNER" % [str(cid),
			SeasonHemisphere.label(save, SeasonHemisphere.EUROPE)])
	return " + ".join(PackedStringArray(parts))
