extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_custom_league_rules")


func before_all() -> void:
	TestScratch.clear(CACHE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	TestScratch.release(CACHE_DIR)
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.invalidate_caches()
	TestCustomCompetitionFixture.teardown()


func test_an_attached_custom_league_installs_into_a_new_save() -> void:
	TestCustomCompetitionFixture.setup()
	assert_eq(CustomCompetitionCatalog.internal_id(str(TestCustomCompetitionFixture.example["id"])),
		TestCustomCompetitionFixture.custom_id, "the internal id rule drifted")
	assert_true(CustomCompetitionInstall.participant_custom_clubs(null).is_empty(),
		"a null save carries participant clubs")
	var r: Dictionary = TestCustomCompetitionFixture.attached_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("active", false)), "the custom league is not active")
	assert_eq(str(r.get("above", "")), "NL", "the custom league did not attach below NL")
	assert_eq(int(r.get("table_size", 0)), 6, "the custom league did not install six clubs")
	assert_eq(str(r.get("name", "")), "Border League", "the custom name is missing")
	assert_eq(str(r.get("short", "")), "BDL", "the custom code is missing")
	assert_eq(int(r.get("installed_count", 0)), 1,
		"the save did not record the custom competition")
	assert_eq(str(r.get("installed_id", "")), str(TestCustomCompetitionFixture.example["id"]),
		"the installed id drifted")
	assert_eq(int(r.get("club_entry_count", 0)), 1,
		"the referenced custom club was not recorded")
	assert_eq((r.get("missing_clubs", []) as Array).size(), 0,
		"an installed club row is missing")
	assert_true(bool(r.get("referenced_save", false)),
		"the save catalog does not list the referencing save")
	assert_true(bool(r.get("referenced_comp", false)),
		"the competition catalog does not list the referencing save")


func test_a_tier_replacement_excises_clubs_refills_cups_and_clamps() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.replacement_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("active", false)), "the replacement league is not active")
	assert_true(bool(r.get("old_inactive", false)), "the replaced tier stayed active")
	assert_eq(str(r.get("above", "")), "SA", "the replacement did not sit under Serie A")
	assert_eq(int(r.get("excised_count", 0)), 5, "the replacement did not excise five clubs")
	assert_true(bool(r.get("excised_gone", false)), "an excised club stayed in the save")
	assert_eq((r.get("missing_pool", []) as Array).size(), 0,
		"a replacement club missed the Coppa pool")
	assert_eq((r.get("stale_pool", []) as Array).size(), 0, "an excised club stayed in the pool")
	assert_eq(int(r.get("pr", 0)), 8, "the Coppa PR pool changed size")
	assert_eq(int(r.get("r1", 0)), 28, "the Coppa R1 pool changed size")
	assert_eq(int(r.get("r16", 0)), 8, "the Coppa R16 pool changed size")
	assert_gte(int(r.get("couplings", 0)), 1, "no coupling was recorded")
	assert_eq(int(r.get("sa_relegation", 0)), 2, "Serie A did not clamp to the smaller count")
	assert_eq(int(r.get("custom_promotion", 0)), 2,
		"the custom league did not clamp to the smaller count")


func test_a_custom_league_promotes_and_relegates_across_the_boundary() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.rollover_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("up_ok", false)),
		"a custom club did not move up into the National League")
	assert_true(bool(r.get("down_ok", false)),
		"a National League club did not drop into the custom league")
	assert_eq(int(r.get("bottom_after", 0)), int(r.get("bottom_before", -1)),
		"the custom league changed size")
	assert_eq(int(r.get("top_after", 0)), int(r.get("top_before", -1)),
		"the National League changed size")
