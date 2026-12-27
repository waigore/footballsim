extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_registration_lists_448")
var CACHE_DIR := TestScratch.dir("cache_market_registration_lists_448")
const SEED := 6448

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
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


func _fresh(name: String, competitions: Array = ["PL"], uefa: bool = false):
	var season := MarketSandbox.open_cached(name, SEED, competitions, uefa, [], uefa, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _club_in(competition_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
		[competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func test_a_ucl_entrant_declares_a_25_list_with_four_association_trained() -> void:
	var season = _fresh("Registration UEFA", ["PL"], true)
	var club_id := _club_in("PL")
	var declared := MarketRegistrationBoot.declare(club_id, "UCL")
	assert_true(bool(declared.get("ok", false)), "a UCL entrant could not declare a list")
	var counts := MarketRegistration.tally(club_id, "UCL")
	assert_gte(int(counts["association"]), MarketEligibility.association_min(),
		"the UCL list has fewer than four association-trained players")
	assert_lte(int(counts["slots"]), MarketEligibility.slots(),
		"the UCL list is over 25 slots")
	assert_in(MarketRegistration.state_of(club_id, "UCL"),
		[MarketRegistration.REGISTERED, MarketRegistration.PROVISIONAL],
		"the UCL list reads as neither legal nor provisional")


func test_italy_enforces_four_club_and_eight_association_trained() -> void:
	var season = _fresh("Registration Italy", ["PL", "SA"])
	var club_id := _club_in("SA")
	var competition_id := _competition(club_id)
	assert_eq(competition_id, "SA", "the Italian club is not in Serie A")
	var counts := MarketRegistration.tally(club_id, competition_id)
	var base := counts.duplicate()
	base["slots"] = MarketEligibility.slots()
	base["club_trained"] = MarketEligibility.italy_club_min() - 1
	base["association"] = MarketEligibility.italy_association_min() - 1
	var reasons := MarketEligibility.bands(competition_id, "ITA", base)
	assert_in("italy_club_min", reasons, "the four club-trained rule did not bind")
	assert_in("italy_association_min", reasons, "the eight association-trained rule did not bind")
	var legal := counts.duplicate()
	legal["slots"] = MarketEligibility.slots()
	legal["club_trained"] = MarketEligibility.italy_club_min()
	legal["association"] = MarketEligibility.italy_association_min()
	assert_eq(MarketEligibility.bands(competition_id, "ITA", legal), [],
		"a legal Italian list was refused")


func test_the_register_verb_proves_every_rule_with_no_deal_engine() -> void:
	var script: Script = load("res://tools/market_sim/register.gd")
	assert_not_null(script, "the register verb does not load")
	for inject in ["none", "permit", "list_full", "homegrown_min", "non_eu_cap", "u21"]:
		var out: Dictionary = script.run({"competition": "PL", "inject": inject})
		assert_true(bool(out.get("ok", false)),
			"the register verb failed on %s: %s" % [inject, JSON.stringify(out)])
		assert_eq(str(out.get("injected", "")), inject, "the verb lost its injection name")
