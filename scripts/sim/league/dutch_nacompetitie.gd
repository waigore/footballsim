class_name DutchNacompetitie
extends RefCounted


const FORMAT := "dutch_nacompetitie"
const ENTRANTS := 6


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second := competition_id
	var top := LeagueTiers.above(second)
	var ed_table: Array = season.record.standings.table(second)
	var er_table: Array = season.record.standings.table(top)
	if ed_table.size() < 8 or er_table.size() < 16:
		return {}
	var six := DutchEurope.seven_club_entrants(second,
		int(rules.get("promotion_places", 2)))
	if six.size() < ENTRANTS:
		return {}
	var seeds: Array = []
	for club_id in six:
		seeds.append(LeagueTie.seed_by_club_id(ed_table, str(club_id), {"tier": "ED"}))
	var er16 := LeagueTie.seed_by_club_id(er_table,
		str((er_table[15] as Dictionary)["club_id"]), {"tier": "ER"})
	var a := _cross_tie(season, "R1-A", seeds[0], seeds[5])
	var b := _cross_tie(season, "R1-B", seeds[1], seeds[4])
	var c := _cross_tie(season, "R1-C", seeds[2], seeds[3])
	var d := _cross_tie(season, "R2-A", _side(seeds, a), _side(seeds, b))
	var e := _cross_tie(season, "R2-B", er16, _side(seeds, c))
	var f := _cross_tie(season, "FINAL", _side(seeds, d), _side(seeds, e))
	var winner := str(f["winner_club_id"])
	var er_club := str(er16["club_id"])
	var promoted := "" if winner == er_club else winner
	var relegated := er_club if winner != er_club else ""
	return {
		"id": "nacompetitie:" + second,
		"competition": competition_id,
		"format": FORMAT,
		"name": "NACOMPETITIE",
		"rounds": [
			{"name": "ROUND 1", "ties": [a, b, c]},
			{"name": "ROUND 2", "ties": [d, e]},
			{"name": "FINAL", "ties": [f]},
		],
		"winner_club_id": winner,
		"winner_club": LeagueTie.club_name(winner),
		"er_club_id": er_club,
		"promoted_club_id": promoted,
		"promoted_club": LeagueTie.club_name(promoted),
		"relegated_club_id": relegated,
		"relegated_club": LeagueTie.club_name(relegated),
		"runner_up_club_id": str(f["loser_club_id"]),
		"text": "%s beat %s in the final" % [LeagueTie.club_name(winner),
			LeagueTie.club_name(str(f["loser_club_id"]))],
		"skipped": false,
	}


static func _cross_tie(season: LeagueSeason, label: String, left: Dictionary,
		right: Dictionary) -> Dictionary:
	var high := left
	var low := right
	if str(left.get("tier", "")) == "ED" and str(right.get("tier", "")) == "ER":
		high = right
		low = left
	elif str(left.get("tier", "")) == str(right.get("tier", "")):
		if int(right.get("position", 99)) < int(left.get("position", 99)):
			high = right
			low = left
	var tie := LeagueTie.aggregate(season, _tie_competition(left, right), label, high, low, 2)
	var high_won := str(tie["winner_club_id"]) == str(high["club_id"])
	tie["winner_tier"] = high.get("tier", "") if high_won else low.get("tier", "")
	tie["winner_position"] = int(high["position"]) if high_won else int(low["position"])
	return tie


static func _tie_competition(left: Dictionary, right: Dictionary) -> String:
	var a := PLRepository.competition_of(str(left.get("club_id", "")))
	var b := PLRepository.competition_of(str(right.get("club_id", "")))
	if a == "" or b == "":
		return a if a != "" else b
	return a if LeagueTiers.tier_of(a) >= LeagueTiers.tier_of(b) else b


static func _side(seeds: Array, tie: Dictionary) -> Dictionary:
	var winner := str(tie["winner_club_id"])
	var tier := str(tie.get("winner_tier", "ED"))
	for seed in seeds:
		if str((seed as Dictionary)["club_id"]) == winner:
			return seed
	return {"club_id": winner, "name": LeagueTie.club_name(winner), "position": 99,
		"points": 0, "tier": tier}
