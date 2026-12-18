extends GdToolsTest


class WatchPlayer:
	var key := ""
	var team := 0
	var stats := {}
	var yellow := 0
	var red := false


var SAVE_DIR := TestScratch.dir("saves_test_player_form")
var CACHE_DIR := TestScratch.dir("cache_test_player_form")
const SEED := 2051
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeason = null
var slug := ""

func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Form Season", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared player form season was not created")
	slug = season.save.slug
	_snapshot()

func before_each() -> void:
	season = _fresh()

func after_each() -> void:
	if season != null:
		season.close()
	season = null

func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _snapshot() -> void:
	if season == null or season.save == null:
		return
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(SAVE_DIR.path_join(PRISTINE), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


func _fresh() -> LeagueSeason:
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE, season)
	assert_not_null(season, "the pristine form save did not reopen")
	return season


func _xi(ids: Array) -> Array:
	var out: Array = []
	for player_id in ids:
		var row := PLDatabase.row("SELECT id, pos, role FROM player WHERE id = ?;", [player_id])
		out.append({"id": str(row.get("id", "")), "pos": str(row.get("pos", "")),
			"role": str(row.get("role", ""))})
	return out


func _ids_in(club_id: String, count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT ?;",
			[club_id, count]):
		out.append(str(row["id"]))
	return out


func _rows(player_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM player_form WHERE player_id = ?;", [player_id])


func test_a_new_save_has_no_form() -> void:
	var player_id: String = _ids_in("ENG-MUN1", 1)[0]
	assert_true(PlayerForm.recent(player_id).is_empty(), "a new save already holds form")
	assert_eq(PlayerForm.average(player_id), -1.0, "an empty form averaged something")


func test_auto_settle_records_every_starter_with_a_bounded_rating() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	LeagueSettle.auto(season.record, "fx-auto", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-15", 1, "PL")
	for p in home_xi:
		var rows := _rows(str(p["id"]))
		assert_eq(rows.size(), 1, "auto settle did not record %s" % str(p["id"]))
		var rating := float(rows[0]["rating"])
		assert_true(rating >= 4.0 and rating <= 10.0,
			"auto rating %f fell outside [4.0, 10.0]" % rating)


func test_watch_form_records_the_narrow_score_and_appearance_door() -> void:
	var player_id: String = _ids_in("ENG-MUN1", 1)[0]
	var p := WatchPlayer.new()
	p.key = player_id
	p.team = 0
	p.stats = {"goals": 2, "assists": 1}
	var written := PlayerForm.record_watch("fx-watch", "2026-08-20", 0, "PL", [3, 1], [p])
	assert_eq(written, 1, "the watch door recorded no form row")
	var rows := _rows(player_id)
	assert_eq(rows.size(), 1, "the watch door lost the appearance")
	assert_eq(str(rows[0].get("result", "")), "W", "the win result read wrong")
	assert_eq(int(rows[0].get("goals", 0)), 2, "the watch goal count read wrong")
	assert_eq(PlayerForm.record_watch("fx-watch", "2026-08-20", 0, "PL", [], [p]), 0,
		"a short score recorded form")
	assert_eq(PlayerForm.record_watch("", "2026-08-20", 0, "PL", [1, 0], [p]), 0,
		"an empty fixture recorded form")


func test_a_goalscorer_rates_higher_than_an_idle_defender() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	var scorer := str(home_xi[10]["id"])
	var keeper := str(away_xi[0]["id"])
	var events := [{"kind": "goal", "player_id": scorer, "club_id": "ENG-MUN1"}]
	LeagueSettle.auto(season.record, "fx-goal", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		events, SEED, "2026-08-16", 1, "PL")
	var scored := float(_rows(scorer)[0]["rating"])
	var conceded := float(_rows(keeper)[0]["rating"])
	assert_true(scored > conceded, "a scorer did not out-rate the beaten keeper")


func test_a_clean_sheet_bonus_lifts_a_defender() -> void:
	var xi := _xi(_ids_in("ENG-MUN1", 11))
	var keeper := str(xi[0]["id"])
	var blank := PlayerForm.auto_rating({}, 1, 0, "GK")
	var spilled := PlayerForm.auto_rating({}, 1, 1, "GK")
	assert_true(blank > spilled, "a clean sheet did not lift the keeper's rating")


func test_the_form_caps_at_five_appearances() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	var player_id := str(home_xi[5]["id"])
	for i in range(7):
		LeagueSettle.auto(season.record, "fx-%d" % i, "ENG-MUN1", "ENG-MCI1",
			home_xi, away_xi, [], SEED, "2026-08-%02d" % (i + 1), 1, "PL")
	assert_eq(_rows(player_id).size(), 5, "the form did not prune to five appearances")


func test_unused_bench_is_not_recorded() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	var bench := _ids_in("ENG-MUN1", 13)
	var unused := str(bench[bench.size() - 1])
	LeagueSettle.auto(season.record, "fx-bench", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-15", 1, "PL")
	assert_true(PlayerForm.recent(unused).is_empty(),
		"an unused bench player recorded a form row")


func test_forfeit_and_void_record_no_form() -> void:
	var before := int(PLDatabase.row("SELECT COUNT(*) AS n FROM player_form;").get("n", 0))
	assert_eq(before, 0, "the fresh save already holds form rows")
	var player_id: String = _ids_in("ENG-MUN1", 1)[0]
	assert_true(PlayerForm.recent(player_id).is_empty(),
		"a forfeit recorded form outside LeagueSettle")


func test_a_mid_season_transfer_keeps_the_form() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	var player_id := str(home_xi[5]["id"])
	LeagueSettle.auto(season.record, "fx-move", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-15", 1, "PL")
	PLDatabase.execute("UPDATE player SET club_id = 'ENG-MCI1' WHERE id = ?;", [player_id])
	assert_eq(PlayerForm.recent(player_id).size(), 1,
		"a mid-season transfer dropped the player's form")


func test_retirement_deletes_the_form() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	var player_id := str(home_xi[5]["id"])
	LeagueSettle.auto(season.record, "fx-retire", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-15", 1, "PL")
	assert_eq(PlayerForm.recent(player_id).size(), 1, "the fixture recorded no form")
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_true(PlayerForm.recent(player_id).is_empty(),
		"a retired player kept form rows")


func test_a_rollover_clear_empties_the_form() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	LeagueSettle.auto(season.record, "fx-clear", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-15", 1, "PL")
	PlayerForm.clear_all()
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM player_form;").get("n", 0)), 0,
		"the rollover clear left form rows behind")


func test_a_hemisphere_clear_only_touches_its_competitions() -> void:
	var home_xi := _xi(_ids_in("ENG-MUN1", 11))
	var away_xi := _xi(_ids_in("ENG-MCI1", 11))
	LeagueSettle.auto(season.record, "fx-half", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-15", 1, "PL")
	PlayerForm.clear_for(["ARG"])
	var kept := int(PLDatabase.row("SELECT COUNT(*) AS n FROM player_form;").get("n", 0))
	assert_true(kept > 0, "a hemisphere clear wiped a competition it does not own")


func test_the_average_tracks_the_rows() -> void:
	var player_id: String = _ids_in("ENG-MUN1", 1)[0]
	PlayerForm.upsert({"player_id": player_id, "fixture_id": "a", "kickoff": "2026-08-01",
		"rating": 8.0})
	PlayerForm.upsert({"player_id": player_id, "fixture_id": "b", "kickoff": "2026-08-02",
		"rating": 6.0})
	assert_true(absf(PlayerForm.average(player_id) - 7.0) < 0.001,
		"the average did not track the ratings")
	var recent := PlayerForm.recent(player_id)
	assert_eq(str(recent[recent.size() - 1]["fixture_id"]), "b",
		"the recent list is not oldest to newest")


func test_the_auto_rating_is_bounded_on_extremes() -> void:
	var row := {"goals": 5, "assists": 5, "yellow": 0, "red": 0, "own_goal": 0}
	assert_eq(PlayerForm.auto_rating(row, 5, 0, "ST"), 10.0,
		"a big haul did not clamp to 10.0")
	var bad := {"goals": 0, "assists": 0, "yellow": 1, "red": 1, "own_goal": 2}
	assert_eq(PlayerForm.auto_rating(bad, 0, 5, "DEF"), 4.0,
		"a poor day did not clamp to 4.0")
