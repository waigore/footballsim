class_name FriendliesMint
extends RefCounted


const LEGACY_WINDOW_DAYS := 14


static func run(season: LeagueSeason, cycle: String = "") -> Dictionary:
	var state := begin_state(season, cycle)
	if not bool(state.get("ok", false)):
		return state.get("result", {"ok": false, "reason": str(state.get("reason", ""))})
	while bool(state.get("pending", false)):
		if step_state(state, -1):
			break
	return state.get("result", {"ok": true})


static func begin_state(season: LeagueSeason, cycle: String = "") -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {"ok": false, "pending": false, "reason": "no_season",
			"result": {"ok": false, "reason": "no_season"}}
	if FriendliesWindows.is_modern(season.save):
		return FriendliesWindowFlow.begin(season, cycle)
	var result := _run_legacy(season)
	return {"ok": bool(result.get("ok", false)), "pending": false,
		"reason": str(result.get("reason", "")), "result": result}


static func step_state(state: Dictionary, budget_usec: int = -1) -> bool:
	if not bool(state.get("pending", false)):
		return true
	return FriendliesWindowFlow.step(state, budget_usec)


static func _run_legacy(season: LeagueSeason) -> Dictionary:
	var save := season.save
	if not save.ensure_open():
		return {"ok": false, "reason": "no_save"}
	save.reload()
	var season_index := save.season_index()
	if str(save.meta.get(Friendlies.META_KEY, "")) == str(season_index) \
			and not _friendly_ids().is_empty():
		return {"ok": true, "skipped": true}
	var league_ids: Array = save.full_actives()
	var first_league := _first_league_date(league_ids)
	if first_league == "":
		return {"ok": false, "reason": "no_league_fixtures"}
	var end := FixtureCalendar.add_days(first_league, -1)
	var start := FixtureCalendar.add_days(end, -(LEGACY_WINDOW_DAYS - 1))
	var clubs := _clubs(league_ids)
	if clubs.size() < 2:
		return {"ok": false, "reason": "too_few_clubs"}
	var seed := int(str(save.meta.get("seed", "0")))
	var ctx := _context(season, season_index, seed, start, end, clubs)
	var start_epoch := str(save.meta.get("season_start_epoch", ""))
	var alignment_raw := str(save.meta.get("season_alignment", ""))
	var clipped := alignment_raw != "" and alignment_raw != "{}" and alignment_raw != "[]"
	if SeasonStart.valid(start_epoch) and clipped:
		var epoch_date := SeasonStart.epoch(start_epoch)
		if str(ctx["start"]) < epoch_date:
			ctx["start"] = epoch_date
		var kept: Array = []
		for raw_day in (ctx["dates"] as Array):
			if str(raw_day) >= epoch_date:
				kept.append(raw_day)
		ctx["dates"] = kept
		if kept.is_empty():
			return {"ok": true, "skipped": true}
	start = str(ctx["start"])
	if start > end:
		return {"ok": true, "skipped": true}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	_clear()
	var rules := {"kind": "friendly", "format": Friendlies.FORMAT_ONEOFF, "rounds": [],
		"hosted": false, "tour": false, "teams": 2}
	FriendlyCups._write_competition(Friendlies.ONE_OFF_ID, "Friendlies", "FRIENDLY", "",
		rules)
	FriendlyCups.install(ctx)
	var filled := FriendlyPairing.fill_oneoffs(clubs, ctx["ties"], seed, season_index,
		ClubLinks.partner_set())
	_write_oneoffs(ctx, filled["pairs"])
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	LeagueInterest.note_install()
	save.put_meta(Friendlies.META_KEY, str(season_index))
	save.put_meta(Friendlies.META_WINDOW_END, end)
	save.put_meta("friendly_window_start", start)
	var earliest := _min_fixture_date()
	if earliest != "":
		save.set_date(earliest)
	return {"ok": true, "start": start, "end": end,
		"oneoffs": (filled["pairs"] as Array).size(), "cups": (ctx["dates"] as Array).size()}


static func _first_league_date(league_ids: Array) -> String:
	if league_ids.is_empty():
		return ""
	var marks := ConstraintCommon.marks(league_ids.size())
	var binds: Array = []
	for cid in league_ids:
		binds.append(str(cid))
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id IN ("
		+ marks + ") AND status <> 'played' AND stage <> ?;", binds + [TieReports.STAGE])
	if row.get("d", null) == null:
		return ""
	return str(row["d"])


static func _clubs(league_ids: Array) -> Array:
	if league_ids.is_empty():
		return []
	var marks := ConstraintCommon.marks(league_ids.size())
	var binds: Array = []
	for cid in league_ids:
		binds.append(str(cid))
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, competition_id, name, abbr, country, stadium, capacity FROM club "
			+ "WHERE stub = 0 AND competition_id IN (" + marks + ") ORDER BY id;", binds):
		var comp := str(row["competition_id"])
		var nation := LeagueTiers.country_of(comp)
		if nation == "":
			nation = str(row.get("country", ""))
		out.append({
			"id": str(row["id"]), "competition_id": comp, "name": str(row["name"]),
			"abbr": str(row["abbr"]), "nation": nation,
			"stadium": str(row.get("stadium", "")),
			"city": str(row.get("city", "")),
			"capacity": int(row.get("capacity", 0)),
		})
	return out


static func _context(season: LeagueSeason, season_index: int, seed: int, start: String,
		end: String, clubs: Array) -> Dictionary:
	var save := season.save
	var club_by := {}
	for club in clubs:
		club_by[str((club as Dictionary)["id"])] = club
	var occupancy := _occupancy(save)
	var occupied: Dictionary = occupancy["occupied"]
	var blocked: Dictionary = occupancy["blocked"]
	var earliest_existing := str(occupancy["earliest"])
	if earliest_existing != "" and earliest_existing < start:
		start = earliest_existing
		if blocked.has(start):
			start = FixtureCalendar.add_days(start, -1)
	var venues := _venues(clubs)
	var ties := {}
	for club in clubs:
		ties[str((club as Dictionary)["id"])] = 0
	return {
		"season": season, "season_index": season_index, "seed": seed,
		"clubs": clubs, "club_by": club_by, "ties": ties,
		"occupied": occupied, "blocked": blocked, "dates": _open_dates(start, end, blocked),
		"venues": venues["neutral"], "all_venues": venues["all"], "day_counts": {},
		"start": start, "end": end,
	}


static func _occupancy(save: LeagueSave) -> Dictionary:
	var occupied := {}
	var blocked := {}
	var earliest_existing := ""
	for row in PLDatabase.rows(
			"SELECT kickoff, home_club_id, away_club_id, competition_id FROM league_fixture "
			+ "WHERE status <> 'played' AND stage <> ?;", [TieReports.STAGE]):
		var date := str(row["kickoff"])
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		cell[str(row["home_club_id"])] = true
		cell[str(row["away_club_id"])] = true
		if LeagueCup.kind(str(row.get("competition_id", ""))) == "supercup":
			blocked[date] = true
		if earliest_existing == "" or date < earliest_existing:
			earliest_existing = date
	var reserved := FixtureScheduleIndex.reservations(save)
	for raw in reserved.keys():
		var date := str(raw)
		blocked[date] = true
		if earliest_existing == "" or date < earliest_existing:
			earliest_existing = date
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		for club in (reserved[date] as Dictionary).keys():
			cell[str(club)] = true
	return {"occupied": occupied, "blocked": blocked, "earliest": earliest_existing}


static func _open_dates(start: String, end: String, blocked: Dictionary) -> Array:
	var dates: Array = []
	var day := FixtureCalendar.days_from(start)
	var last := FixtureCalendar.days_from(end)
	while day <= last:
		var date := FixtureCalendar.date_from(day)
		day += 1
		if blocked.has(date):
			continue
		dates.append(date)
	return dates


static func _venues(clubs: Array) -> Dictionary:
	var venues: Array = []
	var all_venues: Array = []
	for club in clubs:
		var stadium := str((club as Dictionary).get("stadium", ""))
		if stadium != "" and not all_venues.has(stadium):
			all_venues.append(stadium)
	for row in PLRepository.shared().competitions():
		var rules: Variant = (row as Dictionary).get("rules", {})
		if not rules is Dictionary:
			continue
		for entry in (rules as Dictionary).get("rounds", []):
			if not entry is Dictionary:
				continue
			if str((entry as Dictionary).get("host", "")) != "neutral":
				continue
			var venue := str((entry as Dictionary).get("venue", ""))
			if venue != "" and not venues.has(venue):
				venues.append(venue)
	venues.sort()
	for venue in venues:
		if not all_venues.has(venue):
			all_venues.append(venue)
	all_venues.sort()
	return {"neutral": venues, "all": all_venues}


static func _clear() -> void:
	var ids := _friendly_ids()
	if ids.is_empty():
		return
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = []
	for cid in ids:
		binds.append(str(cid))
	var fixture_marks := "SELECT id FROM league_fixture WHERE competition_id IN (" + marks + ")"
	PLDatabase.execute("DELETE FROM match_event WHERE fixture_id IN (" + fixture_marks + ");",
		binds)
	PLDatabase.execute(
		"DELETE FROM goal_highlight WHERE fixture_id IN (" + fixture_marks + ");", binds)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id IN (" + marks + ");",
		binds)
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id IN (" + marks + ");",
		binds)
	PLDatabase.execute("DELETE FROM league_player_stat WHERE competition_id IN ("
		+ marks + ");", binds)
	PLDatabase.execute("DELETE FROM league_discipline WHERE competition_id IN ("
		+ marks + ");", binds)
	PLDatabase.execute("DELETE FROM league_absence WHERE competition_id IN ("
		+ marks + ");", binds)
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id IN (" + marks + ");",
		binds)
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id IN (" + marks + ");",
		binds)
	LeagueMembership.clear_competitions(ids, false)
	PLDatabase.execute("DELETE FROM save_competition WHERE competition_id IN ("
		+ marks + ");", binds)
	PLDatabase.execute("DELETE FROM competition WHERE id IN (" + marks + ");", binds)


static func _friendly_ids() -> Array:
	var out: Array = []
	if PLDatabase.get_db() == null:
		return out
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id;"):
		var parsed: Variant = row.get("rules", "{}")
		var data: Variant = parsed if parsed is Dictionary else JSON.parse_string(str(parsed))
		if data is Dictionary and str((data as Dictionary).get("kind", "")) == "friendly":
			out.append(str(row.get("id", "")))
	return out


static func _write_oneoffs(ctx: Dictionary, pairs: Array) -> void:
	if pairs.is_empty():
		return
	var season_index := int(ctx["season_index"])
	var seed := int(ctx["seed"])
	var rng := Friendlies.rng_for(seed, season_index, "oneoff_dates")
	var occupied: Dictionary = ctx["occupied"]
	var dates: Array = ctx["dates"]
	var venues: Array = ctx["venues"] if not (ctx["venues"] as Array).is_empty() \
		else ctx["all_venues"]
	var start := str(ctx["start"])
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		var chosen := _oneoff_date(occupied, dates, home, away, ctx, rng, i)
		if chosen == "":
			continue
		if not occupied.has(chosen):
			occupied[chosen] = {}
		var cell: Dictionary = occupied[chosen]
		cell[home] = true
		cell[away] = true
		var counts: Dictionary = ctx["day_counts"]
		counts[chosen] = int(counts.get(chosen, 0)) + 1
		var matchday := FixtureCalendar.days_from(chosen) - FixtureCalendar.days_from(start) + 1
		var venue := ""
		if not venues.is_empty():
			venue = str(venues[(i + absi(rng.randi())) % venues.size()])
		var fx_id := "fr-%d-%04d" % [season_index, i]
		var fx := {
			"id": fx_id, "competition_id": Friendlies.ONE_OFF_ID, "matchday": matchday,
			"kickoff": chosen, "kickoff_time": FixtureCalendar.KICKOFF_TIMES[i % 3],
			"home": home, "away": away, "stage": "", "venue": venue,
		}
		_write_oneoff(fx, season_index)


static func _oneoff_date(occupied: Dictionary, dates: Array, home: String, away: String,
		ctx: Dictionary, rng: RandomNumberGenerator, index: int) -> String:
	var counts: Dictionary = ctx["day_counts"]
	var offset := absi(rng.randi() + index) % maxi(dates.size(), 1)
	var best := ""
	var best_count := 999999
	for step in range(dates.size()):
		var date := str(dates[(offset + step) % dates.size()])
		var cell: Dictionary = occupied.get(date, {})
		if cell.has(home) or cell.has(away):
			continue
		var count := int(counts.get(date, 0))
		if count < best_count:
			best_count = count
			best = date
			if count == 0:
				break
	return best


static func _write_oneoff(fx: Dictionary, season_index: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, watch_choice, "
		+ "suggested, stage, leg, season_index, venue) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', 0, 'unset', 0, '', 0, ?, ?);",
		[str(fx["id"]), str(fx["competition_id"]), int(fx["matchday"]), str(fx["kickoff"]),
		 str(fx["kickoff_time"]), str(fx["home"]), str(fx["away"]), season_index,
		 str(fx["venue"])])


static func _min_fixture_date() -> String:
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE stage <> ?;", [TieReports.STAGE])
	if row.get("d", null) == null:
		return ""
	return str(row["d"])
