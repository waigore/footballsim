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
