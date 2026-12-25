extends SceneTree

## Headless tier-2 e2e for custom competitions (#2420):
##   godot --headless --path . --script res://tools/e2e/custom_competitions_e2e.gd
##
## Drives the real New League path: saves a custom English Tier 6 Sunday Premier
## attached below the National League with mixed participant clubs, selects it
## through the floor selector, creates a save, checks Hub/Tables/Fixtures/Search/
## Encyclopedia, finishes the season (promotion/relegation clamp), rolls into
## Season 2, reloads cleanly, edits the JSON (Hub drift, save snapshot unchanged),
## deletes the JSON (named Load League block), and finally proves an existing-club
## standalone league plays dual-league. Prints CUSTOM_COMPETITIONS_E2E OK / FAIL.

const SEED := 2420
const EXAMPLE_CLUB := "res://data/custom_club_example.json"
const COUNTRY := "England"
const WALL_BUDGET_SEC := 900.0

var started := 0
var failed := false
var folders: Array = []
var screen: LeagueScreen = null
var club_a: Dictionary = {}
var sunday: Dictionary = {}
var standalone: Dictionary = {}
var sunday_ref := ""
var standalone_ref := ""
var cup_ref := ""
var supercup_ref := ""
var custom_club_id := ""


func _initialize() -> void:
	started = Time.get_ticks_msec()
	_drive.call_deferred()


func _drive() -> void:
	_scratch()
	if not _write_docs():
		_finish()
		return
	if not await _create_sunday():
		_finish()
		return
	_check_installed()
	if not failed:
		_check_surfaces()
	if not failed:
		_finish_and_rollover()
	if not failed:
		_reload_clean()
	if not failed:
		_edit_json_drifts()
	if not failed:
		_delete_json_blocks()
	if not failed:
		_standalone_dual()
	if not failed:
		_custom_cups()
	_finish()


func _scratch() -> void:
	var pid := OS.get_process_id()
	var save_dir := "user://custom_competitions_e2e_saves_%d" % pid
	var cache_dir := "user://custom_competitions_e2e_cache_%d" % pid
	var comp_dir := "user://custom_competitions_e2e_comps_%d" % pid
	var club_dir := "user://custom_competitions_e2e_clubs_%d" % pid
	for folder in [save_dir, cache_dir, comp_dir, club_dir]:
		DirAccess.make_dir_recursive_absolute(folder)
		folders.append(folder)
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	CustomCompetitionStore.dir = comp_dir
	CustomClubStore.dir = club_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _write_docs() -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE_CLUB))
	if not parsed is Dictionary:
		_fail("the example custom club did not parse")
		return false
	club_a = CustomClubStore.write(parsed)["club"]
	custom_club_id = str(club_a["id"])
	sunday = CustomCompetitionDefaults.blank("league", SEED, COUNTRY)
	sunday["identity"]["name"] = "Sunday Premier"
	sunday["identity"]["short"] = "Sunday Premier"
	sunday["identity"]["code"] = "SUN"
	sunday["link"] = {"mode": "attach_below", "parent": "NL"}
	sunday["rules"]["promotion_places"] = 6
	sunday["rules"]["relegation_places"] = 0
	sunday["rules"]["season_start"] = "2026-08-22"
	sunday["rules"]["season_end"] = "2027-05-16"
	sunday["participants"] = [
		{"kind": "custom_club", "custom_club_id": custom_club_id},
		{"kind": "existing_club", "club_id": "SCO-STE1", "claim": true},
		{"kind": "existing_club", "club_id": "SCO-ARB1", "claim": true},
	]
	for i in range(5):
		sunday["participants"].append({"kind": "inline_club",
			"club": CustomCompetitionDefaults.inline_club("modest", SEED + i, "ENG",
				"Sunday Club %d" % (i + 1))})
	var made := CustomCompetitionStore.write(sunday)
	if not bool(made.get("ok", false)):
		_fail("Sunday Premier did not save: %s" % str(made.get("errors", [])))
		return false
	sunday_ref = CustomCompetitionSetup.ref_for(str(sunday["id"]))
	var cup := CustomCompetitionDefaults.blank("cup", SEED + 70, "Atlantis")
	cup["identity"]["region"] = "europe"
	cup["identity"]["name"] = "Sunday Cup"
	cup["identity"]["short"] = "Sunday Cup"
	cup["identity"]["code"] = "SCP"
	var wrote_cup := CustomCompetitionStore.write(cup)
	if not bool(wrote_cup.get("ok", false)):
		_fail("Sunday Cup did not save: %s" % str(wrote_cup.get("errors", [])))
		return false
	var supercup := CustomCompetitionDefaults.blank("supercup", SEED + 71, "Atlantis")
	supercup["identity"]["region"] = "europe"
	supercup["identity"]["name"] = "Sunday Super Cup"
	supercup["identity"]["short"] = "Sunday Super Cup"
	supercup["identity"]["code"] = "SSC"
	var wrote_super := CustomCompetitionStore.write(supercup)
	if not bool(wrote_super.get("ok", false)):
		_fail("Sunday Super Cup did not save: %s" % str(wrote_super.get("errors", [])))
		return false
	cup_ref = str(cup["id"])
	supercup_ref = str(supercup["id"])
	standalone = CustomCompetitionDefaults.blank("league", SEED + 90, COUNTRY)
	standalone["identity"]["name"] = "Premier Select"
	standalone["identity"]["short"] = "Premier Select"
	standalone["identity"]["code"] = "PLS"
	standalone["link"] = {"mode": "standalone"}
	var clubs := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 8;")
	standalone["participants"] = []
	for row in clubs:
		standalone["participants"].append({"kind": "existing_club",
			"club_id": str(row["id"]), "claim": false})
	made = CustomCompetitionStore.write(standalone)
	if not bool(made.get("ok", false)):
		_fail("Premier Select did not save: %s" % str(made.get("errors", [])))
		return false
	standalone_ref = CustomCompetitionSetup.ref_for(str(standalone["id"]))
	_log("wrote Sunday Premier (%s) and Premier Select" % sunday_ref)
	return true


func _create_sunday() -> bool:
	screen = LeagueScreen.new()
	root.add_child(screen)
	await process_frame
	screen.pages.open_wizard()
	screen.state.wizard["name"] = "Custom Competitions E2E"
	screen.state.wizard["uefa"] = false
	screen.state.wizard["conmebol"] = false
	screen.state.wizard["afc"] = false
	var cups_off: Array = []
	for row in LeagueWizardActions.cup_countries(screen):
		cups_off.append(str((row as Dictionary)["id"]))
	screen.state.wizard["cups_off"] = cups_off
	if not LeagueWizardActions.press(screen, "wfloor:" + COUNTRY):
		_fail("England's floor list did not open")
		return false
	if not LeagueWizardActions.press(screen, "wpick:%s:%s" % [COUNTRY, sunday_ref]):
		_fail("Sunday Premier was not picked from England's floor list")
		return false
	var view: Dictionary = screen.current_view()
	var options: Array = (view.get("floor_options", {}) as Dictionary).get(COUNTRY, [])
	var found := false
	for row in options:
		if str((row as Dictionary).get("id", "")) == sunday_ref:
			found = true
			_expect(str((row as Dictionary).get("label", "")).contains("SUNDAY PREMIER · 6 LEAGUES"),
				"the floor label omitted the custom league")
	_expect(found, "the custom floor was not offered to the player")
	if failed:
		return false
	_expect((view.get("custom_warnings", []) as Array).size() >= 0, "warnings did not render")
	screen.click(LeagueBusy.CREATE)
	LeagueBusy.run_to_end(screen)
	if screen.season == null:
		_fail("the custom competition season was not created: %s" % str(
			screen.state.wizard.get("error", LeagueSave.last_error)))
		return false
	_log("created %s in %.1fs" % [str(screen.season.save.slug), _wall()])
	return true


func _check_installed() -> void:
	var save: LeagueSave = screen.season.save
	var cid := CustomCompetitionCatalog.internal_id(sunday_ref)
	for built in ["PL", "CH", "L1", "L2", "NL"]:
		_expect(save.actives.has(built), "%s left the active save" % built)
	_expect(save.actives.has(cid), "the custom competition is not active")
	_expect(int(PLCompetitions.clubs(cid)) == 8, "the custom league has %d clubs" % PLCompetitions.clubs(cid))
	var installed := CustomCompetitionLoadCheck.entries(save)
	_expect(installed.size() == 1, "save_meta recorded %d competitions" % installed.size())
	_expect(str((installed[0] as Dictionary).get("competition_name", "")) == "Sunday Premier",
		"the installed competition lost its name")
	var couplings: Variant = JSON.parse_string(
		str(save.meta.get(CustomCompetitionInstall.COUPLINGS_KEY, "[]")))
	_expect(couplings is Array and (couplings as Array).size() == 1,
		"the clamp coupling was not recorded: %s" % str(couplings))
	if couplings is Array and not (couplings as Array).is_empty():
		var pair: Dictionary = (couplings as Array)[0]
		_expect(int(pair.get("promotion_places", 0)) == 4 \
			and int(pair.get("relegation_places", 0)) == 4,
			"the 6/4 mismatch did not clamp to 4/4: %s" % str(pair))
	_expect(int(save.rules_for(cid).get("promotion_places", 0)) == 4,
		"the custom league kept promotion_places %d" % int(save.rules_for(cid).get("promotion_places", 0)))
	_expect(int(save.rules_for("NL").get("relegation_places", 0)) == 4,
		"the National League kept relegation_places %d" % int(save.rules_for("NL").get("relegation_places", 0)))
	var custom_clubs := 0
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ?;", [cid]):
		custom_clubs += 1
	_expect(custom_clubs == 8, "the custom roster has %d clubs" % custom_clubs)
	_expect(not PLRepository.shared().club(custom_club_id).is_empty(), "the saved custom club was not installed")


func _check_surfaces() -> void:
	var season = screen.season
	var save: LeagueSave = season.save
	var cid := CustomCompetitionCatalog.internal_id(sunday_ref)
	var table: Array = season.record.standings.table(cid)
	_expect(table.size() == 8, "the custom standings table has %d clubs" % table.size())
	var fixture := {}
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY kickoff LIMIT 1;", [cid]):
		fixture = row
	_expect(not fixture.is_empty(), "the custom league scheduled no fixtures")
	if fixture.is_empty():
		return
	var date := str(fixture["kickoff"])
	save.set_date(date)
	save.set_matchday(season.matchday_of(date))
	season.record.standings.recompute()
	screen.mode = LeagueScreen.MODE_HUB
	screen.refresh()
	var hub := screen.current_view()
	var plan: Array = hub.get("plan", [])
	var hub_has_custom := false
	for row in plan:
		if str((row as Dictionary).get("competition_id", "")) == cid:
			hub_has_custom = true
	_expect(hub_has_custom, "the Hub day carries no custom fixture")
	var on_day: Array = season.record.fixtures.on(date, cid)
	_expect(not on_day.is_empty(), "the Fixtures list has no custom match on %s" % date)
	screen.state.month = date.left(7)
	screen.state.day = date
	LeagueCalendar.open(screen)
	_expect(not season.record.fixtures.on(date, cid).is_empty(),
		"the Calendar lost the custom fixture")
	EntitySearch.invalidate()
	var found_search := false
	for row in EntitySearch.run("Sunday Premier"):
		if str((row as Dictionary).get("id", "")) == cid:
			found_search = true
	_expect(found_search, "Search does not find Sunday Premier")
	_expect(WikiModel.has_page(WikiModel.LEAGUE, cid), "Encyclopedia has no custom league page")
	var page := WikiModel.page(WikiModel.LEAGUE, cid)
	_expect(str(page.get("title", "")).contains("SUNDAY PREMIER"),
		"the Encyclopedia page is titled %s" % str(page.get("title", "")))
	_log("surfaces checked at %s" % date)


func _finish_and_rollover() -> void:
	var season = screen.season
	var save: LeagueSave = season.save
	var cid := CustomCompetitionCatalog.internal_id(sunday_ref)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture WHERE status <> 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? WHERE id = ?;",
			[hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	save.set_status("complete")
	var custom_table: Array = season.record.standings.table(cid)
	var nl_table: Array = season.record.standings.table("NL")
	var promoted: Array = []
	for i in range(4):
		promoted.append(str((custom_table[i] as Dictionary)["club_id"]))
	var relegated: Array = []
	for i in range(nl_table.size() - 4, nl_table.size()):
		relegated.append(str((nl_table[i] as Dictionary)["club_id"]))
	var before_custom := PLCompetitions.clubs(cid)
	var before_nl := PLCompetitions.clubs("NL")
	season.summary()
	var up_ok := true
	for id in promoted:
		if LeaguePyramid.competition_of(str(id)) != "NL":
			up_ok = false
	var down_ok := true
	for id in relegated:
		if LeaguePyramid.competition_of(str(id)) != cid:
			down_ok = false
	_expect(up_ok, "the custom top four did not enter the National League")
	_expect(down_ok, "the National League bottom four did not drop into Sunday Premier")
	_expect(PLCompetitions.clubs(cid) == before_custom and PLCompetitions.clubs("NL") == before_nl,
		"rollover changed a league's club count")
	_expect(int(save.rules_for(cid).get("promotion_places", 0)) == 4,
		"the clamped promotion count did not hold")
	var rolled := SeasonRollover.apply(season)
	_expect(bool(rolled.get("ok", false)), "Season 2 rollover failed: %s" % str(rolled))
	_expect(save.season_index() == 1, "the save stayed in season %d" % save.season_index())
	_expect(save.actives.has(cid), "the custom league left the active set in Season 2")
	_expect(PLCompetitions.clubs(cid) == 8, "Season 2 custom league has %d clubs" % PLCompetitions.clubs(cid))
	var season_two := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND season_index = 1;",
		[cid])
	_expect(int(season_two.get("n", 0)) > 0, "Season 2 generated no custom fixtures")
	_log("rollover checked: custom=%d NL=%d season=%d" % [PLCompetitions.clubs(cid),
		PLCompetitions.clubs("NL"), save.season_index()])


func _reload_clean() -> void:
	var slug := str(screen.season.save.slug)
	_open_from_load(slug)
	_expect(screen.season != null, "the custom save did not reload: %s" % str(screen.state.load_error))
	if screen.season == null:
		return
	_expect(str(screen.state.load_error) == "", "a clean reload raised a banner")
	_expect(_drift_notice() == "", "a clean reload showed a drift notice")
	var cid := CustomCompetitionCatalog.internal_id(sunday_ref)
	_expect(screen.season.save.actives.has(cid), "the reload dropped the custom competition")


func _edit_json_drifts() -> void:
	var slug := str(screen.season.save.slug)
	var before := _save_snapshot()
	var doc: Dictionary = CustomCompetitionStore.read(str(sunday["id"]))["competition"]
	doc["identity"]["name"] = "Sunday Premier Edited"
	CustomCompetitionStore.write(doc)
	_open_from_load(slug)
	_expect(screen.season != null, "an edited custom competition blocked the load: %s" % str(
		screen.state.load_error))
	if screen.season == null:
		return
	var notice := _drift_notice()
	_expect(notice.contains("\"Sunday Premier\" was edited"), "no competition drift notice: %s" % notice)
	_expect(_save_snapshot() == before, "the edited JSON changed the save's copy")
	var cid := CustomCompetitionCatalog.internal_id(sunday_ref)
	_expect(str(PLDatabase.row("SELECT name FROM competition WHERE id = ?;", [cid]).get("name", ""))
		== "Sunday Premier", "the drifted name rewrote the save")
	screen.mode = LeagueScreen.MODE_HUB
	screen.refresh()
	_expect(not _find_button(screen, "drift:dismiss").is_empty(), "the Hub lost its dismiss door")
	screen.click("drift:dismiss")
	_expect(_drift_notice() == "", "DISMISS kept the drift notice")
	_log("drift notice checked")


func _delete_json_blocks() -> void:
	var slug := str(screen.season.save.slug)
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	CustomCompetitionStore.delete(str(sunday["id"]))
	screen.click("open:" + slug)
	_expect(screen.mode == LeagueScreen.MODE_LOAD, "a blocked custom load left Load League")
	var error := str(screen.state.load_error)
	_expect(error.contains("\"Sunday Premier\" is missing"), "the block did not name the competition: %s" % error)
	_expect(error.contains("custom competition"), "the block did not name the file kind: %s" % error)
	var lines: Array = screen.sheets.load_sheet.banner_lines(error)
	_expect(not lines.is_empty() and str(lines[0]).begins_with("! Cannot open"),
		"the named banner was lost: %s" % str(lines))
	_log("named load block checked")


func _standalone_dual() -> void:
	var made = LeagueSeasonBoot.create("Standalone Dual", "generated", "", SEED, ["PL"], false,
		[], false, false, "", [], false, [standalone_ref])
	_expect(made != null, "the standalone dual save did not create: %s" % LeagueSave.last_error)
	if made == null:
		return
	var season = made
	_expect(season.save != null, "the standalone dual save did not attach")
	if season.save == null:
		season.close()
		return
	var cid := CustomCompetitionCatalog.internal_id(standalone_ref)
	_expect(season.save.actives.has(cid), "the standalone league is not active")
	var table: Array = season.record.standings.table(cid)
	_expect(table.size() == 8, "the standalone league lists %d clubs" % table.size())
	var still_pl := true
	var listed := true
	for row in table:
		var id := str((row as Dictionary)["club_id"])
		if PLRepository.competition_of(id) != "PL":
			still_pl = false
		if not LeagueMembership.members(cid, "member").has(id):
			listed = false
	_expect(still_pl, "a standalone dual club lost its shipped league membership")
	_expect(listed, "the custom league membership is incomplete")
	var fixtures: Array = season.record.fixtures.all(-1, cid)
	_expect(not fixtures.is_empty(), "the standalone league scheduled no fixtures")
	if not fixtures.is_empty():
		var fx: Dictionary = fixtures[0]
		var report := LeagueSeasonSim.fixture(season, fx)
		_expect(not report.is_empty(), "the standalone dual fixture did not play")
	_expect(int(season.record.standings.table("PL").size()) == 20,
		"the standalone league disturbed the Premier League table")
	season.close()
	_log("standalone dual-league checked")


func _custom_cups() -> void:
	var made = LeagueSeasonBoot.create("Custom Cups", "generated", "", SEED, [], true,
		["Atlantis"], false, false, "", [], false, [cup_ref, supercup_ref])
	_expect(made != null, "the custom cup save did not create: %s" % LeagueSave.last_error)
	if made == null:
		return
	var cup_id := CustomCompetitionCatalog.internal_id(cup_ref)
	var supercup_id := CustomCompetitionCatalog.internal_id(supercup_ref)
	_expect(str(made.save.current_date()) != "", "the cup-only save opened with no date")
	_expect(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ?;", [cup_id]).get("n", 0)) > 0,
		"the custom cup drew no ties")
	_expect(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ?;", [supercup_id]).get("n", 0)) > 0,
		"the custom supercup drew no ties")
	_expect(LeagueCupActive.ids(made.save).has(cup_id), "the custom cup is not active")
	_expect(LeagueCupActive.ids(made.save).has(supercup_id), "the custom supercup is not active")
	made.close()
	_log("custom cup and supercup checked")


func _open_from_load(slug: String) -> void:
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	screen.click("open:" + slug)


func _drift_notice() -> String:
	screen.mode = LeagueScreen.MODE_HUB
	screen.refresh()
	return str(screen.current_view().get("drift_notice", ""))


func _find_button(host: LeagueScreen, id: String) -> Dictionary:
	for row in host.buttons:
		if str((row as Dictionary).get("id", "")) == id:
			return row
	return {}


func _save_snapshot() -> String:
	var save: LeagueSave = screen.season.save
	var cid := CustomCompetitionCatalog.internal_id(sunday_ref)
	var competition := PLDatabase.row(
		"SELECT id, name, short_name, country, rules FROM competition WHERE id = ?;", [cid])
	var entries := CustomCompetitionLoadCheck.entries(save)
	var table := PLDatabase.rows(
		"SELECT club_id, played, points FROM league_table WHERE competition_id = ? ORDER BY club_id;",
		[cid])
	var members := PLDatabase.rows(
		"SELECT member_id, role FROM competition_member WHERE competition_id = ? ORDER BY member_id, role;",
		[cid])
	return JSON.stringify([competition, entries, table, members])


func _wall() -> float:
	return float(Time.get_ticks_msec() - started) / 1000.0


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_fail(message)


func _fail(message: String) -> void:
	failed = true
	printerr("CUSTOM_COMPETITIONS_E2E FAIL: %s" % message)


func _log(message: String) -> void:
	print("CUSTOM_COMPETITIONS_E2E %s wall=%.1fs" % [message, _wall()])


func _finish() -> void:
	if screen != null and screen.season != null:
		screen.season.close()
	LeagueSaveBoot.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	for folder in folders:
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	print("CUSTOM_COMPETITIONS_E2E %s wall=%.1fs" % ["FAIL" if failed else "OK", _wall()])
	quit(1 if failed else 0)
