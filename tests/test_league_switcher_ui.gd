extends GdToolsTest


const SEED := 9902
const PRISTINE := "_pristine.sqlite"

var SAVE_DIR := TestScratch.dir("saves_league_switcher_ui")
var CACHE_DIR := TestScratch.dir("cache_league_switcher_ui")
var screens: Array = []


func before_all() -> void:
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	var built = LeagueSeason.create("Switcher UI", "generated", "", SEED, ["PL", "LL"])
	assert_not_null(built, "the switcher UI save could not be created")
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id = 'LL';")
	built.save.reload()
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for raw in screens:
		if not is_instance_valid(raw):
			continue
		var screen: Control = raw
		if screen.season != null:
			screen.season.close()
		screen.queue_free()
	screens.clear()
	LeagueSeasonCore.active = null
	LeagueSaveBoot.close()
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	TestScratch.clear(SAVE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fresh(name: String) -> Array:
	var season = TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "the switcher UI save did not restore: %s" % name)
	var screen := LeagueScreen.new()
	add_child(screen)
	screens.append(screen)
	screen.ui_scale = 1.0
	screen.pages.open_season(season)
	return [screen, season]


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func test_tables_offer_full_first_tabs_filters_and_fast_notice() -> void:
	var pair := _fresh("table_tabs")
	var screen: Control = pair[0]
	LeagueDoors.open_table(screen)
	var view: Dictionary = screen.current_view()
	var comps: Array = view["competitions"]
	assert_eq(comps.map(func(comp): return str(comp["id"])), ["PL", "LL"],
		"the table tabs did not list the leagues in save order")
	assert_eq(comps.map(func(comp): return str(comp["detail"])), ["full", "fast"],
		"the competitions lost their detail fields")
	var ids: Array = []
	for item in screen.buttons:
		ids.append(str(item.get("id", "")))
	for id in ["tbl:filter:all", "tbl:filter:full", "tbl:filter:fast",
			"tbl:league:PL", "tbl:league:LL", "detail:open"]:
		assert_true(ids.has(id), "the tables screen lost %s" % id)
	var fast_tab := _item(screen.buttons, "tbl:league:LL")
	assert_true(str(fast_tab.get("label", "")).ends_with(" · FAST"),
		"the fast tab lost its FAST tag")
	screen.click("tbl:filter:fast")
	assert_eq(screen.sheets.book.table.league_tab, "LL",
		"the FAST filter did not switch to the fast league")
	view = screen.current_view()
	assert_eq(str(view.get("detail", "")), "fast", "the table did not read the fast detail")
	assert_true(bool(view.get("fast_notice", false)), "the fast table lost its notice flag")
	screen.sheets.book.table.layout(screen.design_vp(), view)
	assert_true(str(view.get("notice", "")).begins_with("FAST SIM ·"),
		"the fast table lost its notice")


func test_hub_filters_scope_full_first_and_auto_full() -> void:
	var plan := [
		{"id": "f1", "competition_id": "LL", "detail": "fast", "auto_full": false,
			"watched": 0, "home_club_id": "A", "away_club_id": "B"},
		{"id": "f2", "competition_id": "PL", "detail": "full", "auto_full": false,
			"watched": 0, "home_club_id": "C", "away_club_id": "D"},
		{"id": "f3", "competition_id": "LL", "detail": "fast", "auto_full": true,
			"watched": 1, "home_club_id": "E", "away_club_id": "F"},
		{"id": "f4", "competition_id": "BSA", "detail": "fast", "auto_full": true,
			"watched": 0, "home_club_id": "G", "away_club_id": "H"},
	]
	var view := {"filters": {"league": "", "interest": false}, "scope": "", "interests": []}
	var flags := LeagueHubFilters.flags(view, plan)
	assert_eq(flags["comps"], ["PL", "LL", "BSA"],
		"the hub chips did not pin Full first")
	assert_eq(str(flags["scope"]), "full", "a mixed day did not default to FULL")
	var shown := LeagueHubFilters.shown(plan, flags)
	assert_eq(shown.map(func(fx): return str(fx["id"])), ["f2", "f3", "f4"],
		"the FULL scope did not keep auto-Full fast fixtures")
	var strip := LeagueHubFilters.strip(Vector2(1600, 900), flags, plan, false, 58.0, 0.0)
	var ids: Array = []
	for item in strip["items"]:
		ids.append(str((item as Dictionary).get("id", "")))
	assert_true(ids.has("hubscope:full") and ids.has("hubscope:all"),
		"the scope chips went missing")
	view["scope"] = "all"
	flags = LeagueHubFilters.flags(view, plan)
	assert_eq(LeagueHubFilters.shown(plan, flags).size(), 4,
		"ALL did not restore the fast fixtures")
	assert_eq(LeaguePlanSheet.auto_tag(plan[2]), "FULL · WATCH",
		"a watched fast tie lost its tag")
	assert_eq(LeaguePlanSheet.auto_tag(plan[3]), "FULL · FOLLOWED",
		"a followed fast tie lost its tag")
	assert_eq(LeaguePlanSheet.auto_tag(plan[0]), "", "a plain fast tie grew a tag")
	var items: Array = LeaguePlanSheet.layout(plan, {}, 24.0, 1576.0, 80.0, false,
		Vector2(1600, 900))
	var fast_head := false
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "league_head" \
				and str((item as Dictionary).get("competition", "")) == "LL":
			assert_true(bool((item as Dictionary).get("fast", false)),
				"a fast competition head lost its FAST flag")
			fast_head = true
	assert_true(fast_head, "the plan layout lost the La Liga head")
