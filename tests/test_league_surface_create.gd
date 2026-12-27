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
	var before := rig.catalog_size()
	rig.open_wizard("Overwrite Target")
	rig.press_create()
	assert_true(rig.overwrite_open(), "CREATE took a taken name without asking")
	assert_false(rig.busy(), "CREATE started before the answer")
	assert_eq(rig.mode(), rig.mode_wizard(), "the question left the wizard")
	rig.click("overwrite_no")
	assert_false(rig.overwrite_open(), "CANCEL left the question up")
	assert_eq(rig.mode(), rig.mode_wizard(), "CANCEL left the wizard")
	assert_eq(rig.catalog_size(), before, "CANCEL wrote something")
	assert_true(rig.catalog_has("Overwrite Target", target), "CANCEL removed the old save")
	rig.press_create()
	assert_true(rig.overwrite_open(), "the second CREATE did not ask")
	rig.click("overwrite_yes")
	rig.resolve_busy()
	if rig.mode() == "setup":
		rig.click("setup:skip")
	assert_false(rig.overwrite_open(), "the answer left the question up")
	assert_eq(rig.mode(), rig.mode_hub(), "the confirmed CREATE did not open a season")
	rig.track_screen_season()
	assert_eq(rig.catalog_count("Overwrite Target"), 1,
		"two saves share one display name after the overwrite")
	assert_false(rig.catalog_has("Overwrite Target", target), "the old save survived the overwrite")
