class_name ScottishLowerPlayoff
extends RefCounted


const FORMAT := "scottish_lower_playoff"


static func format(rules: Dictionary) -> bool:
	return rules.has("playoff_format") \
		and str(rules.get("playoff_format", "")) == FORMAT


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.actives.has(competition_id):
		return false
	var top := LeagueTiers.above(competition_id)
	if top == "" or not season.save.actives.has(top):
		return false
	return season.record.fixtures.unplayed() == 0


static func build(season: LeagueSeason, competition_id: String,
		rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var top := LeagueTiers.above(competition_id)
	var top_table: Array = season.record.standings.table(top)
	var lower_table: Array = season.record.standings.table(competition_id)
	if top_table.size() < 9 or lower_table.size() < 4:
		return {}
	var seeds: Array = [
		_seed(LeagueTie.seed_at(top_table, 8), 1),
		_seed(LeagueTie.seed_at(lower_table, 1), 2),
		_seed(LeagueTie.seed_at(lower_table, 2), 3),
		_seed(LeagueTie.seed_at(lower_table, 3), 4),
	]
	var semis: Array = [
		LeagueTie.two_legs(season, competition_id, "SEMI-FINAL 1",
			seeds[0], seeds[3], {"penalties": true}),
		LeagueTie.two_legs(season, competition_id, "SEMI-FINAL 2",
			seeds[1], seeds[2], {"penalties": true}),
	]
	var finalists: Array = [
		LeagueTie.side_of(seeds, semis[0]),
		LeagueTie.side_of(seeds, semis[1]),
	]
	var high: Dictionary = finalists[0]
	if int(finalists[1]["seed"]) < int(high["seed"]):
		high = finalists[1]
	var low: Dictionary = finalists[1] if high == finalists[0] else finalists[0]
	var final := LeagueTie.two_legs(season, competition_id, "FINAL", high, low,
		{"penalties": true})
	var rounds: Array = [
		{"name": "SEMI-FINALS", "ties": semis},
		{"name": "FINAL", "ties": [final]},
	]
	var winner := str(final["winner_club_id"])
	var lower_won := winner != str(seeds[0]["club_id"])
	var bracket := LeagueTie.bracket(competition_id, FORMAT, rounds, winner)
	bracket["promoted_club_id"] = winner if lower_won else ""
	bracket["relegated_club_id"] = str(seeds[0]["club_id"]) if lower_won else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket


static func _seed(row: Dictionary, rank: int) -> Dictionary:
	var out := row.duplicate()
	out["seed"] = rank
	return out
