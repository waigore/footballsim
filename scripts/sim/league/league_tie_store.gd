class_name LeagueTieStore
extends RefCounted


static func one(competition_id: String, round_id: String, tie_index: int) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
		[competition_id, round_id, tie_index])


static func winner_of(competition_id: String, round_id: String) -> String:
	var cached: Variant = LeagueTieStore.QuietCache.winners_for(competition_id, round_id)
	if cached != null:
		var list: Array = cached
		return "" if list.is_empty() else str(list[list.size() - 1])
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '' ORDER BY tie_index DESC LIMIT 1;",
		[competition_id, round_id])
	return str(row.get("winner_club_id", ""))


static func runner_up_of(competition_id: String, round_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT home_club_id, away_club_id, winner_club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ? LIMIT 1;",
		[competition_id, round_id])
	if row.is_empty():
		return ""
	var winner := str(row.get("winner_club_id", ""))
	if winner == "" or winner == str(row.get("home_club_id", "")):
		return str(row.get("away_club_id", ""))
	return str(row.get("home_club_id", ""))


static func winners(competition_id: String, round_id: String) -> Array:
	var cached: Variant = LeagueTieStore.QuietCache.winners_for(competition_id, round_id)
	if cached != null:
		return (cached as Array).duplicate()
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
			+ "AND winner_club_id <> '' ORDER BY tie_index;", [competition_id, round_id]):
		out.append(str(row["winner_club_id"]))
	return out


static func tie_index_of(fixture_id: String) -> int:
	var parts := fixture_id.split("-")
	if parts.size() < 2:
		return -1
	return int(parts[parts.size() - 2])


static func aggregate_level(competition_id: String, round_id: String, tie_index: int) -> bool:
	if competition_id == "" or round_id == "" or tie_index < 0:
		return true
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return true
	return int(tie.get("home_goals", 0)) == int(tie.get("away_goals", 0))


static func leg_totals(tie: Dictionary, home: String, home_goals: int,
		away_goals: int) -> Array:
	var goals := [int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0))]
	if home == str(tie.get("home_club_id", "")):
		goals[0] = int(goals[0]) + home_goals
		goals[1] = int(goals[1]) + away_goals
	else:
		goals[0] = int(goals[0]) + away_goals
		goals[1] = int(goals[1]) + home_goals
	return goals


static func store(competition_id: String, round_id: String, tie_index: int,
		goals_home: int, goals_away: int, winner: String, pens: Vector2i,
		extra_time: bool) -> void:
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, pens.x, pens.y, 1 if extra_time else 0,
		 competition_id, round_id, tie_index])


static func install_round(competition_id: String, round_id: String, position: int,
		pairs: Array, rule: Dictionary, id_prefix: String, season_index: int = 0,
		defer_store: bool = false) -> void:
	if not LeagueTieStore.QuietCache.enabled:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, status, "
			+ "season_index) VALUES (?, ?, ?, 'open', ?);",
			[competition_id, round_id, position, season_index])
	var first_date := str(rule.get("date", ""))
	var second_date := str(rule.get("second_leg", ""))
	var legs := int(rule.get("legs", 1))
	var rows: Array = []
	var fixture_rows: Array = []
	var tie_dicts: Array = []
	var fixture_dicts: Array = []
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		rows.append([competition_id, round_id, i, home, away, "", 0, 0, -1, -1, 0,
			season_index])
		tie_dicts.append({"competition_id": competition_id, "round_id": round_id,
			"tie_index": i, "home_club_id": home, "away_club_id": away,
			"winner_club_id": "", "home_goals": 0, "away_goals": 0, "pens_home": -1,
			"pens_away": -1, "extra_time": 0, "season_index": season_index})
		for leg in range(1, legs + 1):
			var fixture_home := home if leg == 1 else away
			var fixture_away := away if leg == 1 else home
			var date := _leg_date(first_date, second_date, leg)
			var fixture_id := "%s-%s-%s-%02d-%d" % [id_prefix, competition_id, round_id,
				i, leg]
			var kickoff_time: String = FixtureCalendar.KICKOFF_TIMES[
				(i + leg) % FixtureCalendar.KICKOFF_TIMES.size()]
			fixture_rows.append([fixture_id, competition_id, position, date, kickoff_time,
				fixture_home, fixture_away, "pending", 0, 0, round_id, leg, season_index])
			fixture_dicts.append({"id": fixture_id, "competition_id": competition_id,
				"matchday": position, "kickoff": date, "kickoff_time": kickoff_time,
				"home_club_id": fixture_home, "away_club_id": fixture_away,
				"status": "pending", "watched": 0, "suggested": 0, "stage": round_id,
				"leg": leg, "season_index": season_index})
	if LeagueTieStore.QuietCache.enabled:
		LeagueTieStore.QuietCache.note_install(competition_id, round_id, position, season_index,
			tie_dicts, fixture_dicts, defer_store)
		if not defer_store:
			if not rows.is_empty():
				PLDatabase.insert_many("cup_tie",
					["competition_id", "round_id", "tie_index", "home_club_id", "away_club_id",
					"winner_club_id", "home_goals", "away_goals", "pens_home", "pens_away",
					"extra_time", "season_index"], rows, "REPLACE")
			if not fixture_rows.is_empty():
				PLDatabase.insert_many("league_fixture",
					["id", "competition_id", "matchday", "kickoff", "kickoff_time", "home_club_id",
					"away_club_id", "status", "watched", "suggested", "stage", "leg",
					"season_index"], fixture_rows, "REPLACE")
	else:
		PLDatabase.insert_many("cup_tie",
			["competition_id", "round_id", "tie_index", "home_club_id", "away_club_id",
			"winner_club_id", "home_goals", "away_goals", "pens_home", "pens_away",
			"extra_time", "season_index"], rows, "REPLACE")
		if not fixture_rows.is_empty():
			PLDatabase.insert_many("league_fixture",
				["id", "competition_id", "matchday", "kickoff", "kickoff_time", "home_club_id",
				"away_club_id", "status", "watched", "suggested", "stage", "leg",
				"season_index"], fixture_rows, "REPLACE")
	LeagueTieStore.QuietCache.note_round(competition_id, round_id)
	LeagueInterest.note_install()
	FixtureScheduler.settle(LeagueSave.current)


static func _leg_date(first_date: String, second_date: String, leg: int) -> String:
	if leg <= 1:
		return first_date
	if second_date != "":
		return second_date
	return FixtureCalendar.add_days(first_date, 7 * (leg - 1))


class QuietCache:
	static var enabled := false
	static var _epoch := -1
	static var _cache: Dictionary = {}
	static var _fixtures: Dictionary = {}
	static var _ties: Dictionary = {}
	static var _deferred_rounds: Dictionary = {}
	static var _deferred_tie_rows: Array = []
	static var _deferred_fixture_rows: Array = []
	static var _member_adds: Array = []
	static var _member_clears: Array = []


	static func begin() -> void:
		enabled = true
		_epoch = PLDatabase.db_epoch
		_cache.clear()
		_fixtures.clear()
		_ties.clear()
		_deferred_rounds.clear()
		_deferred_tie_rows.clear()
		_deferred_fixture_rows.clear()
		_member_adds.clear()
		_member_clears.clear()
		_prime_rounds()


	static func end() -> void:
		enabled = false
		_cache.clear()
		_fixtures.clear()
		_ties.clear()
		_deferred_rounds.clear()
		_deferred_tie_rows.clear()
		_deferred_fixture_rows.clear()
		_member_adds.clear()
		_member_clears.clear()
		_epoch = -1


	static func _ensure() -> void:
		if _epoch != PLDatabase.db_epoch:
			_cache.clear()
			_fixtures.clear()
			_ties.clear()
			_epoch = PLDatabase.db_epoch


	static func _prime_rounds() -> void:
		for row in PLDatabase.rows(
				"SELECT r.competition_id, r.round_id, COUNT(t.tie_index) AS n, "
				+ "SUM(CASE WHEN t.winner_club_id <> '' THEN 1 ELSE 0 END) AS done "
				+ "FROM cup_round r LEFT JOIN cup_tie t ON t.competition_id = r.competition_id "
				+ "AND t.round_id = r.round_id GROUP BY r.competition_id, r.round_id;"):
			var cid := str(row.get("competition_id", ""))
			var rid := str(row.get("round_id", ""))
			_cache["has|" + cid + "|" + rid] = true
			_cache["stage|" + cid + "|" + rid] = true
			var total := int(row.get("n", 0))
			var done := int(row.get("done", 0)) if row.get("done", null) != null else 0
			_cache["complete|" + cid + "|" + rid] = total > 0 and done >= total


	static func prime_competitions(ids: Array) -> void:
		if not enabled:
			return
		_ensure()
		for raw in ids:
			var cid := str(raw)
			if cid == "":
				continue
			for round_id in CompetitionRules.round_ids(cid):
				var rid := str(round_id)
				if not _cache.has("has|" + cid + "|" + rid):
					_cache["has|" + cid + "|" + rid] = false
				if not _cache.has("stage|" + cid + "|" + rid):
					_cache["stage|" + cid + "|" + rid] = false
				if not _fixtures.has("fix|" + cid + "|" + rid):
					_fixtures["fix|" + cid + "|" + rid] = []
				if not _ties.has("ties|" + cid + "|" + rid):
					_ties["ties|" + cid + "|" + rid] = []


	static func preload_active(ids: Array) -> void:
		if not enabled or ids.is_empty():
			return
		_ensure()
		for row in PLDatabase.select_in(
				"SELECT id, competition_id, kickoff, kickoff_time, stage, leg, matchday, "
				+ "home_club_id, away_club_id FROM league_fixture WHERE status <> 'played' AND",
				"competition_id", ids, " ORDER BY competition_id, stage, kickoff, kickoff_time, id;"):
			var key := "fix|" + str(row["competition_id"]) + "|" + str(row["stage"])
			if not _fixtures.has(key):
				_fixtures[key] = []
			(_fixtures[key] as Array).append(row)
		for row in PLDatabase.select_in(
				"SELECT * FROM cup_tie WHERE", "competition_id", ids,
				" ORDER BY competition_id, round_id, tie_index;"):
			var key := "ties|" + str(row["competition_id"]) + "|" + str(row["round_id"])
			if not _ties.has(key):
				_ties[key] = []
			(_ties[key] as Array).append(row)


	static func lookup(key: String) -> Variant:
		if not enabled:
			return null
		_ensure()
		if _cache.has(key):
			return _cache[key]
		return null


	static func put(key: String, value: Variant) -> void:
		if not enabled:
			return
		_ensure()
		_cache[key] = value


	static func fixtures_for(competition_id: String, stage: String) -> Variant:
		if not enabled:
			return null
		_ensure()
		var key := "fix|" + competition_id + "|" + stage
		if not _fixtures.has(key):
			return null
		return _fixtures[key]


	static func ties_for(competition_id: String, round_id: String) -> Variant:
		if not enabled:
			return null
		_ensure()
		var key := "ties|" + competition_id + "|" + round_id
		if not _ties.has(key):
			return null
		return _ties[key]


	static func note_round(competition_id: String, round_id: String) -> void:
		if not enabled:
			return
		_ensure()
		_cache["has|" + competition_id + "|" + round_id] = true
		_cache["stage|" + competition_id + "|" + round_id] = true
		_cache["complete|" + competition_id + "|" + round_id] = false


	static func note_stage(competition_id: String, round_id: String) -> void:
		if not enabled:
			return
		_ensure()
		_cache["stage|" + competition_id + "|" + round_id] = true
		_cache["has|" + competition_id + "|" + round_id] = true
		_cache["stage_done|" + competition_id + "|" + round_id] = false
		_fixtures.erase("fix|" + competition_id + "|" + round_id)
		_ties.erase("ties|" + competition_id + "|" + round_id)


	static func note_install(competition_id: String, round_id: String, position: int,
			season_index: int, tie_rows: Array, fixture_rows: Array, defer_store: bool) -> void:
		if not enabled:
			return
		_ensure()
		_ties["ties|" + competition_id + "|" + round_id] = tie_rows.duplicate(true)
		_fixtures["fix|" + competition_id + "|" + round_id] = fixture_rows.duplicate(true)
		_deferred_rounds["%s\u001f%s" % [competition_id, round_id]] = {
			"competition_id": competition_id, "round_id": round_id,
			"position": position, "status": "open", "season_index": season_index}
		if defer_store:
			_deferred_tie_rows.append_array(tie_rows)
			_deferred_fixture_rows.append_array(fixture_rows)


	static func invalidate_complete(competition_id: String, round_id: String) -> void:
		if enabled:
			_cache.erase("complete|" + competition_id + "|" + round_id)


	static func invalidate_stage_complete(competition_id: String, round_id: String) -> void:
		if enabled:
			_cache.erase("stage_done|" + competition_id + "|" + round_id)


	static func buffer_member_rows(rows: Array) -> void:
		if enabled:
			_member_adds.append_array(rows)


	static func buffer_member_clear(competition_id: String, role: String) -> void:
		if enabled:
			_member_clears.append([competition_id, role])


	static func put_winners(competition_id: String, round_id: String, winners: Array,
			losers: Array) -> void:
		if not enabled:
			return
		_ensure()
		_cache["winners|" + competition_id + "|" + round_id] = winners.duplicate()
		_cache["losers|" + competition_id + "|" + round_id] = losers.duplicate()


	static func winners_for(competition_id: String, round_id: String) -> Variant:
		return lookup("winners|" + competition_id + "|" + round_id)


	static func losers_for(competition_id: String, round_id: String) -> Variant:
		return lookup("losers|" + competition_id + "|" + round_id)


	static func take_deferred() -> Dictionary:
		var out := {
			"rounds": _deferred_rounds.values(),
			"ties": _deferred_tie_rows.duplicate(true),
			"fixtures": _deferred_fixture_rows.duplicate(true),
			"member_adds": _member_adds.duplicate(true),
			"member_clears": _member_clears.duplicate(true),
		}
		_deferred_rounds.clear()
		_deferred_tie_rows.clear()
		_deferred_fixture_rows.clear()
		_member_adds.clear()
		_member_clears.clear()
		return out
