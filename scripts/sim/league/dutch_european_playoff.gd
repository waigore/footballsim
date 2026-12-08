class_name DutchEuropeanPlayoff
extends RefCounted


const FIELD_PLACES := 4
const NO_SLOT_REASON := "NO CONTINENTAL SLOT AT THIS RANK"


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if competition_id != "ER" or not season.save.actives.has("ER"):
		return false
	return season.record.fixtures.unplayed() == 0


static func granted(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	if str(season.save.meta.get("uefa", "off")) != "on":
		return true
	var bound := LeagueUefaAccess.binding(season.save, season.save.season_index() + 1)
	if bound.is_empty():
		return true
	var uecl: Variant = (bound.get("UECL", {}) as Dictionary).get("NED", {})
	if not (uecl is Dictionary) or (uecl as Dictionary).is_empty():
		return false
	for key in (uecl as Dictionary).keys():
		var entry: Dictionary = (uecl as Dictionary)[key]
		if str(entry.get("slot_kind", "")) == "playoff":
			return true
	return false


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary,
		cup_winner: String) -> Dictionary:
	if not runs(season, competition_id) || int(rules.get("europe_playoff_places", 0)) <= 0:
		return {}
	if not granted(season):
		return _skipped(season, competition_id, [], {}, NO_SLOT_REASON)
	var table: Array = season.record.standings.table(competition_id)
	if table.size() < 9:
		return {}
	var places: Array = []
	for row in table:
		places.append(str((row as Dictionary)["club_id"]))
	var slot := DutchEurope.cup_slot(places, cup_winner)
	var field_ids: Array = slot["field"]
	var field: Array = []
	for club_id in field_ids:
		field.append(_seed(table, str(club_id)))
	if field.size() < FIELD_PLACES:
		return {}
	var eufa := str(season.save.meta.get("uefa", "off")) == "on"
	if not eufa:
		return _skipped(season, competition_id, field, slot, "UEFA OFF")
	var top := field.slice(0, FIELD_PLACES)
	var semi_a := _leg(season, "SF-A", top[0], top[3])
	var semi_b := _leg(season, "SF-B", top[1], top[2])
	var final := _leg(season, "FINAL",
		_winner_seed(top, semi_a), _winner_seed(top, semi_b))
	var winner := str(final["winner_club_id"])
	return {
		"id": "europe_playoff:ER",
		"competition": competition_id,
		"name": "EUROPEAN PLAY-OFF",
		"format": "dutch_europe_playoff",
		"field": field,
		"rounds": [
			{"name": "SEMI-FINALS", "ties": [semi_a, semi_b]},
			{"name": "FINAL", "ties": [final]},
		],
		"winner_club_id": winner,
		"winner_club": _club_name(winner),
		"runner_up_club_id": str(final["loser_club_id"]),
		"text": "%s won the European play-off" % _club_name(winner),
		"band": true,
		"skipped": false,
	}


static func _skipped(season: LeagueSeason, competition_id: String, field: Array,
		slot: Dictionary, reason: String) -> Dictionary:
	return {
		"id": "europe_playoff:ER",
		"competition": competition_id,
		"name": "EUROPEAN PLAY-OFF",
		"format": "dutch_europe_playoff",
		"field": field,
		"rounds": [],
		"winner_club_id": "",
		"winner_club": "",
		"runner_up_club_id": "",
		"text": "not played — %s" % reason,
		"band": true,
		"skipped": true,
		"reason": reason,
	}


static func _leg(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	return LeagueTie.aggregate(season, "ER", label, high, low, 1)


static func _winner_seed(seeds: Array, tie: Dictionary) -> Dictionary:
	var winner := str(tie["winner_club_id"])
	for seed in seeds:
		if str((seed as Dictionary)["club_id"]) == winner:
			return seed
	return {"club_id": winner, "name": _club_name(winner), "position": 99, "points": 0}


static func _seed(table: Array, club_id: String) -> Dictionary:
	for row in table:
		if str((row as Dictionary)["club_id"]) == club_id:
			return {"club_id": club_id, "name": str((row as Dictionary)["club_name"]),
				"position": int((row as Dictionary).get("position", 0)),
				"points": int((row as Dictionary).get("points", 0))}
	return {"club_id": club_id, "name": _club_name(club_id), "position": 99, "points": 0}


static func _club_name(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))
