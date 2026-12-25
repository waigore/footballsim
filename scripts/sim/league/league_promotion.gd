class_name LeaguePromotion
extends RefCounted


static func movers(season: LeagueSeason, relegation: Dictionary) -> Dictionary:
	if season == null or season.record == null or season.save == null:
		return {}
	var pair := LeagueRelegation.pair_for(season)
	if pair.is_empty():
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	var top := str(pair["top"])
	var second := str(pair["second"])
	var top_rules := season.save.rules_for(top)
	var second_rules := season.save.rules_for(second)
	var top_table: Array = season.record.standings.table(top)
	var second_table: Array = season.record.standings.table(second)
	var top_drop := int(top_rules.get("relegation_places", 2))
	var second_up := int(second_rules.get("promotion_places", 2))
	if top_table.size() < top_drop or second_table.size() < second_up:
		return {}
	var down: Array = []
	for i in range(top_table.size() - top_drop, top_table.size()):
		down.append(str((top_table[i] as Dictionary)["club_id"]))
	var up: Array = []
	for i in range(second_up):
		up.append(str((second_table[i] as Dictionary)["club_id"]))
	var playoff := ""
	if not relegation.is_empty():
		var winner := str(relegation.get("winner_club_id", ""))
		var loser := str(relegation.get("loser_club_id", ""))
		if winner != "" and loser != "":
			playoff = winner
			if winner == str(relegation.get("second_club_id", "")):
				up.append(winner)
				down.append(loser)
	return {
		"top": top, "second": second,
		"to_top": up, "to_second": down,
		"relegation_winner": playoff,
		"applied": false,
	}


static func apply(season: LeagueSeason, movers: Dictionary) -> bool:
	if season == null or season.record == null or movers.is_empty():
		return false
	var top := str(movers.get("top", ""))
	var second := str(movers.get("second", ""))
	if top == "" or second == "":
		return false
	var up: Array = movers.get("to_top", [])
	var down: Array = movers.get("to_second", [])
	if up.is_empty() and down.is_empty():
		return false
	if not _needs_swap(up, down, top, second):
		return true
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for club_id in up:
		_move(str(club_id), top)
	for club_id in down:
		_move(str(club_id), second)
	PLDatabase.transaction("COMMIT;")
	movers["applied"] = true
	PLRepository.shared().invalidate()
	return true


static func _needs_swap(up: Array, down: Array, top: String, second: String) -> bool:
	for club_id in up:
		if LeaguePyramid.competition_of(str(club_id)) != top:
			return true
	for club_id in down:
		if LeaguePyramid.competition_of(str(club_id)) != second:
			return true
	return false


static func _move(club_id: String, competition_id: String) -> void:
	LeaguePyramid.move_club(club_id, competition_id)
