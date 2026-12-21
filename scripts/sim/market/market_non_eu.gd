class_name MarketNonEu
extends RefCounted


static func senior_cap(competition_id: String) -> int:
	return _cap("senior_non_eu_cap_by_competition", competition_id)


static func matchday_cap(competition_id: String) -> int:
	return _cap("matchday_non_eu_cap_by_competition", competition_id)


static func on_pitch(competition_id: String) -> bool:
	var table: Variant = MarketRules.section("registration").get(
		"on_pitch_non_eu_by_competition", {})
	return table is Dictionary and bool((table as Dictionary).get(competition_id, false))


static func is_senior(player: Dictionary, season_year: int = -1) -> bool:
	var year := season_year if season_year >= 0 else current_season_year()
	var born := str(player.get("date_of_birth", ""))
	if born.length() >= 10:
		return born < "%04d-01-01" % (year - 23)
	return int(player.get("age", 0)) >= 23


static func current_season_year() -> int:
	var date := ""
	if LeagueSave.current != null:
		date = LeagueSave.current.current_date()
	return season_year(date)


static func season_year(date: String) -> int:
	if date.length() < 7:
		return 2026
	var year := int(date.substr(0, 4))
	var month := int(date.substr(5, 2))
	return year if month >= 6 else year - 1


static func _cap(key: String, competition_id: String) -> int:
	if competition_id == "":
		return -1
	var caps: Variant = MarketRules.section("registration").get(key, {})
	if caps is Dictionary and (caps as Dictionary).has(competition_id):
		return int((caps as Dictionary)[competition_id])
	return -1
