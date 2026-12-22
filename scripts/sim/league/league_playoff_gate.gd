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


static func seeds(season: LeagueSeason, second: String, rules: Dictionary, fallback: int) -> Array:
	var table: Array = season.record.standings.table(second)
	var auto := int(rules.get("promotion_places", 2))
	var places := int(rules.get("promotion_playoff_places", fallback))
	if table.size() < auto + places:
		return []
	var out: Array = []
	for offset in range(places):
		out.append(LeagueTie.seed_at(table, auto + offset))
	return out


static func promoted_bracket(second: String, format_id: String, rounds: Array,
		final: Dictionary) -> Dictionary:
	var winner := str(final["winner_club_id"])
	var bracket := LeagueTie.bracket(second, format_id, rounds, winner)
	bracket["promoted_club_id"] = winner
	bracket["playoff_winner_club_id"] = winner
	return bracket


static func three_six(season: LeagueSeason, second: String, format_id: String,
		rules: Dictionary, tie: Callable) -> Dictionary:
	var seeds := seeds(season, second, rules, 4)
	if seeds.size() != 4:
		return {}
	var semis: Array = [
		tie.call(season, "SEMI-FINAL 1", seeds[0], seeds[3]),
		tie.call(season, "SEMI-FINAL 2", seeds[1], seeds[2]),
	]
	var sides := LeagueTie.higher(LeagueTie.side_of([seeds[0], seeds[3]], semis[0]),
		LeagueTie.side_of([seeds[1], seeds[2]], semis[1]))
	var final: Dictionary = tie.call(season, "FINAL", sides[0], sides[1])
	return promoted_bracket(second, format_id, [
		{"name": "SEMI-FINALS", "ties": semis},
		{"name": "FINAL", "ties": [final]},
	], final)
