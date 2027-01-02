class_name TestRolloverFixtures
extends RefCounted


const SEED := 5150
const SNAP_OPEN := "_open_pl.sqlite"
const OPEN_STEM := "rollover_open_pl"

var save_dir := ""
var cache_dir := ""
var open_ready := false
var tracked: Array = []
var finished_cache: Dictionary = {}


func _init(saves: String, cache: String) -> void:
	save_dir = saves
	cache_dir = cache


func setup(with_open: bool = true) -> void:
	finished_cache.clear()
	PLDatabase.cache_dir = cache_dir
	LeagueSave.dir = save_dir
	clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	open_ready = false
	if not with_open:
		return
	var pristine := TestSharedCache.cached(OPEN_STEM)
	if not pristine.is_empty():
		var out := FileAccess.open(save_dir.path_join(SNAP_OPEN), FileAccess.WRITE)
		if out != null:
			out.store_buffer(pristine)
			out.close()
			open_ready = true
			return
	var built := TestWorldCache.open("_open_pristine", "generated", "fixture_days", SEED)
	if built != null:
		TestSeasonMint.snapshot(built, save_dir, SNAP_OPEN)
		built.close()
		TestSharedCache.keep(OPEN_STEM,
			FileAccess.get_file_as_bytes(save_dir.path_join(SNAP_OPEN)))
	open_ready = built != null


func teardown() -> void:
	for season in tracked:
		(season as LeagueSeasonCore).close()
	tracked.clear()
	finished_cache.clear()
	open_ready = false
	clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func clean() -> void:
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)


func track(season: LeagueSeasonCore) -> LeagueSeasonReport:
	if season != null:
		tracked.append(season)
	return season as LeagueSeasonReport


static func create(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonReport:
	return TestWorldCache.open(name, calendar_mode, advance_mode, seed, competitions,
		cups, cup_countries, uefa, conmebol, season_start)


static func open_slug(slug: String) -> LeagueSeasonReport:
	return LeagueSeasonReport.open(slug)


static func clear_active() -> void:
	LeagueSeasonCore.active = null


static func apply_cached(season: LeagueSeasonCore) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return SeasonRollover.apply(season as LeagueSeason)
	if not season.save.ensure_open():
		return SeasonRollover.apply(season as LeagueSeason)
	PLDatabase.close()
	var key := FileAccess.get_md5(season.save.path)
	if key == "":
		season.save.ensure_open()
		return SeasonRollover.apply(season as LeagueSeason)
	var stem := "rollover_applied_%s" % key
	var bytes := TestSharedCache.cached(stem)
	var record := TestSharedCache.cached_text(stem)
	var parsed: Variant = str_to_var(record) if record != "" else null
	if not bytes.is_empty() and parsed is Dictionary and _restore_applied(season, bytes):
		return parsed as Dictionary
	season.save.ensure_open()
	var result := SeasonRollover.apply(season as LeagueSeason)
	if bool(result.get("ok", false)):
		season.save.ensure_open()
		PLDatabase.close()
		TestSharedCache.keep(stem, FileAccess.get_file_as_bytes(season.save.path))
		TestSharedCache.keep_text(stem, var_to_str(result))
		season.save.ensure_open()
		_reload_applied(season)
	return result


static func _restore_applied(season: LeagueSeasonCore, bytes: PackedByteArray) -> bool:
	var out := FileAccess.open(season.save.path, FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(bytes)
	out.close()
	_reload_applied(season)
	return PLDatabase.current_path() != ""


static func _reload_applied(season: LeagueSeasonCore) -> void:
	season.save.reload()
	season.rules = season.save.rules
	season.rules_by = season.save.rules_by
	season.record.report.memo.clear()
	PLRepository.shared().invalidate()


func open(name: String) -> LeagueSeasonReport:
	return track(TestSeasonMint.restore(save_dir, name, SNAP_OPEN))


func mark_finished(season: LeagueSeasonCore) -> void:
	TestSeasonMint.mark_finished(season)


func shape_key(cups: bool, comps: Array, uefa: bool) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for cid in comps:
		parts.append(str(cid))
	return "%s_%s_%s" % ["cups" if cups else "nocups", "_".join(parts),
		"uefa" if uefa else "nouefa"]


func finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false) -> LeagueSeasonReport:
	var key := shape_key(cups, comps, uefa)
	if not finished_cache.has(key):
		var snap := "%s.sqlite" % key
		var stem := "rollover_%s" % key
		var pristine := TestSharedCache.cached(stem)
		if not pristine.is_empty():
			var out := FileAccess.open(save_dir.path_join(snap), FileAccess.WRITE)
			if out != null:
				out.store_buffer(pristine)
				out.close()
				finished_cache[key] = snap
		if not finished_cache.has(key):
			var built: LeagueSeasonCore = null
			if open_ready and not cups and not uefa and comps.size() == 1 and str(comps[0]) == "PL":
				built = TestSeasonMint.restore(save_dir, "_build_%s" % key, SNAP_OPEN)
			else:
				built = TestWorldCache.open("_build_%s" % key, "generated", "fixture_days",
					SEED, comps, cups, [], uefa)
			if built != null:
				TestSeasonMint.mark_finished(built)
				SeasonSettle.apply(built)
				TestSeasonMint.snapshot(built, save_dir, snap)
				built.close()
				finished_cache[key] = snap
				TestSharedCache.keep(stem,
					FileAccess.get_file_as_bytes(save_dir.path_join(snap)))
	return track(TestSeasonMint.restore(save_dir, name, str(finished_cache.get(key, ""))))


static func labels(season: LeagueSeasonCore) -> Array:
	var out: Array = []
	for cid in season.save.actives:
		out.append(str(PLRepository.shared().competition(str(cid)).get("season_label", "")))
	return out


static func sorted_copy(values: Array) -> Array:
	var out := values.duplicate()
	out.sort()
	return out


static func members(competition_id: String, role: String, iso: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? AND role = ? "
			+ "AND member_kind = 'club';", [competition_id, role]):
		var club := str(row["member_id"])
		if LeagueUefa.association_of(club) == iso:
			out.append(club)
	out.sort()
	return out


static func shape_counts() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, role, member_id FROM competition_member "
			+ "WHERE member_kind = 'club';"):
		var cid := str(row["competition_id"])
		var role := str(row["role"])
		if not LeagueUefa.is_continental(cid) or role.begins_with("drop:"):
			continue
		var key := "%s|%s|%s" % [cid, LeagueUefa.association_of(str(row["member_id"])), role]
		out[key] = int(out.get(key, 0)) + 1
	return out


static func pin_cup_final(competition_id: String, winner: String, loser: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES (?, 'F', 0, ?, ?, ?, 2, 0);",
		[competition_id, winner, loser, winner])


static func finish_places(season: LeagueSeasonCore) -> Array:
	var places: Array = []
	for row in season.record.standings.table("PL"):
		places.append(str(row["club_id"]))
	return places


static func cup_members(competition_id: String, role: String = "") -> Array:
	var out: Array = []
	var sql := ("SELECT member_id, role FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club'")
	var bindings: Array = [competition_id]
	if role != "":
		sql += " AND role = ?"
		bindings.append(role)
	for row in PLDatabase.rows(sql + " ORDER BY member_id;", bindings):
		out.append(str(row["member_id"]))
	return out


static func stub_ids(cup_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 1 ORDER BY id;", [cup_id]):
		out.append(str(row["id"]))
	return out
