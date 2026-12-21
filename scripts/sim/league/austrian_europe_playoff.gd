class_name AustrianEuropePlayoff
extends RefCounted


const ABL := "ABL"
const CUP := "OFC"
const ISO := "AUT"
const KEY := "europe_playoff_aut"
const BAND := 6
const CLUBS := 12
const BYE_FROM := 3


static func runs(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.actives.has(ABL):
		return false
	return season.record.fixtures.unplayed() == 0


static func field(places: Array, cup_winner: String) -> Dictionary:
	if places.size() < CLUBS:
		return {}
	var championship: Array = []
	for index in range(BYE_FROM, BAND):
		var club := str(places[index])
		if club != cup_winner:
			championship.append(club)
	var qualification := ""
	for index in range(BAND, places.size()):
		var club := str(places[index])
		if club != cup_winner:
			qualification = club
			break
	if championship.size() < 2 or qualification == "":
		return {}
	return {"bye": str(championship[0]), "semi_host": qualification,
		"semi_away": str(championship[1])}


static func settle(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or not season.save.actives.has(ABL):
		return {}
	var rules := season.save.rules_for(ABL)
	if int(rules.get("europe_playoff_places", 0)) <= 0:
		return {}
	return build(season, LeagueCupState.winner(CUP))


static func build(season: LeagueSeason, cup_winner: String) -> Dictionary:
	if not runs(season):
		return {}
	var table: Array = season.record.standings.table(ABL)
	var places: Array = []
	for row in table:
		places.append(str((row as Dictionary)["club_id"]))
	var slot := field(places, cup_winner)
	if slot.is_empty():
		return {}
	var bye := LeagueTie.seed_by_club_id(table, str(slot["bye"]))
	var host := LeagueTie.seed_by_club_id(table, str(slot["semi_host"]))
	var away := LeagueTie.seed_by_club_id(table, str(slot["semi_away"]))
	var seeds: Array = [bye, away, host]
	if not DutchEuropeanPlayoff.granted(season, ISO):
		return _skipped(seeds, DutchEuropeanPlayoff.NO_SLOT_REASON)
	if str(season.save.meta.get("uefa", "off")) != "on":
		return _skipped(seeds, "UEFA OFF")
	var semi := LeagueTie.knockout_legs(season, ABL, "SF", host, away, 1, true)
	var finalist := LeagueTie.side_of(seeds, semi)
	var final := LeagueTie.knockout_legs(season, ABL, "FINAL", bye, finalist, 2, true,
		str(bye["club_id"]))
	var winner := str(final["winner_club_id"])
	var out := _shell(seeds)
	out["rounds"] = [
		{"name": "SEMI-FINAL", "ties": [semi]},
		{"name": "FINAL", "ties": [final]},
	]
	out["winner_club_id"] = winner
	out["winner_club"] = LeagueTie.club_name(winner)
	out["runner_up_club_id"] = str(final["loser_club_id"])
	out["text"] = "%s won the Conference League play-off" % LeagueTie.club_name(winner)
	return out


static func _shell(seeds: Array) -> Dictionary:
	return {
		"id": "europe_playoff:" + ABL,
		"competition": ABL,
		"name": "CONFERENCE LEAGUE PLAY-OFF",
		"format": "austrian_europe_playoff",
		"field": seeds,
		"rounds": [],
		"winner_club_id": "",
		"winner_club": "",
		"runner_up_club_id": "",
		"text": "",
		"band": true,
		"skipped": false,
	}


static func _skipped(seeds: Array, reason: String) -> Dictionary:
	var out := _shell(seeds)
	out["text"] = "not played — %s" % reason
	out["skipped"] = true
	out["reason"] = reason
	return out
