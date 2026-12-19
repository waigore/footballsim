class_name LeaguePlayoffGate
extends RefCounted


static func format(rules: Dictionary, expected: String) -> bool:
	if expected == "" or not rules.has("playoff_format"):
		return false
	return str(rules.get("playoff_format", "")) == expected


static func pair_runs(season: LeagueSeason, competition_id: String, second: String,
		top: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if competition_id != second or not season.save.actives.has(second):
		return false
	if not season.save.actives.has(top) or LeagueTiers.above(second) != top:
		return false
	return season.record.fixtures.unplayed() == 0
