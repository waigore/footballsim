extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_league_reason")
var CACHE_DIR := TestScratch.dir("cache_league_reason")
const SEED := 1639

var pristine := ""
var opened: Array = []


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("Reason", "generated", "", SEED)
	assert_not_null(built, "the reason pristine was not created")
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine = ""
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _followed(season: LeagueSeason) -> String:
	var today := str(season.save.current_date())
	var club := str(PLDatabase.row(
		"SELECT home_club_id FROM league_fixture WHERE kickoff = ? ORDER BY id LIMIT 1;",
		[today]).get("home_club_id", ""))
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	return club


func _fake(season: LeagueSeason, mode: String) -> FakeReasonScreen:
	var fake := FakeReasonScreen.new()
	fake.season = season
	fake.mode = mode
	return fake


func test_the_band_hides_without_auto_advance_or_a_shortlist() -> void:
	var season := _fresh("hidden")
	var fake := _fake(season, LeagueModes.MODE_HUB)
	assert_false(bool(LeagueReason.build(fake).get("visible", false)),
		"the band showed with no shortlist")
	_followed(season)
	assert_true(bool(LeagueReason.build(fake).get("visible", false)),
		"the band hid with Auto advance active")
	LeagueInterest.set_auto_advance(season.save, false)
	assert_false(bool(LeagueReason.build(fake).get("visible", false)),
		"the band showed with Auto advance off")
	fake.mode = LeagueModes.MODE_TABLE
	LeagueInterest.set_auto_advance(season.save, true)
	assert_false(bool(LeagueReason.build(fake).get("visible", false)),
		"the band showed on a screen it does not own")


func test_the_hub_band_names_the_followed_fixture_club() -> void:
	var season := _fresh("hub")
	var club := _followed(season)
	var data := LeagueReason.build(_fake(season, LeagueModes.MODE_HUB))
	assert_true(bool(data.get("visible", false)), "the hub band hid")
	var found := false
	for row in data.get("rows", []):
		if str((row as Dictionary).get("club_id", "")) == club:
			found = true
			assert_true(str((row as Dictionary).get("text", "")).contains("fixtures"),
				"the hub reason named another cause")
	assert_true(found, "the hub band dropped the followed club")


func test_a_stop_notice_wins_and_is_truthful() -> void:
	var season := _fresh("stop")
	_followed(season)
	var fake := _fake(season, LeagueModes.MODE_HUB)
	fake.state.advance_notice = "STOPPED AT 20/AUG/2026"
	var data := LeagueReason.build(fake)
	assert_true((data.get("rows", []) as Array).is_empty(),
		"a stopped band still listed club reasons")
	var text := " ".join(PackedStringArray(data.get("lines", [])))
	assert_true(text.contains("stopped Auto advance"), "the stopped band lost its reason")
	assert_true(text.contains("CONTINUE"), "the stopped band lost the continue hint")


func test_the_news_band_groups_events_by_club() -> void:
	var season := _fresh("news")
	var club := _followed(season)
	var date := str(season.save.current_date())
	LeagueInterestEvent.capture_injury(season.save, date, club,
		str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? LIMIT 1;", [club])
			.get("id", "")), "muscle", 14, "")
	var data := LeagueReason.build(_fake(season, LeagueScreen.MODE_INTEREST_NEWS))
	var found := false
	for row in data.get("rows", []):
		if str((row as Dictionary).get("club_id", "")) == club:
			found = true
	assert_true(found, "the news band dropped the followed club")


func test_the_transfers_band_falls_back_truthfully() -> void:
	var season := _fresh("manual")
	var club := _followed(season)
	var data := LeagueReason.build(_fake(season, LeagueModes.MODE_TRANSFERS))
	var text := " ".join(PackedStringArray(data.get("lines", [])))
	assert_true(text.contains("manually"), "the manual fallback lost its wording")
	var found := false
	for row in data.get("rows", []):
		if str((row as Dictionary).get("club_id", "")) == club:
			found = true
	assert_true(found, "the manual fallback dropped the followed club")


func test_the_layer_toggles_and_exposes_club_links() -> void:
	var season := _fresh("layer")
	var club := _followed(season)
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	screen.get_meta("reason_layer")._process(0.3)
	assert_true(screen.get_meta("reason_layer").visible, "the layer did not show on the hub")
	var pill: Rect2 = screen.get_meta("reason_layer").pill_rect
	assert_true(pill.size.x > 0.0, "the pill drew no hit area")
	assert_eq(screen.button_at(pill.get_center()), "reason:toggle",
		"the pill did not answer its press")
	screen.click("reason:toggle")
	assert_true(bool(screen.get_meta("reason_open", false)), "the pill did not open the tray")
	assert_true(screen.get_meta("reason_layer").visible, "the open tray hid the band")
	var hit := ""
	for zone in screen.get_meta("reason_layer")._zones:
		if str((zone as Dictionary).get("id", "")) == "club:" + club:
			hit = screen.get_meta("reason_layer").hit(((zone as Dictionary)["rect"] as Rect2).get_center())
	assert_eq(hit, "club:" + club, "the club name is not a clickable door")
	screen.queue_free()


class FakeReasonScreen:
	var state := LeagueUiState.new()
	var season: LeagueSeason = null
	var mode := "hub"
	var touch := false
