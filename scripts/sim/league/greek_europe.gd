class_name GreekEurope
extends RefCounted


static func cup_slot(places: Array, cup_winner: String, taken: Dictionary) -> Dictionary:
	var winner := str(cup_winner)
	if winner != "" and not taken.has(winner):
		return {"club": winner, "source": "GREEK CUP WINNER"}
	for i in range(places.size()):
		var club := str(places[i])
		if club == "" or taken.has(club):
			continue
		return {"club": club, "source": "GREEK CUP WINNER IN · GSL %s"
			% LeagueEuropePicks.ordinal(i + 1)}
	return {}


static func _ordinal(place: int) -> String:
	return LeagueEuropePicks.ordinal(place)
