extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_clip_wait")
var CACHE_DIR := TestScratch.dir("cache_test_clip_wait")
const SEED := 9518

var season: LeagueSeason = null
var host = null
var watch: LeagueWatch = null
var fixture := ""

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Clip Wait", "generated", "fixture_days", SEED)
	season.advance()
	var best := 0
	for row in season.record.fixtures.all():
		var count: int = season.record.clips.list(str(row["id"])).size()
		if count > best:
			best = count
			fixture = str(row["id"])
	host = FakeWatchHost.new()
	host.season = season
	host.screen = LeagueScreen.new()
	add_child(host.screen)
	host.screen.season = season
	watch = LeagueWatch.new(host)

func after_all() -> void:
	if host != null and host.screen != null:
		host.screen.queue_free()
	if season != null:
		season.close()
		season = null
	LeagueSeason.active = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)

func _uncache(index: int) -> void:
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = NULL WHERE fixture_id = ? AND goal_index = ?;",
		[fixture, index])

func _report_mode() -> void:
	host.screen.pages.show_report(fixture)

func test_a_cold_row_waits_then_plays() -> void:
	_report_mode()
	_uncache(0)
	host.played = []
	watch.on_goal_highlight(fixture, 0)
	assert_not_null(watch.building, "a cold row started no build")
	assert_true(host.screen.clip_loading, "the loading door was not raised in the tap frame")
	assert_true(host.played.is_empty(), "a cold row played before its run finished")
	var ticks := 0
	while watch.building != null and ticks < 400:
		watch.tick()
		ticks += 1
	assert_null(watch.building, "the wait never finished the run")
	assert_false(host.screen.clip_loading, "the loading door stayed up after the run")
	assert_eq(host.played, ["%s#0" % fixture], "the finished build did not play its row")
	assert_true(season.record.clips.cached(fixture, 0), "the finished build stored no pack")

func test_a_cached_row_skips_the_door() -> void:
	_report_mode()
	var before = watch.building
	assert_null(before, "a stale build was still in flight")
	host.played = []
	watch.on_goal_highlight(fixture, 0)
	assert_null(watch.building, "a cached row started another build")
	assert_false(host.screen.clip_loading, "a cached row raised the loading door")
	assert_eq(host.played, ["%s#0" % fixture], "a cached row did not play at once")

func test_leaving_the_report_drops_the_build_and_stores_nothing() -> void:
	_report_mode()
	_uncache(0)
	var build = season.record.clips.begin_build(fixture, 0)
	assert_not_null(build, "the play path refused to start a build")
	watch.building = build
	watch.build_fixture = fixture
	watch.build_index = 0
	host.screen.clip_loading = true
	host.screen.mode = LeagueScreen.MODE_HUB
	watch.tick()
	assert_null(watch.building, "leaving the report kept the build")
	assert_false(host.screen.clip_loading, "leaving the report left the loading door up")
	assert_false(season.record.clips.cached(fixture, 0),
		"leaving the report cached a half-drawn pack")

func test_a_second_tap_while_building_is_ignored() -> void:
	_report_mode()
	_uncache(0)
	host.played = []
	watch.on_goal_highlight(fixture, 0)
	var first = watch.building
	assert_not_null(first, "a cold row started no build")
	watch.on_goal_highlight(fixture, 0)
	assert_true(watch.building == first, "a second tap replaced the build in flight")

func test_a_watch_row_is_never_built() -> void:
	_report_mode()
	watch.abort_build()
	var row := season.record.fixtures.one(fixture)
	season.record.clips.clear(fixture)
	season.record.clips.add([{"fixture_id": fixture, "goal_index": 0,
		"club_id": str(row["home_club_id"]), "minute": 10, "source": "watch",
		"home_club_id": str(row["home_club_id"]),
		"away_club_id": str(row["away_club_id"])}])
	host.played = []
	watch.on_goal_highlight(fixture, 0)
	assert_null(watch.building, "a watch row started an AUTO build")
	assert_false(host.screen.clip_loading, "a watch row raised the loading door")

func test_a_leftover_watch_still_hands_the_season_back() -> void:
	var held := ""
	for row in season.record.fixtures.all():
		if str(row["status"]) != "played":
			held = str(row["id"])
			break
	assert_true(held != "", "no pending fixture to watch")
	var row: Dictionary = season.record.fixtures.one(held)
	season.watching_fixture = held
	season.finishing = true
	var engine := TestMatchProbe.match(SEED + 5, str(row["home_club_id"]), str(row["away_club_id"]))
	engine.phase = "full_time"
	engine.score = [2, 0]
	host.game.engine = engine
	host.game.result_recorded = true
	watch.engine = engine
	watch.tick()
	assert_false(season.finishing,
		"a watch the broadcast already recorded left the season finishing")
	assert_eq(season.watching_fixture, "", "the season still waits for that watch")
	assert_true(bool(season.report(held)["played"]), "the finished watch was never recorded")

func test_a_leftover_watch_records_its_own_summary() -> void:
	var held := ""
	for row in season.record.fixtures.all():
		if str(row["status"]) != "played":
			held = str(row["id"])
			break
	assert_true(held != "", "no pending fixture to watch")
	var row: Dictionary = season.record.fixtures.one(held)
	season.watching_fixture = held
	season.finishing = true
	var engine := TestMatchProbe.match(SEED + 6, str(row["home_club_id"]), str(row["away_club_id"]))
	engine.phase = "full_time"
	engine.score = [3, 1]
	host.game.engine = engine
	host.game.result_recorded = false
	watch.engine = engine
	watch.tick()
	assert_true(host.game.result_recorded, "the leftover watch did not record its summary")
	assert_false(season.finishing, "the recorded watch left the season finishing")
	assert_eq(season.watching_fixture, "", "the season still waits for that watch")
	var stored := season.report(held)
	assert_true(bool(stored["played"]), "the finished watch was not stored")
	assert_eq(int((stored["score"] as Array)[0]), 3, "the stored watch lost its home score")

class FakeWatchHost:
	var season = null
	var screen = null
	var layer = null
	var game = null
	var result = null
	var played: Array = []

	func _init() -> void:
		game = FakeGame.new()
		game.host = self

class FakeGame:
	var host = null
	var replay = null
	var hud_layer = null
	var paused := false
	var touch := false
	var select_open := false
	var engine = null
	var result_recorded := false

	func play_goal_clip(pack: Dictionary, _done := Callable()) -> void:
		if host != null:
			host.played.append("%s#%d" % [str(pack.get("fixture_id", "")),
				int(pack.get("goal_index", -1))])
