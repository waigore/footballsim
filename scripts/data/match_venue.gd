class_name MatchVenue
extends RefCounted


static func of(fixture: Dictionary, home_club_id: String) -> Dictionary:
	var venue := str(fixture.get("venue", ""))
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
	return str(fixture.get("venue", "")) != ""
