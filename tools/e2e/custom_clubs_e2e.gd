extends SceneTree

## Headless tier-2 e2e for custom clubs (#2271):
##   godot --headless --path . --script res://tools/e2e/custom_clubs_e2e.gd
##
## Drives the real LeagueScreen door path: writes the shipped example club to a
## scratch store, opens New League with PL (+ English cups), places the club over
## ENG-ARS1 on the placement step, creates the season, then
##   * checks the club row, squad, table, fixtures and search all read the custom
##     club (and no longer read Arsenal),
##   * simulates until the slot has played league and cup fixtures,
##   * reloads cleanly from Load League with no banner and no drift notice,
##   * edits the JSON: the save still opens, the Hub shows the drift notice and
##     the save's club / squad data are byte-for-byte unchanged,
##   * deletes the JSON: Load League refuses the save with a named error.
## Prints CUSTOM_CLUBS_E2E OK / FAIL and exits non-zero on any failure.

const SEED := 2271
const SLOT := "ENG-ARS1"
const REPLACED := "Arsenal"
const EXAMPLE := "res://data/custom_club_example.json"
const CUP_IDS := ["FAC", "EFLC"]
const MIN_LEAGUE_PLAYED := 3
const MAX_ADVANCES := 200
const WALL_BUDGET_SEC := 900.0

var started := 0
var failed := false
var folders: Array = []
var screen: Control = null


func _initialize() -> void:
	started = Time.get_ticks_msec()
	_run.call_deferred()


func _run() -> void:
	_scratch()
	var club := _write_club()
	if club.is_empty():
		_finish()
		return
	if not await _create_placed(club):
		_finish()
		return
	_check_rewrite(club)
	if not failed:
		_simulate(club)
	if not failed:
		_reload_clean(club)
	if not failed:
		_edited_json_drifts(club)
	if not failed:
		_deleted_json_blocks(club)
	_finish()


func _scratch() -> void:
	var pid := OS.get_process_id()
	var save_dir := "user://custom_clubs_e2e_saves_%d" % pid
	var cache_dir := "user://custom_clubs_e2e_cache_%d" % pid
	var club_dir := "user://custom_clubs_e2e_clubs_%d" % pid
	for folder in [save_dir, cache_dir, club_dir]:
		DirAccess.make_dir_recursive_absolute(folder)
		folders.append(folder)
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	CustomClubStore.dir = club_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _write_club() -> Dictionary:
	var example: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	if not example is Dictionary:
		_fail("the shipped example club did not parse")
		return {}
	var wrote: Dictionary = CustomClubStore.write(example)
	var club: Dictionary = wrote.get("club", {})
	if club.is_empty():
		_fail("the example club did not save: %s" % str(wrote))
	return club


func _create_placed(club: Dictionary) -> bool:
	screen = LeagueScreen.new()
	root.add_child(screen)
	await process_frame
	screen.pages.open_wizard()
	screen.state.wizard["floors"] = LeagueFloors.floors_from(["PL"])
	screen.state.wizard["competitions"] = ["PL"]
	screen.state.wizard["uefa"] = false
	screen.state.wizard["conmebol"] = false
	screen.state.wizard["name"] = "Custom Clubs E2E"
	screen.click(LeagueBusy.CREATE)
	if str(screen.mode) != LeagueModes.MODE_PLACE:
		_fail("CREATE SEASON skipped the placement step (mode %s)" % str(screen.mode))
		return false
	screen.click("place:pick:" + str(club["id"]))
	screen.click("place:swap:" + SLOT)
	var placed: Array = LeaguePlaceDoors.placements_of(screen)
	if placed.size() != 1 or str((placed[0] as Dictionary).get("slot_id", "")) != SLOT:
		_fail("the swap did not register: %s" % str(placed))
		return false
	screen.click(LeagueBusy.CREATE)
	LeagueBusy.run_to_end(screen)
	if screen.season == null:
		_fail("the placed season was not created: %s" % str(screen.state.wizard.get("error", "")))
		return false
	_log("created %s" % str(screen.season.save.slug))
	return true


func _check_rewrite(club: Dictionary) -> void:
	var name := _club_name(club)
	var row := PLDatabase.row("SELECT name, formation_source FROM club WHERE id = ?;", [SLOT])
	_expect(str(row.get("name", "")) == name, "the slot reads %s, not %s" % [str(row.get("name", "")), name])
	_expect(str(row.get("formation_source", "")) == ManagerData.CUSTOM_SOURCE,
		"the slot kept a seeded formation source")
	_expect(int(PLDatabase.row("SELECT COUNT(*) AS n FROM club WHERE name = ?;",
		[REPLACED]).get("n", 0)) == 0, "%s still exists beside its replacement" % REPLACED)
	var squad: Array = club.get("players", [])
	var players := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'senior';",
		[SLOT]).get("n", 0))
	_expect(players == squad.size(), "the slot carries %d senior players, not the %d-man custom squad" % [
		players, squad.size()])
	var first := str((squad[0] as Dictionary).get("name", "")) if not squad.is_empty() else ""
	_expect(int(PLDatabase.row("SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND name = ?;",
		[SLOT, first]).get("n", 0)) == 1, "the custom squad's %s is missing" % first)
	_expect(_table_name(SLOT) == name, "the PL table does not name %s" % name)
	_expect(not screen.season.record.fixtures.all(-1, "PL").filter(
		Callable(self, "_involves")).is_empty(), "no PL fixture involves the slot")
	_expect(_search_has(name, SLOT), "search for %s misses the slot" % name)
	_expect(not _search_has(REPLACED, SLOT), "search for %s still finds the slot" % REPLACED)
	var meta: Array = CustomClubLoadCheck.entries(screen.season.save)
	_expect(meta.size() == 1 and str((meta[0] as Dictionary).get("slot_id", "")) == SLOT,
		"save_meta does not record the placement: %s" % str(meta))


func _simulate(club: Dictionary) -> void:
	var season = screen.season
	var steps := 0
	while steps < MAX_ADVANCES:
		if _wall_exceeded():
			return
		if _played("PL") >= MIN_LEAGUE_PLAYED and _played_cups() >= 1:
			break
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s" % season.save.current_date())
			return
		if bool(step.get("complete", false)):
			break
		steps += 1
	_log("simulated %d steps to %s: league=%d cups=%d" % [
		steps, season.save.current_date(), _played("PL"), _played_cups()])
	_expect(_played("PL") >= MIN_LEAGUE_PLAYED, "the slot played only %d PL fixtures" % _played("PL"))
	_expect(_played_cups() >= 1, "the slot never played a domestic cup tie")
	var table: Array = season.record.standings.table("PL")
	var seen := false
	for raw in table:
		var row: Dictionary = raw
		if str(row.get("club_id", "")) != SLOT:
			continue
		seen = true
		_expect(str(row.get("club_name", "")) == _club_name(club), "the table renamed the slot")
		_expect(int(row.get("played", 0)) == _played("PL"),
			"the table counts %d games, fixtures %d" % [int(row.get("played", 0)), _played("PL")])
	_expect(seen, "the slot is missing from the PL table")
	_expect(not season.record.fixtures.recent(SLOT).is_empty(), "the slot has no recent results")


func _reload_clean(club: Dictionary) -> void:
	var slug := str(screen.season.save.slug)
	_open_from_load(slug)
	_expect(screen.season != null, "a clean save did not reopen: %s" % str(screen.state.load_error))
	if screen.season == null:
		return
	_expect(str(screen.state.load_error) == "", "a clean load raised a banner")
	_expect(_club_name(club) == str(PLDatabase.row(
		"SELECT name FROM club WHERE id = ?;", [SLOT]).get("name", "")), "the reload lost the club")
	_expect(_drift_notice() == "", "a clean load showed a drift notice")


func _edited_json_drifts(club: Dictionary) -> void:
	var slug := str(screen.season.save.slug)
	var before := _snapshot()
	var edited := club.duplicate(true)
	(edited["identity"] as Dictionary)["nickname"] = "The Firs"
	CustomClubStore.write(edited)
	_open_from_load(slug)
	_expect(screen.season != null, "an edited club blocked the load: %s" % str(screen.state.load_error))
	if screen.season == null:
		return
	var notice := _drift_notice()
	_expect(notice.contains("\"%s\" was edited" % _club_name(club)), "no drift notice: %s" % notice)
	_expect(_snapshot() == before, "the edited JSON changed the save's club data")
	CustomClubLoadCheck.dismiss(screen.season.save)
	_expect(_drift_notice() == "", "DISMISS kept the drift notice")


func _deleted_json_blocks(club: Dictionary) -> void:
	var slug := str(screen.season.save.slug)
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	CustomClubStore.delete(str(club["id"]))
	screen.click("open:" + slug)
	var error := str(screen.state.load_error)
	_expect(str(screen.mode) == "load", "a blocked load left Load League (mode %s)" % str(screen.mode))
	_expect(error.contains("\"%s\" is missing" % _club_name(club)), "the block did not name the club: %s" % error)
	_log("blocked: %s" % error)


func _open_from_load(slug: String) -> void:
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	screen.click("open:" + slug)


func _drift_notice() -> String:
	screen.mode = LeagueModes.MODE_HUB
	return str(screen.current_view().get("drift_notice", ""))


func _snapshot() -> String:
	var club := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [SLOT])
	var squad := PLDatabase.rows("SELECT id, name, number, pos FROM player WHERE club_id = ? ORDER BY id;",
		[SLOT])
	return JSON.stringify([club, squad])


func _club_name(club: Dictionary) -> String:
	return str((club.get("identity", {}) as Dictionary).get("name", ""))


func _table_name(club_id: String) -> String:
	for raw in screen.season.record.standings.table("PL"):
		if str((raw as Dictionary).get("club_id", "")) == club_id:
			return str((raw as Dictionary).get("club_name", ""))
	return ""


func _search_has(query: String, club_id: String) -> bool:
	EntitySearch.invalidate()
	for raw in EntitySearch.run(query):
		if str((raw as Dictionary).get("id", "")) == club_id:
			return true
	return false


func _involves(row: Dictionary) -> bool:
	return str(row.get("home_club_id", "")) == SLOT or str(row.get("away_club_id", "")) == SLOT


func _played(competition_id: String) -> int:
	var n := 0
	for raw in screen.season.record.fixtures.all(-1, competition_id):
		var row: Dictionary = raw
		if str(row.get("status", "")) == "played" and _involves(row):
			n += 1
	return n


func _played_cups() -> int:
	var n := 0
	for cid in CUP_IDS:
		n += _played(str(cid))
	return n


func _wall_exceeded() -> bool:
	if float(Time.get_ticks_msec() - started) / 1000.0 <= WALL_BUDGET_SEC:
		return false
	_fail("wall budget %.0fs exceeded" % WALL_BUDGET_SEC)
	return true


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_fail(message)


func _fail(message: String) -> void:
	failed = true
	printerr("CUSTOM_CLUBS_E2E FAIL: %s" % message)


func _log(message: String) -> void:
	print("CUSTOM_CLUBS_E2E %s wall=%.1fs" % [message, float(Time.get_ticks_msec() - started) / 1000.0])


func _finish() -> void:
	if screen != null and screen.season != null:
		screen.season.close()
	LeagueSaveBoot.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	for folder in folders:
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	print("CUSTOM_CLUBS_E2E %s wall=%.1fs" % ["FAIL" if failed else "OK",
		float(Time.get_ticks_msec() - started) / 1000.0])
	quit(1 if failed else 0)
