extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_cup_tied_fuzz_622")
var CACHE_DIR := TestScratch.dir("cache_cup_tied_fuzz_622")
const SEED := 6622
const CASES := 400

var opened: Array = []
var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Cup Tied Fuzz", "generated", "fixture_days", SEED,
		["PL"], true, [], true)
	assert_not_null(season, "the fuzz season was not created: %s" % LeagueSave.last_error)
	opened.append(season)


func after_all() -> void:
	for item in opened:
		(item as LeagueSeason).close()
	opened.clear()
	season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func test_the_cup_tied_verdict_is_deterministic_and_matches_the_reference() -> void:
	var families := ["FAC", "EFLC", "UCL", "UEL", "UECL"]
	var clubs := ["A", "B", "C", "D"]
	var domestic_stages := ["R1", "R2", "R3", "QF", "SF", "F"]
	var uefa_stages := ["Q1", "Q3", "PO", "LP", "R16", "SF", "F"]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for _i in range(CASES):
		var competition_id: String = families[rng.randi_range(0, families.size() - 1)]
		var family := CupTied.family_of(competition_id)
		var stages := uefa_stages if family == CupTied.POOL else domestic_stages
		var rows: Array = []
		var count := rng.randi_range(0, 6)
		for _j in range(count):
			var comp := competition_id
			if family == CupTied.POOL:
				comp = families[rng.randi_range(2, families.size() - 1)]
			rows.append({
				"player_id": "p",
				"club_id": clubs[rng.randi_range(0, clubs.size() - 1)],
				"competition_id": comp,
				"stage": stages[rng.randi_range(0, stages.size() - 1)],
			})
		var target: String = clubs[rng.randi_range(0, clubs.size() - 1)]
		var stage: String = stages[rng.randi_range(0, stages.size() - 1)]
		var first := CupTied.verdict(rows, competition_id, target, stage)
		var again := CupTied.verdict(rows, competition_id, target, stage)
		assert_eq(first, again, "the same seed produced two verdicts")
		assert_eq(first, _reference(family, rows, target, stage),
			"the verdict disagrees with the reference for %s" % competition_id)


func test_a_target_never_bars_when_it_is_the_only_club() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	for _i in range(CASES):
		var club: String = ["A", "B"][rng.randi_range(0, 1)]
		var row := {"player_id": "p", "club_id": club, "competition_id": "FAC",
			"stage": "R3"}
		assert_false(CupTied.verdict([row], "FAC", club, "R4"),
			"a one-club record was barred in a later round")


func _reference(family: String, rows: Array, target: String, stage: String) -> bool:
	if rows.is_empty() or target == "":
		return false
	var clubs := {}
	for raw in rows:
		clubs[str((raw as Dictionary).get("club_id", ""))] = true
	if family == CupTied.POOL:
		if clubs.has(target):
			return false
		var qualifying_only := true
		for raw in rows:
			var row_stage := str((raw as Dictionary).get("stage", ""))
			if not CupTied.QUALIFYING.has(row_stage):
				qualifying_only = false
				break
		if qualifying_only and stage != "" and not CupTied.QUALIFYING.has(stage):
			return false
		return true
	if stage != "":
		for raw in rows:
			var row := raw as Dictionary
			if str(row.get("club_id", "")) != target and str(row.get("stage", "")) == stage:
				return true
	return not clubs.has(target) and clubs.size() >= 2
