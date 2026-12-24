extends GdToolsTest


const SAVE_DIR := "saves_afc_registration"
const CACHE_DIR := "cache_afc_registration"
const SNAP := "_afc_registration.sqlite"

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestAfcMint.create("_afc_registration_base", 2293)
	assert_not_null(base, "the AFC pristine was not created")
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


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
	TestScratch.clear(save_path)


func _fresh(name: String):
	assert_true(pristine_ready, "the AFC pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_afc_matchdays_drop_domestic_caps_and_name_twelve() -> void:
	_fresh("afc_matchday")
	for cid in LeagueAfc.IDS:
		var bench := MatchBenchRules.for_fixture(str(cid), "LS")
		assert_eq(int(bench.get("named", 0)), 12, "%s does not name 12 substitutes" % cid)
		assert_false(bench.has("matchday_non_eu_cap"), "%s kept a domestic matchday cap" % cid)
		for association in ["JPN", "KOR", "AUS"]:
			assert_eq(LineupSheetCap.cap_for(str(cid), association), -1,
				"%s applied a %s sheet cap" % [cid, association])


func test_afc_lists_cap_at_twenty_five_without_quotas() -> void:
	_fresh("afc_bands")
	assert_true(MarketEligibility.is_afc("ACLE"), "ACLE is not an AFC list")
	assert_false(MarketEligibility.is_afc("J1L"), "J1 is an AFC list")
	var crowded := {"slots": 25, "association": 0, "non_eu": 25, "foreign": 25}
	assert_eq(MarketEligibility.bands("ACLE", "JPN", crowded), [],
		"a full foreign ACLE list broke a quota")
	assert_eq(MarketEligibility.breaches("ACL2", "KOR", crowded), [],
		"a full foreign ACL2 list breached a quota")
	crowded["slots"] = 26
	assert_eq(MarketEligibility.bands("ACLE", "JPN", crowded), ["list_full"],
		"a 26-man ACLE list was not full")


func test_afc_entrants_declare_without_uefa() -> void:
	var season = _fresh("afc_declare")
	season.save.put_meta("uefa", "off")
	season.save.put_meta("afc", "on")
	var out: Dictionary = MarketRegistrationBoot.declare_entrants(season.save)
	assert_gt(int(out.get("declared", 0)), 0, "AFC entrants waited for UEFA")
	var club := str(PLDatabase.row(
		"SELECT m.member_id AS id FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = 'ACLE' AND m.member_kind = 'club' AND c.stub = 0 "
		+ "ORDER BY m.member_id LIMIT 1;").get("id", ""))
	assert_ne(club, "", "no live ACLE entrant")
	var listed := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_registration WHERE competition_id = 'ACLE' "
		+ "AND club_id = ?;", [club]).get("n", 0))
	assert_gt(listed, 0, "%s registered nobody for ACLE" % club)
	season.save.put_meta("afc", "off")
	var quiet: Dictionary = MarketRegistrationBoot.declare_entrants(season.save)
	assert_eq(int(quiet.get("declared", -1)), 0, "an all-off save declared entrants")


func test_afc_bans_form_their_own_pool_and_follow_drops() -> void:
	var season = _fresh("afc_bans")
	assert_eq(BanScope.kind_of("ACLE"), BanScope.KIND_AFC, "ACLE bans joined another pool")
	assert_eq(BanScope.kind_of("ACL2"), BanScope.KIND_AFC, "ACL2 bans joined another pool")
	assert_eq(BanScope.kind_of("J1L"), BanScope.KIND_LEAGUE, "J1 bans left the league pool")
	var tie: Dictionary = TestAfcMint.ties("ACLE", "PS")[0]
	var clubs := [str(tie.get("home_club_id", "")), str(tie.get("away_club_id", ""))]
	var banned := {}
	for club in clubs:
		var player := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ord, id LIMIT 1;",
			[club]).get("id", ""))
		assert_true(SeasonAvailability.suspend(player, club, 3, "red",
			season.save.current_date(), "ACLE"), "%s could not be banned" % player)
		banned[club] = player
	TestAfcMint.until(season, "ACL2", "GS")
	var winner := str(TestAfcMint.ties("ACLE", "PS")[0].get("winner_club_id", ""))
	assert_true(clubs.has(winner), "the PS tie has no winner")
	for club in clubs:
		var row := PLDatabase.row(
			"SELECT competition_id, matches_left FROM league_absence WHERE player_id = ?;",
			[banned[club]])
		var expected := "ACLE" if club == winner else "ACL2"
		assert_eq(str(row.get("competition_id", "")), expected,
			"%s's AFC ban sits in the wrong competition" % club)
		assert_eq(int(row.get("matches_left", 0)), 3, "%s's AFC ban changed length" % club)
	assert_eq(LeagueAfcState.rescope_bans(), 0, "a settled AFC ban moved again")
