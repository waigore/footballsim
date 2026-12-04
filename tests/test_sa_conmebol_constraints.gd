extends GdToolsTest


const SAVE_DIR := "saves_conmebol_constraints"
const CACHE_DIR := "cache_conmebol_constraints"


func before_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = false
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	LeagueSave.dir = TestScratch.dir(SAVE_DIR)


func after_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = true
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func test_the_registry_counts_the_seven_predicates() -> void:
	var counts := ConstraintRegistry.counts("conmebol_access")
	assert_eq(int(counts["total"]), 7, "the conmebol-access registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every tiered conmebol-access predicate is checked")
	assert_eq(int(counts["deferred"]), 0, "no conmebol-access predicate is deferred")


func test_the_oracle_names_its_scopes_and_ids() -> void:
	for scope in ["access", "composition", "pots", "recopa", "reserve", "determinism"]:
		assert_true(ConmebolAccessConstraints.SCOPES.has(scope), "%s is not an oracle scope" % scope)
	assert_eq(ConmebolAccessConstraints.checked_ids().size(), 6, "the oracle names six scopes")


func test_the_seeded_field_satisfies_every_scope() -> void:
	var season := LeagueSeasonBoot.create("conmebol_constraints", "generated", "fixture_days", 1,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL save did not boot")
	var access := ConmebolAccessConstraints.scan("access", {"enabled": true})
	assert_true(bool(access.get("ok", false)), "access breached: %s"
		% JSON.stringify(access.get("breaches", [])))
	var reserve := ConmebolAccessConstraints.scan("reserve", {"enabled": true})
	assert_true(bool(reserve.get("ok", false)), "reserve breached: %s"
		% JSON.stringify(reserve.get("breaches", [])))
	season.close()


func test_a_short_group_stage_is_caught() -> void:
	var season := LeagueSeasonBoot.create("conmebol_short", "generated", "fixture_days", 2,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL save did not boot")
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = 'LIB' AND role = 'GS' "
		+ "AND member_id = (SELECT member_id FROM competition_member WHERE competition_id = 'LIB' "
		+ "AND role = 'GS' ORDER BY member_id LIMIT 1);")
	var report := ConmebolAccessConstraints.scan("composition", {"enabled": true})
	var ids: Array = []
	for breach in (report.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-CONM-02"), "a short Libertadores group was not caught")
	season.close()


func test_the_oracle_covers_pots_recopa_and_determinism() -> void:
	var season := LeagueSeasonBoot.create("conmebol_oracle", "generated", "fixture_days", 3,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL oracle save did not boot")
	var unknown := ConmebolAccessConstraints.scan("nope", {"enabled": true})
	assert_false(bool(unknown.get("ok", true)), "an unknown scope should fail")
	for club_id in ["BRA-FLA1", "BRA-PAL1", "ARG-CABJ1", "ARG-EST1"]:
		PLDatabase.execute("UPDATE club SET competition_id = 'LIB' WHERE id = ?;", [club_id])
	PLRepository.shared().invalidate()
	var pots_ok := ConmebolAccessConstraints.scan("pots", {"enabled": true,
		"groups": [["BRA-FLA1", "ARG-CABJ1"], ["BRA-PAL1", "ARG-EST1"]]})
	assert_true(bool(pots_ok.get("ok", false)), "distinct-nation pots should pass")
	var pots_bad := ConmebolAccessConstraints.scan("pots", {"enabled": true,
		"groups": [["BRA-FLA1", "BRA-PAL1"]]})
	var pot_ids: Array = []
	for breach in (pots_bad.get("breaches", []) as Array):
		pot_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(pot_ids.has("C-CONM-04"), "two clubs from one nation should breach pots")
	var recopa_ok := ConmebolAccessConstraints.scan("recopa", {"enabled": true,
		"lib_champion": "BRA-FLA1", "sud_champion": "BRA-PAL1"})
	assert_true(bool(recopa_ok.get("ok", false)), "distinct Recopa champions should pass")
	var recopa_bad := ConmebolAccessConstraints.scan("recopa", {"enabled": true,
		"lib_champion": "BRA-FLA1", "sud_champion": "BRA-FLA1"})
	var recopa_ids: Array = []
	for breach in (recopa_bad.get("breaches", []) as Array):
		recopa_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(recopa_ids.has("C-CONM-05"), "a same-club Recopa should breach")
	var groups := [["BRA-FLA1", "ARG-CABJ1"], ["BRA-PAL1", "ARG-EST1"]]
	var det_ok := ConmebolAccessConstraints.scan("determinism", {"enabled": true,
		"groups": groups, "groups_again": groups.duplicate(true)})
	assert_true(bool(det_ok.get("ok", false)), "identical draws should pass determinism")
	var det_bad := ConmebolAccessConstraints.scan("determinism", {"enabled": true,
		"groups": groups, "groups_again": [["ARG-CABJ1", "BRA-FLA1"]]})
	var det_ids: Array = []
	for breach in (det_bad.get("breaches", []) as Array):
		det_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(det_ids.has("C-CONM-07"), "a drifted draw should breach determinism")
	var places := ConmebolAccessConstraints.scan("access", {"enabled": true,
		"field": {"BRA": 7, "ARG": 6, "BOL": 4, "CHI": 4, "COL": 4, "ECU": 4,
			"PAR": 4, "PER": 4, "URU": 4, "VEN": 4},
		"title_holder": {"BRA": true}})
	assert_true(bool(places.get("ok", false)), "authored places with a title holder should pass")
	var ctx := ConmebolAccessConstraints.context(null, 0)
	assert_true(ctx is Dictionary, "context should return a dictionary")
	season.close()
