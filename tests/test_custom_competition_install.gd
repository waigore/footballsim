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


func test_seeded_dynamic_fuzz_keeps_c_setup_13() -> void:
	assert_true(CustomCompetitionAudit.dynamic_problems({"links": []}).is_empty(),
		"an empty dynamic case raised a breach")
	assert_true(bool(CustomCompetitionSelection.prepare([], []).get("ok", false)),
		"an empty selection was not accepted")
	var failures: Array = TestCustomCompetitionFixture.dynamic_fuzz()
	assert_eq(failures.size(), 0, str(failures))


func test_seeded_load_fuzz_keeps_c_setup_14() -> void:
	var failures: Array = TestCustomCompetitionFixture.load_fuzz()
	assert_eq(failures.size(), 0, str(failures))


func test_the_runtime_audit_keeps_c_setup_13_clean() -> void:
	var ids: Array = TestCustomCompetitionFixture.runtime_audit()
	assert_false(ids.has("C-SETUP-13"), str(ids))


func test_catalog_and_load_helpers_cover_their_branches() -> void:
	assert_eq(CustomCompetitionCatalog.custom_id("custom:abc"), "abc", "custom id drifted")
	assert_eq(CustomCompetitionCatalog.internal_id("abc"), "custom:abc", "internal id drifted")
	assert_true(CustomCompetitionCatalog.is_custom("custom:abc"), "a custom prefix was missed")
	assert_false(CustomCompetitionCatalog.is_custom("PL"), "a shipped id looked custom")
	assert_true(CustomCompetitionCatalog.installed_entries(null).is_empty(),
		"a null save has installed entries")
	assert_true(CustomCompetitionCatalog.installed_ids(null).is_empty(),
		"a null save has installed ids")
	assert_true(CustomCompetitionCatalog.installed_club_ids(null).is_empty(),
		"a null save has installed clubs")
	assert_true(CustomCompetitionCatalog.referencing("").is_empty(), "a blank id has saves")
	assert_eq(CustomCompetitionLoadCheck.judge({}, {"ok": false}), "blocked",
		"an unreadable file was not blocked")
	assert_eq(CustomCompetitionLoadCheck.reason({"errors": ["missing file is missing"]}),
		"is missing", "the reason dropped the missing hint")
	assert_eq(CustomCompetitionLoadCheck.reason({"errors": []}), "its id does not match this save",
		"a blank error list did not explain the id mismatch")
	assert_true(CustomCompetitionLoadCheck.message([{"kind": "competition",
		"competition_name": "X", "path": "p", "reason": "is missing"}]).contains(
		"custom competition"), "the message dropped its noun")
	assert_true(CustomCompetitionLoadCheck.drift_notice(["A"]).contains("was edited"),
		"a one-file drift notice used the wrong verb")
	assert_true(CustomCompetitionLoadCheck.entries(null).is_empty(), "a null save has entries")


func test_selection_helpers_cover_error_and_conflict_paths() -> void:
	var bad_kind := CustomCompetitionSelection.prepare([123], ["PL"])
	assert_false(bool(bad_kind.get("ok", false)), "a numeric selection was accepted")
	var missing := {"id": "11111111-1111-4111-8111-111111111111", "format": "custom-competition",
		"version": 1, "kind": "league", "identity": {"name": "M", "short": "M", "code": "M",
			"country": "Italy"}, "link": {"mode": "attach_below",
			"parent": "custom:22222222-2222-4222-8222-222222222222"}}
	var cascaded := CustomCompetitionSelection.prepare([{"doc": missing}], ["SB"])
	assert_false(bool(cascaded.get("ok", false)), "a missing custom parent was accepted")
	var bad_doc: Dictionary = TestCustomCompetitionFixture.example.duplicate(true)
	bad_doc["identity"]["code"] = "x"
	var invalid := CustomCompetitionSelection.prepare([{"doc": bad_doc}], ["NL"])
	assert_false(bool(invalid.get("ok", false)), "an invalid document was accepted")
	var provided := CustomCompetitionSelection.prepare(
		[{"doc": TestCustomCompetitionFixture.example.duplicate(true)}], ["NL"])
	assert_true(bool(provided.get("ok", false)), str(provided.get("error", "")))
	var first := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, 1)
	first["id"] = "33333333-3333-4333-8333-333333333333"
	var second := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, 2)
	second["id"] = "44444444-4444-4444-8444-444444444444"
	var replaced := CustomCompetitionSelection.prepare(
		[{"doc": first}, {"doc": second}], ["SA"])
	assert_false(bool(replaced.get("ok", false)), "two replacements were accepted")
	assert_true(str(replaced.get("error", "")).contains("both replace"),
		str(replaced.get("error", "")))
	var attached := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "attach_below", "parent": "SB"}, 3)
	attached["id"] = "55555555-5555-4555-8555-555555555555"
	var clash := CustomCompetitionSelection.prepare(
		[{"doc": first}, {"doc": attached}], ["SA"])
	assert_false(bool(clash.get("ok", false)), "an attach to a replaced tier was accepted")


func test_dynamic_audit_covers_every_rule_branch() -> void:
	var base := {"shipped": ["PL", "NL"], "links": [{"competition_id": "custom:A",
		"mode": "attach_below", "parent": "NL"}], "rules": {"NL": {"relegation_places": 2},
		"custom:A": {"promotion_places": 2}},
		"clubs": [{"club_id": "C1", "competition_id": "custom:A"},
			{"club_id": "C2", "competition_id": "custom:A", "mode": "dual"}],
		"custom_clubs": [{"custom_club_id": "U1", "competition_id": "custom:A"}],
		"rollover": {"before": {"NL": 20}, "after": {"NL": 20}}}
	assert_true(CustomCompetitionAudit.dynamic_problems(base).is_empty(), "a clean case failed")
	var unknown := base.duplicate(true)
	(unknown["links"] as Array).append({"competition_id": "custom:B", "mode": "sideways"})
	assert_false(CustomCompetitionAudit.dynamic_problems(unknown).is_empty(),
		"an unknown link mode was accepted")
	var loop := base.duplicate(true)
	loop["links"] = [{"competition_id": "custom:A", "mode": "attach_below",
		"parent": "custom:B"}, {"competition_id": "custom:B", "mode": "attach_below",
		"parent": "custom:A"}]
	assert_true(str(CustomCompetitionAudit.dynamic_problems(loop)).contains("loops"),
		"a pyramid cycle was accepted")
	var clash := base.duplicate(true)
	clash["links"] = [{"competition_id": "custom:A", "mode": "replace_tier",
		"replaces": "NL"}, {"competition_id": "custom:B", "mode": "attach_below",
		"parent": "NL"}]
	assert_true(str(CustomCompetitionAudit.dynamic_problems(clash)).contains("attaches below"),
		"an attach to a replaced tier was accepted")
	var tilted := base.duplicate(true)
	(tilted["rules"]["NL"] as Dictionary)["relegation_places"] = 4
	assert_true(str(CustomCompetitionAudit.dynamic_problems(tilted)).contains("promotes"),
		"an unbalanced boundary was accepted")
	var doubled := base.duplicate(true)
	doubled["placements"] = [{"custom_club_id": "U1", "slot_id": "ENG-ARS1"}]
	assert_true(str(CustomCompetitionAudit.dynamic_problems(doubled)).contains("placement"),
		"a custom club used twice was accepted")
	var lost := base.duplicate(true)
	lost["rollover"] = {"before": {"NL": 20}, "after": {}}
	assert_false(CustomCompetitionAudit.dynamic_problems(lost).is_empty(),
		"a league lost at rollover was accepted")
