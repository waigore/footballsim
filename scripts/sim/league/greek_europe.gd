class_name GreekEurope
extends RefCounted


static func cup_slot(places: Array, cup_winner: String, taken: Dictionary) -> Dictionary:
	var winner := str(cup_winner)
	var index := -1
	for i in range(places.size()):
		if str(places[i]) == winner:
			index = i
			break
	if winner != "" and (index < 0 or index >= 2) and not taken.has(winner):
		return {"club": winner, "source": "GREEK CUP WINNER"}
	for i in range(3, places.size()):
		var club := str(places[i])
		if club == "" or taken.has(club):
			continue
		return {"club": club, "source": "GREEK CUP WINNER IN · GSL %s" % _ordinal(i + 1)}
	return {}


static func _ordinal(place: int) -> String:
	if place == 1:
		return "1ST"
	if place == 2:
		return "2ND"
	if place == 3:
		return "3RD"
	return "%dTH" % place
