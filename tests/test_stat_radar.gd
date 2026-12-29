extends GdToolsTest


const CLUB := "ENG-MUN1"
const LEAGUE := "PL"
const CACHE_DIR := "cache_stat_radar_2926"

var restore_cache := ""
var seed_bytes := PackedByteArray()
var outfield_id := ""
var keeper_id := ""
var _any := ""


func before_all() -> void:
	restore_cache = PLDatabase.cache_dir
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatRadar.shared().invalidate()
	seed_bytes = FileAccess.get_file_as_bytes("res://data/pl_seed.sqlite")
	_open_seed()
	outfield_id = str(_row(
		"SELECT id FROM player WHERE club_id = ? AND role <> 'GK' ORDER BY id LIMIT 1;",
		[CLUB]).get("id", ""))
	keeper_id = str(_row(
		"SELECT id FROM player WHERE club_id = ? AND role = 'GK' ORDER BY id LIMIT 1;",
		[CLUB]).get("id", ""))
	_any = str(_row("SELECT id FROM player ORDER BY id DESC LIMIT 1;").get("id", ""))


func after_all() -> void:
	StatRadar.shared().invalidate()
	PlayerRoster.forget()
	PLDatabase.reset()
	PLDatabase.cache_dir = restore_cache
	PLDatabase.invalidate_caches()
	TestScratch.clear(TestScratch.dir(CACHE_DIR))


func before_each() -> void:
	_open_seed()


func _open_seed() -> void:
	PLDatabase.close()
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.invalidate_caches()
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	PLDatabase.rows("SELECT 1;")


func _open_copy(name: String) -> String:
	var folder := TestScratch.new_dir("stat_radar_%s" % name)
	var path := folder.path_join("world.sqlite")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_buffer(seed_bytes)
	out.close()
	assert_true(PLDatabase.open_path(path), "%s did not open" % name)
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	return path


func _row(sql: String, binds: Array = []) -> Dictionary:
	return PLDatabase.row(sql, binds)


func _subs_of(player_id: String) -> Dictionary:
	var row := _row("SELECT subs FROM player WHERE id = ?;", [player_id])
	var parsed: Variant = JSON.parse_string(str(row.get("subs", "{}")))
	return parsed if parsed is Dictionary else {}


func _face_of(player_id: String, columns: Array) -> Array:
	var row := _row("SELECT pac, sho, pas, dri, def, phy, gk_div, gk_han, gk_kic, gk_ref, "
		+ "gk_spd FROM player WHERE id = ?;", [player_id])
	var out: Array = []
	for key in columns:
		out.append(float(int(row[str(key)])))
	return out


func _group_expected(subs: Dictionary, keeper: bool) -> Array:
	var out: Array = []
	if keeper:
		for key in AttrDefs.KEEPER_GROUP[1]:
			out.append(float(int(subs.get(str(key), 0))))
		return out
	for group in AttrDefs.GROUPS:
		var members: Array = (group as Array)[1]
		var total := 0.0
		for key in members:
			total += float(int(subs.get(str(key), 0)))
		out.append(total / float(members.size()))
	return out


func _cohort_rows(kind: String, scope_id: String) -> Array:
	var sql := "SELECT role, pac, sho, pas, dri, def, phy, gk_div, gk_han, gk_kic, gk_ref, "
	sql += "gk_spd, subs FROM player "
	if kind == "club":
		return PLDatabase.rows(sql + "WHERE club_id = ? ORDER BY id;", [scope_id])
	return PLDatabase.rows(sql + "WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?) "
		+ "ORDER BY id;", [scope_id])


func _raw_axes(row: Dictionary, keeper: bool, mode: String) -> Array:
	if mode == StatRadar.GROUPS:
		var parsed: Variant = JSON.parse_string(str(row.get("subs", "{}")))
		var subs: Dictionary = parsed if parsed is Dictionary else {}
		return _group_expected(subs, keeper)
	var out: Array = []
	var columns: Array = AttrDefs.GLOVE_COLUMNS if keeper else AttrDefs.FACE_KEYS
	for key in columns:
		var value: Variant = row.get(str(key))
		out.append(null if value == null else float(int(value)))
	return out


func _mean(kind: String, scope_id: String, role: String, mode: String) -> Array:
	var keeper := role == "GK"
	var axes := 5 if keeper else 6
	var rows := _cohort_rows(kind, scope_id)
	var totals: Array = []
	var seen: Array = []
	for _i in range(axes):
		totals.append(0.0)
		seen.append(0)
	for raw in rows:
		var row: Dictionary = raw
		if keeper and str(row.get("role", "")) != "GK":
			continue
		var values := _raw_axes(row, keeper, mode)
		for i in range(axes):
			if values[i] == null:
				continue
			totals[i] = float(totals[i]) + float(values[i])
			seen[i] = int(seen[i]) + 1
	var out: Array = []
	for i in range(axes):
		out.append(float(totals[i]) / float(seen[i]))
	return out


func _count(kind: String, scope_id: String, role: String) -> int:
	var where := "WHERE club_id = ?" if kind == "club" else \
		"WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?)"
	var sql := "SELECT COUNT(*) AS n FROM player " + where
	if role == "GK":
		sql += " AND role = 'GK'"
	return int(_row(sql + ";", [scope_id]).get("n", 0))


func _assert_values(got: Array, want: Array, label: String) -> void:
	assert_eq(got.size(), want.size(), "%s: axis count drifted" % label)
	for i in range(mini(got.size(), want.size())):
		assert_almost_eq(float(got[i]), float(want[i]), 0.000001,
			"%s: axis %d drifted" % [label, i])


func test_attr_defs_owns_the_attribute_tables() -> void:
	assert_eq(AttrDefs.GROUPS.size(), 6, "AttrDefs lost a group")
	assert_eq(AttrDefs.FACE_KEYS.size(), 6, "AttrDefs lost a face key")
	assert_eq(AttrDefs.GLOVE_KEYS.size(), 5, "AttrDefs lost a glove key")
	assert_eq(AttrDefs.GLOVE_COLUMNS.size(), 5, "AttrDefs lost a glove column")
	assert_eq(AttrDefs.KEEPER_GROUP[1], ["gk_diving", "gk_handling", "gk_kicking",
		"gk_positioning", "gk_reflexes"], "the GLOVE sub-stats drifted")
	assert_eq(AttrView.GROUPS, AttrDefs.GROUPS, "AttrView no longer re-exports GROUPS")
	assert_eq(AttrView.KEEPER_GROUP, AttrDefs.KEEPER_GROUP,
		"AttrView no longer re-exports KEEPER_GROUP")
	assert_eq(AttrView.FACE_HEADS, AttrDefs.FACE_HEADS, "AttrView lost the face heads")
	assert_eq(AttrView.GLOVE_TITLES, AttrDefs.GLOVE_TITLES, "AttrView lost the glove titles")
	assert_eq(AttrDefs.groups("GK"), [AttrDefs.KEEPER_GROUP], "a keeper read outfield groups")
	assert_eq(AttrDefs.groups("CM"), AttrDefs.GROUPS, "an outfielder read keeper groups")
	assert_eq(AttrView.short("crossing"), "CRO", "the short label drifted")
	assert_eq(AttrView.title("fk_accuracy"), "FREE KICKS", "the full title drifted")
	var keeper_player := {"role": "GK", "gk": {"div": 80, "han": 78, "kic": 70,
		"ref": 84, "spd": 60}}
	var face := AttrView.face_values(keeper_player)
	assert_eq(face.size(), 6, "the squad row face shape changed")
	assert_eq(int(face[5]), 0, "the keeper squad row lost its trailing pad")


func test_an_outfield_face_profile_reads_the_six_face_columns() -> void:
	var profile := StatRadar.shared().profile(outfield_id)
	var want := _face_of(outfield_id, AttrDefs.FACE_KEYS)
	assert_eq(str(profile.get("id", "")), outfield_id, "the profile lost its id")
	assert_false(bool(profile.get("is_keeper", true)), "an outfield player read keeper axes")
	assert_eq(str(profile.get("mode", "")), StatRadar.FACE, "the mode drifted")
	assert_eq(str(profile.get("source", "")), "player", "the face source drifted")
	assert_eq(profile.get("labels", []), AttrDefs.FACE_HEADS, "the face labels drifted")
	_assert_values(profile.get("values", []), want, "outfield face")
	var again := StatRadar.shared().profile(outfield_id)
	assert_eq(again.get("values", []), profile.get("values", []),
		"repeated outfield face reads differed")
	var fallback := StatRadar.shared().profile(outfield_id, "junk")
	assert_eq(str(fallback.get("mode", "")), StatRadar.FACE,
		"an unknown mode did not fall back to FACE")
	assert_eq(fallback.get("values", []), profile.get("values", []),
		"the mode fallback returned different values")


func test_a_keeper_face_profile_has_exactly_five_axes() -> void:
	var profile := StatRadar.shared().profile(keeper_id)
	var want := _face_of(keeper_id, AttrDefs.GLOVE_COLUMNS)
	assert_true(bool(profile.get("is_keeper", false)), "a keeper was not marked as one")
	assert_eq(str(profile.get("mode", "")), StatRadar.FACE, "the keeper mode drifted")
	assert_eq(profile.get("labels", []), AttrDefs.GLOVE_LABELS,
		"the keeper face labels drifted")
	assert_eq((profile.get("values", []) as Array).size(), 5,
		"a keeper face profile carried more than five axes")
	_assert_values(profile.get("values", []), want, "keeper face")


func test_outfield_group_profile_is_the_unweighted_group_mean() -> void:
	var profile := StatRadar.shared().profile(outfield_id, StatRadar.GROUPS)
	var want := _group_expected(_subs_of(outfield_id), false)
	assert_eq(str(profile.get("mode", "")), StatRadar.GROUPS, "the group mode drifted")
	assert_eq(str(profile.get("source", "")), "subs", "the group source drifted")
	var labels: Array = []
	for group in AttrDefs.GROUPS:
		labels.append(str((group as Array)[0]))
	assert_eq(profile.get("labels", []), labels, "the outfield group labels drifted")
	_assert_values(profile.get("values", []), want, "outfield groups")
	assert_eq((profile.get("values", []) as Array).size(), 6,
		"the outfield group profile lost an axis")


func test_keeper_group_profile_reads_the_glove_sub_stats() -> void:
	var profile := StatRadar.shared().profile(keeper_id, StatRadar.GROUPS)
	var want := _group_expected(_subs_of(keeper_id), true)
	assert_true(bool(profile.get("is_keeper", false)), "the keeper group profile lost its role")
	assert_eq(profile.get("labels", []), AttrDefs.KEEPER_GROUP_LABELS,
		"the keeper group labels drifted")
	assert_eq((profile.get("values", []) as Array).size(), 5,
		"the keeper group profile carried more than five axes")
	_assert_values(profile.get("values", []), want, "keeper groups")


func test_a_cross_role_profile_keeps_the_requested_axes() -> void:
	var keeper_as_outfield := StatRadar.shared().profile(keeper_id, StatRadar.FACE, "CM")
	assert_false(bool(keeper_as_outfield.get("is_keeper", true)),
		"an outfielder viewer did not keep outfield axes")
	assert_eq(keeper_as_outfield.get("labels", []), AttrDefs.FACE_HEADS,
		"the cross-role face labels drifted")
	_assert_values(keeper_as_outfield.get("values", []),
		_face_of(keeper_id, AttrDefs.FACE_KEYS), "keeper on outfield axes")
	var outfield_as_keeper := StatRadar.shared().profile(outfield_id, StatRadar.FACE, "GK")
	assert_true(bool(outfield_as_keeper.get("is_keeper", false)),
		"a keeper viewer did not keep keeper axes")
	assert_eq(outfield_as_keeper.get("labels", []), AttrDefs.GLOVE_LABELS,
		"the cross-role keeper face labels drifted")
	_assert_values(outfield_as_keeper.get("values", []),
		_face_of(outfield_id, AttrDefs.GLOVE_COLUMNS), "outfielder on keeper axes")
	var groups := StatRadar.shared().profile(outfield_id, StatRadar.GROUPS, "GK")
	assert_eq(groups.get("labels", []), AttrDefs.KEEPER_GROUP_LABELS,
		"the cross-role keeper group labels drifted")
	_assert_values(groups.get("values", []), _group_expected(_subs_of(outfield_id), true),
		"outfielder on keeper groups")


func test_missing_players_return_empty_and_free_agents_still_profile() -> void:
	assert_true(StatRadar.shared().profile("NOT-A-PLAYER").is_empty(),
		"a missing player returned a profile")
	assert_true(StatRadar.shared().profile("").is_empty(), "an empty id returned a profile")
	_open_copy("free_agent")
	assert_true(PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [outfield_id]),
		"the fixture could not free the agent")
	var profile := StatRadar.shared().profile(outfield_id)
	assert_false(profile.is_empty(), "a free agent lost his profile")
	assert_true(StatRadar.shared().squad_average("", "CM").is_empty(),
		"a free agent's empty club produced a squad average")


func test_squad_average_is_the_exact_club_mean() -> void:
	for role in ["CM", "GK"]:
		for mode in [StatRadar.FACE, StatRadar.GROUPS]:
			var avg := StatRadar.shared().squad_average(CLUB, role, mode)
			assert_true(bool(avg.get("available", false)),
				"%s %s squad average was unavailable" % [role, mode])
			assert_eq(str(avg.get("scope", "")), "club", "the squad scope drifted")
			assert_eq(str(avg.get("scope_id", "")), CLUB, "the squad scope id drifted")
			assert_eq(int(avg.get("count", 0)), _count("club", CLUB, role),
				"%s %s squad count drifted" % [role, mode])
			var labels: Array = AttrDefs.GLOVE_LABELS if role == "GK" else AttrDefs.FACE_HEADS
			if mode == StatRadar.GROUPS:
				labels = AttrDefs.KEEPER_GROUP_LABELS if role == "GK" else \
					AttrDefs.groups("CM").map(func(g): return str((g as Array)[0]))
			assert_eq(avg.get("labels", []), labels,
				"%s %s squad labels drifted" % [role, mode])
			_assert_values(avg.get("values", []), _mean("club", CLUB, role, mode),
				"squad %s %s" % [role, mode])
	assert_true(StatRadar.shared().squad_average("NOT-A-CLUB", "CM").is_empty(),
		"a club with no players returned an average")
	assert_true(StatRadar.shared().squad_average("", "CM").is_empty(),
		"an empty club id returned an average")


func test_league_average_covers_the_league_and_rejects_other_kinds() -> void:
	for role in ["CM", "GK"]:
		for mode in [StatRadar.FACE, StatRadar.GROUPS]:
			var avg := StatRadar.shared().league_average(LEAGUE, role, mode)
			assert_true(bool(avg.get("available", false)),
				"%s %s league average was unavailable" % [role, mode])
			assert_eq(str(avg.get("scope", "")), "league", "the league scope drifted")
			assert_eq(str(avg.get("scope_id", "")), LEAGUE, "the league scope id drifted")
			assert_eq(int(avg.get("count", 0)), _count("league", LEAGUE, role),
				"%s %s league count drifted" % [role, mode])
			_assert_values(avg.get("values", []), _mean("league", LEAGUE, role, mode),
				"league %s %s" % [role, mode])
	for other in ["", "FAC", "UCL", "CS", "NOT-A-COMPETITION"]:
		assert_true(StatRadar.shared().league_average(other, "CM").is_empty(),
			"%s returned a league average" % other)


func test_an_open_save_counts_academy_players_through_roster() -> void:
	var snapshot := StatRadar.shared().squad_average(CLUB, "CM")
	_open_copy("roster")
	assert_true(PLDatabase.table_exists("player"), "the save lost its player table")
	assert_true(PLDatabase.execute(
		"ALTER TABLE player ADD COLUMN roster TEXT NOT NULL DEFAULT 'senior';"),
		"the fixture could not add the roster column")
	assert_true(PlayerRoster.available(), "the roster column was not detected")
	var picked := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 2;", [CLUB])
	assert_eq(picked.size(), 2, "the fixture lost its club players")
	assert_true(PLDatabase.execute(
		"UPDATE player SET roster = 'academy' WHERE id IN (?, ?);",
		[str(picked[0]["id"]), str(picked[1]["id"])]), "the fixture could not mark academy players")
	var saved := StatRadar.shared().squad_average(CLUB, "CM")
	assert_true(bool(saved.get("available", false)), "the save squad average was unavailable")
	assert_eq(int(saved.get("count", 0)), _count("club", CLUB, "CM"),
		"the save squad average lost an academy player")
	assert_eq(int(saved.get("count", 0)), int(snapshot.get("count", 0)),
		"the open save and the snapshot counted different players")
	_assert_values(saved.get("values", []), snapshot.get("values", []),
		"open save vs snapshot squad average")


func _tiny_world(name: String) -> void:
	var folder := TestScratch.new_dir("stat_radar_%s" % name)
	var path := folder.path_join("tiny.sqlite")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.close()
	assert_true(PLDatabase.open_path(path), "%s did not open" % name)
	assert_true(PLDatabase.execute("CREATE TABLE player (id TEXT PRIMARY KEY, "
		+ "club_id TEXT, role TEXT, pac INTEGER, sho INTEGER, pas INTEGER, dri INTEGER, "
		+ "def INTEGER, phy INTEGER, gk_div INTEGER, gk_han INTEGER, gk_kic INTEGER, "
		+ "gk_ref INTEGER, gk_spd INTEGER, subs TEXT);"),
		"the tiny player table was not created")
	PlayerRoster.forget()
	StatRadar.shared().invalidate()


func _insert_player(id: String, club: String, role: String, face: Array, gk: Array,
		subs: Dictionary) -> void:
	var binds: Array = [id, club, role]
	binds.append_array(face)
	binds.append_array(gk)
	binds.append(JSON.stringify(subs))
	assert_true(PLDatabase.execute("INSERT INTO player (id, club_id, role, pac, sho, pas, "
		+ "dri, def, phy, gk_div, gk_han, gk_kic, gk_ref, gk_spd, subs) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);", binds),
		"the tiny player %s was not inserted" % id)


func _subs_row(value: int) -> Dictionary:
	var out := {}
	for key in FCRatings.sub_stat_keys():
		out[str(key)] = value
	return out


func test_a_single_player_club_average_matches_him() -> void:
	_tiny_world("single")
	var face := [70, 60, 50, 40, 30, 80]
	_insert_player("p1", "C1", "ST", face, [60, 58, 55, 62, 70], _subs_row(55))
	var avg := StatRadar.shared().squad_average("C1", "ST")
	assert_true(bool(avg.get("available", false)), "a one-player club had no average")
	assert_eq(int(avg.get("count", 0)), 1, "a one-player club counted another player")
	_assert_values(avg.get("values", []), [70.0, 60.0, 50.0, 40.0, 30.0, 80.0],
		"one-player squad average")
	assert_true(StatRadar.shared().squad_average("C1", "GK").is_empty(),
		"a club with no keeper produced a keeper average")


func test_a_missing_face_column_is_excluded_from_its_axis_mean() -> void:
	_tiny_world("null_axis")
	_insert_player("p1", "C1", "ST", [70, 60, null, 40, 30, 80], [60, 58, 55, 62, 70],
		_subs_row(55))
	_insert_player("p2", "C1", "ST", [50, 40, 30, 20, 10, 60], [50, 48, 45, 52, 60],
		_subs_row(55))
	var avg := StatRadar.shared().squad_average("C1", "ST")
	assert_true(bool(avg.get("available", false)), "a partly null cohort lost its average")
	assert_eq(int(avg.get("count", 0)), 2, "the null axis player left the cohort count")
	_assert_values(avg.get("values", []), [60.0, 50.0, 30.0, 30.0, 20.0, 70.0],
		"partial squad average")
	_tiny_world("all_null_axis")
	_insert_player("p1", "C1", "ST", [70, 60, null, 40, 30, 80], [60, 58, 55, 62, 70],
		_subs_row(55))
	assert_true(StatRadar.shared().squad_average("C1", "ST").is_empty(),
		"a cohort with an empty axis returned a fake value")


func test_profile_and_average_reads_issue_one_query_and_cache() -> void:
	_open_copy("cache")
	var radar := StatRadar.shared()
	radar.league_average(LEAGUE, "CM")
	radar.invalidate()
	var before := PLDatabase.query_count
	var first := radar.profile(outfield_id)
	var profile_queries := PLDatabase.query_count - before
	before = PLDatabase.query_count
	var repeat_profile := radar.profile(outfield_id)
	var repeat_profile_queries := PLDatabase.query_count - before
	before = PLDatabase.query_count
	var squad := radar.squad_average(CLUB, "CM")
	var squad_queries := PLDatabase.query_count - before
	before = PLDatabase.query_count
	var repeat_squad := radar.squad_average(CLUB, "CM")
	var repeat_squad_queries := PLDatabase.query_count - before
	before = PLDatabase.query_count
	var league := radar.league_average(LEAGUE, "CM")
	var league_queries := PLDatabase.query_count - before
	before = PLDatabase.query_count
	var repeat_league := radar.league_average(LEAGUE, "CM")
	var repeat_league_queries := PLDatabase.query_count - before
	assert_eq(profile_queries, 1, "a first profile read was not one bounded query")
	assert_eq(squad_queries, 1, "a first squad cohort read was not one batch query")
	assert_eq(league_queries, 1, "a first league cohort read was not one batch query")
	assert_eq(repeat_profile_queries, 0, "a repeated profile read queried again")
	assert_eq(repeat_squad_queries, 0, "a repeated squad read queried again")
	assert_eq(repeat_league_queries, 0, "a repeated league read queried again")
	assert_eq(repeat_profile.get("values", []), first.get("values", []),
		"repeated profiles differed")
	assert_eq(repeat_squad.get("values", []), squad.get("values", []),
		"repeated squad averages differed")
	assert_eq(repeat_league.get("values", []), league.get("values", []),
		"repeated league averages differed")
	before = PLDatabase.query_count
	PLDatabase.invalidate_caches()
	var after_epoch := radar.profile(outfield_id)
	var epoch_queries := PLDatabase.query_count - before
	var cleared_on_epoch: bool = epoch_queries > 0 and after_epoch.get("values", []) == first.get("values", [])
	assert_true(PLDatabase.execute("UPDATE player SET pac = 11 WHERE id = ?;", [outfield_id]),
		"the fixture could not write")
	before = PLDatabase.query_count
	var after_write := radar.profile(outfield_id)
	var stamp_queries := PLDatabase.query_count - before
	var cleared_on_stamp: bool = stamp_queries > 0 \
		and float((after_write.get("values", []) as Array)[0]) == 11.0
	var per_cohort: int = maxi(profile_queries, maxi(squad_queries, league_queries))
	assert_eq(per_cohort, 1, "a radar cohort read was not one bounded query")
	assert_true(cleared_on_epoch, "a db_epoch change kept the cached profile")
	assert_true(cleared_on_stamp, "a write_stamp change kept the cached profile")


func test_radar_values_clamp_to_the_printable_range() -> void:
	_open_copy("clamp")
	assert_true(PLDatabase.execute(
		"UPDATE player SET pac = 150, sho = -4, gk_div = 140 WHERE id = ?;", [outfield_id]),
		"the fixture could not push values out of range")
	var profile := StatRadar.shared().profile(outfield_id, StatRadar.FACE, "GK")
	var values: Array = profile.get("values", [])
	assert_eq(values.size(), 5, "the keeper profile lost an axis")
	assert_almost_eq(float(values[0]), 99.0, 0.0001, "an oversized value was not clamped")
	var outfield := StatRadar.shared().profile(outfield_id)
	var face: Array = outfield.get("values", [])
	assert_almost_eq(float(face[0]), 99.0, 0.0001, "an oversized face value was not clamped")
	assert_almost_eq(float(face[1]), 0.0, 0.0001, "a negative face value was not clamped")


func test_radar_reads_do_not_write() -> void:
	var path := _open_copy("writes")
	var epoch := PLDatabase.db_epoch
	var stamp := PLDatabase.write_stamp
	var before_md5 := FileAccess.get_md5(path)
	var meta_before := _meta_state()
	var archive_before := _archive_state()
	PLDatabase.trace_log.clear()
	PLDatabase.trace_enabled = true
	var radar := StatRadar.shared()
	for role in ["CM", "GK"]:
		for mode in [StatRadar.FACE, StatRadar.GROUPS]:
			radar.profile(outfield_id, mode, role)
			radar.profile(keeper_id, mode, role)
			radar.squad_average(CLUB, role, mode)
			radar.league_average(LEAGUE, role, mode)
	radar.squad_average("", "CM")
	radar.league_average("FAC", "CM")
	PLDatabase.trace_enabled = false
	var executes := _executes_in_trace()
	PLDatabase.trace_log.clear()
	var after_md5 := FileAccess.get_md5(path)
	assert_eq(PLDatabase.db_epoch, epoch, "radar reads bumped the database epoch")
	assert_eq(PLDatabase.write_stamp, stamp, "radar reads bumped the write stamp")
	assert_eq(before_md5, after_md5, "radar reads changed the database bytes")
	assert_eq(meta_before, _meta_state(), "radar reads changed save_meta")
	assert_eq(archive_before, _archive_state(), "radar reads changed the season archive")
	assert_eq(executes, 0, "radar reads ran a writing statement")


func _meta_state() -> String:
	if not PLDatabase.table_exists("save_meta"):
		return "none"
	return str(PLDatabase.rows("SELECT key, value FROM save_meta ORDER BY key;"))


func _archive_state() -> String:
	if not PLDatabase.table_exists("season_archive"):
		return "none"
	return str(PLDatabase.row("SELECT COUNT(*) AS n FROM season_archive;").get("n", 0))


func _executes_in_trace() -> int:
	var count := 0
	for raw in PLDatabase.trace_log:
		var sql := str(raw).strip_edges().to_upper()
		if not (sql.begins_with("SELECT") or sql.begins_with("PRAGMA")
				or sql.begins_with("WITH")):
			count += 1
	return count


func test_a_seeded_radar_fuzz_stays_exact() -> void:
	var ids: Array = []
	for raw in PLDatabase.rows("SELECT id FROM player WHERE club_id IN "
			+ "(SELECT id FROM club WHERE competition_id = ?) ORDER BY id;", [LEAGUE]):
		ids.append(str((raw as Dictionary).get("id", "")))
	var clubs: Array = []
	for raw in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? "
			+ "AND stub = 0 ORDER BY id;", [LEAGUE]):
		clubs.append(str((raw as Dictionary).get("id", "")))
	var rng := RandomNumberGenerator.new()
	for i in range(12):
		rng.seed = 2926 + i
		var pid := str(ids[rng.randi_range(0, ids.size() - 1)])
		var keeper_role := rng.randi_range(0, 1) == 0
		var role := "GK" if keeper_role else "CM"
		var groups := rng.randi_range(0, 1) == 1
		var mode := StatRadar.GROUPS if groups else StatRadar.FACE
		var profile := StatRadar.shared().profile(pid, mode, role)
		var want: Array = _group_expected(_subs_of(pid), keeper_role) if groups else \
			_face_of(pid, AttrDefs.GLOVE_COLUMNS if keeper_role else AttrDefs.FACE_KEYS)
		_assert_values(profile.get("values", []), want, "fuzz profile %d" % i)
		assert_eq((profile.get("values", []) as Array).size(), 5 if keeper_role else 6,
			"fuzz profile %d lost an axis" % i)
		for value in profile.get("values", []):
			assert_between(float(value), 0.0, 99.0, "fuzz profile %d left 0..99" % i)
	for i in range(6):
		rng.seed = 3926 + i
		var club := str(clubs[rng.randi_range(0, clubs.size() - 1)])
		var role := "GK" if rng.randi_range(0, 1) == 0 else "ST"
		var mode := StatRadar.GROUPS if rng.randi_range(0, 1) == 1 else StatRadar.FACE
		var avg := StatRadar.shared().squad_average(club, role, mode)
		assert_true(bool(avg.get("available", false)),
			"fuzz squad average %d came back unavailable" % i)
		assert_eq(int(avg.get("count", 0)), _count("club", club, role),
			"fuzz squad average %d count drifted" % i)
		_assert_values(avg.get("values", []), _mean("club", club, role, mode),
			"fuzz squad average %d" % i)
		var league := StatRadar.shared().league_average(LEAGUE, role, mode)
		_assert_values(league.get("values", []), _mean("league", LEAGUE, role, mode),
			"fuzz league average %d" % i)
