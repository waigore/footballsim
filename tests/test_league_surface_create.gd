extends GdToolsTest


var rig: TestLeagueSurfaceCreateRig = null


func before_all() -> void:
	rig = TestLeagueSurfaceCreateRig.new(self,
		TestScratch.dir("saves_test_league_surface_create"),
		TestScratch.dir("cache_test_league_surface_create"))
	assert_true(rig.boot(), "the league surface pristine was not created")


func before_each() -> void:
	assert_true(rig.begin(), "the league surface pristine did not reopen")


func after_each() -> void:
	rig.cleanup_each()


func after_all() -> void:
	rig.cleanup_all()


func test_create_season_asks_before_a_taken_name_is_overwritten() -> void:
	var target := rig.legacy_named("Overwrite Target")
	assert_true(target != "", "the legacy copy was not written")
	var before := LeagueSaveCatalog.list().size()
	rig.screen.season = null
	rig.screen.pages.open_wizard()
	rig.screen.state.wizard["name"] = "Overwrite Target"
	rig.screen.refresh()
	rig.press_create()
	assert_true(rig.screen.overwrite.is_open(), "CREATE took a taken name without asking")
	assert_false(rig.screen.busy, "CREATE started before the answer")
	assert_eq(rig.screen.mode, rig.mode_wizard(), "the question left the wizard")
	rig.screen.click("overwrite_no")
	assert_false(rig.screen.overwrite.is_open(), "CANCEL left the question up")
	assert_eq(rig.screen.mode, rig.mode_wizard(), "CANCEL left the wizard")
	assert_eq(LeagueSaveCatalog.list().size(), before, "CANCEL wrote something")
	assert_true(LeagueSaveCatalog.find_by_name("Overwrite Target").has(target),
		"CANCEL removed the old save")
	rig.press_create()
	assert_true(rig.screen.overwrite.is_open(), "the second CREATE did not ask")
	rig.screen.click("overwrite_yes")
	LeagueBusy.run_to_end(rig.screen)
	if rig.screen.mode == "setup":
		rig.screen.click("setup:skip")
	assert_false(rig.screen.overwrite.is_open(), "the answer left the question up")
	assert_eq(rig.screen.mode, rig.mode_hub(), "the confirmed CREATE did not open a season")
	rig.opened.append(rig.screen.season)
	assert_eq(LeagueSaveCatalog.find_by_name("Overwrite Target").size(), 1,
		"two saves share one display name after the overwrite")
	assert_false(LeagueSaveCatalog.find_by_name("Overwrite Target").has(target),
		"the old save survived the overwrite")
