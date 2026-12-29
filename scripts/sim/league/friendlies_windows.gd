class_name FriendliesWindows
extends RefCounted


const WINDOW_DAYS := 21
const META_WINDOWS := "friendly_windows"


static func one_off_id(cycle: String) -> String:
	return Friendlies.ONE_OFF_ID if cycle == "" else Friendlies.ONE_OFF_ID + "_" + cycle


static func windows(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var raw := str(season.save.meta.get(META_WINDOWS, ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}

static func is_modern(save: LeagueSave) -> bool:
	if save == null:
		return false
	var raw := str(save.meta.get("season_alignment", ""))
	return raw != "" and raw != "{}" and raw != "[]"


static func run(season: LeagueSeason, cycle: String = "") -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {"ok": false, "reason": "no_season"}
	var save := season.save
	if not save.ensure_open():
		return {"ok": false, "reason": "no_save"}
	save.reload()
	var season_index := save.season_index()
	if cycle != "":
		season_index = SeasonHemisphereRollover.index_of(save, cycle)
	if _already_minted(save, season_index, cycle):
		return {"ok": true, "skipped": true}
	var epoch := SeasonStart.epoch(SeasonStart.normalize_start(
		str(save.meta.get("season_start_epoch", ""))))
	var leagues := opening_leagues(save, cycle)
	if leagues.is_empty():
		return {"ok": true, "skipped": true}
	var windows := build_windows(leagues, epoch)
	if windows.is_empty():
		return {"ok": true, "skipped": true}
	var tops := opening_tops(leagues, windows)
	var top_cycles := {}
	for top in tops:
		top_cycles[top] = SeasonHemisphere.of(str(top))
	var t_cycle := tour_cycle(save, leagues)
	var anchor := tour_anchor(leagues, windows, t_cycle)
	var tours_on := not anchor.is_empty()
	var clubs := clubs_with_windows(save, leagues, windows)
	if clubs.size() < 2:
		return {"ok": true, "skipped": true}
	var seed := int(str(save.meta.get("seed", "0")))
	var ctx := context(season, season_index, seed, windows, clubs, tops, top_cycles,
		t_cycle, anchor, tours_on, cycle)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	clear_friendlies(cycle)
	var one_off := one_off_id(cycle)
	var rules := {"kind": "friendly", "format": Friendlies.FORMAT_ONEOFF, "rounds": [],
		"hosted": false, "tour": false, "teams": 2, "cycle": cycle,
		"season_index": season_index, "window_start": "", "window_end": ""}
	FriendlyCups._write_competition(one_off, "Friendlies", "FRIENDLY", "", rules)
	FriendliesWindowCups.install_cups(ctx)
	var pairs := FriendliesWindowPairing.fill_oneoffs(ctx)
	FriendliesWindowPairing.write_oneoffs(ctx, pairs, one_off)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	LeagueInterest.note_install()
	if cycle == "":
		save.put_meta(Friendlies.META_KEY, str(season_index))
	_write_windows(save, windows, cycle)
	return {"ok": true, "windows": windows, "oneoffs": pairs.size(),
		"cycles": cycle}


static func _already_minted(save: LeagueSave, season_index: int, cycle: String) -> bool:
	for row in PLDatabase.rows("SELECT rules FROM competition ORDER BY id;"):
		var parsed: Variant = row.get("rules", "{}")
		var data: Variant = parsed if parsed is Dictionary else JSON.parse_string(str(parsed))
		if not data is Dictionary:
			continue
		var rules: Dictionary = data
		if str(rules.get("kind", "")) != "friendly":
			continue
		if int(rules.get("season_index", -1)) != season_index:
			continue
		if cycle == "" or str(rules.get("cycle", "")) == cycle:
			return true
	if cycle == "" and str(save.meta.get(Friendlies.META_KEY, "")) == str(season_index):
		return true
	return false


static func _alignment_map(save: LeagueSave) -> Dictionary:
	var raw := str(save.meta.get("season_alignment", ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func opening_leagues(save: LeagueSave, cycle: String = "") -> Array:
	var align := _alignment_map(save)
	var out: Array = []
	for raw in save.actives:
		var cid := str(raw)
		if CompetitionRules.kind(cid) != "league":
			continue
		var info := align.get(cid, {})
		var midseason := false
		if info is Dictionary:
			midseason = str((info as Dictionary).get("mode", "")) == "midseason"
		if cycle == "":
			if not midseason:
				out.append(cid)
		elif SeasonHemisphere.of(cid) == cycle:
			out.append(cid)
	return out


static func mw1_of(cid: String) -> String:
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = ? "
		+ "AND status <> 'played' AND stage <> ?;", [cid, TieReports.STAGE])
	if row.get("d", null) == null:
		return ""
	return str(row["d"])


static func build_windows(league_ids: Array, epoch: String) -> Dictionary:
	var out := {}
	for raw in league_ids:
		var cid := str(raw)
		var mw1 := mw1_of(cid)
		if mw1 == "":
			continue
		var start := FixtureCalendar.add_days(mw1, -WINDOW_DAYS)
		if start < epoch:
			start = epoch
		var end := FixtureCalendar.add_days(mw1, -1)
		out[cid] = {"start": start, "end": end, "mw1": mw1}
	return out


static func opening_tops(league_ids: Array, windows: Dictionary) -> Array:
	var out: Array = []
	for raw in league_ids:
		var cid := str(raw)
		if int(LeagueTiers.tier_of(cid)) != 0:
			continue
		var win: Dictionary = windows.get(cid, {})
		if win.is_empty():
			continue
		if str(win.get("start", "")) > str(win.get("end", "")):
			continue
		out.append(cid)
	return out


static func tour_cycle(save: LeagueSave, league_ids: Array = []) -> String:
	for raw in save.actives:
		var cid := str(raw)
		if CompetitionRules.kind(cid) != "league":
			continue
		if SeasonHemisphere.of(cid) == SeasonHemisphere.EUROPE:
			return SeasonHemisphere.EUROPE
	var best := ""
	var best_mw1 := ""
	for raw in league_ids:
		var cid := str(raw)
		var mw1 := mw1_of(cid)
		if mw1 == "":
			continue
		if best == "" or mw1 < best_mw1:
			best = SeasonHemisphere.of(cid)
			best_mw1 = mw1
	return best


static func tour_anchor(league_ids: Array, windows: Dictionary, t_cycle: String) -> String:
	if t_cycle == "":
		return ""
	var best := ""
	var best_mw1 := ""
	for raw in league_ids:
		var cid := str(raw)
		if SeasonHemisphere.of(cid) != t_cycle:
			continue
		var win: Dictionary = windows.get(cid, {})
		if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
			continue
		if int(LeagueTiers.tier_of(cid)) != 0 and best != "":
			continue
		var mw1 := str(win.get("mw1", ""))
		if best == "" or mw1 < best_mw1:
			best = cid
			best_mw1 = mw1
	return best


static func clubs_with_windows(save: LeagueSave, league_ids: Array,
		windows: Dictionary) -> Array:
	if league_ids.is_empty():
		return []
	var marks := ConstraintCommon.marks(league_ids.size())
	var binds: Array = []
	for cid in league_ids:
		binds.append(str(cid))
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, competition_id, name, abbr, country, stadium, city, capacity FROM club "
			+ "WHERE stub = 0 AND competition_id IN (" + marks + ") ORDER BY id;", binds):
		var comp := str(row.get("competition_id", ""))
		var win: Dictionary = windows.get(comp, {})
		if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
			continue
		var nation := LeagueTiers.country_of(comp)
		if nation == "":
			nation = str(row.get("country", ""))
		out.append({
			"id": str(row["id"]), "competition_id": comp, "name": str(row["name"]),
			"abbr": str(row["abbr"]), "nation": nation,
			"stadium": str(row.get("stadium", "")), "city": str(row.get("city", "")),
			"capacity": int(row.get("capacity", 0)),
			"window_start": str(win["start"]), "window_end": str(win["end"]),
			"mw1": str(win.get("mw1", "")),
		})
	return out


static func context(season: LeagueSeason, season_index: int, seed: int,
		windows: Dictionary, clubs: Array, tops: Array, top_cycles: Dictionary,
		t_cycle: String, anchor: String, tours_on: bool, cycle: String) -> Dictionary:
	var save := season.save
	var club_by := {}
	var club_windows := {}
	var min_start := ""
	var max_end := ""
	var ties := {}
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club["id"])
		club_by[cid] = club
		club_windows[cid] = {"start": str(club.get("window_start", "")),
			"end": str(club.get("window_end", ""))}
		ties[cid] = 0
		var ws := str(club.get("window_start", ""))
		var we := str(club.get("window_end", ""))
		if min_start == "" or ws < min_start:
			min_start = ws
		if max_end == "" or we > max_end:
			max_end = we
	var occupied := {}
	var blocked := {}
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
	var reserved := FixtureScheduleIndex.reservations(save)
	for raw in reserved.keys():
		var date := str(raw)
		blocked[date] = true
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		for club in (reserved[date] as Dictionary).keys():
			cell[str(club)] = true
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
	return {"season": season, "season_index": season_index, "seed": seed,
		"clubs": clubs, "club_by": club_by, "club_windows": club_windows, "ties": ties,
		"occupied": occupied, "blocked": blocked, "dates": [], "venues": venues,
		"all_venues": all_venues, "day_counts": {}, "start": min_start, "end": max_end,
		"windows": windows, "top_ids": tops, "top_cycles": top_cycles,
		"tour_cycle": t_cycle, "tour_anchor": anchor, "tours_on": tours_on,
		"cycle": cycle}


static func clear_friendlies(cycle: String) -> void:
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id;"):
		var parsed: Variant = row.get("rules", "{}")
		var data: Variant = parsed if parsed is Dictionary else JSON.parse_string(str(parsed))
		if not data is Dictionary:
			continue
		var rules: Dictionary = data
		if str(rules.get("kind", "")) != "friendly":
			continue
		if cycle != "" and str(rules.get("cycle", "")) != cycle:
			continue
		ids.append(str(row.get("id", "")))
	if ids.is_empty():
		return
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = ids.duplicate()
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


static func _write_windows(save: LeagueSave, windows: Dictionary, cycle: String) -> void:
	var out := {}
	if cycle != "":
		var raw := str(save.meta.get(META_WINDOWS, ""))
		var parsed: Variant = JSON.parse_string(raw) if raw != "" else {}
		if parsed is Dictionary:
			out = (parsed as Dictionary).duplicate(true)
	for cid in windows.keys():
		out[str(cid)] = windows[cid]
	save.put_meta(META_WINDOWS, JSON.stringify(out))
