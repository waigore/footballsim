extends GdToolsTest


const SAVE_DIR := "saves_afc_core"
const CACHE_DIR := "cache_afc_core"
const SNAP := "_afc_core.sqlite"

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
	var base := TestAfcMint.create("_afc_core_base", 2293)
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
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the AFC pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_afc_ids_join_the_continental_facade() -> void:
	var season = _fresh("afc_facade")
	assert_eq(LeagueAfc.active_ids(season.save), ["ACLE", "ACL2"], "AFC is not live on the save")
	assert_true(SeasonHemisphere.cycles(season).has(SeasonHemisphere.EUROPE),
		"AFC did not join the August–May cycle")
	for cid in LeagueAfc.IDS:
		assert_eq(LeagueContinental.confederation_of(str(cid)), "AFC", "%s is not AFC" % cid)
		assert_true(LeagueContinental.active_ids(season.save).has(cid),
			"%s missing from the continental ids" % cid)
	assert_eq(LeagueContinental.night_label("ACLE"), "AFC NIGHT", "the AFC night label drifted")
	season.save.put_meta("afc", "off")
	assert_eq(LeagueAfc.active_ids(season.save), [], "an off save still runs AFC")
	assert_false(LeagueContinental.active_ids(season.save).has("ACLE"), "off AFC leaked")


func test_afc_stays_off_without_an_asian_league() -> void:
	var stray := TestAfcMint.create("afc_europe_only", 2294, ["SPL"])
	opened.append(stray)
	assert_eq(str(stray.save.meta.get("afc", "")), "off", "a Europe-only save switched AFC on")
	var rows := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture "
		+ "WHERE competition_id IN ('ACLE', 'ACL2');")
	assert_eq(int(rows.get("n", -1)), 0, "a Europe-only save drew AFC fixtures")


func test_preliminary_ties_stay_inside_each_zone() -> void:
	var season = _fresh("afc_prelim")
	var elite := TestAfcMint.ties("ACLE", "PS")
	var two := TestAfcMint.ties("ACL2", "PS")
	assert_eq(elite.size(), 4, "ACLE PS is not four ties")
	assert_eq(two.size(), 3, "ACL2 PS is not three ties")
	assert_eq(_zone_split(elite), {"west": 2, "east": 2}, "ACLE PS is not two ties per zone")
	assert_eq(_zone_split(two), {"west": 2, "east": 1}, "ACL2 PS is not 2 West + 1 East")
	var legs := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture "
		+ "WHERE competition_id IN ('ACLE', 'ACL2') AND stage = 'PS';")
	assert_eq(int(legs.get("n", 0)), 7, "a preliminary tie is not one leg")
	assert_eq(LeagueAfcState.pump(season), 0, "pumping again redrew a round")
	assert_false(LeagueAfcState.ready("ACLE", "LS"), "the league stage is ready before the PS")


func test_league_stage_is_two_zone_swiss_tables() -> void:
	var season = _fresh("afc_league_stage")
	TestAfcMint.until(season, "ACLE", "LS")
	assert_true(LeagueAfc.has_stage("ACLE", "LS"), "the ACLE league stage was not drawn")
	for zone in LeagueAfc.ZONES:
		var clubs := LeagueAfcLeaguePhase.clubs(str(zone))
		assert_eq(clubs.size(), 16, "%s league stage is not 16 clubs" % zone)
		_check_swiss(str(zone), clubs)
	var total := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture "
		+ "WHERE competition_id = 'ACLE' AND stage = 'LS';")
	assert_eq(int(total.get("n", 0)), 128, "the league stage is not 2 x 64 fixtures")


func test_acl2_groups_split_west_and_east() -> void:
	var season = _fresh("afc_groups")
	TestAfcMint.until(season, "ACL2", "GS")
	var groups := LeagueAfcGroups.groups()
	assert_eq(groups.size(), 8, "ACL2 did not lay out eight groups")
	var seen := {}
	for group_id in groups:
		var members := LeagueAfcGroups.members(str(group_id))
		assert_eq(members.size(), 4, "group %s is not four clubs" % group_id)
		var zone := LeagueAfcGroups.zone_of_group(str(group_id))
		assert_eq(zone, "west" if "ABCD".contains(str(group_id)) else "east",
			"group %s is in the wrong zone" % group_id)
		var nations := {}
		for club in members:
			assert_eq(LeagueAfcSeeds.zone_of(str(club)), zone, "%s crossed zones" % club)
			var nation := LeagueAfcSeeds.association_of(str(club))
			assert_false(nations.has(nation), "group %s repeats %s" % [group_id, nation])
			nations[nation] = true
			seen[club] = true
	assert_eq(seen.size(), 32, "the group field is not 32 distinct clubs")
	for row in TestAfcMint.ties("ACLE", "PS"):
		var loser := _loser_of(row)
		assert_true(seen.has(loser), "ACLE PS loser %s did not drop to ACL2" % loser)


func test_the_draw_is_deterministic_by_seed() -> void:
	var one = _fresh("afc_det_one")
	TestAfcMint.until(one, "ACLE", "LS")
	var first := _fixture_keys("ACLE", "LS")
	one.close()
	opened.erase(one)
	var two = _fresh("afc_det_two")
	TestAfcMint.until(two, "ACLE", "LS")
	assert_eq(_fixture_keys("ACLE", "LS"), first, "the league stage draw drifted for one seed")


func test_live_advance_plays_ties_then_table_matches() -> void:
	var season = _fresh("afc_live")
	_pull_forward(season, "PS")
	_advance(season)
	var open := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture "
		+ "WHERE competition_id IN ('ACLE', 'ACL2') AND stage = 'PS' AND status <> 'played';")
	assert_eq(int(open.get("n", -1)), 0, "live play left a preliminary tie open")
	for tie in TestAfcMint.ties("ACLE", "PS"):
		assert_ne(str(tie["winner_club_id"]), "", "a live preliminary tie has no winner")
	assert_true(LeagueAfc.has_stage("ACLE", "LS"), "live play did not draw the league stage")
	var first: Dictionary = PLDatabase.row("SELECT * FROM league_fixture "
		+ "WHERE competition_id = 'ACLE' AND stage = 'LS' ORDER BY kickoff, id LIMIT 1;")
	PLDatabase.execute("UPDATE league_fixture SET kickoff = ? WHERE id = ?;",
		[season.save.current_date(), str(first["id"])])
	_advance(season)
	var row := PLDatabase.row("SELECT status, tie_winner FROM league_fixture WHERE id = ?;",
		[str(first["id"])])
	assert_eq(str(row.get("status", "")), "played", "live play skipped a league stage match")
	assert_eq(str(row.get("tie_winner", "")), "", "a league stage match was decided like a tie")
	var table := PLDatabase.row("SELECT COUNT(*) AS n FROM league_table "
		+ "WHERE competition_id IN ('ACLE', 'ACL2');")
	assert_eq(int(table.get("n", -1)), 0, "an AFC table match wrote the domestic table")
	assert_eq(LeagueAfcTable.played("ACLE", "LS").size(), 1,
		"the AFC table did not read the played match")


func test_registration_skips_afc_when_it_is_off() -> void:
	var season = _fresh("afc_registration")
	season.save.put_meta("uefa", "on")
	season.save.put_meta("afc", "off")
	var off: Dictionary = MarketRegistrationBoot.declare_entrants(season.save)
	season.save.put_meta("afc", "on")
	var on: Dictionary = MarketRegistrationBoot.declare_entrants(season.save)
	assert_true(bool(off.get("ok", false)), "registration failed with AFC off")
	assert_gt(int(on.get("declared", 0)), int(off.get("declared", 0)),
		"AFC entrants were declared on an AFC-off save")


func test_the_relaxed_swiss_fallback_still_pairs_everyone() -> void:
	var pots: Array = []
	var assoc := {}
	for p in range(3):
		var pot: Array = []
		for i in range(4):
			var club := "C%d%d" % [p, i]
			pot.append(club)
			assoc[club] = "N%d" % i
		pots.append(pot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var days := LeagueAfcSwiss.schedule(pots, assoc, rng)
	assert_eq(days.size(), 6, "an odd pot count should fall back to six relaxed days")
	var met := {}
	for day in days:
		assert_eq((day as Array).size(), 6, "a relaxed day did not pair all twelve clubs")
		for match in day:
			var key := "%s|%s" % [match["home"], match["away"]]
			assert_false(met.has(key), "%s met twice" % key)
			met[key] = true
	var loose := LeagueAfcSwiss.relaxed(["A", "B", "C", "D"], {"A": "X", "B": "X", "C": "X",
		"D": "X"}, rng, 3, false)
	assert_eq(loose.size(), 3, "the non-strict fallback did not fill three days")
	assert_eq(LeagueAfcSwiss.structured([["A", "B"]], {}, rng), [], "one pot cannot be structured")


func test_group_ties_fall_through_head_to_head_and_lots() -> void:
	_fresh("afc_tiebreaks")
	var clubs := ["T1", "T2", "T3", "T4"]
	var rows: Array = []
	var day := 0
	for i in range(clubs.size()):
		for j in range(i + 1, clubs.size()):
			day += 1
			var goals := [1, 1] if j < 3 else [i + 2, 0]
			rows.append(["tb-%d" % day, day, clubs[i], clubs[j], goals[0], goals[1]])
	for row in rows:
		PLDatabase.execute("INSERT INTO league_fixture (id, competition_id, matchday, kickoff, "
			+ "home_club_id, away_club_id, home_goals, away_goals, status, stage) "
			+ "VALUES (?, 'ACL2', ?, '2026-09-15', ?, ?, ?, ?, 'played', 'TB');", row)
	var table := LeagueAfcTable.group("ACL2", "TB", clubs)
	assert_eq(table.size(), 4, "the tie-break table lost a club")
	assert_eq(str((table[3] as Dictionary)["club_id"]), "T4", "the pointless club is not last")
	assert_eq(str((table[0] as Dictionary)["club_id"]), "T3", "goal difference did not break the h2h tie")
	var level := LeagueAfcTable.league("ACL2", "NONE", ["T1", "T2"])
	assert_eq(level.size(), 2, "an unplayed league table lost a club")
	assert_eq(LeagueAfcTable.fair_play("ACL2", "TB", []), {}, "no clubs should have no fair play")


func test_guards_and_the_facade_answer_for_afc() -> void:
	var season = _fresh("afc_guards")
	LeagueAfcState.start(null)
	assert_eq(LeagueAfcState.pump(null), 0, "a null season pumped")
	LeagueAfcState.after_played(null, {})
	LeagueAfcState.after_played(season, {"competition_id": "UCL", "stage": "QF"})
	var table_fx := {"id": "x", "competition_id": "ACLE", "stage": "LS"}
	assert_eq(LeagueAfcState.simulate_table(null, table_fx, [], []), {}, "a null season simulated")
	assert_eq(LeagueAfcState.record_auto(season, table_fx, 1, 0), {}, "a table match became a tie")
	assert_eq(LeagueUefaState.record_decider(season, table_fx, MatchDeciderSheet.new()), {},
		"a table match took a decider")
	assert_eq(LeagueContinental.ids_of("AFC"), ["ACLE", "ACL2"], "the AFC ids drifted")
	assert_eq(LeagueContinental.ids_of("CONMEBOL").size(), 3, "the CONMEBOL ids drifted")
	assert_eq(LeagueContinental.night_label("UCL"), "UEFA NIGHT", "the UEFA night label drifted")
	assert_eq(LeagueContinental.stage_label("ACLE"), LeagueAfc.stage_label("ACLE"),
		"the facade lost the AFC stage label")
	assert_true(LeagueContinental.table_fixture(table_fx), "an ACLE LS match is not a table match")
	assert_true(LeagueContinental.table_fixture({"competition_id": "UCL", "stage": "LP"}),
		"a UCL league phase match is not a table match")
	assert_true(LeagueContinental.tie_fixture({"competition_id": "ACLE", "stage": "PS"}),
		"an ACLE preliminary is not a tie")
	var card := LeagueAfc.card(season.save, "ACLE")
	assert_eq(str(card.get("stage", "")), "PRELIMINARY", "the ACLE card lost its stage")
	assert_gt(int(card.get("alive", 0)), 0, "the ACLE card lost its alive count")
	assert_true(LeagueAfc.tonight(season.save) is Array, "tonight should return an array")
	assert_eq(LeagueAfc.holder(season.save, "ACL2"), "JPN-GAM1", "the ACL2 holder drifted")
	season.save.put_meta(LeagueAfc.HOLDER_META % "ACL2", "KOR-ULS1")
	assert_eq(LeagueAfc.holder(season.save, "ACL2"), "KOR-ULS1", "the holder seam was ignored")


func _pull_forward(season, stage: String) -> void:
	PLDatabase.execute("UPDATE league_fixture SET kickoff = ? WHERE competition_id IN "
		+ "('ACLE', 'ACL2') AND stage = ?;", [season.save.current_date(), stage])


func _advance(season) -> void:
	for _i in range(4):
		season.advance()
		var due := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'pending' "
			+ "AND competition_id IN ('ACLE', 'ACL2') AND kickoff <= ?;",
			[season.save.current_date()])
		if int(due.get("n", 0)) == 0:
			return


func _zone_split(ties: Array) -> Dictionary:
	var out := {"west": 0, "east": 0}
	for tie in ties:
		var home := LeagueAfcSeeds.zone_of(str(tie["home_club_id"]))
		assert_eq(home, LeagueAfcSeeds.zone_of(str(tie["away_club_id"])), "a tie crossed zones")
		out[home] = int(out.get(home, 0)) + 1
	return out


func _check_swiss(zone: String, clubs: Array) -> void:
	var played := {}
	var pairs := {}
	var homes := {}
	for club in clubs:
		played[club] = 0
		homes[club] = 0
	for fx in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'ACLE' "
			+ "AND stage = 'LS' AND id LIKE ?;", ["%-LS-" + zone.left(1) + "-%"]):
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		assert_true(clubs.has(home) and clubs.has(away), "a %s fixture crossed zones" % zone)
		assert_ne(LeagueAfcSeeds.association_of(home), LeagueAfcSeeds.association_of(away),
			"%s v %s share an association" % [home, away])
		var key := "%s|%s" % ([home, away] if home < away else [away, home])
		assert_false(pairs.has(key), "%s met twice" % key)
		pairs[key] = true
		played[home] = int(played[home]) + 1
		homes[home] = int(homes[home]) + 1
		played[away] = int(played[away]) + 1
	for club in clubs:
		assert_eq(int(played[club]), 8, "%s does not play eight matches" % club)
		assert_eq(int(homes[club]), 4, "%s does not host four matches" % club)


func _fixture_keys(competition_id: String, stage: String) -> Array:
	var out: Array = []
	for fx in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND stage = ? ORDER BY id;", [competition_id, stage]):
		out.append("%s:%s:%s" % [fx["id"], fx["home_club_id"], fx["away_club_id"]])
	return out


func _loser_of(tie: Dictionary) -> String:
	var winner := str(tie.get("winner_club_id", ""))
	var home := str(tie.get("home_club_id", ""))
	return str(tie.get("away_club_id", "")) if winner == home else home
