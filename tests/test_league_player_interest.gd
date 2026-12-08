extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_player_interest")
var CACHE_DIR := TestScratch.dir("cache_test_player_interest")
const SEED := 2040
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeason = null
var slug := ""

func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Star Season", "generated", "fixture_days", SEED)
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
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.release(folder)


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
	if season != null:
		season.close()
		season = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(SAVE_DIR.path_join(PRISTINE))
	var dest := SAVE_DIR.path_join(slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	assert_true(out != null and not bytes.is_empty(), "the pristine star save was missing")
	out.store_buffer(bytes)
	out.close()
	season = LeagueSeason.open(slug)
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


func test_retirement_drops_the_star_and_logs_a_notice() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	var name := PLRepository.shared().player_name(player_id)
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


func test_the_wiki_star_door_reads_the_shortlist() -> void:
	var player_id := _a_player()
	assert_false(WikiInterest.starred(season, player_id), "an unstarred player read as starred")
	assert_eq(WikiInterest.player_label(season, player_id), "STAR",
		"an unstarred player does not offer STAR")
	season.set_player_interest(player_id, true)
	assert_true(WikiInterest.starred(season, player_id), "a starred player read as unstarred")
	assert_eq(WikiInterest.player_label(season, player_id), "STARRED",
		"a starred player does not read STARRED")


func test_a_retirement_update_opens_the_season_brief() -> void:
	var player_id := _a_player()
	season.set_player_interest(player_id, true)
	SeasonAgeing.release(player_id, "ENG-MUN1", season.save.season_index(),
		season.save.current_date())
	assert_true(LeaguePlayerBrief.has_updates(season), "the brief does not detect the update")
	season.record.player_interest.clear_updates()
	assert_false(LeaguePlayerBrief.has_updates(season), "the brief outlived a cleared log")
