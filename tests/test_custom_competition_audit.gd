extends GdToolsTest


func before_all() -> void:
	TestCustomCompetitionFixture.setup()


func after_all() -> void:
	TestCustomCompetitionFixture.teardown()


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
