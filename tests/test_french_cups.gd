extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_french_cups")
var CACHE_DIR := TestScratch.dir("cache_test_french_cups")
const SEED := 6060
const FRENCH := ["FL", "FL2"]

var season: LeagueSeason = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("French Cups", "generated", "fixture_days", SEED, FRENCH,
		true, ["France"])


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR + "/" + name)


func test_the_seed_ships_the_french_cups() -> void:
	assert_true(PLCompetitions.exists("CDF"), "the seed carries no Coupe de France")
	assert_true(PLCompetitions.exists("TDC"), "the seed carries no Trophée des Champions")
	assert_eq(LeagueCup.kind("CDF"), "cup", "the Coupe de France is not a cup")
	assert_eq(LeagueCup.kind("TDC"), "supercup", "the Trophée des Champions is not a supercup")


func test_the_coupe_de_france_is_seven_rounds() -> void:
	var rounds := LeagueCup.rounds("CDF")
	assert_eq(rounds.size(), 7, "the Coupe de France is not seven rounds")
	var want := ["R8", "R64", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Coupe de France round order moved")
	var rules := LeagueCup.rules("CDF")
	var entrants: Dictionary = rules.get("entrants", {})
	assert_eq(int(entrants.get("R8", 0)), 92, "the Round 8 pool is not ninety-two")
	assert_eq(int(entrants.get("R64", 0)), 18, "the Round of 64 pool is not eighteen")


func test_only_the_final_plays_extra_time() -> void:
	for rid in ["R8", "R64", "R32", "R16", "QF", "SF"]:
		assert_false(bool(LeagueCup.round_rule("CDF", rid).get("extra_time", true)),
			"%s plays extra time before the final" % rid)
	assert_true(bool(LeagueCup.round_rule("CDF", "F").get("extra_time", false)),
		"the final goes straight to penalties")


func test_the_rounds_host_two_divisions_down_and_the_final_is_neutral() -> void:
	for rid in ["R8", "R64", "R32", "R16", "QF", "SF"]:
		assert_eq(str(LeagueCup.round_rule("CDF", rid).get("host", "")), "lower_two",
			"%s does not host the club two divisions lower" % rid)
	assert_true(CupHosting.is_neutral("CDF", "F"), "the final is not neutral")
	assert_eq(CupHosting.venue_of("CDF", "F"), "Stade de France",
		"the final is not at the Stade de France")


func test_the_coupe_de_france_winner_enters_the_europa_league() -> void:
	var europe: Dictionary = LeagueCup.rules("CDF").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "LP", "the cup winner does not enter the league phase")


func test_the_trophee_des_champions_is_one_neutral_match() -> void:
	var rounds := LeagueCup.rounds("TDC")
	assert_eq(rounds.size(), 1, "the Trophée des Champions is not one round")
	var final: Dictionary = rounds[0]
	assert_eq(str(final.get("id", "")), "F", "the single round is not the final")
	assert_eq(str(final.get("host", "")), "neutral", "the supercup is not neutral")
	assert_eq(str(final.get("venue", "")), "Stade de France", "the supercup moved venue")
	assert_false(bool(final.get("extra_time", true)), "the supercup plays extra time")
	var entrants: Dictionary = LeagueCup.rules("TDC").get("entrants", {})
	assert_eq(int(entrants.get("F", 0)), 2, "the supercup is not a two-club field")


func test_the_cups_activate_for_a_french_save() -> void:
	var active := LeagueCup.active_ids(season.save)
	assert_true(active.has("CDF"), "the Coupe de France did not activate")
	assert_true(active.has("TDC"), "the Trophée des Champions did not activate")
	assert_true(LeagueCup.countries().has("France"), "France is not a cup country")


func test_the_cups_hub_lists_both_french_cups() -> void:
	var cards := LeagueCupView.cups(season)
	var ids: Array = []
	for card in cards:
		ids.append(str((card as Dictionary).get("id", "")))
	assert_true(ids.has("CDF"), "the cups hub does not list the Coupe de France")
	assert_true(ids.has("TDC"), "the cups hub does not list the Trophée des Champions")


func test_the_season_one_pool_matches_the_field() -> void:
	var r8 := LeagueCup.entrants("CDF", "R8")
	var r64 := LeagueCup.entrants("CDF", "R64")
	assert_eq(r8.size(), 92, "the Round 8 pool is not ninety-two clubs")
	assert_eq(r64.size(), 18, "the Round of 64 pool is not eighteen clubs")
	var seen := {}
	for club_id in r8 + r64:
		assert_false(seen.has(str(club_id)), "%s enters the Coupe de France twice" % club_id)
		seen[str(club_id)] = true
	var final := LeagueCup.entrants("TDC", "F")
	assert_eq(final.size(), 2, "the supercup field is not two clubs")


func test_the_france_pool_rows_rebuild_for_a_second_season() -> void:
	var played := 0
	var winners := {"FAC": "", "KNVB": "", "CDF": ""}
	var runners := {"CDR": ""}
	var rows := LeagueCupPoolRows.for_country("France", played, winners, runners)
	assert_false(rows.is_empty(), "France seeded no second-season cup rows")
	var cups := {}
	var roles := {}
	for row in rows:
		cups[str(row["comp"])] = true
		roles[str(row["role"])] = roles.get(str(row["role"]), 0) + 1
	assert_true(cups.has("CDF"), "the second-season pool carries no Coupe de France")
	assert_eq(int(roles.get("R8", 0)) + int(roles.get("R64", 0)) + int(roles.get("F", 0)),
		rows.size(), "a second-season row names an unknown round")
	assert_true(int(roles.get("R8", 0)) > 0, "the Round 8 pool is empty")
	assert_true(int(roles.get("R64", 0)) > 0, "the Round of 64 pool is empty")


func test_the_cup_lookup_falls_back_to_the_rank_table() -> void:
	assert_eq(LeagueEuropePicks.cup_of("FRA", "UEL", "LP"), "CDF",
		"France lost its own cup")
	var unknown := LeagueEuropePicks.cup_of("XYZ", "UEL", "LP")
	assert_true(unknown is String, "an unknown association returned no string")
