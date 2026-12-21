class_name LeagueEuropeCalendar
extends RefCounted


static func calendar(league: String) -> bool:
	return SeasonHemisphere.CALENDAR_LEAGUES.has(league)


static func live(save: LeagueSave, league: String) -> bool:
	if save == null or not calendar(league):
		return true
	var year := int(SeasonHemisphere.label(save, SeasonHemisphere.NORWAY).left(4))
	var europe_end := int(SeasonHemisphere.label(save, SeasonHemisphere.EUROPE).left(4)) + 1
	return year < europe_end


static func archived(league: String) -> Array:
	var row := PLDatabase.row(
		"SELECT MAX(season_index) AS latest FROM season_archive WHERE competition_id = ?;",
		[league])
	if row.is_empty() or row.get("latest") == null:
		return []
	return SeasonArchive.table(int(row["latest"]), league)
