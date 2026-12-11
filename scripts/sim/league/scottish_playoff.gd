class_name ScottishPlayoff
extends RefCounted


const FORMAT := "scottish_playoff"
const TOP := "SPL"
const SECOND := "SCH"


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
	var table: Array = season.record.standings.table(SECOND)
	var top_table: Array = season.record.standings.table(TOP)
	if table.size() < 4 or top_table.size() < 12:
		return {}
	var second := LeagueTie.seed_at(table, 1)
	var third := LeagueTie.seed_at(table, 2)
	var fourth := LeagueTie.seed_at(table, 3)
	var qf := LeagueTie.two_legs(season, SECOND, "QUARTER-FINAL", third, fourth,
		{"penalties": true})
	var qf_winner := LeagueTie.side_of([third, fourth], qf)
	var sf := LeagueTie.two_legs(season, SECOND, "SEMI-FINAL", second, qf_winner,
		{"penalties": true})
	var sf_winner := LeagueTie.side_of([second, qf_winner], sf)
	var eleventh := LeagueTie.seed_at(top_table, 10)
	var final := LeagueTie.two_legs(season, TOP, "FINAL", eleventh, sf_winner,
		{"penalties": true})
	var winner := str(final["winner_club_id"])
	var lower_won := winner == str(sf_winner["club_id"])
	var rounds: Array = [
		{"name": "QUARTER-FINAL", "ties": [qf]},
		{"name": "SEMI-FINAL", "ties": [sf]},
		{"name": "FINAL", "ties": [final]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner)
	bracket["promoted_club_id"] = winner if lower_won else ""
	bracket["relegated_club_id"] = str(eleventh["club_id"]) if lower_won else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket
