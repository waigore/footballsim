class_name FixtureScheduler
extends RefCounted


const MIDWEEK := [2, 3, 4]
const MAX_MOVES := 512
const MAX_SEARCH_DAYS := 400
const REPORT_STAGE := "TIE"
const CONFLICT_KEY := "schedule_conflict"
const ERROR_KEY := "schedule_error"

static var apply_calls := 0

static var _defer_depth := 0
static var _defer_pending := false


static func defer_begin() -> void:
	_defer_depth += 1


static func defer_end(save: LeagueSave) -> void:
	if _defer_depth > 0:
		_defer_depth -= 1
	if _defer_depth > 0 or not _defer_pending:
		return
	_defer_pending = false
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
	var moved_id := ""
	var target := ""
	if fixture_id != "":
		target = _free_date(save, index, fixture_id, str(hit["date"]))
		if target != "":
			moved_id = fixture_id
	if moved_id == "":
		var candidates: Array = []
		if fixture_id != "" \
				and str((index["rows"][fixture_id] as Dictionary).get("stage", "")) != "":
			candidates.append(fixture_id)
		candidates.append_array(FixtureScheduleIndex.fallback_staged(index, hit, fixture_id))
		if fixture_id != "" \
				and str((index["rows"][fixture_id] as Dictionary).get("stage", "")) != "":
			for raw in candidates:
				if str(raw) == fixture_id:
					continue
				var forward_id := str(raw)
				var forward_from := str((index["rows"][forward_id] as Dictionary).get("kickoff", ""))
				target = _free_date(save, index, forward_id, forward_from)
				if target != "":
					moved_id = forward_id
					break
		if moved_id == "":
			for raw in candidates:
				var staged_id := str(raw)
				var before := str((index["rows"][staged_id] as Dictionary).get("kickoff", ""))
				target = _free_date_backward(save, index, staged_id, before)
				if target != "":
					moved_id = staged_id
					break
	if moved_id == "":
		blocked[key] = true
		var found := FixtureScheduleIndex.describe(index, hit)
		if fixture_id == "" or bool(found["fixed"]):
			(out["errors"] as Array).append(found)
		else:
			(out["conflicts"] as Array).append(found)
		return
	FixtureScheduleIndex.move(index, moved_id, target)
	(out["moved"] as Array).append({"id": moved_id, "from": str(hit["date"]), "to": target})


static func _free_date_backward(save: LeagueSave, index: Dictionary, fixture_id: String,
		before: String) -> String:
	if before == "":
		return ""
	var row: Dictionary = index["rows"][fixture_id]
	var competition_id := str(row.get("competition_id", ""))
	var rules := save.rules_for(competition_id)
	var lower := FixtureScheduleIndex.floor_date(index, fixture_id)
	var current := save.current_date()
	if current != "":
		var tomorrow := FixtureCalendar.add_days(current, 1)
		if tomorrow > lower:
			lower = tomorrow
	var season_start := str(rules.get("season_start", ""))
	if season_start != "" and season_start > lower:
		lower = season_start
	var upper := FixtureCalendar.add_days(before, -1)
	if lower != "" and upper < lower:
		return ""
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	var gap := FixtureBreak.window(rules)
	var floor_day := FixtureCalendar.days_from(lower) if lower != "" \
		else FixtureCalendar.days_from(upper) - MAX_SEARCH_DAYS
	for midweek_only in [true, false]:
		var day := FixtureCalendar.days_from(upper)
		var seen := 0
		while day >= floor_day and seen < MAX_SEARCH_DAYS:
			seen += 1
			var date := FixtureCalendar.date_from(day)
			var weekday := FixtureCalendar.weekday_of(day)
			day -= 1
			if midweek_only and not MIDWEEK.has(weekday):
				continue
			if FixtureBreak.covers(gap, date):
				continue
			if not FixtureScheduleIndex.is_free(index, date, home, away):
				continue
			return date
	return ""


static func settle(save: LeagueSave) -> void:
	if PLDatabase.defer_schedule:
		return
	if _defer_depth > 0:
		_defer_pending = true
		return
	apply(save)
	LeagueInterest.resync()
	FixturesConstraints.scan("fixtures")


static func installed_conflicts(save: LeagueSave, fixtures: Array) -> bool:
	if save == null or fixtures.is_empty():
		return false
	var dates: Dictionary = {}
	var counts: Dictionary = {}
	var ids: Array = []
	for raw in fixtures:
		var row: Dictionary = raw
		var date := str(row.get("kickoff", ""))
		var fixture_id := str(row.get("id", ""))
		if date == "" or fixture_id == "":
			continue
		dates[date] = true
		ids.append(fixture_id)
		for column in ["home_club_id", "away_club_id"]:
			var club := str(row.get(column, ""))
			if club == "":
				continue
			var cell := "%s|%s" % [date, club]
			counts[cell] = int(counts.get(cell, 0)) + 1
			if int(counts[cell]) > 1:
				return true
	if dates.is_empty():
		return false
	var date_list: Array = dates.keys()
	var binds: Array = date_list.duplicate()
	var sql := ("SELECT id, kickoff, home_club_id, away_club_id FROM league_fixture "
		+ "WHERE status <> 'played' AND stage <> 'TIE' AND kickoff IN ("
		+ ConstraintCommon.marks(date_list.size()) + ")")
	if not ids.is_empty():
		sql += " AND id NOT IN (" + ConstraintCommon.marks(ids.size()) + ")"
		binds.append_array(ids)
	for row in PLDatabase.rows(sql + ";", binds):
		var record: Dictionary = row
		var date := str(record.get("kickoff", ""))
		for column in ["home_club_id", "away_club_id"]:
			var club := str(record.get(column, ""))
			if club == "":
				continue
			var cell := "%s|%s" % [date, club]
			counts[cell] = int(counts.get(cell, 0)) + 1
			if int(counts[cell]) > 1:
				return true
	var reserved := FixtureScheduleIndex.reservations(save)
	for raw_date in date_list:
		var date := str(raw_date)
		var cell_reserved: Dictionary = reserved.get(date, {})
		for raw_club in cell_reserved.keys():
			if int(counts.get("%s|%s" % [date, str(raw_club)], 0)) > 0:
				return true
	return false


static func reconcile_after_install(save: LeagueSave, fixtures: Array) -> void:
	if save == null or PLDatabase.defer_schedule:
		return
	if LeagueTieQuietCache.enabled or installed_conflicts(save, fixtures):
		settle(save)
		return
	LeagueInterest.resync()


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
