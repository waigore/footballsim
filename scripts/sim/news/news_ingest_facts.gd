class_name NewsIngestFacts
extends RefCounted


static func blank() -> Dictionary:
	return {
		"category": "", "kind": "", "date": "",
		"player_id": "", "player_name": "", "player_pos": "", "player_nationality": "",
		"player_ovr": 0,
		"club_id": "", "club_name": "", "club_abbr": "", "club_country": "",
		"club_color": "", "club_color_dark": "", "club_color_light": "",
		"other_club_id": "", "other_club_name": "", "other_club_abbr": "",
		"other_club_country": "", "other_club_color": "",
		"from_club_id": "", "from_club_name": "", "from_club_abbr": "",
		"from_club_country": "", "from_club_color": "",
		"to_club_id": "", "to_club_name": "", "to_club_abbr": "",
		"to_club_country": "", "to_club_color": "",
		"competition_id": "", "competition_name": "", "competition_short": "",
		"manager_id": "", "manager_name": "",
		"fixture_id": "", "home_club_id": "", "home_club_name": "", "home_club_abbr": "",
		"home_club_country": "", "home_club_color": "",
		"away_club_id": "", "away_club_name": "", "away_club_abbr": "",
		"away_club_country": "", "away_club_color": "",
		"deal_id": "", "war_id": "",
		"home_goals": 0, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"extra_time": 0, "matchday": 0,
		"stage": "", "stage_name": "",
		"summary_only": false,
		"scorers": [], "shots": [],
		"fee": 0, "ask": 0, "bid": 0, "wage": 0, "years": 0, "points": 0,
		"state": "",
		"reason_code": "", "reason_text": "",
		"detail": "", "detail_text": "",
		"grade": "", "days": 0, "matches": 0, "due_on": "",
		"milestone_label": "", "milestone_value": 0,
		"max_reputation": 0, "derby": false, "followed": false,
	}


static func club(facts: Dictionary, prefix: String, club_id: String) -> void:
	facts[prefix + "id"] = club_id
	if club_id == "":
		return
	var row := PLDatabase.row(
		"SELECT name, abbr, country, color, color_dark, color_light FROM club WHERE id = ?;",
		[club_id])
	if row.is_empty():
		return
	facts[prefix + "name"] = str(row.get("name", ""))
	facts[prefix + "abbr"] = str(row.get("abbr", ""))
	facts[prefix + "country"] = str(row.get("country", ""))
	facts[prefix + "color"] = str(row.get("color", ""))
	if prefix == "club_":
		facts[prefix + "color_dark"] = str(row.get("color_dark", ""))
		facts[prefix + "color_light"] = str(row.get("color_light", ""))


static func player(facts: Dictionary, player_id: String) -> void:
	facts["player_id"] = player_id
	if player_id == "":
		return
	var row := PLDatabase.row(
		"SELECT name, pos, nationality, ovr FROM player WHERE id = ?;", [player_id])
	if row.is_empty():
		return
	facts["player_name"] = str(row.get("name", ""))
	facts["player_pos"] = str(row.get("pos", ""))
	facts["player_nationality"] = str(row.get("nationality", ""))
	facts["player_ovr"] = int(row.get("ovr", 0))


static func competition(facts: Dictionary, competition_id: String) -> void:
	facts["competition_id"] = competition_id
	if competition_id == "":
		return
	var row := PLDatabase.row(
		"SELECT name, short_name FROM competition WHERE id = ?;", [competition_id])
	if row.is_empty():
		return
	facts["competition_name"] = str(row.get("name", ""))
	facts["competition_short"] = str(row.get("short_name", ""))


static func manager(facts: Dictionary, manager_id: String) -> void:
	facts["manager_id"] = manager_id
	if manager_id == "":
		return
	var row := PLDatabase.row("SELECT name FROM manager WHERE manager_id = ?;", [manager_id])
	if not row.is_empty():
		facts["manager_name"] = str(row.get("name", ""))


static func fixture(facts: Dictionary, fx: Dictionary) -> void:
	var fixture_id := str(fx.get("id", ""))
	var stage := str(fx.get("stage", ""))
	facts["fixture_id"] = fixture_id
	facts["home_goals"] = int(fx.get("home_goals", 0))
	facts["away_goals"] = int(fx.get("away_goals", 0))
	facts["pens_home"] = int(fx.get("pens_home", -1))
	facts["pens_away"] = int(fx.get("pens_away", -1))
	facts["extra_time"] = int(fx.get("extra_time", 0))
	facts["matchday"] = int(fx.get("matchday", 0))
	facts["stage"] = stage
	facts["stage_name"] = CompetitionRules.badge(stage) if stage != "" else ""
	facts["summary_only"] = int(fx.get("summary_only", 0)) != 0
	competition(facts, str(fx.get("competition_id", "")))
	club(facts, "home_club_", str(fx.get("home_club_id", "")))
	club(facts, "away_club_", str(fx.get("away_club_id", "")))


static func seal(facts: Dictionary, category: String, kind: String, date: String) -> Dictionary:
	facts["category"] = category
	facts["kind"] = kind
	facts["date"] = date
	var clubs := _club_ids(facts)
	facts["max_reputation"] = _max_reputation(clubs)
	facts["derby"] = _derby(facts)
	facts["followed"] = _followed(clubs, str(facts.get("player_id", "")))
	return facts


static func _club_ids(facts: Dictionary) -> Array:
	var out: Array = []
	for key in ["club_id", "other_club_id", "from_club_id", "to_club_id",
			"home_club_id", "away_club_id"]:
		var value := str(facts.get(key, ""))
		if value != "" and not out.has(value):
			out.append(value)
	return out


static func _max_reputation(clubs: Array) -> int:
	if clubs.is_empty() or not PLDatabase.table_exists("club_finance"):
		return 0
	var best := 0
	for row in PLDatabase.select_in(
			"SELECT club_id, reputation FROM club_finance WHERE", "club_id", clubs):
		best = maxi(best, int(row.get("reputation", 0)))
	return clampi(best, 0, 99)


static func _derby(facts: Dictionary) -> bool:
	for pair in [["home_club_id", "away_club_id"], ["from_club_id", "to_club_id"],
			["club_id", "other_club_id"]]:
		var a := str(facts.get(pair[0], ""))
		var b := str(facts.get(pair[1], ""))
		if a != "" and b != "":
			return MatchStorylines.is_derby(a, b)
	return false


static func _followed(clubs: Array, player_id: String) -> bool:
	if not clubs.is_empty() and PLDatabase.table_exists("league_interest"):
		if not PLDatabase.select_in("SELECT club_id FROM league_interest WHERE", "club_id",
				clubs).is_empty():
			return true
	if player_id != "" and PLDatabase.table_exists("player_interest"):
		if not PLDatabase.row(
				"SELECT player_id FROM player_interest WHERE player_id = ?;",
				[player_id]).is_empty():
			return true
	return false
