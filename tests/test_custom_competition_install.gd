extends GdToolsTest


func before_all() -> void:
	TestCustomCompetitionFixture.setup()


func after_all() -> void:
	TestCustomCompetitionFixture.teardown()


func test_an_attached_custom_league_installs_into_a_new_save() -> void:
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


func test_a_standalone_league_adds_dual_membership_without_claim() -> void:
	var r: Dictionary = TestCustomCompetitionFixture.standalone_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_eq(int(r.get("members", 0)), 6, "the standalone league lost its members")
	assert_eq(int(r.get("table_size", 0)), 6, "the standalone table is not six clubs")
	assert_true(bool(r.get("shipped_ok", false)), "an existing club lost its shipped membership")
	assert_true(bool(r.get("listed_ok", false)), "an existing club is not in the standalone league")


func test_a_custom_cup_and_supercup_draw_their_rounds() -> void:
	var r: Dictionary = TestCustomCompetitionFixture.cups_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("cup_active", false)), "the custom cup is not active")
	assert_true(bool(r.get("super_active", false)), "the custom supercup is not active")
	assert_true(bool(r.get("has_round", false)), "the custom cup drew no first round")
	assert_eq(int(r.get("tie_count", 0)), 4, "the custom cup is not four ties")
	assert_eq(int(r.get("entrants", 0)), 8, "the custom cup lost its entrants")
	assert_eq(int(r.get("super_ties", 0)), 1, "the custom supercup is not one final")
	assert_eq(int(r.get("installed_count", 0)), 2,
		"the cup save did not record both competitions")
	assert_eq((r.get("no_row", []) as Array).size(), 0, "a cup club lost its row")
	assert_eq((r.get("no_finance", []) as Array).size(), 0, "a cup club has no finance row")
	assert_eq((r.get("unseated", []) as Array).size(), 0, "a cup club has no seated manager")


func test_a_tier_replacement_excises_clubs_refills_cups_and_clamps() -> void:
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


func test_invalid_custom_configurations_are_rejected() -> void:
	var r: Dictionary = TestCustomCompetitionFixture.invalid_cases()
	assert_true(bool(r.get("twin_failed", false)), "two attaches to NL were accepted")
	assert_true(str(r.get("twin_error", "")).contains("both attach below"),
		str(r.get("twin_error", "")))
	assert_true(bool(r.get("claim_failed", false)),
		"a claim on an active shipped league was accepted")
	assert_true(str(r.get("claim_error", "")).contains("still active"),
		str(r.get("claim_error", "")))


func test_a_custom_club_cannot_also_be_placed() -> void:
	var r: Dictionary = TestCustomCompetitionFixture.exclusivity_case()
	assert_true(bool(r.get("failed", false)), "the double-used custom club was accepted")
	assert_true(str(r.get("error", "")).contains("already plays in a custom competition"),
		str(r.get("error", "")))


func test_load_check_blocks_missing_and_notices_edited_competitions() -> void:
	assert_eq(CustomCompetitionLoadCheck.drift_notice([]), "", "an empty notice was not empty")
	assert_true(CustomCompetitionLoadCheck.drift_notice(["Border League"]).contains(
		"Border League"), "the drift notice dropped the name")
	var r: Dictionary = TestCustomCompetitionFixture.load_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_eq(r.get("drift", []), ["Border League"], "the drift notice lost the name")
	assert_eq(str(r.get("row_name", "")), "Border League", "the drifted file rewrote the save")
	assert_true(bool(r.get("dismissed", false)), "the notice did not dismiss")
	assert_true(bool(r.get("missing_rejected", false)), "a missing competition file still opened")
	assert_true(str(r.get("missing_error", "")).contains("Border League"),
		str(r.get("missing_error", "")))
	assert_true(str(r.get("missing_error", "")).contains("is missing"),
		str(r.get("missing_error", "")))


func test_seeded_dynamic_fuzz_keeps_c_setup_12() -> void:
	assert_true(CustomCompetitionAudit.dynamic_problems({"links": []}).is_empty(),
		"an empty dynamic case raised a breach")
	assert_true(bool(CustomCompetitionSelection.prepare([], []).get("ok", false)),
		"an empty selection was not accepted")
	var failures: Array = TestCustomCompetitionFixture.dynamic_fuzz()
	assert_eq(failures.size(), 0, str(failures))


func test_seeded_load_fuzz_keeps_c_setup_13() -> void:
	var failures: Array = TestCustomCompetitionFixture.load_fuzz()
	assert_eq(failures.size(), 0, str(failures))


func test_the_runtime_audit_keeps_c_setup_12_clean() -> void:
	var ids: Array = TestCustomCompetitionFixture.runtime_audit()
	assert_false(ids.has("C-SETUP-13"), str(ids))
