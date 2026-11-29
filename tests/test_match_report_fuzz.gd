extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_match_report_fuzz_693")
var CACHE_DIR := TestScratch.dir("cache_match_report_fuzz_693")
const SEEDS := [6693, 7101, 7102, 7103, 7104, 7105, 7106, 7107]

var opened: Array = []


func before_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	MatchReportConstraints.assert_on_breach = false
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


func _season(seed: int) -> LeagueSeason:
	var season := LeagueSeason.create("_match_report_fuzz_%d" % seed, "generated",
		"fixture_days", seed, ["PL"], false)
	assert_not_null(season, "seed %d did not create a season" % seed)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_every_seeded_auto_day_keeps_the_clip_invariants() -> void:
	for seed in SEEDS:
		var season := _season(seed)
		season.advance()
		var report := MatchReportConstraints.scan("clips")
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed, JSON.stringify(report.get("breaches"))])


func test_the_clip_list_always_matches_the_report_events() -> void:
	for seed in SEEDS:
		var season := _season(seed)
		season.advance()
		for fx in season.record.fixtures.all():
			var fixture_id := str(fx["id"])
			if str(fx.get("status", "")) != "played":
				continue
			var goals := 0
			for e in season.record.report.events(fixture_id):
				if str(e.get("kind", "")) == "goal":
					goals += 1
			assert_eq(season.record.clips.list(fixture_id).size(), goals,
				"seed %d, %s: clips and goal events disagree" % [seed, fixture_id])


func test_a_dropped_goal_event_is_caught_at_every_seed() -> void:
	for seed in SEEDS:
		var season := _season(seed)
		season.advance()
		var target := PLDatabase.row(
			"SELECT e.fixture_id AS fixture_id FROM match_event e "
			+ "WHERE e.kind = 'goal' ORDER BY e.fixture_id, e.id LIMIT 1;")
		assert_false(target.is_empty(), "seed %d reported no goal at all" % seed)
		var fixture_id := str(target["fixture_id"])
		var before := _ids(MatchReportConstraints.scan("clips"))
		assert_false(before.has(MatchReportConstraints.ID_CLIP_EVENTS),
			"seed %d was already short before the plant" % seed)
		PLDatabase.execute(
			"DELETE FROM match_event WHERE id = (SELECT id FROM match_event "
			+ "WHERE fixture_id = ? AND kind = 'goal' ORDER BY id LIMIT 1);", [fixture_id])
		var after := _ids(MatchReportConstraints.scan("clips"))
		assert_true(after.has(MatchReportConstraints.ID_CLIP_EVENTS),
			"seed %d did not catch a dropped goal event (got %s)" % [seed, str(after)])


func test_a_dropped_clip_is_caught_at_every_seed() -> void:
	for seed in SEEDS:
		var season := _season(seed)
		season.advance()
		var target := PLDatabase.row(
			"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id, goal_index LIMIT 1;")
		assert_false(target.is_empty(), "seed %d stored no clip at all" % seed)
		var before := _ids(MatchReportConstraints.scan("clips"))
		assert_false(before.has(MatchReportConstraints.ID_CLIP_SCORE),
			"seed %d was already short before the plant" % seed)
		PLDatabase.execute(
			"DELETE FROM goal_highlight WHERE rowid = (SELECT rowid FROM goal_highlight "
			+ "WHERE fixture_id = ? ORDER BY goal_index LIMIT 1);", [str(target["fixture_id"])])
		var after := _ids(MatchReportConstraints.scan("clips"))
		assert_true(after.has(MatchReportConstraints.ID_CLIP_SCORE),
			"seed %d did not catch a dropped clip (got %s)" % [seed, str(after)])
