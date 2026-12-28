class_name FollowTip
extends RefCounted


const CLUBS_FULL := "HOLD A CLUB NAME TO FOLLOW IT"
const PLAYERS_FULL := "HOLD A PLAYER NAME TO FOLLOW THEM"
const BOTH_FULL := "HOLD A CLUB OR PLAYER NAME TO FOLLOW"
const SHORT := "HOLD A NAME TO FOLLOW"


static func wording(has_clubs: bool, has_players: bool, touch: bool) -> Array:
	if not has_clubs and not has_players:
		return ["", ""]
	var full := CLUBS_FULL
	if has_clubs and has_players:
		full = BOTH_FULL
	elif has_players:
		full = PLAYERS_FULL
	var short := SHORT
	if touch:
		full = full.replace("HOLD ", "LONG-PRESS ")
		short = short.replace("HOLD ", "LONG-PRESS ")
	return [full, short]


static func flags(names: InterestNames) -> Dictionary:
	var clubs := false
	var players := false
	if names != null:
		for zone in names.zones:
			if str(zone.get("kind", InterestNames.CLUB)) == InterestNames.PLAYER:
				players = true
			else:
				clubs = true
	return {"clubs": clubs, "players": players}


static func for_names(names: InterestNames, touch: bool) -> Array:
	var found := flags(names)
	return wording(bool(found["clubs"]), bool(found["players"]), touch)
