class_name LeaguePlayoffs
extends RefCounted


const FORMATS := {
	"four_two_leg": {"places": 4, "eliminators": false, "semi_legs": 2},
	"six_two_leg": {"places": 6, "eliminators": true, "semi_legs": 2},
	"six_one_leg": {"places": 6, "eliminators": true, "semi_legs": 1},
}


static func bracket_for(format: String) -> String:
	if FORMATS.has(format):
		return ""
	if format == LeagueSegunda.FORMAT:
		return "segunda"
	if format == LeagueSerieB.FORMAT:
		return "serie_b"
	if format == LeagueItalyLadder.FORMAT:
		return "italy_ladder"
	if format == DutchNacompetitie.FORMAT:
		return "dutch_nacompetitie"
	if format == LeagueSpainLadder.PRIMERA or format == LeagueSpainLadder.SEGUNDA:
		return "spain_ladder"
	if format == FrenchLigue2Ladder.FORMAT:
		return "french_ligue2"
	if format == PortugalPlayoff.FORMAT:
		return "portugal"
	if format == BelgiumPlayoff.FORMAT:
		return "belgium"
	if LeagueLadderPlayoff.PLANS.has(format):
		return "ladder"
	if format == TurkeyPlayoff.FORMAT:
		return "turkey"
	if format == CzechBarrage.FORMAT:
		return "czech"
	if format == PolishPlayoff.FORMAT:
		return "poland"
	if format == KoreaPlayoff.FORMAT:
		return "korea"
	if format == JapanPlayoff.FORMAT:
		return "japan"
	if format == ScottishLowerPlayoff.FORMAT:
		return "scottish_lower"
	if format == SwissBarrage.FORMAT:
		return "swiss"
	return ""


static func build_for(bracket: String, season: LeagueSeason, competition_id: String,
		rules: Dictionary) -> Dictionary:
	match bracket:
		"segunda":
			return LeagueSegunda.build(season, competition_id, rules)
		"serie_b":
			return LeagueSerieB.build(season, competition_id, rules)
		"italy_ladder":
			return LeagueItalyLadder.build(season, competition_id, rules)
		"dutch_nacompetitie":
			return DutchNacompetitie.build(season, competition_id, rules)
		"spain_ladder":
			return LeagueSpainLadder.build(season, competition_id, rules)
		"french_ligue2":
			return FrenchLigue2Ladder.build(season, competition_id, rules)
		"portugal":
			return PortugalPlayoff.build(season, competition_id, rules)
		"belgium":
			return BelgiumPlayoff.build(season, competition_id, rules)
		"ladder":
			return LeagueLadderPlayoff.build(season, competition_id, rules)
		"turkey":
			return TurkeyPlayoff.build(season, competition_id, rules)
		"czech":
			return CzechBarrage.build(season, competition_id, rules)
		"poland":
			return PolishPlayoff.build(season, competition_id, rules)
		"korea":
			return KoreaPlayoff.build(season, competition_id, rules)
		"japan":
			return JapanPlayoff.build(season, competition_id, rules)
		"scottish_lower":
			return ScottishLowerPlayoff.build(season, competition_id, rules)
		"swiss":
			return SwissBarrage.build(season, competition_id, rules)
	return build(season, competition_id)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	var actives: Array = season.save.actives
	if not actives.has(competition_id) or LeagueTiers.above(competition_id) == "":
		return false
	if not actives.has(LeagueTiers.above(competition_id)):
		return false
	return season.record.fixtures.unplayed() == 0


static func build_all(season: LeagueSeason) -> Dictionary:
	var out := {}
	if season == null or season.save == null:
		return out
	for cid in season.save.actives:
		var bracket := build(season, str(cid))
		if not bracket.is_empty():
			out[str(cid)] = bracket
	return out


static func build(season: LeagueSeason, competition_id: String) -> Dictionary:
	if not runs(season, competition_id):
		return {}
	var rules := season.save.rules_for(competition_id)
	var format := str(rules.get("playoff_format", ""))
	var bracket := bracket_for(format)
	if bracket != "":
		return build_for(bracket, season, competition_id, rules)
	if not FORMATS.has(format):
		return {}
	var need := int((FORMATS[format] as Dictionary)["places"])
	var places := int(rules.get("promotion_playoff_places", 0))
	if places < need:
		return {}
	var seeds := LeagueTie.seeds(season, competition_id,
		int(rules.get("promotion_places", 0)), places)
	if seeds.size() < need:
		return {}
	var rounds: Array = []
	if format == "four_two_leg":
		var semis := _four_semis(season, competition_id, seeds)
		rounds.append({"name": "SEMI-FINALS", "ties": semis})
		rounds.append(_final_round(season, competition_id, seeds, semis, 1))
	else:
		var semis_legs := 2 if format == "six_two_leg" else 1
		var elims := [
			LeagueTie.aggregate(season, competition_id, "ELIMINATOR 1", seeds[2], seeds[5], 1),
			LeagueTie.aggregate(season, competition_id, "ELIMINATOR 2", seeds[3], seeds[4], 1),
		]
		rounds.append({"name": "ELIMINATORS", "ties": elims})
		var semis := [
			LeagueTie.aggregate(season, competition_id, "SEMI-FINAL 1", seeds[0],
				LeagueTie.side_of(seeds, elims[1]), semis_legs),
			LeagueTie.aggregate(season, competition_id, "SEMI-FINAL 2", seeds[1],
				LeagueTie.side_of(seeds, elims[0]), semis_legs),
		]
		rounds.append({"name": "SEMI-FINALS", "ties": semis})
		rounds.append(_final_round(season, competition_id, seeds, semis, 1))
	var last: Dictionary = rounds[rounds.size() - 1]
	var final: Dictionary = (last["ties"] as Array)[0]
	return LeagueTie.bracket(competition_id, format, rounds, str(final["winner_club_id"]))


static func _four_semis(season: LeagueSeason, competition_id: String, seeds: Array) -> Array:
	return [
		LeagueTie.aggregate(season, competition_id, "SEMI-FINAL 1", seeds[0], seeds[3], 2),
		LeagueTie.aggregate(season, competition_id, "SEMI-FINAL 2", seeds[1], seeds[2], 2),
	]


static func _final_round(season: LeagueSeason, competition_id: String, seeds: Array,
		semis: Array, legs: int) -> Dictionary:
	var final := LeagueTie.aggregate(season, competition_id, "FINAL",
		LeagueTie.side_of(seeds, semis[0]), LeagueTie.side_of(seeds, semis[1]), legs)
	return {"name": "FINAL", "ties": [final]}