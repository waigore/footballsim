extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_jobs_ui_1015")
var CACHE_DIR := TestScratch.dir("cache_jobs_ui_1015")
const SEED := 1017
const PRISTINE := "jobs_ui_pristine.sqlite"
const DESK := Vector2(1600, 900)
const PHONE := Vector2(913, 411)


const IDENTITY_KEYS := ["STATUS", "ASSOCIATION", "CLUB", "DIVISION", "PREFERRED", "TODAY",
	"BOARD", "SEAT", "TABLE", "MENTALITY"]


func _clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _hex(color: Color) -> String:
	return color.to_html(false)




func _force_pressure(season: LeagueSeasonClock, club_id: String, points: int,
		played: int = 10) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = (SELECT MAX(reputation) FROM club_finance "
		+ "WHERE club_id IN (SELECT id FROM club WHERE competition_id = 'PL')) "
		+ "WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
		+ "WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE league_table SET played = ?, won = 2, drawn = 2, lost = ?, "
		+ "points = ?, gf = 10, ga = 10 WHERE club_id = ?;",
		[played, maxi(played - 4, 0), points, club_id])
	WorldPulse.clear_cache()




func _band_items(items: Array, caption: String) -> Array:
	var start := -1
	var out: Array = []
	for i in range(items.size()):
		var item: Dictionary = items[i]
		if str(item.get("kind", "")) == "caption":
			if start >= 0:
				break
			if str(item.get("label", "")) == caption:
				start = i
			continue
		if start >= 0 and str(item.get("kind", "")) == "market_row":
			out.append(item)
	return out




func _chips(page: Dictionary) -> Array:
	var out: Array = []
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "chips":
			out = block.get("items", []) as Array
	return out




func _block(page: Dictionary, kind: String) -> Array:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == kind:
			return block.get("items", []) as Array
	return []




func _value(items: Array, key: String) -> String:
	for raw in items:
		var item: Array = raw
		if str(item[0]) == key:
			return str(item[1])
	return ""




func _keys(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		out.append(str((raw as Array)[0]))
	return out




func _chip_text(chips: Array) -> String:
	return str((chips[1] as Dictionary).get("text", "")) if chips.size() > 1 else ""




func test_jobs_hub_under_pressure_is_band_two_capped_and_empty_safe() -> void:
	var season := _fresh("jobs_band")
	var fake := _fake(season)
	var fresh := JobView.hub(fake)
	assert_eq((fresh.get("pressure", []) as Array).size(), 0,
		"a fresh save started with seats under pressure")
	var empty_items: Array = LeagueJobsSheet.new().layout(DESK, fresh)
	var calm := false
	for raw in empty_items:
		if str((raw as Dictionary).get("kind", "")) == "note" \
				and str((raw as Dictionary).get("label", "")) \
				== "NO SEATS UNDER PRESSURE · EVERY BOARD IS CALM":
			calm = true
	assert_true(calm, "the empty under-pressure band lost its calm copy")
	var clubs := _clubs()
	for i in range(5):
		_force_pressure(season, str(clubs[i]), 10)
	for i in range(5):
		_force_pressure(season, str(clubs[5 + i]), 19)
	_force_pressure(season, str(clubs[10]), 22)
	assert_eq(str(WorldPulse.band_of(season.save, str(clubs[0])).get("band", "")),
		"on_the_brink", "the brink fixture did not reach the brink")
	assert_eq(str(WorldPulse.band_of(season.save, str(clubs[5])).get("band", "")),
		"under_pressure", "the under-pressure fixture landed elsewhere")
	assert_eq(str(WorldPulse.band_of(season.save, str(clubs[10])).get("band", "")),
		"scrutiny", "the scrutiny fixture landed elsewhere")
	var view := JobView.hub(fake)
	var rows: Array = view.get("pressure", [])
	assert_eq(rows.size(), 8, "the jobs pressure band did not cap at eight rows")
	for i in range(5):
		assert_eq(str((rows[i] as Dictionary).get("band", "")), "on_the_brink",
			"the brink rows did not lead the band")
	for i in range(5, 8):
		assert_eq(str((rows[i] as Dictionary).get("band", "")), "under_pressure",
			"the under-pressure rows trailed the brink rows")
	for raw in rows:
		var row: Dictionary = raw
		assert_true(str(row.get("manager_id", "")) != "", "a pressure row has no manager")
		assert_true(str(row.get("band_label", "")) in ["ON THE BRINK", "UNDER PRESSURE"],
			"a pressure row carries another band label")
		assert_eq(str(row.get("band_tone", "")),
			"danger" if str(row.get("band", "")) == "on_the_brink" else "gold",
			"a pressure row lost its band colour token")
	for raw in rows:
		assert_true(str((raw as Dictionary).get("club_id", "")) != str(clubs[10]),
			"a scrutiny seat leaked into the jobs hub")
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobsSheet.new().layout(vp, view)
		var captions: Array = []
		for raw in items:
			if str((raw as Dictionary).get("kind", "")) == "caption":
				captions.append(str((raw as Dictionary).get("label", "")))
		assert_eq(str(captions[0]), "VACANCIES", "vacancies is not the first band")
		assert_eq(str(captions[1]), "UNDER PRESSURE",
			"under pressure is not the second band at %s" % vp)
		assert_eq(str(captions[2]), "SHORTLISTS",
			"shortlists did not follow under pressure at %s" % vp)
		var band_rows := _band_items(items, "UNDER PRESSURE")
		assert_eq(band_rows.size(), 8, "the sheet drew another row count at %s" % vp)
		for raw in band_rows:
			var row: Dictionary = raw
			var right := str(row.get("right", ""))
			assert_true(right.contains("(TGT "), "a pressure row lost its target position")
			assert_true(right.ends_with("ON THE BRINK") or right.ends_with("UNDER PRESSURE"),
				"a pressure row lost its band right text")
			assert_eq(str(row.get("right_tone", "")),
				"danger" if str(row.get("right_tone", "")) == "danger" else "gold",
				"a pressure row lost its tone")
			assert_true(str(row.get("id", "")).begins_with("manager:"),
				"a pressure row does not open the manager page")
			assert_false(str(row.get("id", "")).begins_with("jsack:"),
				"a pressure row carries a one-tap SACK door")
		var ids := []
		for raw in items:
			ids.append(str((raw as Dictionary).get("id", "")))
		assert_false(ids.has("jsack:"), "the jobs hub added a one-tap SACK button")
		var overlays := 0
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) == "" \
					and (str(item.get("id", "")).begins_with("club:")
						or str(item.get("id", "")).begins_with("manager:")):
				overlays += 1
		assert_gte(overlays, 8, "the pressure rows lost their entity overlays")
	var wide: Dictionary = view.duplicate(true)
	var copies: Array = []
	for i in range(12):
		copies.append((rows[i % rows.size()] as Dictionary).duplicate(true))
	wide["pressure"] = copies
	var capped := _band_items(LeagueJobsSheet.new().layout(DESK, wide), "UNDER PRESSURE")
	assert_eq(capped.size(), 8, "the sheet did not cap the band at eight rows")




func test_manager_page_shows_band_chip_and_seat_table_beside_board() -> void:
	var season := _fresh("manager_band")
	var club_id := str(_clubs()[3])
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var fresh := WikiManager.page(manager_id)
	var fresh_chips := _chips(fresh)
	assert_eq(fresh_chips.size(), 2, "the seated manager page lost its band chip")
	assert_eq(str((fresh_chips[0] as Dictionary).get("text", "")),
		str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", "")).to_upper(),
		"the club chip moved out of first place")
	assert_eq(str(((fresh_chips[0] as Dictionary).get("target", {}) as Dictionary).get(
		"page", "")), "team", "the club chip stopped opening the team page")
	assert_eq(_chip_text(fresh_chips), "SECURE", "a fresh seat is not SECURE")
	assert_eq(str((fresh_chips[1] as Dictionary).get("accent", "")),
		_hex(UiTheme.color(&"live")), "the secure chip lost its live colour")
	assert_eq(str(((fresh_chips[1] as Dictionary).get("target", {}) as Dictionary).get(
		"page", "")), "", "the band chip is not read-only")
	var fresh_identity := _block(fresh, "kv")
	assert_eq(_keys(fresh_identity), IDENTITY_KEYS, "the identity kv order drifted")
	assert_eq(_value(fresh_identity, "SEAT"), "SECURE", "the fresh seat band drifted")
	var fresh_table := _value(fresh_identity, "TABLE")
	assert_true(fresh_table.begins_with("— (TGT "),
		"the table field did not show a dash before match one: %s" % fresh_table)
	assert_true(_value(fresh_identity, "BOARD").ends_with("%"),
		"the board patience lost its percentage")
	var temperament := false
	for raw in fresh.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "section" and str(block.get("text", "")) == "TEMPERAMENT":
			temperament = true
	assert_true(temperament, "the temperament block went missing beside the seat band")
	for entry in [[22, "scrutiny", "SCRUTINY", "soft"], [19, "under_pressure",
			"UNDER PRESSURE", "gold"], [10, "on_the_brink", "ON THE BRINK", "danger"]]:
		_force_pressure(season, club_id, int(entry[0]))
		var info := WorldPulse.band_of(season.save, club_id)
		assert_eq(str(info.get("band", "")), str(entry[1]),
			"the forced seat landed in another band")
		var page := WikiManager.page(manager_id)
		var chips := _chips(page)
		assert_eq(chips.size(), 2, "the seated band chip disappeared")
		assert_eq(_chip_text(chips), str(entry[2]),
			"the band chip label drifted for %s" % str(entry[1]))
		assert_eq(str((chips[1] as Dictionary).get("accent", "")),
			_hex(UiTheme.color(StringName(str(entry[3])))),
			"the band chip accent drifted for %s" % str(entry[1]))
		var identity := _block(page, "kv")
		assert_eq(_value(identity, "SEAT"), str(entry[2]),
			"the seat value drifted for %s" % str(entry[1]))
		assert_eq(_value(identity, "TABLE"), WorldPulseCopy.position_label(
			int(info.get("position", 0)), int(info.get("target", 0))),
			"the table value drifted for %s" % str(entry[1]))
		assert_true(_value(identity, "BOARD").ends_with("%"),
			"the board value stopped being a percentage")




func test_manager_page_hides_the_band_for_honeymoon_early_unseated_and_fallback() -> void:
	var season := _fresh("manager_band_states")
	var club_id := str(_clubs()[4])
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var date := str(season.save.current_date())
	_force_pressure(season, club_id, 10)
	PLDatabase.execute("UPDATE club_seat SET appointed_on = ? WHERE club_id = ?;",
		[date, club_id])
	WorldPulse.clear_cache()
	var honeymoon := WikiManager.page(manager_id)
	assert_eq(_chip_text(_chips(honeymoon)), "SECURE",
		"a honeymoon seat raised a false alarm")
	assert_eq(_value(_block(honeymoon, "kv"), "SEAT"), "SECURE",
		"a honeymoon seat's SEAT field is not SECURE")
	_force_pressure(season, club_id, 0, 5)
	var early := WikiManager.page(manager_id)
	assert_eq(_chip_text(_chips(early)), "SECURE",
		"an early-season seat raised a false alarm")
	assert_eq(_value(_block(early, "kv"), "SEAT"), "SECURE",
		"an early-season SEAT field is not SECURE")
	assert_true(_value(_block(early, "kv"), "TABLE").contains("(TGT "),
		"an early-season table field lost its target")
	JobAppoint.sack(season.save, club_id, date, "performance")
	WorldPulse.clear_cache()
	var free := WikiManager.page(manager_id)
	var free_chips := _chips(free)
	assert_eq(free_chips.size(), 1, "an unemployed page kept a band chip")
	assert_true(str((free_chips[0] as Dictionary).get("text", "")).contains("UNEMPLOYED"),
		"the unemployed page lost its status chip")
	var free_identity := _block(free, "kv")
	assert_false(_keys(free_identity).has("SEAT"), "an unemployed page kept SEAT")
	assert_false(_keys(free_identity).has("TABLE"), "an unemployed page kept TABLE")
	assert_false(_keys(free_identity).has("BOARD"), "an unemployed page kept BOARD")
	JobPeople.set_status(manager_id, "retired", date)
	var retired := WikiManager.page(manager_id)
	assert_eq(_chips(retired).size(), 1, "a retired page kept a band chip")
	assert_false(_keys(_block(retired, "kv")).has("SEAT"), "a retired page kept SEAT")
	assert_false(_keys(_block(retired, "kv")).has("TABLE"), "a retired page kept TABLE")
	var fallback_club := str(_clubs()[5])
	var fallback_manager := str(JobSeat.row(fallback_club).get("manager_id", ""))
	PLDatabase.execute("DELETE FROM manager WHERE manager_id = ?;", [fallback_manager])
	PLDatabase.invalidate_caches()
	var fallback := WikiManager.page(fallback_club)
	assert_eq(str(fallback.get("id", "")), fallback_club,
		"the snapshot fallback lost its club key")
	assert_eq(_chips(fallback).size(), 1, "the snapshot fallback kept a band chip")
	var fallback_keys := _keys(_block(fallback, "kv"))
	assert_false(fallback_keys.has("SEAT"), "the snapshot fallback kept SEAT")
	assert_false(fallback_keys.has("TABLE"), "the snapshot fallback kept TABLE")
	assert_false(fallback_keys.has("BOARD"), "the snapshot fallback kept BOARD")

var opened: Array = []
var pristine_ready := false


class FakeSignal extends RefCounted:
	var fired: Array = []
	func emit(value: String) -> void:
		fired.append(value)


class FakeScreen extends RefCounted:
	const MODE_JOBS := LeagueModes.MODE_JOBS
	const MODE_JOB := LeagueModes.MODE_JOB
	const MODE_JOB_PICK := LeagueModes.MODE_JOB_PICK
	const MODE_WIZARD := LeagueModes.MODE_WIZARD
	const MODE_LOAD := LeagueModes.MODE_LOAD
	const MODE_CUP_DRAW := LeagueModes.MODE_CUP_DRAW
	const MODE_HUB := LeagueModes.MODE_HUB
	const MODE_SYSTEM := LeagueModes.MODE_SYSTEM
	const MODE_INTEREST := LeagueModes.MODE_INTEREST
	const MODE_PLAYER_INTEREST := LeagueModes.MODE_PLAYER_INTEREST
	const MODE_STATS := LeagueModes.MODE_STATS
	const MODE_REPORT := LeagueModes.MODE_REPORT
	var sheets := LeagueSheets.new()
	var season: LeagueSeasonClock = null
	var mode := LeagueModes.MODE_JOBS
	var touch := false
	var ui_scale := 1.0
	var job_id := ""
	var job_pick_club := ""
	var job_view := ""
	var state := LeagueUiState.new()
	var nav := LeagueNavStack.new()
	var panel := LeaguePanel.new()
	var body = null
	var focus := LeagueFieldFocus.new()
	var delete := LeagueDelete.new()
	var deal_id := ""
	var war_id := ""
	var market_view := ""
	var manager_requests := FakeSignal.new()
	var pages = null
	var refreshes := 0
	func _init(owner: LeagueSeasonClock) -> void:
		season = owner
		pages = self
	func design_vp() -> Vector2:
		return Vector2(1600, 900)
	func current_view() -> Dictionary:
		return JobView.pick(self)
	func refresh() -> void:
		refreshes += 1
	func push_page() -> void:
		nav.push(LeagueNavStack.snapshot(self))
	func close() -> void:
		pass
	func show_report(_fixture_id: String) -> void:
		pass
	func show_roundup(_reports: Array) -> void:
		pass
	func open_season(_target: LeagueSeasonClock, _show_podium: bool = false) -> void:
		pass
	func delete_confirm_open() -> bool:
		return false
	var manager_requested:
		get:
			return manager_requests


func before_all() -> void:
	JobsConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonClock.create("_jobs_ui_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the jobs UI pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	pristine_ready = true


func after_all() -> void:
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeasonClock).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonClock:
	assert_true(pristine_ready, "the jobs UI pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fake(season: LeagueSeasonClock) -> FakeScreen:
	return FakeScreen.new(season)


func _club(season: LeagueSeasonClock, index: int) -> String:
	return str(PLRepositoryDoors.shared().club_ids(str(season.save.actives[0]))[index])


func _kinds(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		out[str(item["kind"])] = true
	return out


func test_the_jobs_sheet_lays_every_band_at_both_widths() -> void:
	var season := _fresh("hub_layout")
	var fake := _fake(season)
	JobAppoint.sack(season.save, _club(season, 0), season.save.current_date(), "performance")
	var view := JobView.hub(fake)
	assert_false((view.get("vacancies", []) as Array).is_empty(), "the hub lost the vacancy")
	assert_false((view.get("shortlists", []) as Array).is_empty(), "the hub lost the shortlist")
	assert_false((view.get("unemployed", []) as Array).is_empty(), "the hub lost the pool")
	assert_false((view.get("contracts", []) as Array).is_empty(), "the hub lost the contracts")
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobsSheet.new().layout(vp, view)
		var kinds := _kinds(items)
		assert_true(kinds.has("market_row"), "the hub lost its rows at %s" % vp)
		assert_true(kinds.has("caption"), "the hub lost its captions at %s" % vp)
		assert_true(kinds.has("button"), "the hub lost its appoint door at %s" % vp)
		assert_true(kinds.has("note"), "the hub lost its empty-state notes at %s" % vp)


func test_the_hub_offers_a_vacancy_picker() -> void:
	var season := _fresh("hub_doors")
	var fake := _fake(season)
	var club_id := _club(season, 13)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var view := JobView.hub(fake)
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobsSheet.new().layout(vp, view)
		var picks := 0
		for item in items:
			if str(item["id"]) == "jpick:%s" % club_id:
				picks += 1
		assert_gte(picks, 1, "the vacancy offers no APPOINT… picker at %s" % vp)
	assert_true(LeagueJobDoors.press(fake, "jpick:%s" % club_id),
		"the APPOINT… door lost its press")
	assert_eq(fake.mode, LeagueModes.MODE_JOB_PICK, "the picker did not open")
	assert_eq(fake.job_pick_club, club_id, "the picker opened another club")


func test_the_rumour_rows_offer_a_one_tap_appoint() -> void:
	var season := _fresh("rumour_appoint")
	var fake := _fake(season)
	var club_id := _club(season, 14)
	var sacked := str(JobSeat.row(club_id).get("manager_id", ""))
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var view := JobView.hub(fake)
	var rumours: Array = view.get("rumours", [])
	assert_false(rumours.is_empty(), "the sack wrote no rumour")
	var items: Array = LeagueJobsSheet.new().layout(DESK, view)
	var found := false
	for item in items:
		if str(item["id"]) == "jappoint:%s:%s" % [club_id, sacked]:
			found = true
	assert_true(found, "the rumour row offers no one-tap APPOINT")
	assert_true(LeagueJobDoors.press(fake, "jappoint:%s:%s" % [club_id, sacked]),
		"the rumour APPOINT door lost its press")
	assert_eq(str(JobSeat.row(club_id).get("manager_id", "")), sacked,
		"the one-tap APPOINT did not seat the sacked man")


func test_the_picker_filter_takes_focus_and_text() -> void:
	var season := _fresh("picker_focus")
	var fake := _fake(season)
	var club_id := _club(season, 16)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	fake.mode = LeagueModes.MODE_JOB_PICK
	fake.job_pick_club = club_id
	var rect := LeagueFieldFocus.field_rect(fake, LeagueFieldFocus.JOB_FILTER)
	assert_gt(rect.size.y, 0.0, "the picker filter has no rect to take focus on")
	LeagueFieldFocus.press(fake, LeagueFieldFocus.JOB_FILTER)
	assert_eq(str(fake.focus.kind), LeagueFieldFocus.JOB_FILTER,
		"the filter did not take focus")
	assert_true(LeagueDoors.text_key(fake, 0, "A".unicode_at(0)),
		"the picker did not take a typed letter")
	assert_eq(fake.state.job_query, "a", "the typed letter did not reach the filter")
	assert_true(LeagueDoors.key(fake, KEY_BACKSPACE),
		"the picker did not take a backspace")
	assert_eq(fake.state.job_query, "", "the backspace did not reach the filter")
	fake.mode = LeagueModes.MODE_JOBS
	assert_eq(LeagueFieldFocus.field_rect(fake, LeagueFieldFocus.JOB_FILTER), Rect2(),
		"the filter kept a rect outside the picker")


func test_the_picker_survives_a_nav_snapshot() -> void:
	var season := _fresh("picker_nav")
	var fake := _fake(season)
	var club_id := _club(season, 17)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	fake.job_pick_club = club_id
	fake.state.job_query = "abc"
	var entry := LeagueNavStack.snapshot(fake)
	fake.job_pick_club = ""
	fake.state.job_query = ""
	LeagueNavStack.restore(fake, entry)
	assert_eq(fake.job_pick_club, club_id, "BACK forgot the picker's club")
	assert_eq(fake.state.job_query, "abc", "BACK forgot the picker's filter")


func test_the_picker_lists_pool_shortlist_and_employed_and_filters() -> void:
	var season := _fresh("picker")
	var fake := _fake(season)
	var club_id := _club(season, 15)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	fake.job_pick_club = club_id
	var view := JobView.pick(fake)
	assert_eq(str(view.get("club_id", "")), club_id, "the picker lost its club")
	assert_false((view.get("unemployed", []) as Array).is_empty(),
		"the picker lost the unemployed pool")
	assert_false((view.get("shortlist", []) as Array).is_empty(), "the picker lost the shortlist")
	assert_false((view.get("employed", []) as Array).is_empty(),
		"the picker lost the employed set")
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobPickSheet.new().layout(vp, view)
		var kinds := _kinds(items)
		assert_true(kinds.has("field"), "the picker lost its filter at %s" % vp)
		assert_true(kinds.has("market_row"), "the picker lost its rows at %s" % vp)
		var appoints := 0
		for item in items:
			if str(item["id"]).begins_with("jappoint:"):
				appoints += 1
		assert_gte(appoints, 3, "the picker offers too few APPOINT doors at %s" % vp)
	var owner := ""
	for row in view.get("employed", []):
		owner = str((row as Dictionary).get("manager_id", ""))
		break
	assert_ne(owner, "", "no employed manager is listed")
	fake.state.job_query = str(JobView.manager_name(owner)).substr(0, 6).to_lower()
	var filtered := JobView.pick(fake)
	var kept := false
	for row in filtered.get("employed", []):
		if str((row as Dictionary).get("manager_id", "")) == owner:
			kept = true
	assert_true(kept, "the filter dropped the manager it typed")
	assert_true((filtered.get("employed", []) as Array).size()
		< (view.get("employed", []) as Array).size(), "the filter kept every employed man")


func test_the_jobs_sheet_names_empty_bands() -> void:
	var season := _fresh("hub_empty")
	var view := JobView.hub(_fake(season))
	view["vacancies"] = []
	view["shortlists"] = []
	view["contracts"] = []
	view["unemployed"] = []
	view["rumours"] = []
	view["moves"] = []
	view["feed"] = []
	var items: Array = LeagueJobsSheet.new().layout(DESK, view)
	var notes := 0
	for item in items:
		if str(item["kind"]) == "note":
			notes += 1
	assert_gte(notes, 6, "the empty hub did not name its empty bands")


func test_the_job_inspector_lays_terms_candidates_and_timeline() -> void:
	var season := _fresh("inspector")
	var club_id := _club(season, 1)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var fake := _fake(season)
	fake.job_id = JobView.episode_for(club_id)
	var view := JobView.episode(fake)
	assert_false(bool(view.get("empty", true)), "the inspector did not open")
	assert_true(bool(view.get("searching", false)), "the inspector is not searching")
	var items: Array = LeagueJobSheet.new().layout(DESK, view)
	var kinds := _kinds(items)
	for want in ["title", "note", "caption", "term", "button"]:
		assert_true(kinds.has(want), "the inspector lost its %s block" % want)
	var appoints := 0
	var blocks := 0
	for item in items:
		if str(item["id"]).begins_with("jappoint:"):
			appoints += 1
		if str(item["id"]).begins_with("jblock:"):
			blocks += 1
	assert_gte(appoints, 1, "the inspector offers no APPOINT door")
	assert_gte(blocks, 1, "the inspector offers no BLOCK door")
	var phone: Array = LeagueJobSheet.new().layout(PHONE, view)
	assert_true(_kinds(phone).has("button"), "the phone inspector lost its doors")


func test_the_inspector_of_a_seated_club_offers_a_sack_door() -> void:
	var season := _fresh("seated_inspector")
	var fake := _fake(season)
	var club_id := _club(season, 2)
	var date := season.save.current_date()
	JobAppoint.sack(season.save, club_id, date, "performance")
	var caretaker := str(JobSeat.row(club_id).get("caretaker_id", ""))
	JobAppoint.promote_caretaker(season.save, club_id, date)
	fake.job_id = JobView.episode_for(club_id)
	var view := JobView.episode(fake)
	assert_true(bool(view.get("seated", false)), "the inspector is not seated after promotion")
	assert_eq(str(view.get("club_id", "")), club_id, "the inspector opened another club")
	assert_ne(caretaker, "", "the vacancy minted no caretaker")
	var items: Array = LeagueJobSheet.new().layout(DESK, view)
	var sacked := false
	for item in items:
		if str(item["id"]).begins_with("jsack:"):
			sacked = true
	assert_true(sacked, "a seated inspector offers no SACK door")


func test_the_doors_sack_appoint_promote_and_block() -> void:
	var season := _fresh("doors")
	var fake := _fake(season)
	var club_id := _club(season, 3)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var caretaker := str(JobSeat.row(club_id).get("caretaker_id", ""))
	assert_true(LeagueJobDoors.press(fake, "jsack:%s" % club_id), "the SACK door lost its press")
	assert_true(LeagueJobDoors.press(fake, "jpromote:%s" % club_id), "the promote door lost its press")
	assert_eq(str(JobSeat.row(club_id).get("manager_id", "")), caretaker,
		"the promote door did not seat the caretaker")
	var pick := JobSearch.pick_top(_club(season, 4), season.save.current_date())
	JobAppoint.sack(season.save, _club(season, 4), season.save.current_date(), "performance")
	var target := str(pick.get("manager_id", ""))
	assert_ne(target, "", "the search drew no candidate")
	assert_true(LeagueJobDoors.press(fake, "jblock:%s:%s" % [_club(season, 4), target]),
		"the BLOCK door lost its press")
	assert_true(JobAppoint.blocked(_club(season, 4), target), "the BLOCK door wrote nothing")
	assert_true(LeagueJobDoors.press(fake, "junblock:%s:%s" % [_club(season, 4), target]),
		"the UNBLOCK door lost its press")
	assert_false(JobAppoint.blocked(_club(season, 4), target), "the UNBLOCK door left the block")
	assert_true(LeagueJobDoors.press(fake, "jappoint:%s:%s" % [_club(season, 4), target]),
		"the APPOINT door lost its press")
	assert_eq(str(JobSeat.row(_club(season, 4)).get("manager_id", "")), target,
		"the APPOINT door seated the wrong man")


func test_the_job_door_opens_the_inspector_and_the_news_door() -> void:
	var season := _fresh("open_doors")
	var fake := _fake(season)
	var club_id := _club(season, 5)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var episode := JobView.episode_for(club_id)
	assert_true(LeagueJobDoors.press(fake, "job:%s" % episode), "the job door did not press")
	assert_eq(fake.mode, LeagueModes.MODE_JOB, "the job door did not open the inspector")
	assert_eq(fake.job_id, episode, "the job door opened another episode")
	var news := PLDatabase.row("SELECT id FROM job_news ORDER BY id LIMIT 1;")
	assert_true(LeagueJobDoors.press(fake, "jobnews:%s" % str(news.get("id", ""))),
		"the news door did not press")
	assert_eq(fake.job_id, "N" + str(news.get("id", "")), "the news door opened another item")
	var manager_id := str(JobSeat.row(club_id).get("caretaker_id", ""))
	assert_true(LeagueJobDoors.press(fake, "jobman:%s" % manager_id),
		"the manager door did not press")
	assert_eq((fake.manager_requests.fired as Array)[0], manager_id,
		"the manager door emitted another id")
	assert_false(LeagueJobDoors.press(fake, "unknown:door"), "an unknown door answered")


func test_the_season_rail_reaches_the_jobs_hub() -> void:
	var season := _fresh("rail")
	var fake := _fake(season)
	var found := false
	for item in LeaguePanel.ITEMS:
		if str(item["id"]) == "nav:jobs":
			found = true
	assert_true(found, "the left panel has no JOBS row")
	LeaguePanelDoors.nav(fake, "jobs")
	assert_eq(fake.mode, LeagueModes.MODE_JOBS, "the panel did not open the hub")
	var club_id := _club(season, 6)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	LeagueJobDoors.press(fake, "job:%s" % JobView.episode_for(club_id))
	assert_eq(fake.mode, LeagueModes.MODE_JOB, "the hub did not open the inspector")
	LeagueDoors.back(fake)
	assert_eq(fake.mode, LeagueModes.MODE_JOBS, "BACK did not return to the hub")


func test_the_manager_page_follows_the_person_and_shows_career_and_spells() -> void:
	var season := _fresh("manager_page")
	var club_id := _club(season, 7)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var fx: Dictionary = season.record.fixtures.pending_upto(
		season.save.current_date())[0]
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	JobCareer.stamp(fixture_id, home, away)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE id = ?;", [fixture_id])
	JobCareer.accrue(fixture_id, home, away, 2, 1, "")
	assert_true(WikiModel.has_page(WikiModel.MANAGER, manager_id), "the manager has no page")
	var page := WikiManager.page(manager_id)
	assert_eq(str(page.get("page", "")), WikiModel.MANAGER, "the page is not a manager page")
	var sections: Array = []
	var tables := 0
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section":
			sections.append(str(block.get("text", "")))
		if str(block.get("k", "")) == "table":
			tables += 1
	assert_true(sections.has("CAREER"), "the page has no career block")
	assert_true(sections.has("SPELLS"), "the page has no spells block")
	assert_eq(tables, 1, "the page has no spell table")
	assert_eq(WikiModel.label(WikiModel.MANAGER, manager_id),
		str(JobPeople.manager(manager_id).get("name", "")), "the page crumb names another manager")


func test_the_manager_page_follows_a_move_to_a_new_club() -> void:
	var season := _fresh("follow_move")
	var source := _club(season, 8)
	var target := _club(season, 9)
	var manager_id := str(JobSeat.row(source).get("manager_id", ""))
	JobAppoint.sack(season.save, target, season.save.current_date(), "performance")
	JobAppoint.appoint(season.save, target, manager_id, season.save.current_date(), {"god": true})
	assert_eq(JobSeat.club_of(manager_id), target, "the manager did not move")
	var page := WikiManager.page(manager_id)
	assert_eq(str(page.get("id", "")), manager_id, "the page keyed by a club, not the man")
	var eyebrow := str(page.get("eyebrow", ""))
	assert_true(eyebrow.contains(str(WikiModel.repo().club(target).get("abbr", ""))),
		"the page eyebrow still names the old club")
	assert_eq(page.get("palette", {}), WikiClubPalette.from_club(WikiModel.repo().club(target)),
		"the moved manager should follow his new club palette")


func test_the_retired_and_unemployed_pages_render_without_inventing_stats() -> void:
	var season := _fresh("unseated_pages")
	var club_id := _club(season, 10)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var page := WikiManager.page(manager_id)
	assert_eq(str(page.get("id", "")), manager_id, "the free manager lost the page")
	assert_true(str(page.get("eyebrow", "")).contains("UNEMPLOYED"),
		"the free manager eyebrow is not UNEMPLOYED")
	JobPeople.set_status(manager_id, "retired", season.save.current_date())
	var retired := WikiManager.page(manager_id)
	assert_true(str(retired.get("eyebrow", "")).contains("RETIRED"),
		"the retired manager eyebrow is not RETIRED")


func test_the_club_page_shows_the_seat_or_the_vacancy() -> void:
	var season := _fresh("club_page")
	var club_id := _club(season, 11)
	var seated := WikiTeam.page(club_id)
	var chip := _first_chip(seated)
	assert_eq(str((chip.get("target", {}) as Dictionary).get("id", "")),
		str(JobSeat.row(club_id).get("manager_id", "")), "the club chip names no manager id")
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	PLDatabase.invalidate_caches()
	WikiModel.repo().invalidate()
	var vacant := WikiTeam.page(club_id)
	var caretaker_chip := _first_chip(vacant)
	assert_true(str(caretaker_chip.get("text", "")).contains("VACANT"),
		"the vacant club chip does not say VACANT")
	assert_eq(str((caretaker_chip.get("target", {}) as Dictionary).get("id", "")),
		str(JobSeat.row(club_id).get("caretaker_id", "")), "the vacancy chip names no caretaker")


func test_the_manager_page_falls_back_to_the_snapshot_profile() -> void:
	var season := _fresh("fallback_page")
	var club_id := _club(season, 12)
	PLDatabase.execute("DELETE FROM manager WHERE manager_id = ?;",
		[str(JobSeat.row(club_id).get("manager_id", ""))])
	PLDatabase.invalidate_caches()
	WikiModel.repo().invalidate()
	var page := WikiManager.page(club_id)
	assert_eq(str(page.get("page", "")), WikiModel.MANAGER, "the fallback page is not a manager page")
	assert_eq(str(page.get("id", "")), club_id, "the fallback page lost the club key")
	var kinds := {}
	for block in page.get("blocks", []):
		kinds[str(block.get("k", ""))] = true
	assert_true(kinds.has("bars") or kinds.has("note"), "the fallback page lost its persona row")
	assert_eq(page.get("palette", {}), WikiClubPalette.from_club(WikiModel.repo().club(club_id)),
		"the fallback page should match its club palette")
	assert_true(bool((page.get("palette", {}) as Dictionary).get("themed", false)),
		"the fallback page should be themed")


func test_the_jobs_module_reports_its_own_speed() -> void:
	var season := _fresh("speed")
	var started := Time.get_ticks_msec()
	JobView.hub(_fake(season))
	var elapsed := Time.get_ticks_msec() - started
	assert_lte(elapsed, 2000, "the hub read took %d ms" % elapsed)


func _first_chip(page: Dictionary) -> Dictionary:
	for block in page.get("blocks", []):
		if str(block.get("k", "")) != "chips":
			continue
		for chip in block.get("items", []):
			var target: Dictionary = (chip as Dictionary).get("target", {})
			if str(target.get("page", "")) == WikiModel.MANAGER:
				return chip
	return {}


func test_every_job_mode_builds_through_the_mode_table() -> void:
	var fake := _fake(_fresh("jobs_builders"))
	for mode in [LeagueModes.MODE_JOBS, LeagueModes.MODE_JOB,
			LeagueModes.MODE_JOB_PICK]:
		fake.mode = mode
		var view: Dictionary = LeagueView.build(fake)
		assert_false(view.is_empty(), "%s built no view" % mode)
		assert_eq(str(view.get("screen", "")), mode, "%s view named another mode" % mode)


func test_manager_palette_follows_seat_caretaker_and_unseated_states() -> void:
	var season := _fresh("manager_palette")
	var club_id := _club(season, 4)
	var date := str(season.save.current_date())
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var club_pal := WikiClubPalette.from_club(WikiModel.repo().club(club_id))
	var seated := WikiManager.page(manager_id)
	JobAppoint.sack(season.save, club_id, date, "performance")
	var caretaker_id := str(JobSeat.row(club_id).get("caretaker_id", ""))
	var caretaker := WikiManager.page(caretaker_id)
	var unemployed := WikiManager.page(manager_id)
	JobPeople.set_status(manager_id, "retired", date)
	var retired := WikiManager.page(manager_id)
	assert_eq(seated.get("palette", {}), club_pal, "seated manager should match his club palette")
	assert_true(bool((seated.get("palette", {}) as Dictionary).get("themed", false)),
		"seated manager should be themed")
	assert_eq(caretaker.get("palette", {}), club_pal, "caretaker should match the seated club palette")
	assert_true(bool((caretaker.get("palette", {}) as Dictionary).get("themed", false)),
		"caretaker should be themed")
	assert_eq(unemployed.get("palette", {}), WikiClubPalette.neutral(),
		"an unemployed manager should use the neutral palette")
	assert_false(bool((unemployed.get("palette", {}) as Dictionary).get("themed", true)),
		"an unemployed manager should not be themed")
	assert_eq(retired.get("palette", {}), WikiClubPalette.neutral(),
		"a retired manager should use the neutral palette")
	assert_false(bool((retired.get("palette", {}) as Dictionary).get("themed", true)),
		"a retired manager should not be themed")


func _jobs_grid_view(touch: bool) -> Dictionary:
	var clubs := _clubs()
	var vacancies: Array = []
	var pressure: Array = []
	var shortlists: Array = []
	var rumours: Array = []
	var moves: Array = []
	var contracts: Array = []
	var unemployed: Array = []
	var feed: Array = []
	for i in range(4):
		var club_id := str(clubs[i])
		vacancies.append({"club_id": club_id, "club_name": "Club %d" % i, "days": i + 1,
			"caretaker": "Caretaker", "episode": "ep%d" % i})
		pressure.append({"club_id": club_id, "club_name": "Club %d" % i,
			"manager_id": "M%d" % i, "manager_name": "Manager %d" % i,
			"position": 18, "target": 8, "band_label": "BRINK", "band_tone": "alert"})
		shortlists.append({"club_id": club_id, "club_name": "Club %d" % i,
			"manager_id": "SM%d" % i, "manager_name": "Candidate %d" % i,
			"fit": 0.8, "episode": "ep%d" % i})
		rumours.append({"id": "r%d" % i, "headline": "Rumour %d" % i,
			"kind": JobNews.SACK, "vacant": true, "club_id": club_id,
			"manager_id": "RM%d" % i})
		moves.append({"id": "mv%d" % i, "headline": "Move %d" % i, "kind": JobNews.APPOINT})
		contracts.append({"club_id": club_id, "club_name": "Club %d" % i,
			"manager_id": "CM%d" % i, "manager_name": "Manager %d" % i,
			"expires_on": "2028-06-30"})
		unemployed.append({"manager_id": "U%d" % i, "name": "Free %d" % i, "line": "REP 50"})
		feed.append({"id": "f%d" % i, "headline": "Feed %d" % i, "kind": JobNews.APPOINT})
	return {"date": "2026-08-20", "season_index": 0, "touch": touch,
		"vacancies": vacancies, "pressure": pressure, "shortlists": shortlists,
		"rumours": rumours, "moves": moves, "contracts": contracts,
		"unemployed": unemployed, "feed": feed, "count": 4}


func _inline_buttons(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		if str(item.get("kind", "")) == "button" \
				and (id.begins_with("jpick:") or id.begins_with("jappoint:")):
			out.append(item)
	return out


func test_the_jobs_grids_follow_the_responsive_grid_and_contain_their_controls() -> void:
	var season := _fresh("jobs_grid")
	assert_not_null(season, "the jobs grid fixture did not restore")
	var viewports := [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411)]
	var expected := [3, 2, 1]
	var captions := ["VACANCIES", "UNDER PRESSURE", "SHORTLISTS", "RUMOURS", "MOVES",
		"CONTRACTS", "UNEMPLOYED", "OPEN FEED"]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var per_density: Array = []
		for v in range(viewports.size()):
			var vp: Vector2 = viewports[v]
			var touch := vp.x < 980.0
			var tag := "at %s density %s" % [str(vp), str(density)]
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			var gutter := float(grid["gutter"])
			assert_eq(cols, expected[v], "the jobs grid chose wrong columns %s" % tag)
			var items := LeagueJobsSheet.new().layout(vp, _jobs_grid_view(touch))
			var buttons := _inline_buttons(items)
			var other: Array = []
			for item in items:
				if str(item.get("id", "")).begins_with("club:") \
						or str(item.get("id", "")).begins_with("manager:"):
					other.append(item)
			var signature: Array = []
			for caption in captions:
				var band := _band_items(items, caption)
				assert_eq(band.size(), 4, "the %s band lost rows %s" % [caption, tag])
				for i in range(band.size()):
					var rect: Rect2 = (band[i] as Dictionary)["rect"]
					assert_almost_eq(rect.size.x, cell_w, 0.01,
						"a %s cell width drifted %s" % [caption, tag])
					assert_almost_eq(rect.position.x,
						TestUiGridProbe.cell_x(i % cols, cols, cell_w), 0.01,
						"a %s cell left its column %s" % [caption, tag])
					assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
						"a %s cell ran past the margin %s" % [caption, tag])
					if touch:
						assert_gte(rect.size.y, 44.0,
							"a %s touch row is under 44 %s" % [caption, tag])
				for a in range(band.size()):
					for b in range(a + 1, band.size()):
						assert_false(((band[a] as Dictionary)["rect"] as Rect2).intersects(
							(band[b] as Dictionary)["rect"] as Rect2),
							"two %s cells overlap %s" % [caption, tag])
				signature.append(cols)
				signature.append(cell_w)
				signature.append(((band[0] as Dictionary)["rect"] as Rect2).position.x)
			for b in buttons:
				var br: Rect2 = (b as Dictionary)["rect"]
				var host: Dictionary = {}
				for raw in items:
					var item: Dictionary = raw
					if str(item.get("kind", "")) != "market_row":
						continue
					var rr: Rect2 = item["rect"]
					if rr.encloses(br):
						host = item
						break
				assert_false(host.is_empty(), "an inline button left its cell %s" % tag)
				if not host.is_empty():
					var hr: Rect2 = host["rect"]
					assert_almost_eq(br.position.y + br.size.y * 0.5,
						hr.position.y + hr.size.y * 0.5, 0.01,
						"an inline button is not vertically centred %s" % tag)
					if touch:
						assert_gte(br.size.y, 44.0, "a touch button is under 44 %s" % tag)
			for item in other:
				var er: Rect2 = (item as Dictionary)["rect"]
				var host: Dictionary = {}
				for raw in items:
					var row: Dictionary = raw
					if str(row.get("kind", "")) != "market_row":
						continue
					if (row["rect"] as Rect2).encloses(er):
						host = row
						break
				assert_false(host.is_empty(), "an entity overlay left its cell %s" % tag)
				if host.is_empty():
					continue
				var hr: Rect2 = host["rect"]
				assert_gte(er.position.x, hr.position.x - 0.01,
					"an entity overlay slipped left of its cell %s" % tag)
				for b in buttons:
					assert_lte(er.intersection((b as Dictionary)["rect"] as Rect2).get_area(),
						0.01, "an entity overlay %s %s overlaps inline button %s %s %s" % [
							str(item.get("id", "")), str(er), str(b.get("id", "")),
							str(b.get("rect")), tag])
			signature.append(buttons.size())
			per_density.append(signature)
		seen.append(per_density)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the jobs grid moved with display density")


func test_the_appoint_picker_grids_rows_and_lifts_the_filter_on_touch() -> void:
	var season := _fresh("picker_grid")
	assert_not_null(season, "the picker grid fixture did not restore")
	var clubs := _clubs()
	var club_id := str(clubs[0])
	var make_rows := func(tag: String) -> Array:
		var rows: Array = []
		for i in range(4):
			rows.append({"manager_id": "%s%d" % [tag, i], "name": "Manager %d" % i,
				"club_name": "Club %d" % i, "fit": 0.8})
		return rows
	var view := {"date": "2026-08-20", "touch": true, "club_id": club_id,
		"club_name": "Club Zero", "query": "",
		"shortlist": make_rows.call("S"), "unemployed": make_rows.call("U"),
		"employed": make_rows.call("E")}
	for entry in [[Vector2(1600, 900), false, 3], [Vector2(1280, 720), false, 2],
			[Vector2(913, 411), true, 1]]:
		var vp: Vector2 = entry[0]
		var touch := bool(entry[1])
		var tag := "at %s touch %s" % [str(vp), str(touch)]
		var grid := TestUiGridProbe.layout(vp)
		var cols := int(entry[2])
		var cell_w := float(grid["cell_w"])
		var v := view.duplicate(true)
		v["touch"] = touch
		var items := LeagueJobPickSheet.new().layout(vp, v)
		var field: Dictionary = {}
		var bands: Array = []
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("id", "")) == "jobpick:filter":
				field = item
			if str(item.get("kind", "")) == "market_row":
				bands.append(item)
		assert_false(field.is_empty(), "the picker lost its filter %s" % tag)
		var fr: Rect2 = field["rect"]
		assert_almost_eq(fr.position.x, 24.0, 0.01, "the filter left the margin %s" % tag)
		assert_almost_eq(fr.size.x, vp.x - 48.0, 0.01, "the filter is not full width %s" % tag)
		if touch:
			assert_gte(fr.size.y, 44.0, "the touch filter is under 44 %s" % tag)
		assert_eq(bands.size(), 12, "the picker lost a row %s" % tag)
		for i in range(bands.size()):
			var rect: Rect2 = (bands[i] as Dictionary)["rect"]
			assert_almost_eq(rect.size.x, cell_w, 0.01,
				"a picker cell width drifted %s" % tag)
			assert_almost_eq(rect.position.x,
				TestUiGridProbe.cell_x(i % 4 % cols, cols, cell_w), 0.01,
				"a picker cell left its column %s" % tag)
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
				"a picker cell ran past the margin %s" % tag)


func test_the_club_tactical_bars_carry_tags_and_the_seated_manager() -> void:
	var season := _fresh("club_tactical_bars")
	var club_id := _club(season, 11)
	var page := WikiTeam.page(club_id)
	var bars := _block(page, "bars")
	assert_eq(bars.size(), 8, "the club page lost a tactical bar")
	for raw in bars:
		var item: Dictionary = raw
		assert_true(item.has("slot_key") and item.has("detail")
			and item.has("tag"), "a tactical bar lost its drawer data")
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var manager := JobPeople.manager(manager_id)
	var press: Dictionary = bars[2]
	assert_true(str(press["detail"]).contains("Press reach:"),
		"the seated club bar lost its press note")
	assert_false(str(press["detail"]).contains("Manager (%s)"
		% str(manager.get("name", ""))),
		"the manager row overrode a press trigger it does not store")
	assert_eq(str(press["slot_key"]), "club:style_press", "the press slot key drifted")
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	PLDatabase.invalidate_caches()
	WikiModel.repo().invalidate()
	var vacant_bars := _block(WikiTeam.page(club_id), "bars")
	assert_eq(vacant_bars.size(), 8, "the vacant club kept its bars")
	var seat := JobSeat.row(club_id)
	if str(seat.get("caretaker_id", "")) == "":
		assert_false(str((vacant_bars[2] as Dictionary)["detail"]).contains("Manager ("),
			"a vacant club claimed a manager press trigger")


func test_the_manager_temperament_bars_carry_live_drawer_copy() -> void:
	var season := _fresh("manager_temperament_bars")
	var club_id := _club(season, 11)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var page := WikiManager.page(manager_id)
	var bars := _block(page, "bars")
	assert_eq(bars.size(), 5, "the manager page lost a temperament bar")
	var profile := JobPersona.for_manager(manager_id)
	for i in range(bars.size()):
		var item: Dictionary = bars[i]
		var pair: Array = WikiManager.CHARACTER_LABELS[i]
		var key := str(pair[0])
		assert_eq(str(item["slot_key"]), "manager:" + key,
			"the %s slot key drifted" % key)
		assert_eq(str(item["tag"]), ManagerProfileCopy.tag(key,
			float(item["value"])).to_upper(), "the %s tag drifted" % key)
		assert_eq(str(item["detail"]),
			ManagerProfileCopy.encyclopedia_note(key, profile),
			"the %s drawer copy drifted" % key)
	var patience: Dictionary = bars[3]
	assert_true(str(patience["detail"]).contains(
		"(now %d min)." % ManagerProfileCopy.patience_minutes(profile)),
		"the patience bar lost its live minutes")
