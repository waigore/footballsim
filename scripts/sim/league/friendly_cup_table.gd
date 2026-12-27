class_name FriendlyCupTable
extends RefCounted


static func table(competition_id: String) -> Array:
	var shape := Friendlies.format(competition_id)
	if shape != Friendlies.FORMAT_EMIRATES and shape != Friendlies.FORMAT_ICC:
		return []
	var fixtures := PLDatabase.rows(
		"SELECT f.home_club_id, f.away_club_id, f.home_goals, f.away_goals, f.status, "
		+ "f.pens_home, f.pens_away, h.name AS home_name, a.name AS away_name "
		+ "FROM league_fixture f JOIN club h ON h.id = f.home_club_id "
		+ "JOIN club a ON a.id = f.away_club_id WHERE f.competition_id = ? "
		+ "ORDER BY f.kickoff, f.id;", [competition_id])
	return from_fixtures(shape, fixtures)


static func from_fixtures(shape: String, fixtures: Array) -> Array:
	if shape != Friendlies.FORMAT_EMIRATES and shape != Friendlies.FORMAT_ICC:
		return []
	var acc := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if acc.has(club):
				continue
			var label_key := "home_name" if key == "home_club_id" else "away_name"
			var name := str(fx.get(label_key, ""))
			acc[club] = {"club_id": club, "club_name": name if name != "" else LeagueCup.name_of(club),
				"played": 0, "won": 0, "drawn": 0, "lost": 0, "gf": 0, "ga": 0,
				"points": 0}
		if str(fx.get("status", "")) != "played":
			continue
		_add(acc[str(fx["home_club_id"])], str(fx["away_club_id"]), acc,
			int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0)),
			int(fx.get("pens_home", -1)), int(fx.get("pens_away", -1)), shape)
	var rows: Array = acc.values()
	for row in rows:
		var r: Dictionary = row
		r["gd"] = int(r["gf"]) - int(r["ga"])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		for key in ["points", "gd", "gf"]:
			if int(a[key]) != int(b[key]):
				return int(a[key]) > int(b[key])
		return str(a["club_name"]) < str(b["club_name"])
	)
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


static func _add(home: Dictionary, away_id: String, acc: Dictionary, hg: int, ag: int,
		pens_home: int, pens_away: int, shape: String) -> void:
	var away: Dictionary = acc[away_id]
	home["played"] = int(home["played"]) + 1
	away["played"] = int(away["played"]) + 1
	home["gf"] = int(home["gf"]) + hg
	home["ga"] = int(home["ga"]) + ag
	away["gf"] = int(away["gf"]) + ag
	away["ga"] = int(away["ga"]) + hg
	if hg > ag:
		home["won"] = int(home["won"]) + 1
		away["lost"] = int(away["lost"]) + 1
		home["points"] = int(home["points"]) + 3
	elif ag > hg:
		away["won"] = int(away["won"]) + 1
		home["lost"] = int(home["lost"]) + 1
		away["points"] = int(away["points"]) + 3
	else:
		home["drawn"] = int(home["drawn"]) + 1
		away["drawn"] = int(away["drawn"]) + 1
		if shape == Friendlies.FORMAT_EMIRATES:
			home["points"] = int(home["points"]) + 1
			away["points"] = int(away["points"]) + 1
		elif pens_home >= 0 and pens_away >= 0:
			if pens_home > pens_away:
				home["points"] = int(home["points"]) + 2
				away["points"] = int(away["points"]) + 1
			else:
				away["points"] = int(away["points"]) + 2
				home["points"] = int(home["points"]) + 1
	if shape == Friendlies.FORMAT_EMIRATES:
		home["points"] = int(home["points"]) + hg
		away["points"] = int(away["points"]) + ag
