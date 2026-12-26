class_name SwissBarrage
extends RefCounted


const FORMAT := "swiss_barrage"


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var top := LeagueTiers.above(competition_id)
	var lower_table: Array = season.record.standings.table(competition_id)
	var top_table: Array = season.record.standings.table(top)
	var auto := int(rules.get("promotion_places", 1))
	var down := int(season.save.rules_for(top).get("relegation_places", 1))
	if lower_table.size() < auto + 1 or top_table.size() < down + 1:
		return {}
	var second := LeagueTie.seed_at(lower_table, auto)
	var eleventh := LeagueTie.seed_at(top_table, top_table.size() - down - 1)
	var tie := LeagueTie.two_legs(season, competition_id, "BARRAGE", eleventh, second,
		{"penalties": true})
	var winner := str(tie.get("winner_club_id", ""))
	var low := str(second["club_id"])
	var promoted: Array = []
	var relegated: Array = []
	if winner == low:
		promoted.append(low)
		relegated.append(str(eleventh["club_id"]))
	var bracket := LeagueTie.bracket(competition_id, FORMAT,
		[{"name": "BARRAGE", "ties": [tie]}], winner)
	bracket["name"] = "%s — BARRAGE" % LeagueTie.competition_name(competition_id)
	bracket["text"] = "%s beat %s in the Barrage" % [
		LeagueTie.club_name(winner),
		LeagueTie.club_name(str(eleventh["club_id"]) if winner == low \
			else str(second["club_id"]))]
	bracket["promoted_club_ids"] = promoted
	bracket["relegated_club_ids"] = relegated
	bracket["promoted_club_id"] = low if winner == low else ""
	bracket["relegated_club_id"] = str(eleventh["club_id"]) if winner == low else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket
