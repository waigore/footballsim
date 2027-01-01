extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_plants_591")
var CACHE_DIR := TestScratch.dir("cache_market_plants_591")
const SEED := 6590
const VERB := preload("res://tools/market_sim/constraints.gd")

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestMarketFixture.create("_plants_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the constraints pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	assert_true(pristine_ready, "the constraints pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketSandbox.fund_wage_room()
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _probe(name: String) -> void:
	var spec := MarketPlants.plant(name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season = _fresh("probe_" + name)
	var deal_id := VERB._sign(season, {})
	assert_true(deal_id != "", "the probe deal was not created")
	var season_at := MarketPlants.season_index(spec)
	if season_at >= 0:
		season.save.set_season(season_at, season.save.season_label())
	var scope := MarketPlants.scope(spec)
	var clean := MarketConstraints.scan(scope, deal_id) if scope != "rollback" \
		else {"ok": true, "breaches": []}
	if scope == "rollback":
		MarketConstraints.arm_rollback()
		clean = MarketConstraints.after_rollback()
		MarketConstraints.arm_rollback()
	assert_true(bool(clean.get("ok", false)),
		"the clean save reported %s before the plant" % str(_ids(clean)))
	MarketPlants.apply_sql(spec, deal_id)
	var after := MarketConstraints.after_rollback() if scope == "rollback" \
		else MarketConstraints.scan(scope, deal_id, MarketPlants.overrides(spec, deal_id))
	var found := _ids(after)
	var expected := MarketPlants.expected(spec)
	for raw_id in expected:
		assert_true(found.has(str(raw_id)),
			"the plant did not report %s (got %s)" % [str(raw_id), str(found)])


func test_money_plants() -> void:
	_probe("money_mystery_kind")
	_probe("signed_after_commit")
	_probe("money_offbook_fee")
	_probe("money_cash_formatter")


func test_amortisation_plants() -> void:
	_probe("one_shot_amort")
	_probe("amort_window_short")
	_probe("amort_ledger_dropped")


func test_ffp_plants() -> void:
	_probe("ffp_headroom_short")
	_probe("ffp_offbook_cost")
	_probe("ffp_unknown_kind")


func test_ffp_sanction_plants() -> void:
	_probe("ffp_embargo_with_room")
	_probe("ffp_stacked_rows")
	_probe("ffp_row_wrong_points")
	_probe("ffp_cup_row")
	_probe("ffp_void_unstamped")
	_probe("ffp_state_drift")
	_probe("ffp_pending_without_breach")


func test_deal_plants() -> void:
	_probe("deal_order_swapped")
	_probe("deal_event_missing")
	_probe("deal_two_live")
	_probe("deal_player_stale")


func test_clause_plants() -> void:
	_probe("clause_open_above")
	_probe("clause_met_stale")
	_probe("clause_below_floor")


func test_valuation_plants() -> void:
	_probe("valuation_potential_ignored")
	_probe("valuation_wage_from_potential")


func test_registration_and_eligibility_plants() -> void:
	_probe("reg_club_stale")
	_probe("elig_ineligible")


func test_permit_plants() -> void:
	_probe("permit_voided")
	_probe("permit_seed_blank")
	_probe("permit_slot_shed")


func test_force_plants() -> void:
	_probe("force_window_skip")
	_probe("force_reason_swapped")
	_probe("force_list_refused")


func test_clearance_plants() -> void:
	_probe("clearance_pending_cash")
	_probe("clearance_late_window")
	_probe("clearance_refused_cash")
	_probe("clearance_force_refused")


func test_news_plants() -> void:
	_probe("news_saga_key_split")
	_probe("news_unregistered_without_saga_stage")
	_probe("news_saga_foreign_move")
	_probe("news_render_null_name")
	_probe("news_unregistered_shared_dedupe")


func test_cash_bootstrap_and_wage_plants() -> void:
	_probe("cash_negative")
	_probe("boot_red_cash")
	_probe("wage_over_budget")
	_probe("wage_override_missing_stamp")


func test_loan_plants() -> void:
	_probe("oblig_conversion_unsigned")
	_probe("option_auto_convert")
	_probe("obligation_no_trigger")
	_probe("option_conversion_free")
	_probe("loan_fee_posted")
	_probe("loan_convert_slices")


func test_listing_plants() -> void:
	_probe("listing_over_reads_registered")
	_probe("listing_stale_provisional")
	_probe("listing_keep_only_one_keeper")
	_probe("listing_unlisted_with_room")
	_probe("listing_release_too_deep")
	_probe("listing_signed_reason")


func test_seller_pricing_plants() -> void:
	_probe("seller_refusal_breached")
	_probe("seller_protected_discounted")
	_probe("rationale_bad_pricing")
