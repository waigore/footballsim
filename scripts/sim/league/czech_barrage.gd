class_name CzechBarrage
extends RefCounted


const FORMAT := "czech_barrage"
const TOP := "CZ1"
const SECOND := "CZ2"


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if competition_id != SECOND:
		return false
	if not season.save.actives.has(TOP) or not season.save.actives.has(SECOND):
		return false
	return season.record.fixtures.unplayed() == 0


static func _eligible(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) == ""


static func _eligible_order(table: Array) -> Array:
	var out: Array = []
	for row in table:
		if _eligible(str((row as Dictionary)["club_id"])):
			out.append(row)
	return out


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second_table: Array = season.record.standings.table(SECOND)
	var top_table: Array = season.record.standings.table(TOP)
	if second_table.size() < 3 or top_table.size() < 3:
		return {}
	var eligible := _eligible_order(second_table)
	var auto := int(rules.get("promotion_places", 1))
	var want := int(rules.get("promotion_playoff_places", 2))
	if eligible.size() < auto + want:
		return {}
	var down := int(season.save.rules_for(TOP).get("relegation_places", 1))
	var playoff_down := int(season.save.rules_for(TOP).get("relegation_playoff_places", 2))
	if top_table.size() < down + playoff_down:
		return {}
	var low_a := _seed(eligible[auto])
	var low_b := _seed(eligible[auto + 1])
	var high_a := LeagueTie.seed_at(top_table, top_table.size() - down - 1)
	var high_b := LeagueTie.seed_at(top_table, top_table.size() - down - 2)
	var barrage_a := _legs(season, "BARRAGE A", high_a, low_a)
	var barrage_b := _legs(season, "BARRAGE B", high_b, low_b)
	var promoted: Array = []
	var relegated: Array = []
	_collect(barrage_a, low_a, promoted, relegated)
	_collect(barrage_b, low_b, promoted, relegated)
	var winner := str(promoted[0]) if not promoted.is_empty() \
		else str(barrage_a.get("winner_club_id", ""))
	var rounds: Array = [
		{"name": "BARRAGES", "ties": [barrage_a, barrage_b]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner)
	bracket["promoted_club_ids"] = promoted
	bracket["relegated_club_ids"] = relegated
	bracket["promoted_club_id"] = str(promoted[0]) if not promoted.is_empty() else ""
	bracket["relegated_club_id"] = str(relegated[0]) if not relegated.is_empty() else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket


static func _seed(row: Dictionary) -> Dictionary:
	return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
		"position": int(row.get("position", 0)), "points": int(row.get("points", 0))}


static func _legs(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	return LeagueTie.two_legs(season, SECOND, label, high, low, {"penalties": true})


static func _collect(tie: Dictionary, lower: Dictionary, promoted: Array,
		relegated: Array) -> void:
	var low_id := str(lower["club_id"])
	if str(tie.get("winner_club_id", "")) != low_id:
		return
	promoted.append(low_id)
	relegated.append(str(tie.get("loser_club_id", "")))
