class_name JapanPlayoff
extends RefCounted


const FORMAT := "japan_playoff"
const TOP := "J1L"
const SECOND := "J2L"
const LEVEL := "higher place"


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.pair_runs(season, competition_id, SECOND, TOP)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	return LeaguePlayoffGate.three_six(season, SECOND, FORMAT, rules, ninety)


static func ninety(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	var tie := LeagueTie.knockout_legs(season, SECOND, label, high, low, 1, false)
	if int(tie["home_goals"]) != int(tie["away_goals"]):
		return tie
	return LeagueTie.tie_dict(season, label, str(tie["conditions_key"]), high, low,
		tie["legs"], int(tie["home_goals"]), int(tie["away_goals"]), false, LEVEL,
		str(high["club_id"]), Vector2i(-1, -1))
