class_name LeagueSettle
extends RefCounted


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
	var rows: Array = []
	for side in [[home_xi, home], [away_xi, away]]:
		for p in side[0]:
			var id := str(p["id"])
			rows.append({"player_id": id, "club_id": str(side[1]),
				"competition_id": competition_id, "line": lines[id]})
	record.report.add_player_lines(rows)
	var goals := [MatchEvents.scored(events, home), MatchEvents.scored(events, away)]
	PlayerForm.record_auto(fixture_id, date, record.save.season_index(), competition_id,
		home, away, home_xi, away_xi, events, int(goals[0]), int(goals[1]))
	SeasonCondition.apply_auto(home_xi)
	SeasonCondition.apply_auto(away_xi)
	AvailabilityApply.apply_fixture(matchday, date,
		_sides(home_xi, away_xi, home, away, lines, events), seed, competition_id)


static func abandoned_kind(engine: MatchEngine) -> String:
	return str(engine.abandon_reason) if bool(engine.abandoned) else ""


static func record_match(engine: MatchEngine) -> bool:
	var lines: Array = []
	for p in engine.appeared:
		if str(p.key) == "":
			continue
		lines.append(PLSimStats.player_line(p, str(engine.teams[p.team]["id"]), 90))
	var ok := PLSimStats.record({
		"home": str(engine.teams[0]["id"]),
		"away": str(engine.teams[1]["id"]),
		"score": [engine.score[0], engine.score[1]],
		"players": lines,
	})
	if ok and LeagueSeason.active != null:
		LeagueSeason.engine_finished(engine)
	return ok


static func record_watch(fixture_id: String, kickoff: String, season_index: int,
		_competition_id: String, engine: MatchEngine) -> int:
	if engine == null or fixture_id == "":
		return 0
	var goals := [int(engine.score[0]), int(engine.score[1])]
	var written := 0
	for p in engine.appeared:
		var player_id := str(p.key)
		if player_id == "":
			continue
		var side := int(p.team)
		var stats: Dictionary = p.stats
		var rating := clampf(PLSimStats.rating(stats), PlayerForm.FLOOR, PlayerForm.CEILING)
		var row := {
			"player_id": player_id, "fixture_id": fixture_id, "kickoff": kickoff,
			"season_index": season_index, "rating": rating,
			"goals": int(stats.get("goals", 0)),
			"assists": int(stats.get("assists", 0)),
			"yellow": int(p.yellow),
			"red": 1 if p.red else 0,
			"own_goal": 0,
			"result": PlayerForm.result_of(goals, side),
		}
		if PlayerForm.upsert(row):
			written += 1
			PlayerForm.prune(player_id)
	return written


static func watch(record: LeagueRecord, engine, events: Array, seed: int,
		date: String, matchday: int, competition_id: String = "",
		fixture_id: String = "") -> void:
	var by_club: Dictionary = {}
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
		})
	var sides: Array = []
	for club in by_club:
		sides.append(by_club[club])
	watch_facts(record, sides, seed, date, matchday, competition_id)
	if fixture_id != "":
		record_watch(fixture_id, date, record.save.season_index(), competition_id, engine)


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
