class_name CustomClubStature
extends RefCounted


const PATH := "res://data/custom_club_statures.json"
const DEFAULT_STATURE := "established"
const MIN_STRENGTH := 45
const MAX_STRENGTH := 92

static var _doc: Dictionary = {}


static func doc() -> Dictionary:
	if not _doc.is_empty():
		return _doc
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	_doc = parsed if parsed is Dictionary else {}
	return _doc


static func install(document: Dictionary = {}) -> void:
	_doc = document.duplicate(true)


static func levels() -> Array:
	var raw: Variant = doc().get("levels", [])
	return raw if raw is Array else []


static func ids() -> Array:
	return levels().map(func(level): return str((level as Dictionary).get("id", "")))


static func row(stature: String) -> Dictionary:
	for level in levels():
		if str((level as Dictionary).get("id", "")) == stature:
			return level
	return {}


static func label(stature: String) -> String:
	return str(row(stature).get("label", stature.capitalize()))


static func capacity(stature: String) -> int:
	return int(row(stature).get("capacity", 0))


static func strength(stature: String) -> int:
	return int(row(stature).get("strength", 70))


static func revenue_scale(stature: String) -> float:
	return float(row(stature).get("revenue_scale", 1.0))


static func academy_defaults(stature: String) -> Dictionary:
	var grade := clampi(int(row(stature).get("academy", 3)), 1, 5)
	return {"facilities": grade, "coaching": grade, "mentoring": grade}


static func academy(club: Dictionary) -> Dictionary:
	var out := academy_defaults(str(club.get("stature", DEFAULT_STATURE)))
	var explicit: Variant = club.get("academy", {})
	if not explicit is Dictionary:
		return out
	for key in out:
		if CustomClubSchema.whole_in((explicit as Dictionary).get(key), 1, 5):
			out[key] = int(explicit[key])
	return out


static func computed(stature: String, stadium_capacity: int, competition_id: String,
		clubs: int) -> Dictionary:
	var anchor := MarketWages.revenue_anchor({"capacity": stadium_capacity,
		"competition_id": competition_id})
	var revenue := int(round(float(anchor) * revenue_scale(stature)))
	return {
		"revenue_base": revenue,
		"wage_budget": int(round(float(revenue) * MarketRules.number("wage", "budget_share", 0.55))),
		"cash": MarketPurse.opening(revenue, competition_id, clubs),
		"reputation": MarketPurse.reputation(revenue, 0, clubs),
	}


static func with_overrides(base: Dictionary, overrides: Variant) -> Dictionary:
	var out := base.duplicate()
	if not overrides is Dictionary:
		return out
	for key in CustomClubSchema.FINANCE_KEYS:
		var value: Variant = (overrides as Dictionary).get(key)
		if value != null and CustomClubSchema.whole(value):
			out[key] = int(value)
	return out


static func finances(club: Dictionary, competition_id: String, clubs: int) -> Dictionary:
	var stature := str(club.get("stature", DEFAULT_STATURE))
	var stadium: Dictionary = club.get("stadium", {}) if club.get("stadium") is Dictionary else {}
	var seats := int(stadium.get("capacity", capacity(stature)))
	return with_overrides(computed(stature, seats, competition_id, clubs),
		club.get("finance_overrides"))


static func preview(club: Dictionary) -> Dictionary:
	var spec: Dictionary = doc().get("preview", {})
	return finances(club, str(spec.get("competition_id", "PL")), int(spec.get("clubs", 20)))


static func envelope(competition_id: String, clubs: int, low_capacity: int,
		high_capacity: int) -> Dictionary:
	var low := computed(DEFAULT_STATURE, low_capacity, competition_id, clubs)
	var high := computed(DEFAULT_STATURE, high_capacity, competition_id, clubs)
	var out := {}
	for key in CustomClubSchema.FINANCE_KEYS:
		out[key] = [mini(int(low[key]), int(high[key])), maxi(int(low[key]), int(high[key]))]
	return out
