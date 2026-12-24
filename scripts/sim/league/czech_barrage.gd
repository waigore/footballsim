class_name CzechBarrage
extends RefCounted


const FORMAT := "czech_barrage"


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func eligible_order(table: Array) -> Array:
	var out: Array = []
	for row in table:
		if not ReserveBTeams.is_filial(str((row as Dictionary)["club_id"])):
			out.append(row)
	return out


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second_id := competition_id
	var top := LeagueTiers.above(second_id)
	var eligible := eligible_order(season.record.standings.table(second_id))
	var top_table: Array = season.record.standings.table(top)
	var auto := int(rules.get("promotion_places", 1))
	var top_rules := season.save.rules_for(top)
	var down := int(top_rules.get("relegation_places", 1))
	if eligible.size() < auto + 2 or top_table.size() < down + 2:
		return {}
	var second := LeagueTie.seed_at(eligible, auto)
	var third := LeagueTie.seed_at(eligible, auto + 1)
	var fifteenth := LeagueTie.seed_at(top_table, top_table.size() - down - 1)
	var fourteenth := LeagueTie.seed_at(top_table, top_table.size() - down - 2)
	var ties: Array = [
		LeagueTie.two_legs(season, second_id, "BARRAGE A", fifteenth, second,
			{"penalties": true}),
		LeagueTie.two_legs(season, second_id, "BARRAGE B", fourteenth, third,
			{"penalties": true}),
	]
	var promoted: Array = []
	var relegated: Array = []
	for i in range(ties.size()):
		var tie: Dictionary = ties[i]
		var low := str((second if i == 0 else third)["club_id"])
		if str(tie.get("winner_club_id", "")) != low:
			continue
		promoted.append(low)
		relegated.append(str(tie.get("loser_club_id", "")))
	var winner := str(promoted[0]) if not promoted.is_empty() \
		else str((ties[0] as Dictionary).get("winner_club_id", ""))
	var bracket := LeagueTie.bracket(second_id, FORMAT, [{"name": "BARRAGES", "ties": ties}], winner)
	bracket["name"] = "%s — BARRAGES" % LeagueTie.competition_name(second_id)
	bracket["text"] = "%d of 2 %s clubs won promotion" % [promoted.size(),
		LeagueTie.competition_name(second_id)]
	bracket["promoted_club_ids"] = promoted
	bracket["relegated_club_ids"] = relegated
	bracket["promoted_club_id"] = str(promoted[0]) if not promoted.is_empty() else ""
	bracket["relegated_club_id"] = str(relegated[0]) if not relegated.is_empty() else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket
