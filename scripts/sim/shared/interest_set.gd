class_name InterestSet
extends RefCounted


static func set_of(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		out[str(id)] = true
	return out


static func follows(interest: Dictionary, fx: Dictionary) -> bool:
	return interest.has(str(fx.get("home_club_id", ""))) or interest.has(str(fx.get("away_club_id", "")))
