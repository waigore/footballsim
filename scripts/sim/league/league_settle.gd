class_name LeagueSettle
extends RefCounted


static func player_line(player: MatchPlayer, club_id: String, minutes: int = 90) -> Dictionary:
	var stats: Dictionary = player.stats
	return {
		"player_id": str(player.key),
		"club_id": club_id,
		"minutes": minutes,
		"goals": int(stats.get("goals", 0)),
		"assists": int(stats.get("assists", 0)),
		"shots": int(stats.get("shots", 0)),
		"passes": int(stats.get("passes", 0)),
		"passes_ok": int(stats.get("passes_ok", 0)),
		"tackles": int(stats.get("tackles", 0)),
		"saves": int(stats.get("saves", 0)),
		"yellow": int(player.yellow),
		"red": 1 if player.red else 0,
		"rating": PLSimStats.rating(stats),
	}


static func record_match(engine: MatchEngine) -> bool:
	var lines: Array = []
	for p in engine.appeared:
		if str(p.key) == "":
			continue
		lines.append(player_line(p, str(engine.teams[p.team]["id"]), 90))
	var ok := PLSimStats.record({
		"home": str(engine.teams[0]["id"]),
		"away": str(engine.teams[1]["id"]),
		"score": [engine.score[0], engine.score[1]],
		"players": lines,
	})
	if ok and LeagueSeason.active != null:
		LeagueSeason.engine_finished(engine)
	return ok


static func auto(record: LeagueRecord, fixture_id: String, home: String, away: String,
		home_xi: Array, away_xi: Array, events: Array, seed: int,
		date: String, matchday: int, competition_id: String = "") -> void:
	var lines := {}
	for side in [[home_xi, home], [away_xi, away]]:
		for p in side[0]:
			lines[str(p["id"])] = {"apps": 1, "goals": 0, "assists": 0, "yellow": 0, "red": 0}
	for e in events:
		var id := str(e.get("player_id", ""))
		if not lines.has(id):
			continue
		var kind := str(e.get("kind", ""))
		if kind == "goal":
			if not bool(e.get("own_goal", false)):
				lines[id]["goals"] += 1
		elif kind == "assist":
			lines[id]["assists"] += 1
		elif kind == "yellow":
			lines[id]["yellow"] += 1
		elif kind == "red":
			lines[id]["red"] += 1
			if bool(e.get("second_yellow", false)):
				lines[id]["yellow"] += 1
	var goals := [MatchEvents.scored(events, home), MatchEvents.scored(events, away)]
	_auto_clean_sheets(lines, events, home_xi, away_xi, int(goals[0]), int(goals[1]),
		competition_id)
	var rows: Array = []
	for side in [[home_xi, home], [away_xi, away]]:
		for p in side[0]:
			var id := str(p["id"])
			rows.append({"player_id": id, "club_id": str(side[1]),
				"competition_id": competition_id, "line": lines[id]})
	record.report.add_player_lines(rows)
	PlayerForm.record_auto(fixture_id, date, record.save.season_index(), competition_id,
		home, away, home_xi, away_xi, events, int(goals[0]), int(goals[1]))
	SeasonCondition.apply_auto(home_xi)
	SeasonCondition.apply_auto(away_xi)
	AvailabilityApply.apply_fixture(matchday, date,
		_sides(home_xi, away_xi, home, away, lines, events), seed, competition_id)


static func watch(record: LeagueRecord, engine, events: Array, seed: int,
		date: String, matchday: int, competition_id: String = "",
		fixture_id: String = "") -> void:
	var keepers := _watch_clean_sheet_keepers(engine, competition_id)
	var by_club: Dictionary = {}
	var players: Array = []
	for p in engine.appeared:
		var club := str(engine.teams[p.team]["id"])
		if not by_club.has(club):
			by_club[club] = {"club_id": club, "players": []}
		(by_club[club]["players"] as Array).append({
			"player_id": str(p.key),
			"goals": int(p.stats.get("goals", 0)),
			"assists": int(p.stats.get("assists", 0)),
			"yellow": int(p.yellow),
			"red": bool(p.red),
			"injured": bool(p.injured),
			"clean_sheet": str(p.key) == str(keepers.get(club, "")),
		})
		players.append({
			"player_id": str(p.key), "team": int(p.team), "stats": p.stats,
			"yellow": int(p.yellow), "red": 1 if p.red else 0,
		})
	var sides: Array = []
	for club in by_club:
		sides.append(by_club[club])
	watch_facts(record, sides, seed, date, matchday, competition_id)
	if fixture_id != "":
		PlayerForm.record_watch(fixture_id, date, record.save.season_index(), competition_id,
			[int(engine.score[0]), int(engine.score[1])], players)


static func watch_facts(record: LeagueRecord, sides: Array, seed: int,
		date: String, matchday: int, competition_id: String = "") -> void:
	var rows: Array = []
	var settled: Array = []
	for raw in sides:
		var side: Dictionary = raw
		var club := str(side.get("club_id", ""))
		var card_rows: Array = []
		var card_events: Array = []
		for raw_player in side.get("players", []):
			var p: Dictionary = raw_player
			var player_id := str(p.get("player_id", ""))
			var yellow := int(p.get("yellow", 0))
			var red := 1 if bool(p.get("red", false)) else 0
			rows.append({
				"player_id": player_id, "club_id": club, "competition_id": competition_id,
				"line": {
					"apps": 1, "goals": int(p.get("goals", 0)),
					"assists": int(p.get("assists", 0)), "yellow": yellow, "red": red,
					"clean_sheets": 1 if bool(p.get("clean_sheet", false)) else 0,
				},
			})
			card_rows.append({"player_id": player_id, "yellow": yellow, "red": red})
			if bool(p.get("injured", false)):
				card_events.append({"kind": "injury", "player_id": player_id, "club_id": club})
		settled.append({"club_id": club, "rows": card_rows, "events": card_events})
	record.report.add_player_lines(rows)
	AvailabilityApply.apply_fixture(matchday, date, settled, seed, competition_id)


static func _sides(home_xi: Array, away_xi: Array, home: String, away: String,
		lines: Dictionary, events: Array) -> Array:
	return [
		{"club_id": home, "rows": _cards(home_xi, lines),
			"events": _events_for(events, home)},
		{"club_id": away, "rows": _cards(away_xi, lines),
			"events": _events_for(events, away)},
	]


static func _events_for(events: Array, club_id: String) -> Array:
	var out: Array = []
	for e in events:
		if str(e.get("club_id", "")) == club_id:
			out.append(e)
	return out


static func _cards(xi: Array, lines: Dictionary) -> Array:
	var out: Array = []
	for p in xi:
		var line: Dictionary = lines.get(str(p["id"]), {})
		out.append({"player_id": str(p["id"]), "yellow": int(line.get("yellow", 0)),
			"red": int(line.get("red", 0))})
	return out


static func _auto_clean_sheets(lines: Dictionary, events: Array, home_xi: Array,
		away_xi: Array, home_goals: int, away_goals: int, competition_id: String) -> void:
	if Friendlies.is_friendly(competition_id):
		return
	var conceded := [away_goals, home_goals]
	var xis := [home_xi, away_xi]
	for side in range(2):
		if int(conceded[side]) != 0:
			continue
		var keeper := _starting_natural_keeper(xis[side])
		if keeper == "" or not lines.has(keeper) or _sent_off(events, keeper):
			continue
		var line: Dictionary = lines[keeper]
		line["clean_sheets"] = int(line.get("clean_sheets", 0)) + 1


static func _starting_natural_keeper(xi: Array) -> String:
	for raw in xi:
		if not raw is Dictionary:
			continue
		var p: Dictionary = raw
		if str(p.get("role", "")) == "GK":
			return str(p.get("id", ""))
	return ""


static func _sent_off(events: Array, player_id: String) -> bool:
	for raw in events:
		if not raw is Dictionary:
			continue
		var e: Dictionary = raw
		if str(e.get("kind", "")) == "red" and str(e.get("player_id", "")) == player_id:
			return true
	return false


static func _watch_clean_sheet_keepers(engine: Variant, competition_id: String) -> Dictionary:
	var out := {}
	if engine == null or Friendlies.is_friendly(competition_id):
		return out
	if bool(engine.abandoned) or str(engine.abandon_reason) != "":
		return out
	for side in range(2):
		if int(engine.score[1 - side]) != 0:
			continue
		var keeper := _finishing_natural_keeper(engine, side)
		if keeper == "":
			continue
		out[str(engine.teams[side]["id"])] = keeper
	return out


static func _finishing_natural_keeper(engine: Variant, side: int) -> String:
	for raw in engine.players:
		var p: MatchPlayer = raw
		if int(p.team) != side or str(p.role) != "GK":
			continue
		if not bool(p.is_gk) or bool(p.sent_off) or bool(p.red):
			continue
		return str(p.key)
	return ""
