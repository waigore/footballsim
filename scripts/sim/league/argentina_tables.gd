class_name ArgentinaTables
extends RefCounted


const APD := "APD"
const APN := "APN"
const APERTURA_MARK := "-apertura-"
const CLAUSURA_MARK := "-clausura-"


static func is_argentina(competition_id: String) -> bool:
	return competition_id == APD or competition_id == APN


static func closura_is_half(fixture_id: String) -> bool:
	return fixture_id.contains(CLAUSURA_MARK)


static func print_table() -> String:
	return "APD"


static func table(season: LeagueSeason, competition_id: String, half: String = "") -> Array:
	if season == null or season.save == null:
		return []
	var club_ids: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM club_zone WHERE competition_id = ? ORDER BY club_id;",
			[competition_id]):
		club_ids.append(str(row["club_id"]))
	if club_ids.is_empty():
		return []
	var acc := {}
	for club_id in club_ids:
		acc[str(club_id)] = {"club_id": str(club_id), "played": 0, "won": 0, "drawn": 0,
			"lost": 0, "gf": 0, "ga": 0, "points": 0}
	var rules := season.save.rules_for(competition_id)
	var sql := ("SELECT f.id, f.home_club_id, f.away_club_id, f.home_goals, f.away_goals "
		+ "FROM league_fixture f WHERE f.competition_id = ? AND f.status = 'played' ")
	for fx in PLDatabase.rows(sql, [competition_id]):
		var id := str(fx["id"])
		if half != "":
			var is_clausura := closura_is_half(id)
			if (half == "clausura") != is_clausura and id.contains(APERTURA_MARK):
				continue
			if half == "apertura" and is_clausura:
				continue
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if not acc.has(home) or not acc.has(away):
			continue
		_tally(acc, home, int(fx["home_goals"]), int(fx["away_goals"]), rules)
		_tally(acc, away, int(fx["away_goals"]), int(fx["home_goals"]), rules)
	var rows: Array = acc.values()
	rows.sort_custom(_order)
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


static func _tally(acc: Dictionary, club_id: String, gf: int, ga: int, rules: Dictionary) -> void:
	var s: Dictionary = acc[club_id]
	s["played"] += 1
	s["gf"] += gf
	s["ga"] += ga
	s["points"] += LeagueRules.points(gf, ga, rules)
	if gf > ga:
		s["won"] += 1
	elif gf == ga:
		s["drawn"] += 1
	else:
		s["lost"] += 1


static func _order(a: Dictionary, b: Dictionary) -> bool:
	if int(a["points"]) != int(b["points"]):
		return int(a["points"]) > int(b["points"])
	var gd_a := int(a["gf"]) - int(a["ga"])
	var gd_b := int(b["gf"]) - int(b["ga"])
	if gd_a != gd_b:
		return gd_a > gd_b
	if int(a["gf"]) != int(b["gf"]):
		return int(a["gf"]) > int(b["gf"])
	return str(a["club_id"]) < str(b["club_id"])


static func promedio(season: LeagueSeason) -> Array:
	if season == null or season.save == null:
		return []
	var current := {}
	for row in table(season, APD):
		current[str(row["club_id"])] = row
	var out: Array = []
	for club_id in PLRepository.shared().club_ids(APD):
		var now: Dictionary = current.get(str(club_id), {})
		var prior := _prior(str(club_id))
		var points := int(now.get("points", 0)) + int(prior.get("points", 0))
		var played := int(now.get("played", 0)) + int(prior.get("played", 0))
		var avg := float(points) / float(maxi(played, 1))
		out.append({"club_id": str(club_id), "points": points, "played": played, "average": avg})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["average"]), float(b["average"])):
			return float(a["average"]) > float(b["average"])
		return str(a["club_id"]) < str(b["club_id"]))
	return out


static func _prior(club_id: String) -> Dictionary:
	var row := PLDatabase.row(
		"SELECT points, played FROM promedio_prior WHERE club_id = ?;", [club_id])
	return {"points": int(row.get("points", 0)), "played": int(row.get("played", 0))}
