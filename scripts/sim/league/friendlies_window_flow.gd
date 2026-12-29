class_name FriendliesWindowFlow
extends RefCounted


const FIXTURE_CHUNK := 800
const WRITE_CHUNK := 240
const META_TOUR_CYCLE := "friendly_tour_cycle"


static func run(season: LeagueSeason, cycle: String = "") -> Dictionary:
	var state := begin(season, cycle)
	if not bool(state.get("ok", false)):
		return state.get("result", {"ok": false, "reason": str(state.get("reason", ""))})
	while not step(state, -1):
		pass
	return state.get("result", {"ok": true})


static func begin(season: LeagueSeason, cycle: String = "") -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {"ok": false, "pending": false, "reason": "no_season",
			"result": {"ok": false, "reason": "no_season"}}
	var save := season.save
	if not save.ensure_open():
		return {"ok": false, "pending": false, "reason": "no_save",
			"result": {"ok": false, "reason": "no_save"}}
	return {"ok": true, "pending": true, "season": season, "save": save, "cycle": cycle,
		"phase": "init", "result": {}}


static func step(state: Dictionary, budget_usec: int = 0) -> bool:
	if not bool(state.get("pending", false)):
		return true
	var started := Time.get_ticks_usec()
	while bool(state.get("pending", false)):
		match str(state.get("phase", "")):
			"init":
				_phase_init(state)
			"windows":
				_phase_windows(state)
			"context":
				_phase_context(state)
			"clear":
				_phase_clear(state)
			"cups":
				_phase_cups(state)
			"tours":
				_phase_tours(state)
			"fill":
				_phase_fill(state)
			"write":
				_phase_write(state)
			_:
				_phase_finish(state)
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	return not bool(state.get("pending", false))


static func _phase_init(state: Dictionary) -> void:
	var save: LeagueSave = state["save"]
	var cycle := str(state["cycle"])
	save.reload()
	var season_index := save.season_index()
	if cycle != "":
		season_index = SeasonHemisphere.index_of(save, cycle)
	state["season_index"] = season_index
	if FriendliesWindows._already_minted(save, season_index, cycle):
		_skip(state)
		return
	var epoch := SeasonStart.epoch(SeasonStart.normalize_start(
		str(save.meta.get("season_start_epoch", ""))))
	state["epoch"] = epoch
	var leagues := _opening_leagues(save, cycle, season_index)
	if leagues.is_empty():
		_skip(state)
		return
	state["leagues"] = leagues
	state["windows"] = {}
	state["window_index"] = 0
	state["phase"] = "windows"


static func _skip(state: Dictionary) -> void:
	state["pending"] = false
	state["result"] = {"ok": true, "skipped": true}


static func _opening_leagues(save: LeagueSave, cycle: String,
		season_index: int) -> Array:
	if cycle == "" and season_index > 0:
		var out: Array = []
		for raw in save.actives:
			var cid := str(raw)
			if CompetitionRules.kind(cid) == "league":
				out.append(cid)
		return out
	return FriendliesWindows.opening_leagues(save, cycle)


static func _tour_cycle(save: LeagueSave, leagues: Array) -> String:
	var stored := str(save.meta.get(META_TOUR_CYCLE, ""))
	if stored != "" and SeasonHemisphere.CYCLES.has(stored):
		return stored
	return FriendliesWindows.tour_cycle(save, leagues)


static func _phase_windows(state: Dictionary) -> void:
	var save: LeagueSave = state["save"]
	var leagues: Array = state["leagues"]
	var windows: Dictionary = state["windows"]
	var index := int(state["window_index"])
	if index < leagues.size():
		var cid := str(leagues[index])
		var mw1 := FriendliesWindows.mw1_of(cid)
		if mw1 != "":
			var start := FixtureCalendar.add_days(mw1, -FriendliesWindows.WINDOW_DAYS)
			if start < str(state["epoch"]):
				start = str(state["epoch"])
			windows[cid] = {"start": start, "end": FixtureCalendar.add_days(mw1, -1),
				"mw1": mw1}
		state["window_index"] = index + 1
		return
	if windows.is_empty():
		_skip(state)
		return
	var tops := FriendliesWindows.opening_tops(leagues, windows)
	var top_cycles := {}
	for top in tops:
		top_cycles[top] = SeasonHemisphere.of(str(top))
	var t_cycle := _tour_cycle(save, leagues)
	var anchor := FriendliesWindows.tour_anchor(leagues, windows, t_cycle)
	var tours_on := not anchor.is_empty()
	var clubs := FriendliesWindows.clubs_with_windows(save, leagues, windows)
	if clubs.size() < 2:
		_skip(state)
		return
	state["tops"] = tops
	state["top_cycles"] = top_cycles
	state["t_cycle"] = t_cycle
	state["anchor"] = anchor
	state["tours_on"] = tours_on
	state["clubs"] = clubs
	state["seed"] = int(str(save.meta.get("seed", "0")))
	state["ctx_stage"] = "clubs"
	state["phase"] = "context"


static func _phase_context(state: Dictionary) -> void:
	var stage := str(state.get("ctx_stage", "clubs"))
	if stage == "clubs":
		_ctx_clubs(state)
		return
	if stage == "fixtures":
		_ctx_fixtures(state)
		return
	if stage == "reserved":
		_ctx_reserved(state)
		return
	_ctx_finish(state)


static func _ctx_clubs(state: Dictionary) -> void:
	var clubs: Array = state["clubs"]
	var club_by := {}
	var club_windows := {}
	var ties := {}
	var min_start := ""
	var max_end := ""
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club["id"])
		club_by[cid] = club
		var ws := str(club.get("window_start", ""))
		var we := str(club.get("window_end", ""))
		club_windows[cid] = {"start": ws, "end": we}
		ties[cid] = 0
		if min_start == "" or ws < min_start:
			min_start = ws
		if max_end == "" or we > max_end:
			max_end = we
	var supercups := {}
	for row in PLRepository.shared().competitions():
		var cid2 := str((row as Dictionary).get("id", ""))
		if LeagueCup.kind(cid2) == "supercup":
			supercups[cid2] = true
	state["ctx_partial"] = {"club_by": club_by, "club_windows": club_windows,
		"ties": ties, "min_start": min_start, "max_end": max_end, "supercups": supercups}
	state["ctx_occupied"] = {}
	state["ctx_blocked"] = {}
	state["fixture_last_id"] = ""
	state["ctx_stage"] = "fixtures"


static func _ctx_fixtures(state: Dictionary) -> void:
	var partial: Dictionary = state["ctx_partial"]
	var occupied: Dictionary = state["ctx_occupied"]
	var blocked: Dictionary = state["ctx_blocked"]
	var supercups: Dictionary = partial["supercups"]
	var last_id := str(state["fixture_last_id"])
	var rows := PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id, competition_id FROM league_fixture "
		+ "WHERE status <> 'played' AND stage <> ? AND id > ? ORDER BY id LIMIT ?;",
		[TieReports.STAGE, last_id, FIXTURE_CHUNK])
	for row in rows:
		var date := str(row["kickoff"])
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		cell[str(row["home_club_id"])] = true
		cell[str(row["away_club_id"])] = true
		if supercups.has(str(row.get("competition_id", ""))):
			blocked[date] = true
		last_id = str(row["id"])
	state["fixture_last_id"] = last_id
	if rows.size() < FIXTURE_CHUNK:
		state["ctx_stage"] = "reserved"


static func _ctx_reserved(state: Dictionary) -> void:
	var occupied: Dictionary = state["ctx_occupied"]
	var blocked: Dictionary = state["ctx_blocked"]
	var reserved := FixtureScheduleIndex.reservations(state["save"])
	for raw_date in reserved.keys():
		var date := str(raw_date)
		blocked[date] = true
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		for club in (reserved[date] as Dictionary).keys():
			cell[str(club)] = true
	state["ctx_stage"] = "venues"


static func _ctx_finish(state: Dictionary) -> void:
	var clubs: Array = state["clubs"]
	var venues: Array = []
	var all_venues: Array = []
	for raw in clubs:
		var stadium := str((raw as Dictionary).get("stadium", ""))
		if stadium != "" and not all_venues.has(stadium):
			all_venues.append(stadium)
	for row in PLRepository.shared().competitions():
		var rules: Variant = (row as Dictionary).get("rules", {})
		if rules is String:
			rules = JSON.parse_string(rules as String)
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
	var partial: Dictionary = state["ctx_partial"]
	state["ctx"] = {"season": state["season"], "season_index": int(state["season_index"]),
		"seed": int(state["seed"]), "clubs": clubs, "club_by": partial["club_by"],
		"club_windows": partial["club_windows"], "ties": partial["ties"],
		"occupied": state["ctx_occupied"], "blocked": state["ctx_blocked"], "dates": [],
		"venues": venues, "all_venues": all_venues, "day_counts": {},
		"start": partial["min_start"], "end": partial["max_end"],
		"windows": state["windows"], "top_ids": state["tops"],
		"top_cycles": state["top_cycles"], "tour_cycle": state["t_cycle"],
		"tour_anchor": state["anchor"], "tours_on": state["tours_on"],
		"cycle": state["cycle"]}
	state["phase"] = "clear"


static func _phase_clear(state: Dictionary) -> void:
	var cycle := str(state["cycle"])
	var season_index := int(state["season_index"])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	FriendliesWindows.clear_friendlies(cycle)
	var one_off := FriendliesWindows.one_off_id(cycle)
	var rules := {"kind": "friendly", "format": Friendlies.FORMAT_ONEOFF, "rounds": [],
		"hosted": false, "tour": false, "teams": 2, "cycle": cycle,
		"season_index": season_index, "window_start": "", "window_end": ""}
	FriendlyCups._write_competition(one_off, "Friendlies", "FRIENDLY", "", rules)
	state["one_off"] = one_off
	state["cup_index"] = 0
	state["phase"] = "cups"


static func _phase_cups(state: Dictionary) -> void:
	var ctx: Dictionary = state["ctx"]
	var tops: Array = ctx["top_ids"]
	var index := int(state["cup_index"])
	if index < tops.size():
		FriendliesWindowCups.install_nation(ctx, str(tops[index]))
		state["cup_index"] = index + 1
		return
	state["tour_index"] = 0
	state["phase"] = "tours" if bool(state.get("tours_on", false)) else "fill"


static func _phase_tours(state: Dictionary) -> void:
	var ctx: Dictionary = state["ctx"]
	var index := int(state["tour_index"])
	if index < 3:
		if index == 0:
			FriendliesWindowCups.install_tour(ctx, Friendlies.TOUR_AUDI, "Audi Cup",
				"AUDI CUP", Friendlies.FORMAT_AUDI)
		elif index == 1:
			FriendliesWindowCups.install_tour(ctx, Friendlies.TOUR_EMIRATES, "Emirates Cup",
				"EMIRATES CUP", Friendlies.FORMAT_EMIRATES)
		else:
			FriendliesWindowCups.install_tour(ctx, Friendlies.TOUR_ICC,
				"International Champions Cup", "INT CHAMPIONS CUP", Friendlies.FORMAT_ICC)
		state["tour_index"] = index + 1
		return
	state["phase"] = "fill"


static func _phase_fill(state: Dictionary) -> void:
	var ctx: Dictionary = state["ctx"]
	if not state.has("fill_state"):
		state["fill_state"] = FriendliesWindowPairing.begin_fill(ctx)
		return
	if not FriendliesWindowPairing.step_fill(ctx, state["fill_state"],
			LeagueBusyJob.BUDGET_USEC):
		return
	state["pairs"] = state["fill_state"]["pairs"]
	state["write_state"] = FriendliesWindowPairing.begin_write(ctx, state["pairs"],
		str(state["one_off"]))
	state["phase"] = "write"


static func _phase_write(state: Dictionary) -> void:
	if not FriendliesWindowPairing.step_write(state["ctx"], state["write_state"], WRITE_CHUNK):
		return
	state["phase"] = "finish"


static func _phase_finish(state: Dictionary) -> void:
	var save: LeagueSave = state["save"]
	var cycle := str(state["cycle"])
	var ctx: Dictionary = state["ctx"]
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	LeagueInterest.note_install()
	if cycle == "":
		save.put_meta(Friendlies.META_KEY, str(int(state["season_index"])))
	if str(save.meta.get(META_TOUR_CYCLE, "")) == "":
		var t_cycle := str(state.get("t_cycle", ""))
		if t_cycle != "":
			save.put_meta(META_TOUR_CYCLE, t_cycle)
	FriendliesWindows._write_windows(save, ctx["windows"], cycle)
	state["result"] = {"ok": true, "windows": ctx["windows"],
		"oneoffs": (state["pairs"] as Array).size(), "cycles": cycle}
	state["pending"] = false
