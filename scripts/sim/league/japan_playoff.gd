class_name JapanPlayoff
extends RefCounted


const FORMAT := "japan_playoff"
const LEVEL := "higher place"


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	return LeaguePlayoffGate.three_six(season, competition_id, FORMAT, rules, ninety)


static func ninety(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	var league := PLRepository.competition_of(str(high.get("club_id", "")))
	if league == "":
		league = "J2L"
	var tie := LeagueTie.knockout_legs(season, league, label, high, low, 1, false)
	if int(tie["home_goals"]) != int(tie["away_goals"]):
		return tie
	return LeagueTie.tie_dict(season, label, str(tie["conditions_key"]), high, low,
		tie["legs"], int(tie["home_goals"]), int(tie["away_goals"]), false, LEVEL,
		str(high["club_id"]), Vector2i(-1, -1))
