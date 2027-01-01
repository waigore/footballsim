extends SceneTree

## Headless E2E leg for the save lifecycle (#3172).
## Five phases against one throwaway scratch identity through the real main scene:
##   1. New League wizard creates Save A (PL + English cups) and advances 15+ days via Continue
##   2. Quick Save, Save As Save B, and overwrite modal cancel + confirm
##   3. Load Save B, advance and follow a club, reload Save A and prove zero leakage
##   4. Delete Save B via modal cancel + confirm, return to Main Menu, create fresh Save C
##   5. Open a v26 legacy save through Load League (migrated) and refuse a v25 save

const SCRIPT_PATH := "res://tools/e2e/save_lifecycle_e2e.gd"
const LEG := "save-lifecycle"
const SEED := 3172
const WALL_BUDGET_SEC := 900.0
const MAIN_SCENE := "res://scenes/main.tscn"
const NAME_A := "Save A"
const NAME_B := "Save B"
const NAME_C := "Save C"
const NAME_V26 := "Legacy V26"
const NAME_V25 := "Legacy V25"
const DAYS_PHASE1 := 15
const MATCHDAYS_PHASE1 := 3
const DAYS_PHASE3 := 14
const DAYS_PHASE5 := 14

var gate: E2ERuntimeGate = null
var scratch: E2EScratch = null
var main: Node = null
var league = null
var shell = null
var wiki = null
var screen = null
var started_msec := 0
var phase := "boot"
var failures: Array = []
var watch_club := ""
var snap_league := "PL"
var slug_a := ""
var slug_b := ""
var slug_c := ""
var slug_v26 := ""
var slug_v25 := ""
var save_a_md5 := ""
var save_b_md5 := ""
var snap_a := {}
var season_a = null
var season_prev = null
var conns_season := {}
var conns_screen := {}


func _initialize() -> void:
	started_msec = Time.get_ticks_msec()
	_lifecycle_run.call_deferred()


func _lifecycle_run() -> void:
	gate = E2ERuntimeGate.new()
	gate.attach(LEG)
	scratch = E2EScratch.new()
	scratch.setup(LEG)
	_build_legacy_fixtures()
	if failures.is_empty():
		await _boot()
	if failures.is_empty():
		await _phase1()
	if failures.is_empty():
		await _phase2()
	if failures.is_empty():
		await _phase3()
	if failures.is_empty():
		await _phase4()
	if failures.is_empty():
		await _phase5()
	_finish()


func _boot() -> void:
	phase = "boot"
	main = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	await _lifecycle_frames(4)
	if not _lifecycle_check(main.get("menus") != null, "main scene has no menus"):
		return
	shell = main.menus.shell
	league = main.menus.league
	wiki = main.wiki_host
	shell.prefs_path = scratch.prefs_path
	await _lifecycle_frames(2)
	_lifecycle_check(shell.screen == AppShell.SCREEN_MENU, "main menu open at boot (screen=%s)" % str(shell.screen))
	_lifecycle_check(not league.is_open(), "league layer closed at boot")
	_lifecycle_check(shell.menu.rect_for("new_league").size.x > 0.0, "new_league menu button is laid out")
	_lifecycle_check(LeagueSave.current == null, "no active save at boot")
	_lifecycle_check(gate.check(phase), "unexpected engine error during boot")


func _build_legacy_fixtures() -> void:
	phase = "fixtures"
	slug_v26 = _build_fixture(NAME_V26, 26, true)
	if slug_v26 == "":
		return
	slug_v25 = _build_fixture(NAME_V25, 25, false)
	if slug_v25 == "":
		return
	var names := _catalog_names()
	names.sort()
	_lifecycle_check(names == _sorted([NAME_V25, NAME_V26]), "legacy fixtures listed in catalog (names=%s)" % str(names))
	_lifecycle_check(LeagueSave.current == null, "fixture build released the active save")
	_lifecycle_check(gate.check(phase), "unexpected engine error while building legacy fixtures")


func _build_fixture(name: String, version: int, poison: bool) -> String:
	var job: LeagueBusyJob = LeagueSeasonBoot.begin_create(name, "generated", "", SEED,
		["PL"], true, ["England"], true, false, "europe", [], false, [], false)
	if job == null:
		_fail("legacy fixture %s could not start" % name)
		return ""
	var raw: Variant = job.run_to_end()
	var season := raw as LeagueSeason
	if season == null or job.failed:
		_fail("legacy fixture %s did not build (%s)" % [name, str(job.error)])
		return ""
	var save: LeagueSave = season.save
	var slug := str(save.slug)
	save.put_meta("name", name)
	save.put_meta("setup_done", "1")
	if poison:
		PLDatabase.execute("CREATE TABLE season_stat (player_id TEXT PRIMARY KEY, matches INTEGER);")
		PLDatabase.execute("INSERT INTO season_stat (player_id, matches) VALUES ('probe', 11);")
		PLDatabase.execute("CREATE TABLE fixture (id TEXT PRIMARY KEY);")
		PLDatabase.execute("CREATE TABLE sim_player_stat (player_id TEXT PRIMARY KEY);")
		PLDatabase.execute("INSERT OR REPLACE INTO metadata (key, value) VALUES "
			+ "('snapshot_date', '2026-12-10'), ('source', 'ESPN'), ('ratings_source', 'ratings');")
	save.put_meta("db_version", str(version))
	season.close()
	LeagueSave.close()
	return slug


func _phase1() -> void:
	_phase("phase1-create-advance")
	if not _lifecycle_check(_menu_press("new_league"), "new_league menu button did not respond"):
		return
	await _lifecycle_frames(3)
	if not _lifecycle_check(_wizard_ready(), "new league flow did not open the wizard"):
		return
	_lifecycle_check(LeagueWizardActions.competitions_of(screen).has("PL"), "wizard defaults to the Premier League")
	if not LeagueWizardActions.cups_on(screen).has("England"):
		screen.click("wcups:England")
	if bool(screen.state.wizard.get("uefa", false)):
		screen.click("wuefa")
	_lifecycle_check(bool(screen.state.wizard.get("uefa", false)) == false, "wizard UEFA toggle turned off for the lean save")
	_lifecycle_check(LeagueWizardActions.cups_on(screen).has("England"), "wizard keeps English domestic cups enabled")
	screen.click("name")
	_clear_text(screen.state.wizard, "name")
	_type_text(NAME_A)
	await _lifecycle_frames(1)
	_lifecycle_check(str(screen.state.wizard.get("name", "")) == NAME_A,
		"wizard name typed as %s (got %s)" % [NAME_A, str(screen.state.wizard.get("name", ""))])
	await _click(LeagueBusy.CREATE)
	await _lifecycle_frames(2)
	if not _lifecycle_check(screen.season != null, "wizard create produced no season (error=%s)" % str(screen.state.wizard.get("error", ""))):
		return
	if str(screen.mode) == "setup":
		await _click("setup:skip")
		await _lifecycle_frames(1)
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "league hub active after setup skip (mode=%s)" % str(screen.mode)):
		return
	var save: LeagueSave = screen.season.save
	slug_a = str(save.slug)
	season_a = screen.season
	conns_season = _conn_count(screen.season)
	conns_screen = _screen_conn_count()
	_lifecycle_check(save.name() == NAME_A, "save named %s (got %s)" % [NAME_A, save.name()])
	_lifecycle_check(FileAccess.file_exists(save.path), "save file exists on disk")
	_lifecycle_check(save.path.begins_with(LeagueSave.dir), "save lives in the throwaway save directory")
	var listed: Array = LeagueSaveCatalog.find_by_name(NAME_A)
	_lifecycle_check(listed.size() == 1 and str(listed[0]) == slug_a, "catalog lists Save A exactly once")
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_a, "Save A is the active save")
	_lifecycle_check(PLDatabase.current_path() == save.path, "SQLite is bound to Save A")
	_lifecycle_check(save.is_world(), "wizard save boots as a world save")
	_lifecycle_check(save.detail_of("PL") == CompetitionDetail.DETAIL_FULL, "Premier League stored in Full detail")
	var fast_count := 0
	for raw in save.competition_ids():
		if save.detail_of(str(raw)) == CompetitionDetail.DETAIL_FAST:
			fast_count += 1
	_lifecycle_check(fast_count > 0, "Save A carries Fast-detail leagues (%d)" % fast_count)
	_lifecycle_check(LeagueCup.cups_enabled(save), "domestic cups enabled on Save A")
	_lifecycle_check(LeagueCup.country_cups_enabled(save, "England"), "English domestic cups enabled on Save A")
	_lifecycle_check(not LeagueSaveMeta.uefa_on(save), "UEFA disabled on the lean Save A")
	var start_date := str(save.current_date())
	var start_matchday := int(save.matchday())
	var roundup_seen := false
	var guard := 0
	while guard < 90 and (_days_between(start_date, str(save.current_date())) < DAYS_PHASE1 \
			or int(save.matchday()) < start_matchday + MATCHDAYS_PHASE1):
		guard += 1
		await _press_continue()
		if str(screen.mode) == LeagueScreen.MODE_REPORT:
			roundup_seen = true
			_lifecycle_check(not (screen.state.roundup as Array).is_empty(), "matchday roundup carries played reports")
			await _press_continue()
			if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "roundup dismisses to hub (mode=%s)" % str(screen.mode)):
				return
	var days := _days_between(start_date, str(save.current_date()))
	_lifecycle_check(days >= DAYS_PHASE1, "Continue advanced %d calendar days (need %d)" % [days, DAYS_PHASE1])
	_lifecycle_check(int(save.matchday()) >= start_matchday + MATCHDAYS_PHASE1,
		"Continue advanced matchday to %d (need %d)" % [int(save.matchday()), start_matchday + MATCHDAYS_PHASE1])
	_lifecycle_check(roundup_seen, "Continue opened at least one matchday roundup")
	_lifecycle_check(gate.check(phase), "unexpected engine error during phase 1")


func _phase2() -> void:
	_phase("phase2-save-as-overwrite")
	var save: LeagueSave = screen.season.save
	if not _lifecycle_check(save != null and str(save.slug) == slug_a, "Save A still open before System"):
		return
	await _click("nav:system")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_SYSTEM, "system screen open (mode=%s)" % str(screen.mode)):
		return
	await create_timer(1.05).timeout
	var saved_before := str(save.meta.get("saved_at", ""))
	await _click("sys:quick")
	_lifecycle_check(str(screen.state.sys.get("error", "")) == "", "quick save reported no error")
	_lifecycle_check(str(screen.state.sys.get("status", "")).begins_with("SAVED "),
		"quick save confirmation shown (status=%s)" % str(screen.state.sys.get("status", "")))
	var saved_after := str(save.meta.get("saved_at", ""))
	_lifecycle_check(saved_after != saved_before and saved_after > saved_before,
		"quick save updated saved_at (%s -> %s)" % [saved_before, saved_after])
	var persisted := str(PLDatabase.row("SELECT value FROM save_meta WHERE key = 'saved_at';").get("value", ""))
	_lifecycle_check(persisted == saved_after, "quick save timestamp persisted in Save A")
	_lifecycle_check(gate.check(phase + ":quick"), "unexpected engine error on quick save")
	save_a_md5 = _md5(save.path)
	snap_league = _active_league()
	watch_club = _pick_club(snap_league)
	if watch_club == "":
		return
	await _click("sys:save")
	if not _lifecycle_check(bool(screen.state.sys.get("naming", false)), "Save As naming field opened"):
		return
	await _name_and_commit(NAME_B)
	_lifecycle_check(str(screen.state.sys.get("error", "")) == "", "Save As reported no error")
	_lifecycle_check(str(screen.state.sys.get("status", "")) == "SAVED AS %s" % NAME_B.to_upper(),
		"Save As confirmation shown (status=%s)" % str(screen.state.sys.get("status", "")))
	_lifecycle_check(not bool(screen.state.sys.get("naming", false)), "naming door closed after Save As")
	slug_b = _slug_of(NAME_B)
	if not _lifecycle_check(slug_b != "" and slug_b != slug_a, "Save B slug created"):
		return
	_lifecycle_check(FileAccess.file_exists(_save_path(slug_b)), "Save B file exists on disk")
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_a, "Save A remains active after Save As")
	_lifecycle_check(LeagueSaveCatalog.find_by_name(NAME_B).size() == 1, "Save B listed exactly once")
	_lifecycle_check(_sorted(_catalog_names()) == _sorted([NAME_A, NAME_V25, NAME_V26, NAME_B]),
		"catalog has one entry per save after Save As (names=%s)" % str(_catalog_names()))
	save_b_md5 = _md5(_save_path(slug_b))
	await _click("sys:save")
	await _name_and_commit(NAME_B)
	if not _lifecycle_check(screen.overwrite.is_open(), "overwrite modal opened for duplicate Save B"):
		return
	_lifecycle_check(str(screen.overwrite.mode) == LeagueOverwrite.COPY and str(screen.overwrite.name) == NAME_B,
		"overwrite modal targets Save B copy")
	_lifecycle_check((screen.overwrite.slugs as Array) == [slug_b], "overwrite modal lists only Save B")
	await _click("overwrite_no")
	_lifecycle_check(not screen.overwrite.is_open(), "overwrite modal closed on cancel")
	_lifecycle_check(_md5(_save_path(slug_b)) == save_b_md5, "Save B untouched after overwrite cancel")
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_a, "Save A still active after overwrite cancel")
	await create_timer(1.05).timeout
	await _click("sys:commit")
	if not _lifecycle_check(screen.overwrite.is_open(), "overwrite modal re-opened on confirm"):
		return
	await _click("overwrite_yes")
	_lifecycle_check(not screen.overwrite.is_open(), "overwrite modal closed on confirm")
	_lifecycle_check(str(screen.state.sys.get("error", "")) == "", "overwrite save reported no error")
	_lifecycle_check(str(screen.state.sys.get("status", "")) == "SAVED AS %s" % NAME_B.to_upper(),
		"overwrite confirmation shown (status=%s)" % str(screen.state.sys.get("status", "")))
	_lifecycle_check(LeagueSaveCatalog.find_by_name(NAME_B).size() == 1, "Save B replaced without duplicate catalog entries")
	_lifecycle_check(_sorted(_catalog_names()) == _sorted([NAME_A, NAME_V25, NAME_V26, NAME_B]),
		"catalog has no extra entries after overwrite (names=%s)" % str(_catalog_names()))
	_lifecycle_check(FileAccess.file_exists(_save_path(slug_b)), "Save B file exists after overwrite")
	_lifecycle_check(_md5(_save_path(slug_b)) != save_b_md5, "Save B file rewritten by overwrite")
	_lifecycle_check(_md5(_save_path(slug_a)) == save_a_md5, "Save A file untouched by Save As and overwrite")
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_a, "Save A still active after overwrite confirm")
	snap_a = _lifecycle_snapshot(save)
	_lifecycle_check(int(snap_a["played"]) > 0, "Save A has played league fixtures before mutation")
	_lifecycle_check((snap_a["table"] as Array).size() > 0, "Save A has a populated standings snapshot for %s" % snap_league)
	_lifecycle_check(gate.check(phase), "unexpected engine error during phase 2")


func _phase3() -> void:
	_phase("phase3-switch-isolation")
	await _click("sys:load")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_LOAD, "load screen open (mode=%s)" % str(screen.mode)):
		return
	_lifecycle_check(_load_slugs().has(slug_b), "Save B listed on load screen")
	await _click("open:" + slug_b)
	await _lifecycle_frames(2)
	if not _lifecycle_check(screen.season != null and str(screen.season.save.slug) == slug_b, "Save B opened from the load screen"):
		return
	if str(screen.mode) == "setup":
		await _click("setup:skip")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "Save B opens to hub (mode=%s)" % str(screen.mode)):
		return
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_b, "Save B became the active save")
	_lifecycle_check(PLDatabase.current_path() == _save_path(slug_b), "SQLite bound to Save B file")
	var start_date := str(screen.season.save.current_date())
	var guard := 0
	while guard < 90 and _days_between(start_date, str(screen.season.save.current_date())) < DAYS_PHASE3:
		guard += 1
		await _press_continue()
		if str(screen.mode) == LeagueScreen.MODE_REPORT:
			await _press_continue()
			if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "Save B roundup dismisses to hub"):
				return
	_lifecycle_check(_days_between(start_date, str(screen.season.save.current_date())) >= DAYS_PHASE3,
		"Save B advanced %d days (need %d)" % [_days_between(start_date, str(screen.season.save.current_date())), DAYS_PHASE3])
	await _follow_club(watch_club)
	_lifecycle_check(LeagueInterest.ids(screen.season.save).has(watch_club), "Save B follows %s" % watch_club)
	var snap_b := _lifecycle_snapshot(screen.season.save)
	_lifecycle_check(str(snap_b["date"]) != str(snap_a["date"]), "Save B date diverged from Save A (%s vs %s)" % [str(snap_b["date"]), str(snap_a["date"])])
	_lifecycle_check(int(snap_b["played"]) > int(snap_a["played"]),
		"Save B played counts diverged from Save A (%d vs %d)" % [int(snap_b["played"]), int(snap_a["played"])])
	_lifecycle_check((snap_b["follows"] as Array).has(watch_club) and (snap_a["follows"] as Array).is_empty(),
		"Save B follows diverged from Save A")
	await _click("nav:system")
	_lifecycle_check(str(screen.mode) == LeagueScreen.MODE_SYSTEM, "Save B system screen open")
	await _click("sys:load")
	_lifecycle_check(str(screen.mode) == LeagueScreen.MODE_LOAD, "Save B load screen open")
	await _click("open:" + slug_a)
	await _lifecycle_frames(2)
	if not _lifecycle_check(screen.season != null and str(screen.season.save.slug) == slug_a, "Save A reloaded from the load screen"):
		return
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "Save A reloads to hub (mode=%s)" % str(screen.mode)):
		return
	var save_a: LeagueSave = screen.season.save
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_a, "Save A became active again")
	_lifecycle_check(PLDatabase.current_path() == save_a.path, "SQLite rebound to Save A file")
	var snap_after := _lifecycle_snapshot(save_a)
	_lifecycle_check(JSON.stringify(snap_after) == JSON.stringify(snap_a),
		"Save A snapshot matches after reload (%s)" % _snapshot_diff(snap_a, snap_after))
	_lifecycle_check(gate.check(phase), "unexpected engine error during phase 3")


func _phase4() -> void:
	_phase("phase4-delete-fresh")
	var save_a: LeagueSave = screen.season.save
	if not _lifecycle_check(save_a != null and str(save_a.slug) == slug_a, "Save A open before delete"):
		return
	season_prev = screen.season
	await _click("nav:system")
	await _click("sys:load")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_LOAD, "load screen open for deletion"):
		return
	_lifecycle_check(_load_slugs().has(slug_b), "Save B listed for deletion")
	var before_a := _md5(_save_path(slug_a))
	var before_b := _md5(_save_path(slug_b))
	await _click("delete:" + slug_b)
	if not _lifecycle_check(screen.delete.is_open(), "delete confirmation modal opened"):
		return
	_lifecycle_check(str(screen.delete.slug) == slug_b and str(screen.delete.name) == NAME_B, "delete modal targets Save B")
	await _click("delete_no")
	_lifecycle_check(not screen.delete.is_open(), "delete modal closed on cancel")
	_lifecycle_check(FileAccess.file_exists(_save_path(slug_b)), "Save B survives delete cancel")
	_lifecycle_check(_md5(_save_path(slug_b)) == before_b, "Save B untouched by delete cancel")
	await _click("delete:" + slug_b)
	if not _lifecycle_check(screen.delete.is_open(), "delete modal re-opened"):
		return
	await _click("delete_yes")
	_lifecycle_check(not screen.delete.is_open(), "delete modal closed on confirm")
	_lifecycle_check(LeagueSaveCatalog.find_by_name(NAME_B).is_empty(), "Save B removed from catalog")
	_lifecycle_check(not _load_slugs().has(slug_b), "Save B gone from load list")
	_lifecycle_check(not FileAccess.file_exists(_save_path(slug_b)), "Save B file removed from disk")
	_lifecycle_check(FileAccess.file_exists(_save_path(slug_a)) and _md5(_save_path(slug_a)) == before_a,
		"Save A untouched by deleting Save B")
	_lifecycle_check(screen.season != null and str(screen.season.save.slug) == slug_a, "Save A remains open after deleting Save B")
	_lifecycle_check(LeagueSave.current != null and str(LeagueSave.current.slug) == slug_a, "Save A remains the active save")
	_lifecycle_check(gate.check(phase + ":delete"), "unexpected engine error while deleting Save B")
	await _click("back")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_SYSTEM, "back returns to System (mode=%s)" % str(screen.mode)):
		return
	await _click("sys:menu")
	await _lifecycle_frames(4)
	if not _lifecycle_check(shell.screen == AppShell.SCREEN_MENU, "main menu open after leaving league (screen=%s)" % str(shell.screen)):
		return
	_lifecycle_check(bool(shell.has_season), "main menu sees the waiting season")
	if not _lifecycle_check(_menu_press("new_league"), "new_league clickable from main menu"):
		return
	await _lifecycle_frames(3)
	if not _lifecycle_check(shell.screen == AppShell.SCREEN_CONFIRM, "main menu asks before starting a new league (screen=%s)" % str(shell.screen)):
		return
	await _confirm_press()
	await _lifecycle_frames(3)
	if not _lifecycle_check(_wizard_ready(), "confirming the prompt starts the wizard"):
		return
	screen.click("name")
	_clear_text(screen.state.wizard, "name")
	_type_text(NAME_C)
	await _lifecycle_frames(1)
	_lifecycle_check(str(screen.state.wizard.get("name", "")) == NAME_C, "wizard name typed as Save C")
	await _click(LeagueBusy.CREATE)
	await _lifecycle_frames(2)
	if not _lifecycle_check(screen.season != null, "Save C created (error=%s)" % str(screen.state.wizard.get("error", ""))):
		return
	if str(screen.mode) == "setup":
		await _click("setup:skip")
		await _lifecycle_frames(1)
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "Save C hub active (mode=%s)" % str(screen.mode)):
		return
	var save_c: LeagueSave = screen.season.save
	slug_c = str(save_c.slug)
	_lifecycle_check(save_c.name() == NAME_C, "Save C named Save C (got %s)" % save_c.name())
	_lifecycle_check(slug_c != slug_a and str(LeagueSave.current.slug) == slug_c, "Save C is the active save")
	_lifecycle_check(league.season == screen.season, "league host bound to Save C")
	_lifecycle_check(season_prev != null and season_prev != screen.season, "Save C replaced the previous season object")
	_lifecycle_check(season_prev.get_signal_connection_list("match_recorded").is_empty(),
		"previous season has no leftover match_recorded handlers (%d)" % season_prev.get_signal_connection_list("match_recorded").size())
	_lifecycle_check(season_prev.get_signal_connection_list("state_changed").is_empty(),
		"previous season has no leftover state_changed handlers (%d)" % season_prev.get_signal_connection_list("state_changed").size())
	_lifecycle_check(season_a.get_signal_connection_list("match_recorded").is_empty(),
		"first Save A season has no leftover match_recorded handlers (%d)" % season_a.get_signal_connection_list("match_recorded").size())
	_lifecycle_check(_conn_count(screen.season) == conns_season,
		"Save C handlers match a fresh season (%s vs %s)" % [str(_conn_count(screen.season)), str(conns_season)])
	_lifecycle_check(_screen_conn_count() == conns_screen,
		"league screen handler counts unchanged (%s vs %s)" % [str(_screen_conn_count()), str(conns_screen)])
	_lifecycle_check(LeagueInterest.ids(save_c).is_empty(), "Save C starts with no followed clubs")
	_lifecycle_check((screen.nav.entries as Array).is_empty(), "nav stack clean on Save C")
	_lifecycle_check((screen.state.roundup as Array).is_empty() and (screen.state.report as Dictionary).is_empty(),
		"no leftover roundup or report state on Save C")
	_lifecycle_check(not screen.delete.is_open() and not screen.overwrite.is_open() and not LeagueBusy.busy(screen),
		"no leftover modal or busy state on Save C")
	_lifecycle_check(_sorted(_catalog_names()) == _sorted([NAME_A, NAME_C, NAME_V25, NAME_V26]),
		"catalog after fresh season lists Save A, Save C and legacy fixtures (names=%s)" % str(_catalog_names()))
	var date0 := str(save_c.current_date())
	var guard := 0
	while guard < 8 and str(save_c.current_date()) == date0:
		guard += 1
		await _press_continue()
		if str(screen.mode) == LeagueScreen.MODE_REPORT:
			await _press_continue()
	_lifecycle_check(_days_between(date0, str(save_c.current_date())) == 1,
		"Save C advanced exactly 1 day (%s -> %s)" % [date0, str(save_c.current_date())])
	_lifecycle_check(gate.check(phase), "unexpected engine error during phase 4")


func _phase5() -> void:
	_phase("phase5-legacy")
	await _click("nav:system")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_SYSTEM, "system screen open before legacy load"):
		return
	await _click("sys:load")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_LOAD, "load screen open before legacy load"):
		return
	_lifecycle_check(_load_slugs().has(slug_v26), "v26 legacy save listed")
	_lifecycle_check(_load_slugs().has(slug_v25), "v25 legacy save listed")
	await _click("open:" + slug_v26)
	await _lifecycle_frames(2)
	if not _lifecycle_check(screen.season != null and str(screen.season.save.slug) == slug_v26, "v26 legacy save opened from load screen"):
		return
	if str(screen.mode) == "setup":
		await _click("setup:skip")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "migrated v26 save opens to hub (mode=%s)" % str(screen.mode)):
		return
	var migrated: LeagueSave = screen.season.save
	_lifecycle_check(str(migrated.meta.get("db_version", "")) == str(LeagueSave.SCHEMA_VERSION),
		"v26 save migrated to schema %d (got %s)" % [LeagueSave.SCHEMA_VERSION, str(migrated.meta.get("db_version", ""))])
	var banned := LeagueSaveIsolation.banned_present()
	_lifecycle_check((banned["tables"] as Array).is_empty() and (banned["meta"] as Array).is_empty(),
		"migration stripped banned snapshot tables and meta (%s)" % str(banned))
	var freelist := int(PLDatabase.row("PRAGMA freelist_count;").get("freelist_count", -1))
	_lifecycle_check(freelist == 0, "vacuum left no free pages (freelist_count=%d)" % freelist)
	_lifecycle_check(PLDatabase.current_path() == _save_path(slug_v26), "SQLite bound to migrated v26 file")
	_lifecycle_check(gate.check(phase + ":migrate"), "unexpected engine error migrating the v26 save")
	var start_date := str(migrated.current_date())
	var guard := 0
	while guard < 60 and _days_between(start_date, str(migrated.current_date())) < DAYS_PHASE5:
		guard += 1
		await _press_continue()
		if str(screen.mode) == LeagueScreen.MODE_REPORT:
			await _press_continue()
			if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "migrated save roundup dismisses to hub"):
				return
	_lifecycle_check(_days_between(start_date, str(migrated.current_date())) >= DAYS_PHASE5,
		"migrated v26 save advanced %d days" % _days_between(start_date, str(migrated.current_date())))
	_lifecycle_check(gate.check(phase + ":advance"), "unexpected engine error advancing the migrated save")
	await _surface("hub", [], LeagueScreen.MODE_HUB)
	await _surface("table", ["nav:table"], LeagueScreen.MODE_TABLE)
	await _surface("transfers", ["nav:transfers"], LeagueScreen.MODE_TRANSFERS)
	await _surface("jobs", ["nav:jobs"], LeagueScreen.MODE_JOBS)
	await _surface("cups", ["nav:cups"], LeagueScreen.MODE_CUPS)
	await _surface("europe", ["nav:europe"], LeagueScreen.MODE_EUROPE)
	await _surface("detail", ["nav:system", "sys:detail"], LeagueScreen.MODE_DETAIL)
	if failures.is_empty():
		var club_id := _pick_club("PL")
		if _lifecycle_check(club_id != "", "migrated save has a club for the encyclopedia"):
			screen.click("club:" + club_id)
			await _lifecycle_frames(2)
			_lifecycle_check(wiki != null and wiki.is_showing(), "encyclopedia opened over the league")
			_lifecycle_check(gate.check(phase + ":encyclopedia"), "unexpected engine error opening the encyclopedia")
			wiki.screen.back()
			await _lifecycle_frames(2)
			_lifecycle_check(wiki == null or not wiki.is_showing(), "encyclopedia closed back to the league")
			_lifecycle_check(league.is_open() and str(screen.mode) == LeagueScreen.MODE_HUB, "league hub restored after encyclopedia")
	if not failures.is_empty():
		return
	_lifecycle_check(gate.check(phase + ":surfaces"), "unexpected engine error across migrated surfaces")
	await _click("nav:system")
	await _click("sys:load")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_LOAD, "load screen open before v25 attempt"):
		return
	await _click("open:" + slug_v25)
	await _lifecycle_frames(2)
	_lifecycle_check(str(screen.mode) == LeagueScreen.MODE_LOAD, "v25 refusal stays on load screen (mode=%s)" % str(screen.mode))
	_lifecycle_check(str(screen.state.load_error) == LeagueSave.NEW_SAVE_MESSAGE,
		"v25 refusal shows the legacy-curtain message (got %s)" % str(screen.state.load_error))
	_lifecycle_check(screen.season == null, "v25 refusal leaves no season open")
	_lifecycle_check(FileAccess.file_exists(_save_path(slug_v25)), "v25 save file left untouched")
	_lifecycle_check(FileAccess.file_exists(_save_path(slug_v26)), "v26 save file intact after v25 refusal")
	_lifecycle_check(gate.check(phase), "unexpected engine error during v25 refusal")


func _surface(label: String, steps: Array, expected_mode: String) -> void:
	for raw in steps:
		await _click(str(raw))
	_lifecycle_check(str(screen.mode) == expected_mode, "%s surface active (mode=%s)" % [label, str(screen.mode)])
	_lifecycle_check(gate.check(phase + ":surface:" + label), "unexpected engine error on %s surface" % label)
	if expected_mode != LeagueScreen.MODE_HUB:
		await _click("nav:fixtures")
		_lifecycle_check(str(screen.mode) == LeagueScreen.MODE_HUB, "hub restored after %s surface (mode=%s)" % [label, str(screen.mode)])


func _follow_club(club_id: String) -> void:
	await _click("nav:interest")
	if not _lifecycle_check(str(screen.mode) == LeagueScreen.MODE_INTEREST, "interest screen open (mode=%s)" % str(screen.mode)):
		return
	var query := str(club_id).to_lower()
	var rows: Array = PLDatabase.rows("SELECT name FROM club WHERE id = ?;", [club_id])
	if not rows.is_empty():
		var name := str(rows[0].get("name", ""))
		if name.length() >= 3:
			query = name.substr(0, 3).to_lower()
	_clear_text(screen.state, "interest_query")
	_type_text(query)
	await _lifecycle_frames(1)
	_lifecycle_check(str(screen.state.interest_query) == query, "interest query typed as %s (got %s)" % [query, str(screen.state.interest_query)])
	await _click("interest:add:" + club_id)
	await _lifecycle_frames(1)


func _active_league() -> String:
	var rows: Array = PLDatabase.rows(
		"SELECT competition_id, SUM(played) AS n FROM league_table GROUP BY competition_id ORDER BY n DESC, competition_id LIMIT 1;")
	if rows.is_empty():
		return "PL"
	return str(rows[0].get("competition_id", "PL"))


func _lifecycle_snapshot(save: LeagueSave) -> Dictionary:
	save.ensure_open()
	var table: Array = []
	for raw in PLRepositorySeason.shared().table(snap_league):
		var row: Dictionary = raw
		table.append("%s:%d:%d:%d:%d:%d" % [str(row.get("club_id", "")),
			int(row.get("played", 0)), int(row.get("won", 0)), int(row.get("drawn", 0)),
			int(row.get("lost", 0)), int(row.get("points", 0))])
	var club: Dictionary = PLRepository.shared().club(watch_club)
	var club_table: Dictionary = {}
	if club.get("table") is Dictionary:
		club_table = club.get("table", {})
	var hits: Array = []
	for raw in EntitySearch.run("PL", EntitySearch.ALL, 8):
		var row: Dictionary = raw
		hits.append("%s|%s|%s" % [str(row.get("type", "")), str(row.get("id", "")), str(row.get("name", ""))])
	var follows := LeagueInterest.ids(save)
	follows.sort()
	return {
		"db_path": PLDatabase.current_path(),
		"slug": str(save.slug),
		"path": str(save.path),
		"date": str(save.current_date()),
		"matchday": int(save.matchday()),
		"follows": follows,
		"played": _table_played(table),
		"league": snap_league,
		"table": table,
		"repo_club": "%s:%s:%d:%d:%d:%d" % [str(club.get("id", "")), str(club.get("name", "")),
			int(club_table.get("played", 0)), int(club_table.get("points", 0)),
			int(club_table.get("position", 0)), int(club_table.get("rank", 0))],
		"repo_size": PLRepositorySeason.shared().table(snap_league).size(),
		"search": hits,
		"search_count": EntitySearch.count(),
	}


func _snapshot_diff(before: Dictionary, after: Dictionary) -> String:
	var diffs: Array = []
	for key in before.keys():
		if JSON.stringify(before[key]) != JSON.stringify(after.get(key)):
			diffs.append("%s: %s != %s" % [str(key), JSON.stringify(before[key]), JSON.stringify(after.get(key))])
	return ", ".join(PackedStringArray(diffs))


func _table_played(table: Array) -> int:
	var total := 0
	for raw in table:
		var parts := str(raw).split(":")
		if parts.size() >= 2:
			total += int(parts[1])
	return total


func _pick_club(competition_id: String) -> String:
	var rows: Array = PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT 1;", [competition_id])
	if rows.is_empty():
		_fail("no %s clubs in the open save" % competition_id)
		return ""
	return str(rows[0].get("id", ""))


func _wizard_ready() -> bool:
	if league == null or not league.is_open():
		return false
	screen = league.screen
	return screen != null and str(screen.mode) == LeagueScreen.MODE_WIZARD


func _menu_press(id: String) -> bool:
	if shell == null or shell.menu == null:
		return false
	var rect: Rect2 = shell.menu.rect_for(id)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	return bool(shell.input.click(rect.get_center()))


func _confirm_press() -> bool:
	if shell == null or shell.confirm == null:
		return false
	var rect: Rect2 = shell.confirm.rect_for("confirm")
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	shell.input.confirm_click(rect.get_center())
	return true


func _name_and_commit(text: String) -> void:
	_clear_text(screen.state.sys, "name")
	_type_text(text)
	await _lifecycle_frames(1)
	_lifecycle_check(str(screen.state.sys.get("name", "")) == text,
		"save-as field typed as %s (got %s)" % [text, str(screen.state.sys.get("name", ""))])
	await _click("sys:commit")


func _clear_text(state, key: String) -> void:
	var guard := 0
	while guard < 48:
		guard += 1
		var value = state.get(key)
		if value == null or str(value) == "":
			break
		screen.key(KEY_BACKSPACE)


func _type_text(text: String) -> void:
	for i in range(text.length()):
		screen.text_key(0, text.unicode_at(i))


func _click(id: String) -> void:
	if screen == null:
		_fail("screen missing for click %s" % id)
		return
	if LeagueBusy.busy(screen):
		LeagueBusy.run_to_end(screen)
		await process_frame
	screen.click(id)
	await process_frame
	if LeagueBusy.busy(screen):
		LeagueBusy.run_to_end(screen)
		await process_frame


func _press_continue() -> void:
	if screen == null:
		return
	if LeagueBusy.busy(screen):
		LeagueBusy.run_to_end(screen)
		await process_frame
	screen.click(LeagueBusy.CONTINUE)
	await process_frame
	if LeagueBusy.busy(screen):
		LeagueBusy.run_to_end(screen)
		await process_frame


func _conn_count(season) -> Dictionary:
	return {
		"match_recorded": season.get_signal_connection_list("match_recorded").size(),
		"state_changed": season.get_signal_connection_list("state_changed").size(),
	}


func _screen_conn_count() -> Dictionary:
	var out := {}
	for name in ["closed", "season_opened", "match_requested", "club_requested",
			"manager_requested", "entity_requested", "quit_requested"]:
		out[str(name)] = screen.get_signal_connection_list(str(name)).size()
	return out


func _days_between(from_date: String, to_date: String) -> int:
	var a := Time.get_unix_time_from_datetime_string(from_date)
	var b := Time.get_unix_time_from_datetime_string(to_date)
	return int(round((b - a) / 86400.0))


func _save_path(slug: String) -> String:
	return LeagueSave.dir.path_join(slug + LeagueSave.EXT)


func _md5(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_md5(path)


func _slug_of(name: String) -> String:
	var rows: Array = LeagueSaveCatalog.find_by_name(name)
	if rows.is_empty():
		return ""
	return str(rows[0])


func _catalog_names() -> Array:
	var out: Array = []
	for row in LeagueSaveCatalog.list():
		out.append(str(row.get("name", "")))
	return out


func _load_slugs() -> Array:
	var out: Array = []
	for row in screen.state.saves:
		out.append(str(row.get("slug", "")))
	return out


func _sorted(values: Array) -> Array:
	var copy := values.duplicate()
	copy.sort()
	return copy


func _lifecycle_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _phase(name: String) -> void:
	var clean := gate.check(phase)
	if not clean and failures.is_empty():
		_fail("unexpected engine error during %s" % phase)
	if _over_budget() and failures.is_empty():
		_fail("wall budget exceeded (%.1fs > %.0fs)" % [_elapsed_sec(), WALL_BUDGET_SEC])
	phase = name
	print("SAVE_LIFECYCLE phase=%s" % name)


func _finish() -> void:
	var clean := gate.check(phase)
	if not clean and failures.is_empty():
		failures.append("unexpected engine error during %s" % phase)
	var code := 0
	var elapsed := _elapsed_sec()
	if failures.is_empty() and _over_budget():
		_fail("wall budget exceeded (%.1fs > %.0fs)" % [elapsed, WALL_BUDGET_SEC])
	if failures.is_empty():
		print("SAVE_LIFECYCLE OK phases=5 elapsed=%.1fs budget=%.0fs" % [elapsed, WALL_BUDGET_SEC])
	else:
		code = 1
		printerr("SAVE_LIFECYCLE FAIL count=%d first=%s" % [failures.size(), str(failures[0])])
		_write_fail_file()
	LeagueSave.close()
	if main != null:
		main.free()
		main = null
	scratch.cleanup()
	gate.detach()
	quit(code)


func _elapsed_sec() -> float:
	return float(Time.get_ticks_msec() - started_msec) / 1000.0


func _over_budget() -> bool:
	return WALL_BUDGET_SEC > 0.0 and _elapsed_sec() > WALL_BUDGET_SEC


func _write_fail_file() -> void:
	if gate == null or gate.fail_file.is_empty():
		return
	var rows: Array = []
	for msg in failures:
		rows.append({"file": SCRIPT_PATH, "line": 0, "message": str(msg), "frame": ""})
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": LEG,
		"script": SCRIPT_PATH,
		"phase": phase,
		"summary": str(failures[0]) if not failures.is_empty() else "",
		"replay": "godot --headless --path . --script %s" % SCRIPT_PATH,
		"error_count": rows.size(),
		"errors": rows,
		"missing_expected": [],
	}
	var dir := gate.fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var fh := FileAccess.open(gate.fail_file, FileAccess.WRITE)
	if fh == null:
		return
	fh.store_string(JSON.stringify(payload, "  "))
	fh.close()


func _fail(msg: String) -> void:
	failures.append("[%s] %s" % [phase, msg])
	printerr("SAVE_LIFECYCLE FAIL [%s] %s" % [phase, msg])


func _lifecycle_check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
	return cond
