class_name DutchEurope
extends RefCounted


static func cup_slot(places: Array, cup_winner: String) -> Dictionary:
	var winner_place := _place_of(places, cup_winner)
	if cup_winner == "" or winner_place <= 0 or winner_place <= 4:
		var fifth := _club_at(places, 5)
		return {"club": fifth, "source": _fallback_source(cup_winner, fifth), "kind": "cup",
			"field": _range(places, 6, 9)}
	if winner_place >= 5 and winner_place <= 8:
		var rest: Array = []
		for place in range(5, 9):
			var club := _club_at(places, place)
			if club != "" and club != cup_winner:
				rest.append(club)
		var ninth := _club_at(places, 9)
		if ninth != "":
			rest.append(ninth)
		return {"club": cup_winner, "source": "KNVB BEKER WINNER", "kind": "cup", "field": rest}
	return {"club": cup_winner, "source": "KNVB BEKER WINNER", "kind": "cup",
		"field": _range(places, 5, 8)}


static func picks(places: Array, cup_winner: String, playoff_winner: String) -> Array:
	var out: Array = []
	var slot := cup_slot(places, cup_winner)
	var ucl := [_club_at(places, 1), _club_at(places, 2)]
	for club in ucl:
		if club != "":
			out.append({"comp": "UCL", "round": "LP", "club": club,
				"source": "ER " + ordinal(_place_of(places, club)), "kind": "place"})
	var third := _club_at(places, 3)
	if third != "":
		out.append({"comp": "UCL", "round": "Q3LP", "club": third,
			"source": "ER 3RD", "kind": "place"})
	if str(slot["club"]) != "":
		out.append({"comp": "UEL", "round": "LP", "club": str(slot["club"]),
			"source": str(slot["source"]), "kind": "cup"})
	var fourth := _club_at(places, 4)
	if fourth != "" and fourth != str(slot["club"]):
		out.append({"comp": "UEL", "round": "Q2", "club": fourth,
			"source": "ER 4TH", "kind": "place"})
	if playoff_winner != "":
		out.append({"comp": "UECL", "round": "Q2MP", "club": playoff_winner,
			"source": "ECL PLAY-OFF WINNER", "kind": "playoff"})
	return out


static func field_is_top(places: Array, cup_winner: String) -> bool:
	var winner_place := _place_of(places, cup_winner)
	if cup_winner == "" or winner_place <= 0:
		var fifth := _club_at(places, 5)
		return _club_at(places, 6) != fifth
	return winner_place >= 1 and winner_place <= 4


static func seven_club_entrants(competition_id: String, automatic: int) -> Array:
	var spans := DutchPeriods.breaks(competition_id)
	var final_rows := _final_table(competition_id)
	var eligible: Array = []
	for row in final_rows:
		if _is_filial(str((row as Dictionary)["club_id"])):
			continue
		eligible.append(str((row as Dictionary)["club_id"]))
	var automatic_set := {}
	for i in range(mini(automatic, eligible.size())):
		automatic_set[str(eligible[i])] = true
	var placed := {}
	for index in range(spans.size()):
		var span: Dictionary = spans[index]
		for row in DutchPeriods.table(competition_id, int(span["from"]), int(span["to"])):
			var club := str((row as Dictionary)["club_id"])
			if _is_filial(club) or automatic_set.has(club) or placed.has(club):
				continue
			placed[club] = index + 1
			break
	var by_place := 0
	for club in eligible:
		if by_place >= 2:
			break
		if automatic_set.has(str(club)) or placed.has(str(club)):
			continue
		placed[str(club)] = 0
		by_place += 1
	var order := {}
	for i in range(final_rows.size()):
		order[str((final_rows[i] as Dictionary)["club_id"])] = i
	var six: Array = placed.keys()
	six.sort_custom(func(a, b) -> bool: return int(order.get(a, 999)) < int(order.get(b, 999)))
	return six


static func _final_table(competition_id: String) -> Array:
	var out: Array = []
	var save := LeagueSave.current
	if save != null and LeagueSeason.active != null and LeagueSeason.active.record != null:
		out = LeagueSeason.active.record.standings.table(competition_id)
	if not out.is_empty():
		return out
	for row in PLDatabase.rows(
			"SELECT t.*, c.name AS club_name FROM league_table t JOIN club c ON c.id = t.club_id "
			+ "WHERE t.competition_id = ? ORDER BY t.points DESC, (t.gf - t.ga) DESC, "
			+ "t.gf DESC, c.name ASC;", [competition_id]):
		out.append(row)
	for i in range(out.size()):
		out[i]["position"] = i + 1
	return out


static func _is_filial(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) != ""


static func _place_of(places: Array, club: String) -> int:
	for i in range(places.size()):
		if str(places[i]) == club:
			return i + 1
	return 0


static func _club_at(places: Array, place: int) -> String:
	if place < 1 or place > places.size():
		return ""
	return str(places[place - 1])


static func _range(places: Array, first: int, last: int) -> Array:
	var out: Array = []
	for place in range(first, last + 1):
		var club := _club_at(places, place)
		if club != "":
			out.append(club)
	return out


static func _fallback_source(cup_winner: String, fifth: String) -> String:
	if fifth == "":
		return "KNVB OFF"
	if cup_winner == "":
		return "KNVB OFF · ER 5TH"
	return "KNVB WINNER IN · ER 5TH"


static func ordinal(place: int) -> String:
	match place:
		1:
			return "1ST"
		2:
			return "2ND"
		3:
			return "3RD"
	return "%dTH" % place
