class_name EuropePlayoffs
extends RefCounted


const BY_ISO := {
	"NED": {"league": "ER", "payload": "europe_playoff", "cup": "_europe_playoff_winner"},
	"AUT": {"league": "ABL", "payload": AustrianEuropePlayoff.KEY,
		"cup": "_europe_playoff_winner_aut"},
	"DEN": {"league": "DSL", "payload": DanishEuropePlayoff.KEY,
		"cup": "_europe_playoff_winner_den"},
}
const SOURCE := "ECL PLAY-OFF WINNER"


static func has(iso: String) -> bool:
	return BY_ISO.has(iso)


static func cup_key(iso: String) -> String:
	return str((BY_ISO.get(iso, {}) as Dictionary).get("cup", ""))


static func payload_key(iso: String) -> String:
	return str((BY_ISO.get(iso, {}) as Dictionary).get("payload", ""))


static func for_league(settled: Dictionary, competition_id: String) -> Dictionary:
	for iso in BY_ISO.keys():
		var bracket: Variant = settled.get(payload_key(str(iso)), {})
		if not (bracket is Dictionary) or (bracket as Dictionary).is_empty():
			continue
		if str((bracket as Dictionary).get("competition", "")) == competition_id:
			return bracket
	return {}


static func winners(settled: Dictionary) -> Dictionary:
	var out := {}
	for iso in BY_ISO.keys():
		var bracket: Variant = settled.get(payload_key(str(iso)), {})
		if not (bracket is Dictionary):
			continue
		var won := str((bracket as Dictionary).get("winner_club_id", ""))
		if won != "":
			out[cup_key(str(iso))] = won
	return out


static func focus(cups: Dictionary, club_id: String, iso: String) -> void:
	var owner := iso if has(iso) else "NED"
	for key in BY_ISO.keys():
		cups[cup_key(str(key))] = club_id if str(key) == owner else ""
