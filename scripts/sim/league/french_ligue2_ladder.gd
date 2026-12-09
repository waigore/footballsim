class_name FrenchLigue2Ladder
extends RefCounted


const FORMAT := "french_ligue2_ladder"
const TOP := "FL"
const SECOND := "FL2"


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


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second_table: Array = season.record.standings.table(SECOND)
	var top_table: Array = season.record.standings.table(TOP)
	var auto := int(rules.get("promotion_places", 2))
	var places := int(rules.get("promotion_playoff_places", 3))
	if second_table.size() < auto + places:
		return {}
	var third := LeagueTie.seed_at(second_table, auto)
	var fourth := LeagueTie.seed_at(second_table, auto + 1)
	var fifth := LeagueTie.seed_at(second_table, auto + 2)
	var first_playoff := _single(season, "PLAY-OFF 1", fourth, fifth)
	var winner := LeagueTie.side_of([fourth, fifth], first_playoff)
	var second_playoff := _single(season, "PLAY-OFF 2", third, winner)
	var top_rules := season.save.rules_for(TOP)
	var barrage_place := int(top_rules.get("clubs", 18)) - int(top_rules.get("relegation_places", 2))
	if top_table.size() < barrage_place:
		return {}
	var top_club := LeagueTie.seed_at(top_table, barrage_place - 1)
	var ladder_winner := LeagueTie.side_of([third, fourth, fifth], second_playoff)
	var barrage := _barrage(season, ladder_winner, top_club)
	var rounds: Array = [
		{"name": "PLAY-OFF 1", "ties": [first_playoff]},
		{"name": "PLAY-OFF 2", "ties": [second_playoff]},
		{"name": "BARRAGE", "ties": [barrage]},
	]
	var winner_id := str(barrage["winner_club_id"])
	var top_id := str(top_club["club_id"])
	var second_id := str(ladder_winner["club_id"])
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner_id)
	var ladder_wins := winner_id == second_id
	bracket["promoted_club_id"] = second_id if ladder_wins else ""
	bracket["relegated_club_id"] = top_id if ladder_wins else ""
	bracket["barrage_winner_club_id"] = winner_id
	return bracket


static func _single(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	return LeagueTie.knockout_legs(season, SECOND, label, high, low, 1, false)


static func _barrage(season: LeagueSeason, second: Dictionary, top: Dictionary) -> Dictionary:
	return LeagueTie.two_legs(season, SECOND, "BARRAGE", top, second, {"penalties": true})
