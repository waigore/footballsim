class_name FixtureScheduler
extends RefCounted


const MIDWEEK := [2, 3, 4]
const MAX_MOVES := 512
const MAX_SEARCH_DAYS := 400
const REPORT_STAGE := "TIE"
const CONFLICT_KEY := "schedule_conflict"
const ERROR_KEY := "schedule_error"

static var apply_calls := 0
static var defer_depth := 0
static var defer_pending := false


static func defer_begin() -> void:
	defer_depth += 1


static func defer_end(save: LeagueSave) -> void:
	defer_depth = maxi(defer_depth - 1, 0)
	if defer_depth == 0 and defer_pending:
		defer_pending = false
		settle(save)


static func apply(save: LeagueSave) -> Dictionary:
	var state := FixtureSchedulerStep.begin(save)
	while not FixtureSchedulerStep.step(state, -1):
		pass
	return state["out"]


static func _reconcile(save: LeagueSave, index: Dictionary, hit: Dictionary,
		blocked: Dictionary, out: Dictionary) -> void:
	var key := "%s|%s" % [str(hit["date"]), str(hit["club"])]
	var fixture_id := FixtureScheduleIndex.yielder(index, hit)
	if fixture_id == "":
		blocked[key] = true
		var found := FixtureScheduleIndex.describe(index, hit)
		if bool(found["fixed"]):
			(out["errors"] as Array).append(found)
		else:
			(out["conflicts"] as Array).append(found)
		return
	var target := _free_date(save, index, fixture_id, str(hit["date"]))
	if target == "":
		blocked[key] = true
		(out["conflicts"] as Array).append(FixtureScheduleIndex.describe(index, hit))
		return
	FixtureScheduleIndex.move(index, fixture_id, target)
	(out["moved"] as Array).append({"id": fixture_id, "from": str(hit["date"]), "to": target})


static func settle(save: LeagueSave) -> void:
	if PLDatabase.defer_schedule:
		return
	if defer_depth > 0:
		defer_pending = true
		return
	apply(save)
	LeagueInterest.resync()
	FixturesConstraints.scan("fixtures")


static func reconcile_installed(save: LeagueSave, fixtures: Array) -> void:
	if PLDatabase.defer_schedule or save == null or fixtures.is_empty():
		return
	var reserved: Dictionary = FixtureScheduleIndex.reservations(save)
	var clauses: Array = []
	var binds: Array = []
	for raw in fixtures:
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		if date == "" or home == "" or away == "":
			continue
		clauses.append("(kickoff = ? AND (home_club_id IN (?, ?) OR away_club_id IN (?, ?)))")
		binds.append_array([date, home, away, home, away])
	if clauses.is_empty():
		return
	var updates: Array = []
	for raw in PLDatabase.rows(
			"SELECT id, competition_id, kickoff, home_club_id, away_club_id "
			+ "FROM league_fixture WHERE status <> 'played' AND stage = '' AND ("
			+ " OR ".join(clauses) + ");", binds):
		var row: Dictionary = raw
		var target := _free_installed_date(save, str(row.get("competition_id", "")),
			str(row.get("kickoff", "")), str(row.get("home_club_id", "")),
			str(row.get("away_club_id", "")), reserved)
		if target == "":
			continue
		updates.append([target, str(row.get("id", ""))])
	if not updates.is_empty():
		if PLDatabase.update_many(
				"UPDATE league_fixture SET kickoff = ? WHERE id = ?;", updates):
			PLRepository.shared().invalidate()
	LeagueInterest.resync()


static func _free_installed_date(save: LeagueSave, competition_id: String, after: String,
		home: String, away: String, reserved: Dictionary) -> String:
	var rules := save.rules_for(competition_id)
	var final := str(rules.get("season_end", ""))
	if final == "":
		return ""
	var gap := FixtureBreak.window(rules)
	var lower := FixtureCalendar.add_days(after, 1)
	if lower > final:
		return ""
	var last_day := FixtureCalendar.days_from(final)
	for midweek_only in [true, false]:
		var day := FixtureCalendar.days_from(lower)
		var seen := 0
		while day <= last_day and seen < MAX_SEARCH_DAYS:
			seen += 1
			var date := FixtureCalendar.date_from(day)
			var weekday := FixtureCalendar.weekday_of(day)
			day += 1
			if FixtureBreak.covers(gap, date):
				continue
			if midweek_only and not MIDWEEK.has(weekday):
				continue
			if _installed_date_taken(reserved, date, home, away):
				continue
			return date
	return ""


static func _installed_date_taken(reserved: Dictionary, date: String, home: String,
		away: String) -> bool:
	var held: Dictionary = reserved.get(date, {})
	if held.has(home) or held.has(away):
		return true
	return not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE status <> 'played' AND kickoff = ? "
		+ "AND (home_club_id IN (?, ?) OR away_club_id IN (?, ?)) LIMIT 1;",
		[date, home, away, home, away]).is_empty()


static func conflicts(save: LeagueSave) -> Array:
	if save == null:
		return []
	var parsed: Variant = JSON.parse_string(str(save.meta.get(CONFLICT_KEY, "[]")))
	return parsed if parsed is Array else []


static func errors(save: LeagueSave) -> Array:
	if save == null:
		return []
	var parsed: Variant = JSON.parse_string(str(save.meta.get(ERROR_KEY, "[]")))
	return parsed if parsed is Array else []


static func playable(save: LeagueSave, rows: Array) -> Array:
	var keep := {}
	var index := _empty_index(save, rows)
	if index.is_empty():
		for row in rows:
			keep[str((row as Dictionary).get("id", ""))] = true
		return rows
	for row in _priority(rows):
		var date := str((row as Dictionary).get("kickoff", ""))
		var home := str((row as Dictionary).get("home_club_id", ""))
		var away := str((row as Dictionary).get("away_club_id", ""))
		if not FixtureScheduleIndex.is_free(index, date, home, away):
			continue
		FixtureScheduleIndex.occupy(index, date, home, away)
		keep[str((row as Dictionary).get("id", ""))] = true
	var out: Array = []
	for row in rows:
		if keep.has(str((row as Dictionary).get("id", ""))):
			out.append(row)
	return out


static func _empty_index(save: LeagueSave, rows: Array) -> Dictionary:
	if save == null or rows.is_empty():
		return {}
	var order := {}
	for i in range(save.actives.size()):
		order[str(save.actives[i])] = i
	return {"rows": {}, "on": {}, "order": order, "final": {},
		"reserved": FixtureScheduleIndex.reservations(save), "pending": {},
		"dirty": {}, "_built": true}


static func deferred(save: LeagueSave, rows: Array) -> Array:
	var keep := {}
	for row in playable(save, rows):
		keep[str((row as Dictionary).get("id", ""))] = true
	var out: Array = []
	for row in rows:
		if not keep.has(str((row as Dictionary).get("id", ""))):
			out.append(row)
	return out


static func reschedule(save: LeagueSave, rows: Array, after: String) -> Array:
	var out: Array = []
	if rows.is_empty():
		return out
	var index := FixtureScheduleIndex.build(save)
	for row in rows:
		var fixture_id := str((row as Dictionary).get("id", ""))
		if not index["rows"].has(fixture_id):
			continue
		var target := _free_date(save, index, fixture_id, after)
		if target == "":
			continue
		FixtureScheduleIndex.move(index, fixture_id, target)
		out.append({"id": fixture_id, "from": str((row as Dictionary).get("kickoff", "")),
			"to": target})
	if not out.is_empty():
		FixtureScheduleIndex.flush(index)
		PLRepository.shared().invalidate()
	return out


static func _store(save: LeagueSave, out: Dictionary) -> void:
	var conflicts := JSON.stringify(out.get("conflicts", []))
	var errors := JSON.stringify(out.get("errors", []))
	if str(save.meta.get(CONFLICT_KEY, "")) != conflicts:
		save.put_meta(CONFLICT_KEY, conflicts)
	if str(save.meta.get(ERROR_KEY, "")) != errors:
		save.put_meta(ERROR_KEY, errors)


static func _priority(rows: Array) -> Array:
	var watched: Array = []
	var fixed: Array = []
	var league: Array = []
	for row in rows:
		if int((row as Dictionary).get("watched", 0)) == 1:
			watched.append(row)
		elif str((row as Dictionary).get("stage", "")) != "":
			fixed.append(row)
		else:
			league.append(row)
	return watched + fixed + league


static func _free_date(save: LeagueSave, index: Dictionary, fixture_id: String,
		after: String) -> String:
	var row: Dictionary = index["rows"][fixture_id]
	var competition_id := str(row.get("competition_id", ""))
	var final := FixtureScheduleIndex.final_date(index, save, competition_id)
	if final == "":
		return ""
	var floor := after
	var current := save.current_date()
	if current != "" and current > floor:
		floor = current
	var lower := FixtureCalendar.add_days(floor, 1)
	if lower > final:
		return ""
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	var last_matchday := str((index["final"] as Dictionary).get(competition_id, ""))
	var gap := FixtureBreak.window(save.rules_for(competition_id))
	for midweek_only in [true, false]:
		for avoid_final in [true, false]:
			var found := _search(index, [lower, final, last_matchday], midweek_only,
				avoid_final, gap, home, away)
			if found != "":
				return found
	return ""


static func _search(index: Dictionary, span: Array, midweek_only: bool, avoid_final: bool,
		gap: Array, home: String, away: String) -> String:
	var day := FixtureCalendar.days_from(str(span[0]))
	var last := FixtureCalendar.days_from(str(span[1]))
	var last_matchday := str(span[2])
	var seen := 0
	while day <= last and seen < MAX_SEARCH_DAYS:
		seen += 1
		var date := FixtureCalendar.date_from(day)
		var weekday := FixtureCalendar.weekday_of(day)
		day += 1
		if FixtureBreak.covers(gap, date):
			continue
		if avoid_final and last_matchday != "" and date == last_matchday:
			continue
		if midweek_only and not MIDWEEK.has(weekday):
			continue
		if not FixtureScheduleIndex.is_free(index, date, home, away):
			continue
		return date
	return ""
