extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_geometry_fuzz_672")
var CACHE_DIR := TestScratch.dir("cache_geometry_fuzz_672")
const SEED := 6672
const ITERATIONS := 30

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_geometry_fuzz_pristine", "generated", "fixture_days", SEED,
		["PL", "CH"], false)
	assert_not_null(built, "the geometry fuzz pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the geometry fuzz pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _pick(competition_id: String, rng: RandomNumberGenerator) -> String:
	var ids := _clubs(competition_id)
	return str(ids[rng.randi_range(0, ids.size() - 1)])


func _swap(up: String, down: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [up])
	PLDatabase.execute("UPDATE club SET competition_id = 'PL' WHERE id = ?;", [down])
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_balanced_swaps_keep_the_membership_invariants() -> void:
	var season := _fresh("fuzz_swaps")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(ITERATIONS):
		_swap(_pick("PL", rng), _pick("CH", rng))
		var report := SeasonGeometryConstraints.scan("league")
		assert_true(bool(report.get("ok", false)),
			"balanced swap %d reported %s" % [iteration, JSON.stringify(report.get("breaches"))])


func test_drawn_cup_rounds_keep_the_first_club_drawn_home() -> void:
	_fresh("fuzz_host")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var top := _clubs("PL")
	var low := _clubs("CH")
	assert_true(not top.is_empty() and not low.is_empty(), "the fuzz has no tier pair")
	for iteration in range(ITERATIONS):
		var high := str(top[rng.randi_range(0, top.size() - 1)])
		var under := str(low[rng.randi_range(0, low.size() - 1)])
		for round_id in ["R1", "R5"]:
			assert_eq(LeagueCup.host_order("FAC", str(round_id), high, under), [high, under],
				"iteration %d: the FA Cup %s swapped the first club drawn" % [iteration, round_id])
			assert_eq(LeagueCup.host_order("FAC", str(round_id), under, high), [under, high],
				"iteration %d: the FA Cup %s moved the first club drawn" % [iteration, round_id])
		assert_eq(LeagueCup.host_order("EFLC", "R1", high, under), [under, high],
			"iteration %d: the Carabao first round stopped hosting the lower club" % iteration)


func test_a_lopsided_move_is_caught() -> void:
	var season := _fresh("fuzz_lopsided")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var club := _pick("PL", rng)
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [club])
	PLRepository.shared().invalidate()
	var report := SeasonGeometryConstraints.scan("league")
	assert_true(_ids(report).has(SeasonGeometryConstraints.ID_MEMBERSHIP),
		"a lopsided move was not reported")


func test_the_spanish_cascade_swaps_equal_sizes() -> void:
	var built := LeagueSeason.create("_geometry_fuzz_spain", "generated", "fixture_days", SEED,
		["LL", "LL2", "LL3", "LL4"], false)
	assert_not_null(built, "the Spanish cascade fuzz season was not created")
	opened.append(built)
	var report := SeasonGeometryConstraints.scan("pyramid")
	assert_false(_ids(report).has(SeasonGeometryConstraints.ID_SPAIN),
		"a fresh Spanish cascade breached C-GEOM-09: %s" % JSON.stringify(report.get("breaches")))
