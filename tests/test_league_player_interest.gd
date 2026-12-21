extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_player_interest")
var CACHE_DIR := TestScratch.dir("cache_test_player_interest")
const SEED := 2040
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeasonInterest = null
var slug := ""

func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonInterest.create("Star Season", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared player interest season was not created")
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


func _fresh() -> LeagueSeasonInterest:
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE, season)
	assert_not_null(season, "the pristine star save did not reopen")
	return season


func _a_player(club_id: String = "") -> String:
	var sql := "SELECT id FROM player"
	var binds: Array = []
	if club_id != "":
		sql += " WHERE club_id = ?"
		binds.append(club_id)
	sql += " ORDER BY id LIMIT 1;"
	return str(PLDatabase.row(sql, binds).get("id", ""))


func _watched_count() -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;").get("n", 0))


func test_a_new_save_stars_nobody() -> void:
	assert_true(season.record.player_interest.list().is_empty(),
		"a new save already stars a player")
	assert_false(season.record.player_interest.has_pending_updates(),
		"a new save already holds a retirement update")


func test_an_unknown_player_is_refused() -> void:
	assert_false(season.set_player_interest("NOPE", true),
		"an unknown player was starred")
	assert_true(season.record.player_interest.list().is_empty(),
		"an unknown player reached the shortlist")


func test_starring_persists_and_lists_by_name() -> void:
	var player_id := _a_player()
	assert_true(season.set_player_interest(player_id, true), "the player was not starred")
	assert_true(season.record.player_interest.is_starred(player_id),
		"the star did not persist")
	assert_eq(season.record.player_interest.list().size(), 1, "the shortlist lost the player")
	assert_true((season.state()["player_interests"] as Array).has(player_id),
		"the view dropped the shortlist")


func test_starring_a_free_agent_is_allowed() -> void:
	PLDatabase.execute(
		"INSERT INTO player (id, club_id, name, number, role, pos, ovr, pac, sho, pas, dri, "
		+ "def, phy, height, squad, ord) VALUES ('FREE-1', '', 'Free Agent', 1, 'ST', 'ST', "
		+ "60, 60, 60, 60, 60, 40, 60, 180, 'bench', 99);")
	assert_true(season.set_player_interest("FREE-1", true),
		"a free agent could not be starred")
	assert_true(season.record.player_interest.is_starred("FREE-1"),
		"the free agent left the shortlist")


func test_starring_never_touches_watch() -> void:
	var before := _watched_count()
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	assert_eq(_watched_count(), before, "starring a player mutated a fixture's watch flag")
	season.set_player_interest(player_id, false)
	assert_eq(_watched_count(), before, "unstarring a player mutated a fixture's watch flag")


func test_a_transfer_keeps_the_star() -> void:
	var player_id := _a_player("ENG-MUN1")
	season.set_player_interest(player_id, true)
	PLDatabase.execute("UPDATE player SET club_id = 'ENG-MCI1' WHERE id = ?;", [player_id])
	assert_true(season.record.player_interest.is_starred(player_id),
		"a transfer dropped the starred player")


func test_an_orphan_is_swept() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	PLDatabase.execute("DELETE FROM player_interest WHERE player_id = ?;", [player_id])
	PLDatabase.execute("INSERT INTO player_interest (player_id) VALUES ('GHOST-1');")
	assert_eq(season.record.player_interest.sweep_orphans(), 1,
		"the orphan sweep did not count the ghost id")
	assert_true(season.record.player_interest.list().is_empty(),
		"the orphan sweep left the ghost id behind")


func test_resuming_the_season_sweeps_orphans() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	PLDatabase.execute("DELETE FROM player_interest WHERE player_id = ?;", [player_id])
	PLDatabase.execute("INSERT INTO player_interest (player_id) VALUES ('GHOST-1');")
	SeasonBootstrap.resume(season.save)
	assert_true(season.record.player_interest.list().is_empty(),
		"resuming the season kept the ghost id")


func test_retirement_drops_the_star_and_logs_a_notice() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	var name := PLRepositoryDoors.shared().player_name(player_id)
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_false(season.record.player_interest.is_starred(player_id),
		"a retired player stayed on the shortlist")
	assert_true(season.record.player_interest.has_pending_updates(),
		"a retired starred player logged no update")
	var pending := season.record.player_interest.pending_updates()
	assert_eq(pending.size(), 1, "the retirement log did not hold one row")
	assert_eq(str(pending[0]["player_name"]), name, "the log lost the player's name")
	assert_eq(str(pending[0]["reason"]), "retired", "the log named another reason")


func test_retiring_an_unstarred_player_logs_nothing() -> void:
	var player_id := _a_player()
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_false(season.record.player_interest.has_pending_updates(),
		"an unstarred retirement logged an update")


func test_clearing_the_updates_empties_the_log() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	season.record.player_interest.clear_updates()
	assert_false(season.record.player_interest.has_pending_updates(),
		"the log survived clearing")


func test_an_older_save_opens_with_empty_tables() -> void:
	var tables := ["player_interest", "player_interest_update", "player_form"]
	for table in tables:
		assert_true(PLDatabase.table_exists(table), "%s is missing" % table)
		assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM %s;" % table).get("n", 0)), 0,
			"%s is not empty on a fresh save" % table)


func _a_club_with_fixture() -> String:
	var day := str(season.save.current_date())
	var row := PLDatabase.row(
		"SELECT home_club_id FROM league_fixture WHERE status <> 'played' "
		+ "AND kickoff >= ? ORDER BY kickoff, id LIMIT 1;", [day])
	return str(row.get("home_club_id", ""))


func test_the_next_fixture_reads_a_real_fixture_and_rejects_empty_inputs() -> void:
	assert_eq(LeaguePlayers.next_fixture("", season), "—", "an empty club had a fixture")
	assert_eq(LeaguePlayers.next_fixture("ENG-MUN1", null), "—", "a seasonless row had a fixture")
	var club_id := _a_club_with_fixture()
	assert_ne(club_id, "", "the seed has no upcoming fixture")
	var text := LeaguePlayers.next_fixture(club_id, season)
	assert_ne(text, "—", "the real fixture was not named")
	assert_true(text.begins_with("v ") or text.begins_with("@ "),
		"the fixture lost its home/away mark: %s" % text)
	assert_eq(LeaguePlayers.next_fixture("NOPE", season), "—", "an unknown club had a fixture")


func test_the_shortlist_interest_queries_name_the_next_fixture_and_bids() -> void:
	var day := str(season.save.current_date())
	var club_id := _a_club_with_fixture()
	var row := season.record.player_interest.next_fixture(club_id, day)
	assert_false(row.is_empty(), "the shortlist fixture query lost a real fixture")
	assert_true(season.record.player_interest.next_fixture("", day).is_empty(),
		"an empty club returned a fixture")
	assert_eq(season.record.player_interest.active_bids(""), 0, "an empty war had bids")
	assert_eq(season.record.player_interest.active_bids("NOPE"), 0, "an unknown war had bids")


func test_a_player_row_names_its_club_fixture_and_status() -> void:
	var player_id := _a_player("ENG-MUN1")
	var row := LeaguePlayers.one(player_id, season)
	assert_eq(str(row["id"]), player_id, "the row lost its id")
	assert_ne(str(row["name"]), "", "the row lost its name")
	assert_eq(str(row["club"]), "Manchester United", "the row lost its club")
	assert_ne(str(row["status"]), "", "the row lost its transfer status")
	assert_true(LeaguePlayers.one("", season).is_empty(), "an empty id made a row")
	assert_true(LeaguePlayers.one("NOPE", season).is_empty(), "an unknown id made a row")
	assert_eq(LeaguePlayers.rows([player_id, "NOPE"], season).size(), 1,
		"the row list kept an unknown id")
	assert_eq(LeaguePlayers.club_name(""), "FREE AGENT", "an empty club id lost FREE AGENT")
	assert_eq(LeaguePlayers.club_name("NOPE"), "NOPE", "an unknown club lost its id")


func test_a_free_agent_row_carries_the_free_agent_status() -> void:
	var player_id := _a_player("ENG-MUN1")
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	PLDatabase.invalidate_caches()
	var row := LeaguePlayers.one(player_id, season)
	assert_eq(str(row["club"]), "FREE AGENT", "a free agent lost its club label")
	assert_eq(str(row["status"]), "FREE AGENT", "a free agent lost its status")
	assert_eq(str(row["next"]), "—", "a free agent invented a fixture")


func test_player_search_returns_rows_and_skips_the_excluded() -> void:
	var player_id := _a_player("ENG-MUN1")
	var name := PLRepositoryDoors.shared().player_name(player_id)
	var rows := LeaguePlayers.search(name.left(4), [], season)
	assert_false(rows.is_empty(), "the player search found nobody")
	var first_id := str((rows[0] as Dictionary)["id"])
	for row in LeaguePlayers.search(name.left(4), [first_id], season):
		assert_ne(str((row as Dictionary)["id"]), first_id, "the excluded player returned")
	assert_true(LeaguePlayers.search("zzzznobody", [], season).is_empty(),
		"a search miss invented a row")
	assert_eq(LeaguePlayers.search(name.left(4), [], null).size(), rows.size(),
		"a seasonless search dropped the rows it already found")


func test_the_player_view_slices_and_clamps_its_page() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	var screen := _Screen.new()
	var view := LeaguePlayerInterestView.build(screen, season.state(), season)
	assert_eq(int(view["total"]), 1, "the view lost the shortlist total")
	assert_eq(int(view["pages"]), 1, "one player did not fit one page")
	assert_eq((view["players"] as Array).size(), 1, "the view lost the player row")
	screen.state.player_interest_page = 9
	var clamped := LeaguePlayerInterestView.build(screen, season.state(), season)
	assert_eq(int(clamped["page"]), 0, "a page past the end did not clamp")
	assert_eq(LeaguePlayerInterestView.page_of("oops", 3), 0, "a non-numeric page did not clamp")


func test_the_brief_only_opens_when_a_starred_player_retired() -> void:
	assert_false(LeaguePlayerBrief.has_updates(null), "a null season opened the brief")
	assert_false(LeaguePlayerBrief.has_updates(season), "a quiet season opened the brief")
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_true(LeaguePlayerBrief.has_updates(season), "a retirement did not open the brief")
	var screen := _Screen.new()
	var view := LeaguePlayerBriefView.build(screen, season)
	assert_eq((view["updates"] as Array).size(), 1, "the brief lost the retirement row")
	assert_false(bool(view["touch"]), "a desktop brief read as touch")
	assert_true((LeaguePlayerBriefView.build(screen, null)["updates"] as Array).is_empty(),
		"a null season built brief rows")


func test_day_month_keeps_a_two_part_date_and_rejects_a_bad_one() -> void:
	assert_eq(LeaguePlayers.day_month("2026-08-12"), "12/AUG", "a real date lost its day/month")
	assert_eq(LeaguePlayers.day_month(""), "—", "a bad date made a day/month")


class _Focus:
	var kind := ""


class _Screen:
	var state := LeagueUiState.new()
	var focus := _Focus.new()
	var touch := false
	var refreshed := 0

	func refresh() -> void:
		refreshed += 1
