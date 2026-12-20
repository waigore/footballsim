class_name MatchVenue
extends RefCounted


static func of(fixture: Dictionary, home_club_id: String) -> Dictionary:
	var venue := neutral_venue(fixture)
	if venue != "":
		return {"name": venue, "city": "", "neutral": true}
	var home := TeamData.get_team(home_club_id)
	return {
		"name": str(home.get("stadium", "")),
		"city": str(home.get("city", "")),
		"neutral": false,
	}


static func name_of(fixture: Dictionary, home_club_id: String) -> String:
	return str(of(fixture, home_club_id).get("name", ""))


static func neutral(fixture: Dictionary) -> bool:
	return neutral_venue(fixture) != ""


static func neutral_venue(fixture: Dictionary) -> String:
	var held := str(fixture.get("venue", ""))
	if held != "":
		return held
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	if competition_id == "" or round_id == "":
		return ""
	var comp := PLRepository.shared().competition(competition_id)
	var rules: Variant = comp.get("rules", {})
	if not rules is Dictionary:
		return ""
	for entry in (rules as Dictionary).get("rounds", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == round_id:
			var row: Dictionary = entry
			if str(row.get("host", "")) == "neutral":
				return str(row.get("venue", ""))
			return ""
	return ""
