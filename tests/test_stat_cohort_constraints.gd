extends GdToolsTest


const PLANT_PATH := "res://data/stat_cohorts_plants.json"
const REGISTRY_PATH := "res://data/stat_cohorts_constraints.json"
const CACHE_DIR := "cache_stat_cohort_constraints_2926"
const CLUB := "ENG-MUN1"
const LEAGUE := "PL"

var restore_cache := ""
var seed_bytes := PackedByteArray()
var outfield_id := ""
var keeper_id := ""
var player_ids: Array = []
var club_ids: Array = []


func before_all() -> void:
	restore_cache = PLDatabase.cache_dir
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatRadar.shared().invalidate()
	seed_bytes = FileAccess.get_file_as_bytes("res://data/pl_seed.sqlite")
	_reset()
	outfield_id = str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role <> 'GK' ORDER BY id LIMIT 1;",
		[CLUB]).get("id", ""))
	keeper_id = str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role = 'GK' ORDER BY id LIMIT 1;",
		[CLUB]).get("id", ""))
	for raw in PLDatabase.rows("SELECT id FROM player WHERE club_id IN "
			+ "(SELECT id FROM club WHERE competition_id = 'PL') ORDER BY id;"):
		player_ids.append(str((raw as Dictionary).get("id", "")))
	for raw in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id;"):
		club_ids.append(str((raw as Dictionary).get("id", "")))


func after_all() -> void:
	StatCohortConstraints.assert_on_breach = false
	StatCohortConstraints.clear()
	StatRadar.shared().invalidate()
	PlayerRoster.forget()
	PLDatabase.reset()
	PLDatabase.cache_dir = restore_cache
	PLDatabase.invalidate_caches()
	TestScratch.clear(TestScratch.dir(CACHE_DIR))


func before_each() -> void:
	_reset()


func _reset() -> void:
	PLDatabase.close()
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.invalidate_caches()
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	PLDatabase.rows("SELECT 1;")


func _open_copy(name: String) -> String:
	var folder := TestScratch.new_dir("stat_cohorts_%s" % name)
	var path := folder.path_join("world.sqlite")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_buffer(seed_bytes)
	out.close()
	assert_true(PLDatabase.open_path(path), "%s did not open" % name)
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	return path


func _plants() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	if not parsed is Dictionary:
		return []
	var raw: Variant = (parsed as Dictionary).get("plants", [])
	return raw if raw is Array else []


func _overrides(plant: Dictionary) -> Dictionary:
	var raw: Variant = plant.get("overrides", {})
	return raw if raw is Dictionary else {}


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str((item as Dictionary).get("id", ""))):
			out.append(str((item as Dictionary).get("id", "")))
	return out


func test_the_registry_names_the_four_predicates() -> void:
	var counts := StatCohortConstraints.registry_counts()
	assert_eq(int(counts.get("total", 0)), 4, "the registry should hold four predicates")
	assert_eq(int(counts.get("checked", 0)), 4, "all four predicates carry a tier")
	assert_eq(int(counts.get("deferred", 0)), 0, "no stat-cohorts predicate is deferred")
	var registered: Array = []
	for raw in _json(REGISTRY_PATH).get("predicates", []):
		registered.append(str((raw as Dictionary).get("id", "")))
	for raw_id in StatCohortConstraints.checked_ids():
		assert_true(registered.has(str(raw_id)),
			"%s is checked but not in the registry" % str(raw_id))


func test_a_clean_sample_passes_every_scope() -> void:
	for scope in StatCohortConstraints.SCOPES:
		var report := StatCohortConstraints.audit(scope, StatCohortConstraints.sample(scope))
		assert_true(bool(report.get("ok", false)),
			"a clean %s record reported %s" % [scope, JSON.stringify(_ids(report))])
	var unknown := StatCohortConstraints.audit("moon", {})
	assert_false(bool(unknown.get("ok", true)), "an unknown scope was accepted")


func test_the_oracle_flags_each_bad_shape() -> void:
	var writes := StatCohortConstraints.audit("writes",
		StatCohortConstraints.from_overrides("writes", {"executes": 1}))
	assert_true(_ids(writes).has(StatCohortConstraints.ID_WRITES),
		"a writing statement was accepted")
	var stamp := StatCohortConstraints.audit("writes",
		StatCohortConstraints.from_overrides("writes", {"stamp_after": 8}))
	assert_true(_ids(stamp).has(StatCohortConstraints.ID_WRITES),
		"a moved write_stamp was accepted")
	var cache := StatCohortConstraints.audit("cache",
		StatCohortConstraints.from_overrides("cache", {"repeat_queries": 1}))
	assert_true(_ids(cache).has(StatCohortConstraints.ID_CACHE),
		"a repeated query on cached data was accepted")
	var stale := StatCohortConstraints.audit("cache",
		StatCohortConstraints.from_overrides("cache", {"cleared_on_epoch": false}))
	assert_true(_ids(stale).has(StatCohortConstraints.ID_CACHE),
		"a stale epoch cache was accepted")
	var profile := StatCohortConstraints.audit("profile", StatCohortConstraints.from_overrides(
		"profile", {"values": [71.0, 65.0, 60.0, 68.0, 55.0, 75.0]}))
	assert_true(_ids(profile).has(StatCohortConstraints.ID_PROFILE),
		"a drifted profile was accepted")
	var bounds := StatCohortConstraints.audit("profile", StatCohortConstraints.from_overrides(
		"profile", {"values": [120.0, 65.0, 60.0, 68.0, 55.0, 75.0]}))
	assert_true(_ids(bounds).has(StatCohortConstraints.ID_PROFILE),
		"an out-of-range axis was accepted")
	var average := StatCohortConstraints.audit("average", StatCohortConstraints.from_overrides(
		"average", {"count": 9}))
	assert_true(_ids(average).has(StatCohortConstraints.ID_AVERAGE),
		"a wrong cohort count was accepted")
	var fake := StatCohortConstraints.audit("average", StatCohortConstraints.from_overrides(
		"average", {"scope_id": "", "rows": []}))
	assert_true(_ids(fake).has(StatCohortConstraints.ID_AVERAGE),
		"an unavailable cohort carrying an average was accepted")


func test_the_plant_corpus_is_shaped_and_caught() -> void:
	var plants := _plants()
	assert_gt(plants.size(), 0, "the stat-cohorts plant corpus is empty")
	var controls := 0
	var names := {}
	for raw in plants:
		var plant: Dictionary = raw
		var name := str(plant.get("name", ""))
		assert_false(names.has(name), "the plant name %s repeats" % name)
		names[name] = true
		var scope := str(plant.get("scope", ""))
		assert_true(StatCohortConstraints.SCOPES.has(scope),
			"%s names the unknown scope %s" % [name, scope])
		var expected: Array = []
		for raw_id in plant.get("expected", []):
			expected.append(str(raw_id))
		assert_gt(expected.size(), 0, "%s has no expected id" % name)
		for raw_id in expected:
			assert_true(StatCohortConstraints.checked_ids().has(str(raw_id)),
				"%s names the unknown predicate %s" % [name, str(raw_id)])
		var record := StatCohortConstraints.from_overrides(scope, _overrides(plant))
		var tripped := _ids(StatCohortConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			controls += 1
			assert_true(tripped.is_empty(), "the control plant %s was caught: %s"
				% [name, JSON.stringify(tripped)])
			continue
		for raw_id in expected:
			assert_true(tripped.has(str(raw_id)), "plant %s slipped past %s: %s"
				% [name, str(raw_id), JSON.stringify(tripped)])
	assert_gte(controls, 1, "the corpus has no must-miss control plant")


func test_real_profiles_pass_the_oracle() -> void:
	for player_id in [outfield_id, keeper_id, str(player_ids[0]), str(player_ids[player_ids.size() - 1])]:
		for role in ["", "GK", "CM"]:
			for mode in ["FACE", "GROUPS"]:
				var record := StatCohortConstraints.profile_record(str(player_id), mode, role)
				var report := StatCohortConstraints.audit_record(record)
				assert_true(bool(report.get("ok", false)),
					"a %s %s profile of %s reported %s"
					% [role, mode, str(player_id), JSON.stringify(_ids(report))])
				assert_true(bool(record.get("repeat_identical", false)),
					"a repeated profile of %s differed" % str(player_id))


func test_real_averages_pass_the_oracle() -> void:
	for kind in ["club", "league"]:
		for scope_id in [CLUB if kind == "club" else LEAGUE]:
			for role in ["CM", "GK"]:
				for mode in ["FACE", "GROUPS"]:
					var record := StatCohortConstraints.average_record(kind, scope_id, role, mode)
					var report := StatCohortConstraints.audit_record(record)
					assert_true(bool(report.get("ok", false)),
						"%s %s %s %s reported %s"
						% [kind, scope_id, role, mode, JSON.stringify(_ids(report))])
					assert_true(bool(record.get("available", false)),
						"%s %s %s %s was unexpectedly unavailable" % [kind, scope_id, role, mode])
	for bad in [
			["club", "", "CM"], ["club", "NOT-A-CLUB", "CM"],
			["league", "", "CM"], ["league", "FAC", "CM"], ["league", "UCL", "CM"],
			["league", "NOT-A-COMPETITION", "CM"]]:
		var record := StatCohortConstraints.average_record(str(bad[0]), str(bad[1]),
			str(bad[2]), "FACE")
		var report := StatCohortConstraints.audit_record(record)
		assert_true(bool(report.get("ok", false)),
			"%s %s reported %s" % [str(bad[1]), str(bad[2]), JSON.stringify(_ids(report))])
		assert_false(bool(record.get("available", true)),
			"%s returned an average" % str(bad[1]))


func test_a_seeded_fuzz_stays_clean() -> void:
	var rng := RandomNumberGenerator.new()
	var roles := ["", "GK", "CM", "ST"]
	var modes := ["FACE", "GROUPS"]
	for i in range(16):
		rng.seed = 2926 + i
		var player_id := str(player_ids[rng.randi_range(0, player_ids.size() - 1)])
		var role := str(roles[rng.randi_range(0, roles.size() - 1)])
		var mode := str(modes[rng.randi_range(0, modes.size() - 1)])
		var record := StatCohortConstraints.profile_record(player_id, mode, role)
		var report := StatCohortConstraints.audit_record(record)
		assert_true(bool(report.get("ok", false)),
			"seed %d profile failed: %s" % [2926 + i, JSON.stringify(_ids(report))])
		for value in record.get("values", []):
			assert_between(float(value), 0.0, 99.0,
				"seed %d produced an axis outside 0..99" % (2926 + i))
	var kinds := ["club", "league"]
	for i in range(8):
		rng.seed = 3926 + i
		var kind := str(kinds[rng.randi_range(0, 1)])
		var scope_id := str(club_ids[rng.randi_range(0, club_ids.size() - 1)]) if kind == "club" else LEAGUE
		var role := str(roles[rng.randi_range(1, roles.size() - 1)])
		var mode := str(modes[rng.randi_range(0, 1)])
		var record := StatCohortConstraints.average_record(kind, scope_id, role, mode)
		var report := StatCohortConstraints.audit_record(record)
		assert_true(bool(report.get("ok", false)),
			"seed %d average failed: %s" % [3926 + i, JSON.stringify(_ids(report))])


func test_an_open_save_reading_passes_the_oracle() -> void:
	_open_copy("oracle_open")
	assert_true(PLDatabase.execute(
		"ALTER TABLE player ADD COLUMN roster TEXT NOT NULL DEFAULT 'senior';"),
		"the fixture could not add the roster column")
	var picked := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 2;", [CLUB])
	assert_true(PLDatabase.execute(
		"UPDATE player SET roster = 'academy' WHERE id IN (?, ?);",
		[str(picked[0]["id"]), str(picked[1]["id"])]), "the fixture could not mark academy players")
	for raw in [
			StatCohortConstraints.average_record("club", CLUB, "CM", "FACE"),
			StatCohortConstraints.average_record("club", CLUB, "GK", "GROUPS"),
			StatCohortConstraints.average_record("league", LEAGUE, "CM", "FACE"),
			StatCohortConstraints.profile_record(outfield_id, "GROUPS", ""),
			StatCohortConstraints.profile_record(keeper_id, "FACE", "")]:
		var report := StatCohortConstraints.audit_record(raw)
		assert_true(bool(report.get("ok", false)),
			"an open-save reading reported %s" % JSON.stringify(_ids(report)))
