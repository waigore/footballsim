extends GdToolsTest


const FUZZ_SEEDS := [41001, 41002, 41003]
const FUZZ_TICKS := 2400


func after_each() -> void:
	MatchTraceConstraints.assert_on_breach = false
	MatchTraceConstraints.clear()


func test_seeded_run_pairs_never_perturb_and_reconcile_the_ledger() -> void:
	for seed_in in FUZZ_SEEDS:
		var result := MatchTraceConstraints.pair(seed_in, "ENG-MUN1", "ENG-MCI1", FUZZ_TICKS)
		assert_true(bool(result["perturbation"]["ok"]), "seed %d perturbed: %s"
			% [seed_in, str(MatchTraceConstraints.breaches())])
		assert_true(bool(result["ledger"]["ok"]), "seed %d ledger: %s"
			% [seed_in, str(MatchTraceConstraints.breaches())])
		assert_gt(int(result["entries"]), 20, "seed %d traced actions" % seed_in)
	assert_true(MatchTraceConstraints.breaches().is_empty(), "no breach logged")
