class_name KoreaPlayoff
extends RefCounted


const FORMAT := "korea_playoff"
const LEVEL := "higher place"
const LADDER := "LADDER"
const CROSS_CAP := 4


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func crossings(rules: Dictionary) -> int:
	return (((rules.get("playoff", {}) as Dictionary).get("cross_tier", {}) as Dictionary)
		.get("ties", []) as Array).size()


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second := competition_id
	var top := LeagueTiers.above(second)
	var plan: Dictionary = rules.get("playoff", {})
	var table: Array = season.record.standings.table(second)
	var top_table: Array = season.record.standings.table(top)
	var pairs: Array = (plan.get("ladder", {}) as Dictionary).get("pairs", [])
	var cross: Dictionary = plan.get("cross_tier", {})
	if pairs.is_empty() or crossings(rules) == 0 or table.size() < 5 or top_table.size() < 12:
		return {}
	var ladder := ladder_ties(season, table, pairs)
	var climber := str((ladder[ladder.size() - 1] as Dictionary)["winner_club_id"])
	var ties: Array = []
	for pair in cross["ties"]:
		var high := LeagueTie.seed_at(top_table, int(pair[0]) - 1)
		var low := LeagueTie.seed_by_club_id(table, climber) if str(pair[1]) == LADDER \
			else LeagueTie.seed_at(table, int(pair[1]) - 1)
		ties.append(cross_tie(season, "PROMOTION-RELEGATION %d" % (ties.size() + 1), high, low,
			cross, second))
	return bracket(second, ladder, ties)


static func ladder_ties(season: LeagueSeason, table: Array, pairs: Array) -> Array:
	var ties: Array = []
	for pair in pairs:
		var high := pick(table, (pair as Array)[0], ties)
		var low := pick(table, (pair as Array)[1], ties)
		ties.append(ninety(season, "PLAY-OFF %d" % (ties.size() + 1), high, low))
	return ties


static func pick(table: Array, ref: Variant, ties: Array) -> Dictionary:
	var key := str(ref)
	if key.begins_with("W"):
		var tie: Dictionary = ties[int(key.substr(1)) - 1]
		return LeagueTie.seed_by_club_id(table, str(tie["winner_club_id"]))
	return LeagueTie.seed_at(table, int(key) - 1)


static func ninety(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	var tie := LeagueTie.knockout_legs(season, _league_of(high), label, high, low, 1, false)
	if int(tie["home_goals"]) != int(tie["away_goals"]):
		return tie
	return LeagueTie.tie_dict(season, label, str(tie["conditions_key"]), high, low,
		tie["legs"], int(tie["home_goals"]), int(tie["away_goals"]), false, LEVEL,
		str(high["club_id"]), Vector2i(-1, -1))


static func cross_tie(season: LeagueSeason, label: String, high: Dictionary, low: Dictionary,
		cross: Dictionary, second: String = "") -> Dictionary:
	var league := second if second != "" else _league_of(low)
	var tie := LeagueTie.two_legs(season, league, label, high, low, {
		"legs": int(cross.get("legs", 2)), "penalties": bool(cross.get("penalties", true)),
		"high_hosts_first": str(cross.get("first_leg_host", "lower_tier")) != "lower_tier"})
	tie["away_goals_rule"] = bool(cross.get("away_goals", false))
	tie["foreign_cap"] = int(cross.get("foreign_cap", CROSS_CAP))
	tie["top_club_id"] = str(high["club_id"])
	return tie


static func bracket(second: String, ladder: Array, ties: Array) -> Dictionary:
	var promoted: Array = []
	var relegated: Array = []
	for raw in ties:
		var tie: Dictionary = raw
		if str(tie["winner_club_id"]) == str(tie["top_club_id"]):
			continue
		promoted.append(str(tie["winner_club_id"]))
		relegated.append(str(tie["top_club_id"]))
	var climber := str((ladder[ladder.size() - 1] as Dictionary)["winner_club_id"])
	var winner := str(promoted[0]) if not promoted.is_empty() else climber
	var out := LeagueTie.bracket(second, FORMAT, [
		{"name": "PLAY-OFFS", "ties": ladder},
		{"name": "PROMOTION-RELEGATION", "ties": ties},
	], winner)
	out["name"] = "%s — PROMOTION-RELEGATION" % LeagueTie.competition_name(second)
	out["text"] = "%d of 2 K League 2 clubs won promotion" % promoted.size()
	out["promoted_club_ids"] = promoted
	out["relegated_club_ids"] = relegated
	out["promoted_club_id"] = str(promoted[0]) if not promoted.is_empty() else ""
	out["relegated_club_id"] = str(relegated[0]) if not relegated.is_empty() else ""
	out["playoff_winner_club_id"] = climber
	return out


static func _league_of(row: Dictionary) -> String:
	var league := PLRepository.competition_of(str(row.get("club_id", "")))
	return league if league != "" else "KL2"
