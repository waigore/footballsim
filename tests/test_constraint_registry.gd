extends GdToolsTest


func test_the_family_counts_a_clean_registry() -> void:
	var counts := ConstraintRegistry.counts("knockout")
	assert_eq(int(counts["total"]), 7, "the knockout registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every tiered predicate counts as checked")
	assert_eq(int(counts["deferred"]), 0, "no knockout predicate is deferred")


func test_every_family_shares_one_count() -> void:
	var expected := {
		"availability": 13, "fixtures": 2, "interest": 3, "knockout": 7,
		"lineup": 11, "market": 70, "match_clock": 4, "match_phase": 21,
		"match_report": 28, "rollover": 2, "season_geometry": 8, "substitutions": 7,
		"handball": 3, "fouls": 4, "stamina": 8, "uefa_access": 9, "match_shape": 5,
		"live_attrs": 4,
	}
	for slug in expected:
		var counts := ConstraintRegistry.counts(str(slug))
		assert_eq(int(counts["total"]), int(expected[slug]),
			"%s counted %d predicates, not %d" % [slug, int(counts["total"]),
				int(expected[slug])])
		assert_eq(int(counts["checked"]), int(expected[slug]),
			"%s left a predicate unchecked" % slug)


func test_an_unknown_slug_reads_zero() -> void:
	var counts := ConstraintRegistry.counts("moon")
	assert_eq(int(counts["total"]), 0, "a missing registry counted predicates")
	assert_eq(int(counts["checked"]), 0, "a missing registry counted checks")
	assert_eq(int(counts["deferred"]), 0, "a missing registry counted deferrals")


func test_a_broken_registry_reads_zero() -> void:
	var counts := ConstraintRegistry.counts_of("not a registry")
	assert_eq(int(counts["total"]), 0, "an unparsed registry counted predicates")


func test_an_untiered_or_model_ahead_predicate_defers() -> void:
	var parsed := {"predicates": [
		{"id": "C-T-01", "tiers": ["A", "B"]},
		{"id": "C-T-02", "tiers": []},
		{"id": "C-T-03", "tiers": ["C"], "deferred": {"reason": "later"}},
		{"id": "C-T-04", "tiers": ["C"]},
		"not an entry",
	]}
	var counts := ConstraintRegistry.counts_of(parsed)
	assert_eq(int(counts["total"]), 4, "the count skipped a predicate")
	assert_eq(int(counts["checked"]), 2, "two predicates carry a live check")
	assert_eq(int(counts["deferred"]), 2, "two predicates wait on their check")


func test_a_report_dedupes_and_names_its_scope() -> void:
	var found := [
		{"id": "C-REG-01", "detail": "twice"},
		{"id": "C-REG-01", "detail": "twice"},
		{"id": "C-REG-02", "detail": "once"},
	]
	var counts := {"checked": 4, "deferred": 1, "total": 5}
	var report := ConstraintRegistry.report("xi", found, counts)
	assert_false(bool(report["ok"]), "a breached report read green")
	assert_eq(str(report["scope"]), "xi", "the report named another scope")
	assert_eq(int(report["count"]), 2, "the report counted a repeated breach twice")
	assert_eq(int(report["checked"]), 4, "the report dropped the checked count")
	assert_eq(int(report["deferred"]), 1, "the report dropped the deferred count")
	assert_eq(int(report["total"]), 5, "the report dropped the total")


func test_a_clean_report_reads_green() -> void:
	var report := ConstraintRegistry.report("xi", [], {"checked": 0, "deferred": 0, "total": 0})
	assert_true(bool(report["ok"]), "an empty report read red")
	assert_eq(int(report["count"]), 0, "an empty report counted a breach")


func test_one_domain_base_builds_and_defers() -> void:
	assert_eq(ConstraintDomain.breach("C-REG-01", "x"), {"id": "C-REG-01", "detail": "x"},
		"the shared breach builder moved")
	assert_eq(ConstraintDomain.deferred(), [], "a shared domain deferred a predicate")
	assert_eq(int(ConstraintDomain.CAP), int(ConstraintBreaches.CAP), "the shared cap moved")


func test_one_domain_base_reports_under_its_slug() -> void:
	var report := ConstraintDomain.finish("season-geometry", "league", [], false)
	assert_true(bool(report["ok"]), "a clean domain read red")
	assert_eq(int(report["total"]), 8, "the hyphenated domain read another registry")
	assert_eq(str(report["scope"]), "league", "the shared finish dropped its scope")


func test_the_log_merge_dedupes_and_caps() -> void:
	var log: Array = ConstraintRegistry.merge([], [{"id": "C-REG-01", "detail": "x"}])
	log = ConstraintRegistry.merge(log, [{"id": "C-REG-01", "detail": "x"}])
	assert_eq(log.size(), 1, "a repeated breach entered the log twice")
	for index in range(ConstraintBreaches.CAP + 4):
		log = ConstraintRegistry.merge(log, [{"id": "C-REG-%02d" % index, "detail": "x"}])
	assert_lte(log.size(), ConstraintBreaches.CAP, "the log outgrew its cap")
	assert_eq(str((log[log.size() - 1] as Dictionary).get("id", "")),
		"C-REG-%02d" % (ConstraintBreaches.CAP + 3), "the log dropped its newest entry")
