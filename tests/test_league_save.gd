extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_issue58")
var CACHE_DIR := TestScratch.dir("cache_test_issue58")
const PRISTINE := "_pristine.sqlite"

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var seed_save := SeasonBootstrap.create("Pristine", LeagueRules.defaults())
	assert_not_null(seed_save, "the pristine save was not created: %s" % LeagueSave.last_error)
	_snapshot(seed_save)
	var path := seed_save.path
	LeagueSave.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func after_all() -> void:
	LeagueSave.close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _snapshot(save: LeagueSave) -> void:
	save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(save.path)
	var out := FileAccess.open(SAVE_DIR.path_join(PRISTINE), FileAccess.WRITE)
	assert_true(out != null and not bytes.is_empty(), "the pristine save could not be written")
	out.store_buffer(bytes)
	out.close()

func _fresh(name: String, rules: Dictionary = {}) -> LeagueSave:
	LeagueSave.close()
	PLDatabase.close()
	var slug := LeagueSaveCatalog.unique_slug(name)
	var dest := SAVE_DIR.path_join(slug + LeagueSave.EXT)
	var bytes := FileAccess.get_file_as_bytes(SAVE_DIR.path_join(PRISTINE))
	var out := FileAccess.open(dest, FileAccess.WRITE)
	assert_true(out != null and not bytes.is_empty(), "the pristine save was missing")
	out.store_buffer(bytes)
	out.close()
	var save := LeagueSave.open(slug)
	assert_not_null(save, "the pristine save did not reopen: %s" % LeagueSave.last_error)
	var typed := name.strip_edges()
	save.put_meta("name", typed if typed != "" else "New League")
	if not rules.is_empty():
		_stamp_rules(save, rules)
	LeagueSave.current = save
	return save

func _stamp_rules(save: LeagueSave, rules: Dictionary) -> void:
	save.put_meta("calendar_mode", str(rules.get("calendar_mode", "generated")))
	for cid in save.actives:
		LeagueRules.write(str(cid), LeagueRules.normalize(rules))
	save.rules_by = LeagueRules.read_all()
	if not save.actives.is_empty():
		save.rules = save.rules_by.get(str(save.actives[0]), rules)
	else:
		save.rules = rules

func test_a_save_is_a_self_contained_copy_of_the_seed() -> void:
	var save := _fresh("Test Season")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	assert_true(FileAccess.file_exists(save.path), "the save file is missing")
	assert_true(save.path.begins_with(SAVE_DIR), "the save escaped its directory")
	assert_eq(PLDatabase.current_path(), save.path, "the connection is not on the save")
	var clubs := PLDatabase.row("SELECT COUNT(*) AS n FROM club;")
	assert_gte(int(clubs["n"]), 500, "the save did not copy every competition's clubs")
	var players := PLDatabase.row("SELECT COUNT(*) AS n FROM player;")
	assert_gte(int(players["n"]), 1000, "the save did not copy the squads")
	for table in ["save_meta", "league_rules", "league_fixture", "league_table", "match_event", "league_player_stat"]:
		var found := PLDatabase.row(
			"SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;", [table])
		assert_false(found.is_empty(), "the save has no %s table" % table)

func test_the_schema_probe_reads_the_live_save() -> void:
	var save := _fresh("Schema Probe")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	assert_true(PLDatabase.table_exists("league_table"), "the save lost its league table")
	assert_true(LeagueSaveSchema.table_exists("league_table"), "the schema facade drifted")
	assert_false(PLDatabase.table_exists("no_such_table"), "an unknown table was found")
	assert_false(PLDatabase.table_exists(""), "an empty table name was found")
	PLDatabase.execute("DROP TABLE league_player_stat;")
	assert_false(PLDatabase.table_exists("league_player_stat"),
		"the probe cached a table after it was dropped")

func test_name_rules_and_status_round_trip() -> void:
	var rules := LeagueRules.defaults("generated")
	rules["ucl_places"] = 3
	var save := _fresh("Round Trip", rules)
	assert_eq(save.name(), "Round Trip", "the save lost its name")
	assert_true(save.theme_ready(), "a stamped save is not market-ready")
	assert_eq(save.season_label(), str(save.meta.get("season_label", "")), "the label facade drifted")
	save.set_date("2027-01-02")
	save.set_matchday(23)
	save.set_status("in_progress")
	assert_true(save.set_season(2, "2028-29"), "the season bump did not write")
	save.reload()
	assert_eq(save.current_date(), "2027-01-02", "the clock did not persist")
	assert_eq(save.matchday(), 23, "the gameweek did not persist")
	assert_eq(save.season_index(), 2, "the season index did not persist")
	assert_eq(save.season_label(), "2028-29", "the season label did not persist")
	assert_eq(int(save.rules["ucl_places"]), 3, "the save did not keep its own places")
	var stored := LeagueRules.read()
	assert_eq(int(stored["ucl_places"]), 3, "the rules row was not read back")
	assert_eq(str(stored["calendar_mode"]), "generated", "the calendar mode was lost")


func test_meta_and_persist_refuse_a_null_save() -> void:
	assert_eq(LeagueSaveMeta.display_name(null), "", "a null save still had a name")
	assert_false(LeagueSaveMeta.theme_ready(null), "a null save looked market-ready")
	assert_eq(LeagueSaveMeta.season_label(null), "", "a null save still had a label")
	assert_false(LeagueSaveMeta.set_season(null, 1, "x"), "a null save took a season bump")
	assert_eq(LeagueSaveMeta.matchday(null), 1, "a null save lost the default gameweek")
	LeagueSaveMeta.set_matchday(null, 9)
	assert_false(LeagueSavePersist.touch(null), "Quick Save accepted a null save")
	assert_eq(LeagueSavePersist.write_copy(null, "Ghost"), "", "Save As accepted a null save")

func test_a_finished_save_can_be_listed_and_reopened() -> void:
	var save := _fresh("Listed Season")
	save.set_status("complete")
	var entries := LeagueSaveCatalog.list()
	var found := {}
	for entry in entries:
		if str(entry["slug"]) == save.slug:
			found = entry
	assert_false(found.is_empty(), "the save is missing from the list")
	assert_eq(str(found["name"]), "Listed Season", "the list lost the save name")
	assert_eq(str(found["status"]), "complete", "the list lost the status")
	var reopened := LeagueSave.open(save.slug)
	assert_not_null(reopened, "the save did not reopen")
	assert_eq(reopened.path, save.path, "reopening landed on another file")
	assert_eq(PLDatabase.current_path(), save.path, "reopening did not bind the connection")
	assert_eq(reopened.status(), "complete", "the reopened save lost its status")

func test_two_saves_are_separate_files() -> void:
	var a := _fresh("Alpha")
	var b := _fresh("Alpha")
	assert_ne(a.slug, b.slug, "two saves with one name collided")
	assert_ne(a.path, b.path, "two saves share a file")
	a.set_date("2026-12-01")
	b.set_date("2027-02-01")
	assert_eq(LeagueSave.open(a.slug).current_date(), "2026-12-01", "save A lost its clock")
	assert_eq(LeagueSave.open(b.slug).current_date(), "2027-02-01", "save B lost its clock")

func test_deleting_a_save_unbinds_and_removes_it() -> void:
	var save := _fresh("Doomed")
	var file := save.path
	assert_true(LeagueSaveCatalog.remove(save.slug), "the save was not deleted")
	assert_false(FileAccess.file_exists(file), "the save file survived deletion")
	assert_eq(PLDatabase.current_path(), "", "the connection still points at the deleted save")

func test_a_missing_save_does_not_open() -> void:
	LeagueSave.close()
	assert_null(LeagueSave.open("no-such-save"), "a missing save opened")
	assert_eq(PLDatabase.current_path(), "", "a missing save bound the connection")

func test_closing_returns_to_the_single_match_cache() -> void:
	var save := _fresh("Cache Check")
	assert_eq(PLDatabase.current_path(), save.path, "the save was not the live connection")
	LeagueSave.close()
	var cache := PLDatabase.ensure_cache()
	assert_eq(PLDatabase.current_path(), "", "closing kept the save bound")
	var db := PLDatabase.get_db()
	assert_not_null(db, "the cached seed did not reopen")
	assert_eq(PLDatabase.current_path(), cache, "single-match mode is not on the cached seed")
	assert_eq(PLRepositorySeason.shared().table("PL").size(), 20, "the seed table did not come back")


func test_quick_save_stamps_the_live_save() -> void:
	var save := _fresh("Quick Save")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	save.set_date("2027-03-04")
	assert_true(save.touch(), "Quick Save did not write")
	var stored := save.read_meta()
	assert_true(str(stored.get("saved_at", "")) != "", "Quick Save did not stamp the save")
	assert_eq(PLDatabase.current_path(), save.path, "Quick Save left the save's own file")
	assert_eq(save.current_date(), "2027-03-04", "Quick Save lost the clock")


func test_save_as_writes_a_named_copy_and_keeps_the_original_live() -> void:
	var save := _fresh("Origin")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	save.set_date("2027-04-05")
	var slug := save.write_copy("Origin Snapshot")
	assert_eq(slug, "origin-snapshot", "Save As did not slug the typed name")
	assert_eq(PLDatabase.current_path(), save.path, "Save As left play on the copy")
	assert_eq(save.current_date(), "2027-04-05", "Save As moved the live season")
	var copy := LeagueSave.open(slug)
	assert_not_null(copy, "the copy did not reopen")
	assert_eq(copy.name(), "Origin Snapshot", "the copy lost its typed name")
	assert_eq(copy.current_date(), "2027-04-05", "the copy did not carry the clock")
	var listed := LeagueSaveCatalog.list()
	var slugs: Array = []
	for entry in listed:
		slugs.append(str(entry["slug"]))
	assert_true(slugs.has(slug), "the copy is not in the load list")
	assert_true(slugs.has(save.slug), "the original left the load list")


	copy.close()
	assert_true(save.ensure_open(), "the original could not be rebound")
	save.set_date("2027-05-06")
	assert_eq(LeagueSave.open(slug).current_date(), "2027-04-05",
		"writing the original changed the snapshot")


func test_save_as_with_the_seasons_own_name_rewrites_in_place() -> void:
	var save := _fresh("Same Name")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var before := LeagueSaveCatalog.list().size()
	assert_eq(save.write_copy("Same Name"), save.slug, "naming the save did not rewrite it")
	assert_eq(LeagueSaveCatalog.list().size(), before, "naming the save wrote a second file")
	assert_true(str(save.read_meta().get("saved_at", "")) != "", "the rewrite was not stamped")


func test_save_as_refuses_an_empty_name() -> void:
	var save := _fresh("Refused Copy")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var before := LeagueSaveCatalog.list().size()
	assert_eq(save.write_copy("   "), "", "an empty name was written")
	assert_eq(LeagueSaveCatalog.list().size(), before, "an empty name made a file")


func test_find_by_name_matches_display_names_exactly() -> void:
	var save := _fresh("Exact Name")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	assert_eq(LeagueSaveCatalog.find_by_name("Exact Name"), [save.slug],
		"an exact display name was not found")
	assert_eq(LeagueSaveCatalog.find_by_name("  Exact Name  "), [save.slug],
		"a padded name lost its match")
	assert_eq(LeagueSaveCatalog.find_by_name("exact name"), [],
		"the match ignored case")
	assert_eq(LeagueSaveCatalog.find_by_name("Exact"), [], "a prefix matched a whole name")
	assert_eq(LeagueSaveCatalog.find_by_name(""), [], "an empty name matched everything")


func test_find_by_name_returns_every_legacy_twin() -> void:
	var first := _fresh("Twin Name")
	assert_not_null(first, "the first twin was not created: %s" % LeagueSave.last_error)
	var first_slug := first.slug
	var second := _fresh("Twin Name")
	assert_not_null(second, "the second twin was not created: %s" % LeagueSave.last_error)
	var found := LeagueSaveCatalog.find_by_name("Twin Name")
	assert_eq(found.size(), 2, "the legacy twins were not both found")
	assert_true(found.has(first_slug), "the first twin left the match")
	assert_true(found.has(second.slug), "the second twin left the match")


func _columns(table: String = "league_table") -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("PRAGMA table_info(%s);" % table):
		out[str(row["name"])] = true
	return out

func test_the_ddl_module_owns_every_table_statement() -> void:
	assert_false(LeagueSaveDdl.TABLES.is_empty(), "the DDL module lists no tables")
	for sql in LeagueSaveDdl.TABLES:
		assert_true(str(sql).begins_with("CREATE TABLE IF NOT EXISTS "),
			"a DDL entry is not a table statement: %s" % sql)
	assert_true(LeagueSaveDdl.create_sql("league_table").contains("CREATE TABLE"),
		"the DDL module cannot name its league_table statement")
	assert_eq(LeagueSaveDdl.create_sql("no_such_table"), "",
		"an unknown table returned a statement")
	assert_true(LeagueSaveDdl.player_stat_table().contains("league_player_stat"),
		"the player stat table lost its statement")
	assert_true(LeagueSaveDdl.create_sql("market_war").contains("CREATE TABLE"),
		"the market tables left the DDL module")
	assert_true(LeagueSaveDdl.create_sql("job_trophy").contains("CREATE TABLE"),
		"the jobs tables left the DDL module")


func test_each_ddl_family_keeps_its_statements() -> void:
	for family in [LeagueSaveDdlMarket, LeagueSaveDdlJobs, LeagueSaveDdlDevelopment,
			LeagueSaveDdlInterest]:
		assert_false(family.TABLES.is_empty(), "a DDL family lists no tables")
		for sql in family.TABLES:
			assert_true(str(sql).begins_with("CREATE TABLE IF NOT EXISTS "),
				"a family entry is not a table statement: %s" % sql)
		for sql in family.INDEXES:
			assert_true(str(sql).begins_with("CREATE INDEX IF NOT EXISTS ")
				or str(sql).begins_with("CREATE UNIQUE INDEX IF NOT EXISTS "),
				"a family entry is not an index statement: %s" % sql)
	assert_eq(LeagueSaveDdl.TABLES.size(),
		LeagueSaveDdl.COMPETITION_TABLES.size() + LeagueSaveDdlMarket.TABLES.size()
		+ LeagueSaveDdlJobs.TABLES.size() + LeagueSaveDdlDevelopment.TABLES.size()
		+ LeagueSaveDdlInterest.TABLES.size(),
		"the DDL facade lost or repeated a table")
	assert_eq(LeagueSaveDdl.INDEXES.size(),
		LeagueSaveDdl.COMPETITION_INDEXES.size() + LeagueSaveDdlMarket.INDEXES.size()
		+ LeagueSaveDdlJobs.INDEXES.size() + LeagueSaveDdlDevelopment.INDEXES.size()
		+ LeagueSaveDdlInterest.INDEXES.size(),
		"the DDL facade lost or repeated an index")


func test_the_league_table_keeps_home_and_away_aggregates() -> void:
	var save := _fresh("Side Split")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var columns := _columns()
	assert_true(columns.has("home_played"), "the table has no home record")
	for column in LeagueSaveDdl.SIDE_COLUMNS:
		assert_true(columns.has(column), "the table is missing %s" % column)


func test_ensure_accepts_an_empty_active_list() -> void:
	var save := _fresh("Migrate Guards")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	save.actives = []
	LeagueSaveMigrate.ensure(save)
	assert_true(_columns().has("home_played"), "ensure still writes the side columns")
	assert_false(LeagueSaveMigrate._needs_competition_key("no_such_table"),
		"a missing table does not need a competition key")
	assert_true(str(LeagueSaveMigrate._club_competition("x")).contains("x.club_id"),
		"the club competition fragment names its alias")


func test_an_older_absence_and_discipline_gain_competition_keys() -> void:
	var save := _fresh("Old Keys")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	PLDatabase.execute("DROP TABLE league_absence;")
	PLDatabase.execute(
		"CREATE TABLE league_absence (player_id TEXT PRIMARY KEY, club_id TEXT NOT NULL, "
		+ "kind TEXT NOT NULL, grade TEXT NOT NULL DEFAULT '', "
		+ "days_left INTEGER NOT NULL DEFAULT 0, matches_left INTEGER NOT NULL DEFAULT 0, "
		+ "started_on TEXT NOT NULL DEFAULT '', due_on TEXT NOT NULL DEFAULT '', "
		+ "rate REAL NOT NULL DEFAULT 1.0);")
	PLDatabase.execute(
		"INSERT INTO league_absence (player_id, club_id, kind) VALUES ('p-old', 'ENG-MCI1', 'injury');")
	PLDatabase.execute("DROP TABLE league_discipline;")
	PLDatabase.execute(
		"CREATE TABLE league_discipline (player_id TEXT PRIMARY KEY, club_id TEXT NOT NULL, "
		+ "yellows INTEGER NOT NULL DEFAULT 0, yellow_mark INTEGER NOT NULL DEFAULT 0);")
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, club_id, yellows) VALUES ('p-old', 'ENG-MCI1', 1);")
	LeagueSaveMigrate.run()
	var absence := PLDatabase.row(
		"SELECT competition_id FROM league_absence WHERE player_id = 'p-old';")
	assert_false(absence.is_empty(), "the absence row was lost")
	assert_eq(str(absence["competition_id"]), "", "an injury keeps a blank competition")
	var disc := PLDatabase.row(
		"SELECT competition_id FROM league_discipline WHERE player_id = 'p-old';")
	assert_false(disc.is_empty(), "the discipline row was lost")
	assert_eq(str(disc["competition_id"]), "PL", "discipline takes the club's competition")
	assert_false(LeagueSaveMigrate._needs_competition_key("league_absence"),
		"absence still needs a competition key after migrate")
	assert_false(LeagueSaveMigrate._needs_competition_key("league_discipline"),
		"discipline still needs a competition key after migrate")


func test_a_single_key_league_table_is_rebuilt_on_the_pair() -> void:
	var save := _fresh("Pair Rebuild")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	PLDatabase.execute("DROP TABLE league_table;")
	PLDatabase.execute(
		"CREATE TABLE league_table (club_id TEXT PRIMARY KEY, "
		+ "competition_id TEXT NOT NULL DEFAULT 'PL', "
		+ "played INTEGER NOT NULL DEFAULT 0, won INTEGER NOT NULL DEFAULT 0, "
		+ "drawn INTEGER NOT NULL DEFAULT 0, lost INTEGER NOT NULL DEFAULT 0, "
		+ "gf INTEGER NOT NULL DEFAULT 0, ga INTEGER NOT NULL DEFAULT 0, "
		+ "points INTEGER NOT NULL DEFAULT 0, home_played INTEGER NOT NULL DEFAULT 0);")
	PLDatabase.execute(
		"INSERT INTO league_table (club_id, played, points) "
		+ "SELECT id, 4, 9 FROM club LIMIT 1;")
	LeagueSaveMigrate.run()
	var sql := str(PLDatabase.row(
		"SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'league_table';")
		.get("sql", ""))
	assert_true(sql.contains("PRIMARY KEY (club_id, competition_id)"),
		"the single-key table kept its old key")
	var index := PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'league_table_pair_idx';")
	assert_false(index.is_empty(), "the pair index went missing after the rebuild")
	var row := PLDatabase.row(
		"SELECT played, points, home_played FROM league_table WHERE played = 4;")
	assert_false(row.is_empty(), "the rebuild did not carry its rows across")
	assert_eq(int(row["points"]), 9, "the rebuild lost the carried points")
	assert_eq(int(row["home_played"]), 0, "the rebuild did not start the side columns on zero")


func test_an_older_save_gains_the_side_columns_when_it_opens() -> void:
	var save := _fresh("Old Table")
	PLDatabase.execute("DROP TABLE league_table;")
	PLDatabase.execute(
		"CREATE TABLE league_table (club_id TEXT PRIMARY KEY, "
		+ "played INTEGER NOT NULL DEFAULT 0, won INTEGER NOT NULL DEFAULT 0, "
		+ "drawn INTEGER NOT NULL DEFAULT 0, lost INTEGER NOT NULL DEFAULT 0, "
		+ "gf INTEGER NOT NULL DEFAULT 0, ga INTEGER NOT NULL DEFAULT 0, "
		+ "points INTEGER NOT NULL DEFAULT 0);")
	PLDatabase.execute("INSERT INTO league_table (club_id) SELECT id FROM club;")
	assert_false(_columns().has("home_played"), "the fixture did not start as an older save")
	var reopened := LeagueSave.open(save.slug)
	assert_not_null(reopened, "the older save did not open")
	var upgraded := _columns()
	for column in LeagueSaveDdl.SIDE_COLUMNS:
		assert_true(upgraded.has(column), "opening an older save did not add %s" % column)
	var row := PLDatabase.row("SELECT home_played, away_ga FROM league_table LIMIT 1;")
	assert_eq(int(row["home_played"]), 0, "a migrated row should start on zero")
	assert_eq(int(row["away_ga"]), 0, "a migrated row should start on zero")


func test_a_newer_save_still_opens_with_its_own_schema() -> void:
	var save := _fresh("Newer Build")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	save.put_meta("db_version", str(LeagueSave.SCHEMA_VERSION + 1))
	var slug := save.slug
	LeagueSave.close()
	var reopened := LeagueSave.open(slug)
	assert_not_null(reopened, "a save from a newer build refused to open")
	assert_true(_columns().has("home_played"), "the newer save lost its table columns")


func test_a_save_missing_its_base_tables_still_opens() -> void:
	var save := _fresh("Missing Tables")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var slug := save.slug
	PLDatabase.execute("DROP TABLE save_competition;")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = 'competitions';")
	PLDatabase.execute("DROP INDEX IF EXISTS league_fixture_comp_idx;")
	PLDatabase.execute("ALTER TABLE league_fixture DROP COLUMN competition_id;")
	LeagueSave.close()
	var reopened := LeagueSave.open(slug)
	assert_not_null(reopened, "a save missing its base tables refused to open")
	assert_eq(reopened.competition_ids(), ["PL"], "the repair guessed the wrong competition")
	reopened.close()


func test_a_report_keeps_its_penalty_tag_across_a_reopen() -> void:
	var save := _fresh("Penalty Tags")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var record := LeagueRecord.new(save)
	record.report.add_events([
		{"fixture_id": "tag-fx", "minute": 12, "kind": "goal", "player_id": "p1",
			"club_id": "ENG-MCI1", "detail": "A. Striker", "penalty": true},
		{"fixture_id": "tag-fx", "minute": 40, "kind": "goal", "player_id": "p2",
			"club_id": "ENG-MCI1", "detail": "B. Winger"},
	])
	LeagueSave.close()
	var reopened := LeagueSave.open(save.slug)
	assert_not_null(reopened, "the save did not reopen")
	var rows := LeagueRecord.new(reopened).report.events("tag-fx")
	assert_eq(rows.size(), 2, "the report lost rows")
	assert_eq(int(rows[0].get("penalty", 0)), 1, "the penalty tag did not survive the save")
	assert_eq(int(rows[1].get("penalty", 0)), 0, "an open-play goal was saved as a penalty")


func test_an_older_save_gains_the_penalty_columns_when_it_opens() -> void:
	var save := _fresh("Old Events")
	PLDatabase.execute("DROP TABLE match_event;")
	PLDatabase.execute(
		"CREATE TABLE match_event (id INTEGER PRIMARY KEY AUTOINCREMENT, "
		+ "fixture_id TEXT NOT NULL, minute INTEGER NOT NULL, kind TEXT NOT NULL, "
		+ "player_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL DEFAULT '', "
		+ "detail TEXT NOT NULL DEFAULT '');")
	PLDatabase.execute("DROP TABLE goal_highlight;")
	PLDatabase.execute(
		"CREATE TABLE goal_highlight (id INTEGER PRIMARY KEY AUTOINCREMENT, "
		+ "fixture_id TEXT NOT NULL, goal_index INTEGER NOT NULL, "
		+ "match_event_id INTEGER NOT NULL DEFAULT 0, minute INTEGER NOT NULL DEFAULT 0, "
		+ "club_id TEXT NOT NULL DEFAULT '', scorer_id TEXT NOT NULL DEFAULT '', "
		+ "scorer_name TEXT NOT NULL DEFAULT '', assist_id TEXT NOT NULL DEFAULT '', "
		+ "assist_name TEXT NOT NULL DEFAULT '', commentary TEXT NOT NULL DEFAULT '', "
		+ "source TEXT NOT NULL DEFAULT 'auto', codec TEXT NOT NULL DEFAULT '', "
		+ "version INTEGER NOT NULL DEFAULT 0, home_club_id TEXT NOT NULL DEFAULT '', "
		+ "away_club_id TEXT NOT NULL DEFAULT '', bytes BLOB, UNIQUE(fixture_id, goal_index));")
	assert_false(_columns("match_event").has("penalty"), "the fixture did not start as an older save")
	var reopened := LeagueSave.open(save.slug)
	assert_not_null(reopened, "the older save did not open")
	assert_true(_columns("match_event").has("penalty"), "opening an older save did not add the tag")
	assert_true(_columns("goal_highlight").has("penalty"), "opening an older save did not add the clip tag")
	assert_true(_columns("match_event").has("own_goal"), "opening an older save did not add the own-goal tag")
	assert_true(_columns("goal_highlight").has("own_goal"), "opening an older save did not add the clip own-goal tag")


func test_a_report_keeps_its_own_goal_tag_across_a_reopen() -> void:
	var save := _fresh("Own Goal Tags")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var record := LeagueRecord.new(save)
	record.report.add_events([
		{"fixture_id": "og-fx", "minute": 12, "kind": "goal", "player_id": "p1",
			"club_id": "ENG-MCI1", "detail": "D. Back", "own_goal": true},
		{"fixture_id": "og-fx", "minute": 40, "kind": "goal", "player_id": "p2",
			"club_id": "ENG-MCI1", "detail": "B. Winger"},
	])
	LeagueSave.close()
	var reopened := LeagueSave.open(save.slug)
	assert_not_null(reopened, "the save did not reopen")
	var rows := LeagueRecord.new(reopened).report.events("og-fx")
	assert_eq(rows.size(), 2, "the report lost rows")
	assert_eq(int(rows[0].get("own_goal", 0)), 1, "the own-goal tag did not survive the save")
	assert_eq(int(rows[1].get("own_goal", 0)), 0, "an open-play goal was saved as an own goal")


func test_table_choices_belong_to_their_own_save() -> void:
	var first := _fresh("Reading One")
	assert_true(first.put_meta("table_mode", "full"), "the save took no mode")
	assert_true(first.put_meta("table_sort", "points"), "the save took no sort")
	assert_true(first.put_meta("table_dir", "asc"), "the save took no direction")
	var second := _fresh("Reading Two")
	var view := LeagueTableView.new()
	view.attach(LeagueSave.open(first.slug))
	assert_eq(view.mode, "full", "the first save lost its reading")
	assert_eq(view.order.key, "points", "the first save lost its sort")
	assert_eq(view.order.dir, 1, "the first save lost its direction")
	view.attach(LeagueSave.open(second.slug))
	assert_eq(view.mode, "", "a fresh save borrowed another save's reading")
	assert_eq(view.order.key, "", "a fresh save borrowed another save's sort")
	assert_eq(view.order.dir, -1, "a fresh save borrowed another save's direction")

func test_slugs_are_readable_and_files_stay_in_the_folder() -> void:
	assert_eq(LeagueSaveCatalog.slugify(""), "", "an empty name should fold to nothing")
	assert_eq(LeagueSaveCatalog.unique_slug("!!!"), "league", "an empty name has no fallback slug")
	assert_eq(LeagueSaveCatalog.slugify("  My  Save!! "), "my-save", "punctuation was not folded")
	assert_eq(LeagueSaveCatalog.slugify("2026/27"), "2026-27", "digits and slashes were mishandled")
	var notes := LeagueSave.dir.path_join("notes.txt")
	var out := FileAccess.open(notes, FileAccess.WRITE)
	out.store_string("not a save")
	out.close()
	for entry in LeagueSaveCatalog.list():
		assert_ne(str(entry["slug"]), "notes", "a stray file was listed as a save")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(notes))
	assert_false(LeagueSaveCatalog.remove("no-such-save"), "removing a missing save reported success")

func test_bound_meta_and_doors_read_the_save_only() -> void:
	var save := _fresh("Bound Doors")
	assert_not_null(save, "the bound save was not created: %s" % LeagueSave.last_error)
	save.set_date("2026-08-15")
	PLDatabase.execute(
		"INSERT OR IGNORE INTO league_table (club_id, competition_id, season_index) "
		+ "SELECT id, competition_id, 0 FROM club WHERE competition_id = 'PL';")
	PLRepository.shared().invalidate()
	var repo := PLRepository.shared()
	var meta := repo.meta()
	for key in ["season_label", "current_date", "season_index", "name", "seed", "created_at"]:
		assert_true(meta.has(key), "the bound meta door lost %s" % key)
	for key in ["snapshot_date", "source", "ratings_source"]:
		assert_false(meta.has(key), "the bound meta door exposed %s" % key)
	assert_eq(repo.table("PL").size(), 20, "the bound table door lost the live league")
	assert_eq(repo.table("LL"), [], "the bound table door fell back to table_row")
	assert_eq(repo.leaders(6, "goals", "LL"), [],
		"the bound leaders door fell back to season_stat")
	assert_eq(repo.fixtures("", 8, "LL"), [], "the bound fixtures door fell back to fixture")
	assert_eq(repo.upcoming("", 6, "LL"), [], "the bound upcoming door fell back to fixture")
	var ll_club := str(repo.club_ids("LL")[0])
	assert_true((repo.club(ll_club)["table"] as Dictionary).is_empty(),
		"the bound club door fell back to table_row")
	var bulk := repo.clubs_by_ids([ll_club])
	assert_true(((bulk[ll_club] as Dictionary)["table"] as Dictionary).is_empty(),
		"the bound bulk club door fell back to table_row")
	assert_true(PositionRace.series(ll_club).is_empty(),
		"the bound position race fell back to fixture")


func test_simulated_valuation_form_moves_only_after_sim_appearances() -> void:
	var save := _fresh("Valuation Doors")
	assert_not_null(save, "the valuation save was not created: %s" % LeagueSave.last_error)
	var repo := PLRepository.shared()
	var club_id := "ENG-MUN1"
	var player_id := str(repo.squad(club_id)[0]["id"])
	var before_player := repo.player(player_id)
	assert_true((before_player["season"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world season line")
	assert_true((before_player["career"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world career line")
	var pos := str(before_player["pos"])
	assert_eq(MarketValuation.form_mult(before_player["season"], pos), 1.0,
		"a player with no simulated appearances has a moved form multiplier")
	assert_ne(MarketValuation.form_mult({"apps": 4, "goals": 8, "assists": 4}, pos), 1.0,
		"the form multiplier ignored the apps key")
	var contract := {"end_date": "2027-06-30"}
	var day := "2026-08-15"
	var worth_before := MarketValuation.value(before_player, contract, day)
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 0, 4, 8, 4, 1, 0);",
		[player_id, club_id])
	repo.invalidate()
	var after_player := repo.player(player_id)
	var line: Dictionary = after_player["season"]
	assert_eq(int(line.get("matches", -1)), 4, "the season line lost its matches")
	assert_eq(int(line.get("apps", -1)), 4, "the season line lost its apps")
	assert_eq(int(line.get("goals", -1)), 8, "the season line lost its goals")
	assert_eq(int(line.get("yellow", -1)), 1, "the season line lost its cards")
	assert_eq(str(line.get("season_label", "")), save.season_label(),
		"the season line lost its label")
	assert_eq(int((after_player["career"] as Dictionary).get("matches", -1)), 4,
		"the career line lost the live season")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) "
		+ "VALUES (0, ?, 'Archived', 'PL', ?, 2, 1, 0, 0, 0);", [player_id, club_id])
	repo.invalidate()
	var archived := repo.player(player_id)
	assert_eq(int((archived["career"] as Dictionary).get("matches", -1)), 6,
		"the career line did not add the archived season")
	assert_eq(int((archived["season"] as Dictionary).get("matches", -1)), 4,
		"the season line picked up an archived row")
	var worth_after := MarketValuation.value(archived, contract, day)
	assert_gt(worth_after, worth_before, "simulated form did not move the player's value")
	assert_ne(MarketValuation.form_mult(archived["season"], pos), 1.0,
		"simulated form left the multiplier neutral")


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func test_a_new_save_drops_the_snapshot_tables_and_metadata() -> void:
	var save := _fresh("Isolated Save")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	var state := LeagueSaveIsolation.banned_present()
	assert_eq(state["tables"], [], "a new save kept a snapshot table")
	assert_eq(state["meta"], [], "a new save kept snapshot metadata")
	for table in LeagueSaveIsolation.BANNED_TABLES:
		assert_false(PLDatabase.table_exists(table), "a new save kept %s" % table)
	for table in ["competition", "club", "competition_member", "player", "club_zone",
			"uefa_access_rank", "conmebol_club_ranking", "afc_club_order", "uefa_club_prior",
			"uefa_association_prior", "uefa_rank_prior", "promedio_prior", "league_fixture",
			"league_table", "league_player_stat", "player_season_archive", "player_history",
			"player_form"]:
		assert_true(PLDatabase.table_exists(table), "a new save lost %s" % table)
	var meta := {}
	for row in PLDatabase.rows("SELECT key FROM metadata;"):
		meta[str(row["key"])] = true
	for key in LeagueSaveIsolation.BANNED_META:
		assert_false(meta.has(key), "a new save kept metadata %s" % key)
	assert_true(meta.has("season_label"), "a new save lost its season label")
	assert_true(meta.has("db_version"), "a new save lost its seed version")
	assert_eq(int(str(save.meta.get("db_version", "0"))), LeagueSave.SCHEMA_VERSION,
		"a new save did not stamp the current schema")
	var scan := LeagueSetupConstraints.scan("save_isolation", {"save_isolation": state})
	assert_true(bool(scan.get("ok", false)), str(scan))


func test_a_schema_26_save_migrates_and_strips_the_snapshot() -> void:
	var save := _fresh("Migrate 26")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	PLDatabase.execute(
		"INSERT INTO league_table (club_id, competition_id, played) "
		+ "SELECT id, competition_id, 3 FROM club WHERE competition_id = 'PL' LIMIT 1;")
	PLDatabase.execute(
		"CREATE TABLE season_stat (player_id TEXT PRIMARY KEY, matches INTEGER);")
	PLDatabase.execute(
		"INSERT INTO season_stat (player_id, matches) SELECT id, 11 FROM player LIMIT 1;")
	PLDatabase.execute("CREATE TABLE fixture (id TEXT PRIMARY KEY);")
	PLDatabase.execute("CREATE TABLE sim_player_stat (player_id TEXT PRIMARY KEY);")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO metadata (key, value) VALUES "
		+ "('snapshot_date', '2026-12-10'), ('source', 'ESPN'), ('ratings_source', 'x');")
	save.put_meta("db_version", "26")
	var before_state := LeagueSaveIsolation.banned_present()
	assert_true((before_state["tables"] as Array).has("fixture"),
		"the probe save did not carry a banned table")
	assert_true((before_state["meta"] as Array).has("snapshot_date"),
		"the probe save did not carry banned metadata")
	var slug := save.slug
	LeagueSave.close()
	var reopened := LeagueSave.open(slug)
	assert_not_null(reopened, "a v26 save did not migrate: %s" % LeagueSave.last_error)
	assert_eq(int(str(reopened.meta.get("db_version", "0"))), LeagueSave.SCHEMA_VERSION,
		"the migration did not stamp the new schema")
	var state := LeagueSaveIsolation.banned_present()
	assert_eq(state["tables"], [], "the migration kept a snapshot table")
	assert_eq(state["meta"], [], "the migration kept snapshot metadata")
	var kept := PLDatabase.row("SELECT played FROM league_table LIMIT 1;")
	assert_eq(int(kept.get("played", -1)), 3, "the migration lost simulated rows")
	assert_true(PLDatabase.table_exists("player_season_archive"),
		"the migration lost the sim archive table")
	var free := PLDatabase.row("PRAGMA freelist_count;")
	assert_eq(int(free.get("freelist_count", -1)), 0, "the migration did not vacuum the file")


func test_a_save_older_than_26_still_refuses_to_open() -> void:
	var save := _fresh("Too Old")
	assert_not_null(save, "the save was not created: %s" % LeagueSave.last_error)
	save.put_meta("db_version", "25")
	var slug := save.slug
	LeagueSave.close()
	assert_null(LeagueSave.open(slug), "a save older than the migratable floor opened")
	assert_eq(LeagueSave.last_error, LeagueSave.NEW_SAVE_MESSAGE,
		"an old save refused without the new-save message")
