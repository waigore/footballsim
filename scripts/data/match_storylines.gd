class_name MatchStorylines
extends RefCounted


const PRE_ORDER := ["FINAL", "SEMI-FINAL", "KNOCKOUT", "TITLE RACE", "TOP-4 CLASH",
	"RELEGATION", "DERBY", "GIANT-KILLING", "STREAK", "HOT SEAT"]
const POST_ORDER := ["SHOOTOUT", "EXTRA TIME", "UPSET", "LATE WINNER", "10-MAN WIN",
	"COMEBACK", "HAT-TRICK", "NEW LEADERS", "STREAK SNAPPED", "STREAK", "FINAL", "DERBY"]
const DERBY_PAIRS := [
	["ENG-MUN1", "ENG-MCI1"], ["ENG-LIV1", "ENG-EVE1"], ["ENG-ARS1", "ENG-TOT1"],
	["ENG-CHE1", "ENG-FUL1"], ["ENG-NEW1", "ENG-SUN1"], ["ENG-AVL1", "ENG-WOL1"],
	["ENG-NFO1", "ENG-LEI1"], ["ENG-LIV1", "ENG-MUN1"],
	["SCO-CEL2", "SCO-RAN2"], ["SCO-HIBS1", "SCO-HOM2"], ["SCO-DDE1", "SCO-DUN1"],
	["ESP-RMA1", "ESP-BAR1"], ["ESP-RMA1", "ESP-ATM1"], ["ESP-BAR1", "ESP-ESP1"],
	["ESP-SEV1", "ESP-BET1"], ["ESP-ATH1", "ESP-RSO1"], ["ESP-VAL1", "ESP-LEV1"],
	["ITA-INT1", "ITA-MIL1"], ["ITA-JUV1", "ITA-INT1"], ["ITA-ROMA1", "ITA-LAZ1"],
	["ITA-JUV1", "ITA-TOR1"],
	["GER-DOR1", "GER-S041"], ["GER-HSV1", "GER-SVW1"], ["GER-FCB1", "GER-FCA1"],
	["FRA-PSG2", "FRA-OLM1"], ["FRA-PSG2", "FRA-PAR1"], ["FRA-LILL1", "FRA-RCL1"],
	["NED-AJA2", "NED-FEY2"], ["NED-AJA2", "NED-PSV1"], ["NED-FEY2", "NED-SPA1"],
	["POR-SLB1", "POR-FCP1"], ["POR-SLB1", "POR-SCP1"], ["POR-FCP1", "POR-SCP1"],
	["BEL-AND2", "BEL-CLU1"], ["BEL-AND2", "BEL-USG2"],
	["BRA-FLA1", "BRA-FLU1"], ["BRA-COR1", "BRA-PAL1"], ["BRA-PAL1", "BRA-SAO1"],
	["BRA-COR1", "BRA-SAO1"], ["BRA-FLA1", "BRA-VAS1"], ["BRA-GRE1", "BRA-INT1"],
	["BRA-CRU1", "BRA-CAM1"],
	["ARG-CABJ1", "ARG-RIV1"], ["ARG-RAC1", "ARG-IND1"], ["ARG-NOB1", "ARG-ROS1"],
	["ARG-EST1", "ARG-GLP1"],
]
const HEADLINE_CAP := 3

static var _day_cache := {}
static var _roundup_cache := {}
static var _story_cache := {}
static var _derby_set := {}
static var _modern_epoch := -1
static var _modern_stamp := -1
static var _modern_cached := false


static func derby_pairs() -> Array:
	return DERBY_PAIRS.duplicate(true)


static func is_derby(a: String, b: String) -> bool:
	if a == "" or b == "" or a == b:
		return false
	if _derby_set.is_empty():
		for pair in DERBY_PAIRS:
			_derby_set["%s|%s" % [str(pair[0]), str(pair[1])]] = true
			_derby_set["%s|%s" % [str(pair[1]), str(pair[0])]] = true
	return _derby_set.has("%s|%s" % [a, b])


static func clear_cache() -> void:
	_day_cache.clear()
	_roundup_cache.clear()
	_story_cache.clear()


static func pre_season(date: String) -> bool:
	if date == "" or PLDatabase.get_db() == null:
		return false
	if not PLDatabase.table_exists("save_meta"):
		return false
	if _modern_windows():
		return false
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'friendly_window_end';")
	var end := str(row.get("value", ""))
	return end != "" and date.substr(0, 10) <= end


static func _modern_windows() -> bool:
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("save_meta"):
		return false
	if _modern_epoch == PLDatabase.db_epoch and _modern_stamp == PLDatabase.write_stamp:
		return _modern_cached
	_modern_epoch = PLDatabase.db_epoch
	_modern_stamp = PLDatabase.write_stamp
	_modern_cached = not PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'friendly_windows' LIMIT 1;").is_empty()
	return _modern_cached


static func _pre_fixture(fixture: Dictionary) -> bool:
	var date := str(fixture.get("kickoff", "")).substr(0, 10)
	if _modern_windows():
		return CompetitionRules.kind(str(fixture.get("competition_id", ""))) == "friendly"
	return pre_season(date)


static func day(date: String) -> Dictionary:
	if date == "" or PLDatabase.get_db() == null:
		return _empty("", "none")
	if not _modern_windows() and pre_season(date):
		return _empty(date, "none")
	var fixtures := _day_fixtures(date)
	var open := false
	for fx in fixtures:
		if MatchStorylinesScore.competitive(fx) \
				and str((fx as Dictionary).get("status", "")) != "played":
			open = true
	var key := "%s|%s|%d|%d" % [date, "open" if open else "played",
		PLDatabase.db_epoch, PLDatabase.write_stamp]
	if _day_cache.has(key):
		return _day_cache[key] as Dictionary
	var result := _score_day(date, fixtures, open)
	_day_cache[key] = result
	return result


static func roundup(reports: Array) -> Dictionary:
	var fixtures: Array = []
	var events_by := {}
	for raw in reports:
		if not (raw is Dictionary):
			continue
		var report: Dictionary = raw
		var fixture = report.get("fixture", {})
		if not (fixture is Dictionary):
			continue
		var fx: Dictionary = (fixture as Dictionary).duplicate()
		var id := str(fx.get("id", ""))
		if id == "" or _pre_fixture(fx):
			continue
		var events: Array = report.get("events", fx.get("events", []))
		fx["events"] = events
		fixtures.append(fx)
		events_by[id] = events
	var sig := PackedStringArray()
	for fx in fixtures:
		sig.append("%s:%s:%d:%d" % [str(fx.get("id", "")), str(fx.get("status", "")),
			int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))])
	var key := "%s|%d|%d" % [",".join(sig), PLDatabase.db_epoch, PLDatabase.write_stamp]
	if _roundup_cache.has(key):
		return _roundup_cache[key] as Dictionary
	if fixtures.is_empty():
		var empty := _empty("", "post")
		_roundup_cache[key] = empty
		return empty
	var latest := ""
	for fx in fixtures:
		var day_text := str(fx.get("kickoff", "")).substr(0, 10)
		if day_text > latest:
			latest = day_text
	var ctx := MatchStorylinesContext.load_context(latest, fixtures)
	var entries := {}
	var pool: Array = []
	for fx in fixtures:
		if not MatchStorylinesScore.competitive(fx):
			continue
		var id := str(fx.get("id", ""))
		var story_signal := MatchStorylinesScore.post(fx, events_by.get(id, []), ctx)
		if story_signal.is_empty():
			continue
		var entry := _wrap(fx, story_signal, "post")
		entries[id] = entry
		pool.append(entry)
	var headlines := _headlines(pool)
	var result := {"date": latest, "phase": "post", "entries": entries,
		"headlines": headlines, "title": "TODAY'S STORIES" if not headlines.is_empty() else "",
		"has_suggestions": false}
	_roundup_cache[key] = result
	return result


static func story(fixture: Dictionary, events: Array = []) -> Dictionary:
	var id := str(fixture.get("id", ""))
	var key := "%s|%s|%d|%d|%d|%d|%d|%d|%d|%d" % [id, str(fixture.get("status", "")),
		int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0)),
		str(fixture.get("result_kind", "")).length(), events.size(),
		PLDatabase.write_stamp, PLDatabase.db_epoch,
		int(fixture.get("pens_home", -1)), int(fixture.get("pens_away", -1))]
	if _story_cache.has(key):
		return _story_cache[key] as Dictionary
	var date := str(fixture.get("kickoff", "")).substr(0, 10)
	if not MatchStorylinesScore.played_competitive(fixture) or _pre_fixture(fixture):
		var none := {"tag": "", "text": ""}
		_story_cache[key] = none
		return none
	var ctx := MatchStorylinesContext.load_context(date, [fixture])
	var story_signal := MatchStorylinesScore.post(fixture, events, ctx)
	if story_signal.is_empty():
		var quiet := {"tag": "", "text": MatchStoryCopy.quiet_story(fixture)}
		_story_cache[key] = quiet
		return quiet
	var entry := _wrap(fixture, story_signal, "post")
	var result := {"tag": str(entry.get("tag", "")), "text": MatchStoryCopy.story(entry),
		"entry": entry}
	_story_cache[key] = result
	return result


static func _empty(date: String, phase: String) -> Dictionary:
	return {"date": date, "phase": phase, "entries": {}, "headlines": [], "title": "",
		"has_suggestions": false}


static func _score_day(date: String, fixtures: Array, open: bool) -> Dictionary:
	if fixtures.is_empty():
		return _empty(date, "none")
	var ctx := MatchStorylinesContext.load_context(date, fixtures)
	var played_ids: Array = []
	for fx in fixtures:
		if str((fx as Dictionary).get("status", "")) == "played" \
				and MatchStorylinesScore.competitive(fx):
			played_ids.append(str((fx as Dictionary).get("id", "")))
	var events_by: Dictionary = _events_for(played_ids) if not played_ids.is_empty() else {}
	var entries := {}
	var pool: Array = []
	var suggestions := false
	var phase := "pre" if open else "post"
	for raw in fixtures:
		var fx: Dictionary = raw
		if not MatchStorylinesScore.competitive(fx):
			continue
		var id := str(fx.get("id", ""))
		var story_signal := {}
		if str(fx.get("status", "")) == "played":
			story_signal = MatchStorylinesScore.post(fx, events_by.get(id, []), ctx)
		else:
			story_signal = MatchStorylinesScore.pre(fx, ctx)
		if story_signal.is_empty():
			continue
		var entry := _wrap(fx, story_signal, "pre" if str(fx.get("status", "")) != "played" else "post")
		entries[id] = entry
		if str(entry.get("phase", "")) == phase:
			pool.append(entry)
		if str(entry.get("phase", "")) == "pre":
			suggestions = true
	var headlines := _headlines(pool)
	var title := ""
	if not headlines.is_empty():
		title = "TODAY'S HEADLINES" if open else "TODAY'S STORIES"
	return {"date": date, "phase": phase, "entries": entries, "headlines": headlines,
		"title": title, "has_suggestions": open and suggestions}


static func _day_fixtures(date: String) -> Array:
	return PLDatabase.rows(
		"SELECT f.*, h.name AS home_name, h.abbr AS home_abbr, a.name AS away_name, "
		+ "a.abbr AS away_abbr FROM league_fixture f JOIN club h ON h.id = f.home_club_id "
		+ "JOIN club a ON a.id = f.away_club_id WHERE f.kickoff = ? AND f.stage <> ? "
		+ "ORDER BY f.competition_id, f.kickoff_time, f.id;",
		[date, CompetitionRules.TIE_STAGE])


static func _events_for(fixture_ids: Array) -> Dictionary:
	var out := {}
	if fixture_ids.is_empty():
		return out
	var rows := PLDatabase.select_in(
		"SELECT e.*, p.name AS player_name FROM match_event e "
		+ "LEFT JOIN player p ON p.id = e.player_id WHERE", "e.fixture_id", fixture_ids,
		" ORDER BY e.fixture_id, e.minute, e.id;")
	for raw in rows:
		var row: Dictionary = raw
		var id := str(row.get("fixture_id", ""))
		if not out.has(id):
			out[id] = []
		(out[id] as Array).append(row)
	return out


static func _wrap(fixture: Dictionary, story_signal: Dictionary, phase: String) -> Dictionary:
	var fx: Dictionary = fixture.duplicate()
	var cid := str(fx.get("competition_id", ""))
	var comp_row: Dictionary = PLRepository.shared().competition(cid)
	var short := str(comp_row.get("short_name", comp_row.get("name", cid)))
	var tag := str(story_signal.get("tag", ""))
	var entry := {
		"tag": tag, "phase": phase, "weight": float(story_signal.get("weight", 0.0)),
		"rank": _rank(tag, phase), "fixture": fx,
		"home_name": str(fx.get("home_name", "")), "away_name": str(fx.get("away_name", "")),
		"competition_short": short if short != "" else cid.to_upper(),
		"facts": story_signal.get("facts", {}),
	}
	entry["hook"] = MatchStoryCopy.hook(entry)
	return entry


static func _rank(tag: String, phase: String) -> int:
	var order: Array = PRE_ORDER if phase == "pre" else POST_ORDER
	return order.find(tag)


static func _headlines(pool: Array) -> Array:
	var sorted: Array = pool.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 99))
		var rb := int(b.get("rank", 99))
		if ra != rb:
			return ra < rb
		var wa := float(a.get("weight", 0.0))
		var wb := float(b.get("weight", 0.0))
		if not is_equal_approx(wa, wb):
			return wa > wb
		return str((a.get("fixture", {}) as Dictionary).get("id", "")) \
			< str((b.get("fixture", {}) as Dictionary).get("id", "")))
	return sorted.slice(0, HEADLINE_CAP)
