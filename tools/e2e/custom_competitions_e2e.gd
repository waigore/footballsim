extends SceneTree

## Headless tier-2 e2e for custom competitions (#2420):
##   godot --headless --path . --script res://tools/e2e/custom_competitions_e2e.gd
##
## Drives the real LeagueScreen door path: writes a Sunday Premier custom league
## attached below the National League and a standalone City League with existing
## clubs, selects both in New League, checks Place Custom Clubs hides the saved
## custom club already used as a participant, creates the save, checks standings,
## fixtures, search and encyclopedia, simulates a full season, rolls over into
## Season 2 (clamped promotion/relegation counts), reloads cleanly, edits the
## JSON (Hub drift notice, save snapshot unchanged), and deletes it (Load League
## refuses with a named error). Prints CUSTOM_COMPETITIONS_E2E OK / FAIL.

const SEED := 2420
const EXAMPLE := "res://data/custom_club_example.json"
const MAX_ADVANCES := 500
const WALL_BUDGET_SEC := 900.0

var started := 0
var failed := false
var folders: Array = []
var screen: Control = null


func _initialize() -> void:
	started = Time.get_ticks_msec()
	_drive.call_deferred()


func _drive() -> void:
	_scratch()
	var club := _write_club(JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE)))
	var spare := _write_club(CustomClubDefaults.build("Harbour Rovers", "modest"))
	if club.is_empty() or spare.is_empty():
		_finish()
		return
	var sunday := _write_sunday(club)
	var city := _write_city()
	if sunday.is_empty() or city.is_empty():
		_finish()
		return
	if not await _create(sunday, city):
		_finish()
		return
	_check_created(sunday, city, club)
	if not failed:
		_simulate_and_rollover(sunday, city)
	if not failed:
		_reload_clean(sunday, city)
	if not failed:
		_edited_json_drifts(sunday, city)
	if not failed:
		_deleted_json_blocks(sunday)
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
	PLRepository.shared().invalidate()


func _write_club(doc: Variant) -> Dictionary:
	if not doc is Dictionary:
		_fail("a custom club document did not parse")
		return {}
	var wrote: Dictionary = CustomClubStore.write(doc)
	var club: Dictionary = wrote.get("club", {})
	if club.is_empty():
		_fail("a custom club did not save: %s" % str(wrote))
	return club


func _write_sunday(club: Dictionary) -> Dictionary:
	var doc := CustomCompetitionDefaults.blank("league", SEED, "England")
	doc["id"] = CustomClubSchema.new_uuid()
	doc["identity"]["name"] = "Sunday Premier"
	doc["identity"]["short"] = "Sunday Premier"
	doc["identity"]["code"] = "SUN"
	doc["link"] = {"mode": "attach_below", "parent": "NL"}
	var rules: Dictionary = doc["rules"]
	rules["clubs"] = 6
	rules["matchdays"] = 10
	rules["promotion_places"] = 2
	rules["promotion_playoff_places"] = 0
	rules["relegation_places"] = 0
	rules["relegation_playoff_places"] = 0
	rules["playout_places"] = 0
	rules["ucl_places"] = 0
	rules["uel_places"] = 0
	rules["uecl_places"] = 0
	rules["europe_playoff_places"] = 0
	rules["promotion_skip_gap"] = 0
	var inline_a: Dictionary = (doc["participants"][0] as Dictionary)["club"]
	var inline_b: Dictionary = (doc["participants"][1] as Dictionary)["club"]
	doc["participants"] = [
		{"kind": "custom_club", "custom_club_id": str(club["id"])},
		{"kind": "inline_club", "club": inline_a},
		{"kind": "inline_club", "club": inline_b},
		{"kind": "existing_club", "club_id": "SCO-PAR1", "claim": true},
		{"kind": "existing_club", "club_id": "SCO-LIV1", "claim": true},
		{"kind": "existing_club", "club_id": "SCO-DFA1", "claim": true},
	]
	var wrote := CustomCompetitionStore.write(doc)
	if not bool(wrote.get("ok", false)):
		_fail("the Sunday Premier did not save: %s" % str(wrote.get("errors", [])))
		return {}
	return doc


func _write_city() -> Dictionary:
	var doc := CustomCompetitionDefaults.blank("league", SEED + 1, "England")
	doc["id"] = CustomClubSchema.new_uuid()
	doc["identity"]["name"] = "City League"
	doc["identity"]["short"] = "City League"
	doc["identity"]["code"] = "CTY"
	doc["link"] = {"mode": "standalone"}
	var rules: Dictionary = doc["rules"]
	rules["clubs"] = 6
	rules["matchdays"] = 10
	rules["promotion_places"] = 0
	rules["relegation_places"] = 0
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 6;"):
		ids.append(str(row["id"]))
	if ids.size() < 6:
		_fail("the seed did not provide six PL clubs for the standalone league")
		return {}
	var slots: Array = []
	for id in ids:
		slots.append({"kind": "existing_club", "club_id": str(id), "claim": false})
	doc["participants"] = slots
	var wrote := CustomCompetitionStore.write(doc)
	if not bool(wrote.get("ok", false)):
		_fail("the City League did not save: %s" % str(wrote.get("errors", [])))
		return {}
	return doc


func _create(sunday: Dictionary, city: Dictionary) -> bool:
	screen = LeagueScreen.new()
	root.add_child(screen)
	await process_frame
	screen.pages.open_wizard()
	var sunday_ref := CustomCompetitionSchema.ref_for(str(sunday["id"]))
	var city_ref := CustomCompetitionSchema.ref_for(str(city["id"]))
	screen.click("wfloor:England")
	var options := LeagueWizardCustom.floor_choices("England")
	var found := false
	for raw in options:
		if str((raw as Dictionary).get("id", "")) == sunday_ref:
			found = true
			_expect(str((raw as Dictionary).get("label", ""))
				== "6 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE, SUNDAY PREMIER",
				"the attached floor label is %s" % str((raw as Dictionary).get("label", "")))
	_expect(found, "the attached Sunday Premier did not extend England's floor selector")
	screen.click("wpick:England:" + sunday_ref)
	screen.click("wcustom:" + str(city["id"]))
	var view: Dictionary = screen.current_view()
	_expect(str((view.get("floors", {}) as Dictionary).get("England", "")) == sunday_ref,
		"the floor did not select the attached Sunday Premier")
	_expect((view.get("custom_selected", []) as Array).has(str(city["id"])),
		"the standalone City League was not selected")
	var comps := LeagueWizardActions.competitions_of(screen)
	_expect(comps.has(sunday_ref) and comps.has(city_ref) and comps.has("NL") and comps.has("PL"),
		"the wizard competitions lost a custom or shipped league: %s" % str(comps))
	screen.state.wizard["name"] = "Custom Competitions E2E"
	screen.click(LeagueBusy.CREATE)
	if str(screen.mode) != LeagueModes.MODE_PLACE:
		_fail("CREATE SEASON skipped Place Custom Clubs (mode %s)" % str(screen.mode))
		return false
	view = screen.current_view()
	_expect(int(view.get("hidden", 0)) == 1, "the participant custom club was not hidden")
	_expect((view.get("customs", []) as Array).size() == 1,
		"the available custom club list is %d, not 1" % (view.get("customs", []) as Array).size())
	_expect(str(view.get("hidden_note", "")).contains("1 CLUB HIDDEN"),
		"the hidden count note is missing: %s" % str(view.get("hidden_note", "")))
	var labels := PackedStringArray()
	var ids := PackedStringArray()
	for raw in view.get("leagues", []):
		labels.append(str((raw as Dictionary).get("label", "")))
		ids.append(str((raw as Dictionary).get("id", "")))
	_expect(ids.has(sunday_ref) and ids.has(city_ref),
		"the custom league slots are missing from placement: %s" % str(labels))
	screen.click("place:skip")
	LeagueBusy.run_to_end(screen)
	if screen.season == null:
		_fail("the custom competition season was not created: %s" % str(
			screen.state.wizard.get("error", "")))
		return false
	_log("created %s" % str(screen.season.save.slug))
	return true


func _check_created(sunday: Dictionary, city: Dictionary, club: Dictionary) -> void:
	var season = screen.season
	var sunday_id := CustomCompetitionInstall.internal_id(str(sunday["id"]))
	var city_id := CustomCompetitionInstall.internal_id(str(city["id"]))
	_expect(season.save.actives.has(sunday_id), "the Sunday Premier is not active")
	_expect(season.save.actives.has(city_id), "the City League is not active")
	_expect(season.record.standings.table(sunday_id).size() == 6,
		"the Sunday Premier table is not six clubs")
	_expect(season.record.standings.table(city_id).size() == 6,
		"the City League table is not six clubs")
	_expect(season.record.standings.table("PL").size() == 20,
		"the dual-league City clubs left the PL table")
	_expect(not season.record.fixtures.all(-1, sunday_id).is_empty(),
		"the Sunday Premier has no fixtures")
	_expect(not season.record.fixtures.all(-1, city_id).is_empty(),
		"the City League has no fixtures")
	_expect(CustomCompetitionInstall.participant_custom_clubs(season.save).has(str(club["id"])),
		"the save did not record the participant custom club")
	var double_use := CustomClubRewrite.apply(season.save, [{"slot_id": "ENG-ARS1",
		"custom_club_id": str(club["id"])}])
	_expect(not bool(double_use.get("ok", true)),
		"a participant custom club was also accepted by Place Custom Clubs")
	_expect(not EntitySearch.run("Sunday Premier").is_empty(),
		"search misses the custom competition")
	_expect(not EntitySearch.run(str((club["identity"] as Dictionary)["name"])).is_empty(),
		"search misses the custom club")
	var page := WikiLeague.page(sunday_id)
	_expect(str(page.get("title", "")) == "SUNDAY PREMIER",
		"the encyclopedia title is %s" % str(page.get("title", "")))
	var index := WikiCompetitions.index(sunday_id)
	var names := PackedStringArray()
	for raw in index.get("items", []):
		names.append(str((raw as Dictionary).get("text", "")))
	_expect(names.has("SUNDAY PREMIER") or names.has("SUN"),
		"the encyclopedia index misses the custom league: %s" % str(names))
	screen.mode = LeagueModes.MODE_HUB
	screen.refresh()
	var hub: Dictionary = screen.current_view()
	var hub_ids: Array = []
	for raw in hub.get("competitions", []):
		hub_ids.append(str((raw as Dictionary).get("id", "")))
	_expect(hub_ids.has(sunday_id) and hub_ids.has(city_id),
		"the Hub competitions miss a custom league: %s" % str(hub_ids))
	screen.mode = LeagueModes.MODE_TABLE
	screen.refresh()
	var table: Dictionary = screen.current_view()
	var table_ids: Array = []
	for raw in table.get("competitions", []):
		table_ids.append(str((raw as Dictionary).get("id", "")))
	_expect(table_ids.has(sunday_id) and table_ids.has(city_id),
		"the standings tabs miss a custom league: %s" % str(table_ids))
	_log("checked tables, fixtures, search, encyclopedia and hub")


func _simulate_and_rollover(sunday: Dictionary, city: Dictionary) -> void:
	var season = screen.season
	var sunday_id := CustomCompetitionInstall.internal_id(str(sunday["id"]))
	var city_id := CustomCompetitionInstall.internal_id(str(city["id"]))
	var steps := 0
	season.save.put_meta(MarketTick.AI_KEY, "off")
	season.save.put_meta(JobTick.ENABLED_KEY, "off")
	while steps < MAX_ADVANCES:
		if float(Time.get_ticks_msec() - started) / 1000.0 > WALL_BUDGET_SEC:
			_fail("wall budget %.0fs exceeded" % WALL_BUDGET_SEC)
			return
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s" % season.save.current_date())
			return
		if bool(step.get("complete", false)) or season.save.status() == "complete":
			break
		steps += 1
	season.save.put_meta(MarketTick.AI_KEY, "on")
	season.save.put_meta(JobTick.ENABLED_KEY, "on")
	_log("simulated %d steps to %s" % [steps, season.save.current_date()])
	_expect(season.save.status() == "complete", "the season did not complete")
	_expect(int(season.save.rules_for("NL").get("relegation_places", 0)) == 2,
		"the NL relegation count did not clamp to 2")
	_expect(int(season.save.rules_for(sunday_id).get("promotion_places", 0)) == 2,
		"the Sunday Premier promotion count did not clamp to 2")
	var bottom: Array = season.record.standings.table(sunday_id)
	var top: Array = season.record.standings.table("NL")
	var promoted: Array = []
	for i in range(2):
		promoted.append(str((bottom[i] as Dictionary)["club_id"]))
	var relegated: Array = []
	for i in range(top.size() - 2, top.size()):
		relegated.append(str((top[i] as Dictionary)["club_id"]))
	var result := SeasonRollover.apply(season)
	_expect(bool(result.get("ok", false)), "the rollover refused: %s" % str(result))
	var hemisphere := str(result.get("hemisphere", ""))
	var rolled_index: int = SeasonHemisphereRollover.index_of(season.save, hemisphere) \
		if hemisphere != "" else season.save.season_index()
	_expect(rolled_index == 1, "the rollover did not reach Season 2")
	for club_id in promoted:
		_expect(LeaguePyramid.competition_of(str(club_id)) == "NL",
			"%s did not promote into the National League" % str(club_id))
	for club_id in relegated:
		_expect(LeaguePyramid.competition_of(str(club_id)) == sunday_id,
			"%s did not relegate into the Sunday Premier" % str(club_id))
	_expect(PLCompetitions.clubs("NL") == 24, "the National League lost a club at rollover")
	_expect(PLCompetitions.clubs(sunday_id) == 6, "the Sunday Premier lost a club at rollover")
	_expect(LeagueMembership.members(city_id, "member").size() == 6,
		"the standalone City League lost its dual members")
	_expect(not season.record.fixtures.all(-1, sunday_id).is_empty(),
		"the Sunday Premier has no Season 2 fixtures")
	_expect(not season.record.fixtures.all(-1, city_id).is_empty(),
		"the City League has no Season 2 fixtures")
	_log("rolled over into Season 2 with 2 up and 2 down")


func _reload_clean(sunday: Dictionary, city: Dictionary) -> void:
	var slug := str(screen.season.save.slug)
	_open_from_load(slug)
	_expect(screen.season != null, "a clean save did not reopen: %s" % str(screen.state.load_error))
	if screen.season == null:
		return
	_expect(str(screen.state.load_error) == "", "a clean load raised a banner")
	_expect(_drift_notice() == "", "a clean load showed a drift notice")
	var sunday_id := CustomCompetitionInstall.internal_id(str(sunday["id"]))
	var city_id := CustomCompetitionInstall.internal_id(str(city["id"]))
	_expect(screen.season.save.actives.has(sunday_id) and screen.season.save.actives.has(city_id),
		"the reload lost a custom competition")
	_expect(LeagueMembership.members(city_id, "member").size() == 6,
		"the reload lost the standalone dual members")
	_log("reloaded cleanly")


func _edited_json_drifts(sunday: Dictionary, city: Dictionary) -> void:
	var slug := str(screen.season.save.slug)
	var sunday_id := CustomCompetitionInstall.internal_id(str(sunday["id"]))
	var city_id := CustomCompetitionInstall.internal_id(str(city["id"]))
	var before := _competition_rows(sunday_id, city_id)
	var edited: Dictionary = sunday.duplicate(true)
	(edited["identity"] as Dictionary)["name"] = "Sunday Premier Edited"
	CustomCompetitionStore.write(edited)
	_open_from_load(slug)
	_expect(screen.season != null, "an edited competition blocked the load: %s" % str(
		screen.state.load_error))
	if screen.season == null:
		return
	var notice := _drift_notice()
	_expect(notice.contains("Sunday Premier") and notice.contains("edited"),
		"no competition drift notice: %s" % notice)
	_expect(_competition_rows(sunday_id, city_id) == before,
		"the edited JSON changed the save's competition data")
	screen.click("drift:dismiss")
	_expect(_drift_notice() == "", "DISMISS kept the competition drift notice")
	_log("edited JSON drifted without mutating the save")


func _deleted_json_blocks(sunday: Dictionary) -> void:
	var slug := str(screen.season.save.slug)
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	CustomCompetitionStore.delete(str(sunday["id"]))
	screen.click("open:" + slug)
	var error := str(screen.state.load_error)
	_expect(str(screen.mode) == "load", "a blocked load left Load League (mode %s)" % str(screen.mode))
	_expect(error.contains("Sunday Premier") and error.contains("is missing"),
		"the block did not name the competition: %s" % error)
	_log("blocked: %s" % error)


func _open_from_load(slug: String) -> void:
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	screen.click("open:" + slug)


func _drift_notice() -> String:
	screen.mode = LeagueModes.MODE_HUB
	return str(screen.current_view().get("drift_notice", ""))


func _competition_rows(sunday_id: String, city_id: String) -> String:
	var comps := PLDatabase.rows(
		"SELECT * FROM competition WHERE id IN (?, ?) ORDER BY id;", [sunday_id, city_id])
	var clubs := PLDatabase.rows(
		"SELECT * FROM club WHERE competition_id IN (?, ?) ORDER BY id;",
		[sunday_id, city_id])
	return JSON.stringify([comps, clubs])


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_fail(message)


func _fail(message: String) -> void:
	failed = true
	printerr("CUSTOM_COMPETITIONS_E2E FAIL: %s" % message)


func _log(message: String) -> void:
	print("CUSTOM_COMPETITIONS_E2E %s wall=%.1fs" % [message,
		float(Time.get_ticks_msec() - started) / 1000.0])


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
	print("CUSTOM_COMPETITIONS_E2E %s wall=%.1fs" % ["FAIL" if failed else "OK",
		float(Time.get_ticks_msec() - started) / 1000.0])
	quit(1 if failed else 0)
