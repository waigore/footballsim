extends GdToolsTest


const SAVE_DIR := "saves_australia_season"
const CACHE_DIR := "cache_australia_season"
const SOLO_SNAP := "_aus_solo.sqlite"
const MIXED_SNAP := "_aus_mixed.sqlite"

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
	var solo := LeagueSeasonReport.create("_aus_solo_base", "generated", "fixture_days", 2602,
		["ALM"], false, [], false)
	assert_not_null(solo, "the A-League pristine was not created")
	TestSeasonMint.snapshot(solo, save_path, SOLO_SNAP)
	solo.close()
	var mixed := LeagueSeasonReport.create("_aus_mixed_base", "generated", "fixture_days", 2603,
		["PL", "ALM"], false, [], false)
	assert_not_null(mixed, "the Europe and Australia pristine was not created")
	TestSeasonMint.snapshot(mixed, save_path, MIXED_SNAP)
	mixed.close()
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


func _fresh(name: String, snap: String):
	assert_true(pristine_ready, "the Australia pristines were never snapped")
	var season := TestSeasonMint.restore(save_path, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _finish(competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played' AND competition_id = ?;", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3, str(row["id"])])
	PLDatabase.transaction("COMMIT;")


func _roll(season) -> Dictionary:
	var cycle := SeasonCycleState.finished_cycle(season) if SeasonCycleState.multi_cycle(season) \
		else ""
	return SeasonRolloverRun.new(season, {
		"hemisphere": cycle,
		"competitions": SeasonCycleState.competitions(season, cycle) if cycle != "" else [],
		"played_index": SeasonHemisphereRollover.index_of(season.save, cycle) if cycle != "" \
			else season.save.season_index(),
		"index": (SeasonHemisphereRollover.index_of(season.save, cycle) if cycle != "" \
			else season.save.season_index()) + 1,
		"played_label": SeasonHemisphereRollover.label_of(season.save, cycle) if cycle != "" \
			else season.save.season_label(),
		"from_date": str(season.save.current_date()),
	}).run()


func _alm_fixtures(unplayed_only: bool) -> Array:
	return PLDatabase.rows(
		"SELECT home_club_id, away_club_id, kickoff, matchday FROM league_fixture "
		+ "WHERE competition_id = 'ALM'" + (" AND status <> 'played';" if unplayed_only else ";"))


func test_the_generated_a_league_is_twenty_six_rounds_on_its_own_cycle() -> void:
	var season = _fresh("solo_calendar", SOLO_SNAP)
	var rows := _alm_fixtures(false)
	assert_eq(rows.size(), 156, "the generated A-League is not 156 matches")
	var games := {}
	var homes := {}
	var rounds := {}
	for row in rows:
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		games[home] = int(games.get(home, 0)) + 1
		games[away] = int(games.get(away, 0)) + 1
		homes[home] = int(homes.get(home, 0)) + 1
		rounds[int(row["matchday"])] = true
		assert_true(str(row["kickoff"]) >= "2026-10-16" and str(row["kickoff"]) <= "2027-05-09",
			"an A-League round falls outside October to May")
	assert_eq(rounds.size(), 26, "the A-League is not twenty-six rounds")
	for club in games.keys():
		assert_eq(int(games[club]), 26, "%s does not play twenty-six matches" % club)
		assert_between(int(homes.get(club, 0)), 12, 14, "%s has an unbalanced home split" % club)
	assert_eq(SeasonHemisphere.cycles(season), [SeasonHemisphere.AUSTRALIA],
		"the A-League does not ride the Australian cycle")
	assert_true(SeasonHemisphere.split_year(SeasonHemisphere.AUSTRALIA),
		"the Australian cycle lost its split-year label")
	assert_false(SeasonHemisphere.split_year(SeasonHemisphere.SOUTH_AMERICA),
		"South America became a split-year cycle")


func test_an_australia_only_save_rolls_over_in_mid_june() -> void:
	var season = _fresh("solo_roll", SOLO_SNAP)
	_finish("ALM")
	TestSeasonMint.mark_finished(season)
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Australian rollover failed")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.season_label(), "2027-28", "the next season is not 2027-28")
	assert_eq(str(season.save.current_date()), "2027-06-15",
		"the clock did not land on the mid-June rollover")
	var rows := _alm_fixtures(true)
	assert_eq(rows.size(), 156, "the next A-League lost its third round-robin")
	for row in rows:
		assert_true(str(row["kickoff"]) >= "2027-10-16",
			"a next-season round starts before October")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'ALM' AND stub = 0;").get("n", 0)), 12,
		"the closed league gained or lost a club")
	assert_eq(ConstraintOracles.breaches_for("rollover"), [],
		"the Australian rollover tripped a rollover predicate")


func test_cycle_state_owner_queries_both_cycles_and_scopes_fixtures() -> void:
	var season = _fresh("cycle_state", MIXED_SNAP)
	assert_true(SeasonCycleState.multi_cycle(season), "the mixed save is not multi-cycle")
	assert_eq(SeasonCycleState.competitions(season, SeasonHemisphere.EUROPE), ["PL"],
		"the Europe competitions drifted")
	assert_eq(SeasonCycleState.competitions(season, SeasonHemisphere.AUSTRALIA), ["ALM"],
		"the Australia competitions drifted")
	assert_false(SeasonCycleState.fast_only(season, SeasonHemisphere.AUSTRALIA),
		"a Full A-League read as Fast-only")
	assert_false(SeasonCycleState.finished(season, SeasonHemisphere.AUSTRALIA),
		"an unplayed Australian cycle read as finished")
	assert_eq(SeasonCycleState.unplayed(season, SeasonHemisphere.AUSTRALIA), 156,
		"the Australian cycle unplayed count drifted")
	assert_true(SeasonCycleState.next_date(season, SeasonHemisphere.AUSTRALIA) != "",
		"the Australian next date is empty")
	assert_eq(SeasonCycleState.next_date_outside(season, SeasonHemisphere.EUROPE),
		SeasonCycleState.next_date(season, SeasonHemisphere.AUSTRALIA),
		"the cross-cycle next date drifted")
	assert_eq(SeasonCycleState.finished_cycle(season), "",
		"an open mixed save named a finished cycle")
	var before: Array = season.save.actives.duplicate()
	var scoped_actives: Array = SeasonCycleState.scoped(season, ["ALM"], func() -> Variant:
		return season.save.actives.duplicate())
	assert_eq(scoped_actives, ["ALM"], "the scoped cycle did not narrow the active list")
	assert_eq(season.save.actives, before, "the scoped cycle did not restore the active list")
	assert_eq(season.record.fixtures.scope, [], "the scoped cycle kept a fixture scope")


func test_a_mixed_save_rolls_australia_without_moving_europe() -> void:
	var season = _fresh("mixed_roll", MIXED_SNAP)
	assert_eq(SeasonHemisphere.cycles(season),
		[SeasonHemisphere.EUROPE, SeasonHemisphere.AUSTRALIA], "the save is not two cycles")
	_finish("ALM")
	assert_true(LeagueFinalsSeries.maybe_apply(season), "the mixed save did not install the finals")
	assert_eq(_play_finals(season), 7, "the mixed Finals Series is not seven matches")
	assert_true(SeasonCycleState.finished(season, SeasonHemisphere.AUSTRALIA),
		"the Australian cycle is not finished")
	var result := _roll(season)
	assert_true(bool(result.get("ok", false)), "the Australian hemisphere rollover failed")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.AUSTRALIA,
		"the wrong cycle rolled")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.AUSTRALIA), 1,
		"the Australian index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"Europe moved with Australia")
	assert_eq(SeasonHemisphere.label(season.save, SeasonHemisphere.AUSTRALIA), "2027-28",
		"the Australian label is not split-year")
	assert_eq(season.save.season_label(), "2026-27", "Europe's label moved")
	assert_eq(_alm_fixtures(true).size(), 156, "the scoped rollover lost the third round-robin")
	assert_eq(_ties("FINALS_GF").size(), 0, "the scoped rollover kept last season's finals")
	assert_eq(LeagueFinalsSeries.honours(season.save, "ALM").size(), 1,
		"the scoped rollover lost the Champions record")
	assert_eq(ConstraintOracles.breaches_for("rollover"), [],
		"the scoped rollover tripped a rollover predicate")


func _all_drawn() -> Array:
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 1 WHERE competition_id = 'ALM';")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'ALM' ORDER BY id;"):
		ids.append(str(row["id"]))
	return ids


func _club_name(club_id: String) -> String:
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id])
		.get("name", club_id))


func _ladder(season) -> Array:
	season.record.standings.recompute()
	var out: Array = []
	for row in season.record.standings.table("ALM"):
		out.append(str((row as Dictionary)["club_id"]))
	return out


func test_a_dead_level_ladder_falls_to_seeded_lots_then_fair_play() -> void:
	var season = _fresh("ladder_lots", SOLO_SNAP)
	var ids := _all_drawn()
	var seed := int(str(season.save.meta.get("seed", "0")))
	var lots := ids.duplicate()
	lots.sort_custom(func(a: String, b: String) -> bool:
		return LadderTiebreak.lot(seed, a) > LadderTiebreak.lot(seed, b))
	assert_eq(_ladder(season), lots, "a dead level ladder did not fall to the seeded lots")
	assert_eq(_ladder(season), lots, "the seeded lots are not deterministic")
	var leader := str(lots[0])
	var fixture := str(PLDatabase.row("SELECT id FROM league_fixture WHERE competition_id = 'ALM' "
		+ "AND home_club_id = ? LIMIT 1;", [leader]).get("id", ""))
	PLDatabase.execute("INSERT INTO match_event (fixture_id, minute, kind, club_id) "
		+ "VALUES (?, 30, 'yellow', ?);", [fixture, leader])
	var booked := _ladder(season)
	assert_eq(str(booked[booked.size() - 1]), leader, "a booking did not drop the leader on Fair Play")
	assert_eq(int(LadderTiebreak.fair_play("ALM", [{"club_id": leader}],
		{"fair_play": {"red": 4}}).get(leader, 0)), 1, "a yellow is not one Fair Play point")


func test_asian_bands_skip_new_zealand_and_pass_acl_two_down_without_the_cup() -> void:
	var season = _fresh("afc_bands", SOLO_SNAP)
	_all_drawn()
	var ladder := _ladder(season)
	var projected := CompetitionProjection.project(season, "ALM")
	var eligible: Array = []
	var bands := {}
	for row in projected["rows"]:
		var club := str((row as Dictionary)["club_id"])
		bands[club] = str((row as Dictionary).get("continental_comp", ""))
		if str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club])
				.get("country", "")) == "AUS":
			eligible.append(club)
		elif bands[club] != "":
			fail("New Zealand's %s holds an Asian band" % club)
	assert_eq([bands[eligible[0]], bands[eligible[1]], bands[eligible[2]]],
		["ACLE", "ACLE", "ACL2"], "the Asian bands do not follow the eligible ladder")
	assert_eq(bands[eligible[3]], "", "a fourth eligible club holds an Asian band")
	var notes: Array = projected["notes"]
	assert_has(notes, "AUSTRALIA CUP OFF · ACL TWO PASSES TO THE 3RD ELIGIBLE CLUB",
		"the cup-off pass-down is not noted")
	for i in 3:
		var club := str(ladder[i])
		if not eligible.has(club):
			assert_has(notes, "%s · NZL · INELIGIBLE FOR AFC" % _club_name(club),
				"a top-three New Zealand club is not flagged")
	assert_false(CompetitionProjectionAfc.applies("PL"), "Asian bands leaked into England")
	var places := CompetitionProjectionAfc.places(season, projected["rows"])
	assert_eq(places.size(), 3, "the podium does not list three Asian places")
	assert_eq([str(places[0]["club_id"]), str(places[0]["reason"])], [eligible[0], "ACLE LS"],
		"the podium's first Asian place is not the top eligible club")
	assert_eq(str(places[2]["reason"]), "ACL2 GS", "the podium lost ACL Two")
	assert_eq(GeometryAsiaScopes.band_breaches(GeometryAsiaScopes.context(projected["rows"])), [],
		"the projected Asian places breach their geometry")
	var corpus: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/season_geometry_plants.json"))
	for spec in (corpus as Dictionary).get("plants", []):
		if str((spec as Dictionary)["name"]) == "new_zealand_asian_band":
			var caught := GeometryAsiaScopes.band_breaches((spec as Dictionary)["overrides"])
			assert_eq(caught.size(), 1, "the New Zealand band plant did not trip one breach")
			assert_eq(str((caught[0] as Dictionary)["id"]) if not caught.is_empty() else "",
				"C-GEOM-21", "the band plant tripped another predicate")
	var doubled := {"rows": [{"club_id": "A", "country": "AUS", "continental_comp": "ACL2"},
		{"club_id": "B", "country": "AUS", "continental_comp": "ACL2"}]}
	assert_eq(GeometryAsiaScopes.band_breaches(doubled).size(), 1,
		"a second ACL Two place was not caught")


func test_the_ladder_rules_name_finals_places_and_twelve_steps() -> void:
	var season = _fresh("ladder_rules", SOLO_SNAP)
	var rules: Dictionary = season.save.rules_for("ALM")
	assert_eq(LeagueFinalsRules.bands(rules), [LeagueFinalsRules.BYE, LeagueFinalsRules.ZONE],
		"the A-League does not band two byes then the elimination finals")
	var zones: Array = []
	for position in [1, 2, 3, 6, 7, 12]:
		zones.append(LeagueFinalsRules.zone(position, rules))
	assert_eq(zones, ["finals_bye", "finals_bye", "finals", "finals", "", ""],
		"the ladder does not mark two byes, four finalists and no relegation")
	assert_eq(LeagueFinalsRules.bands({"clubs": 20}), [], "an open league grew finals bands")
	assert_eq(LeagueFinalsRules.bands({"finals": {"qualifiers": 4, "rounds": []}}),
		[LeagueFinalsRules.ZONE], "a series with no opening pairs grew byes")
	assert_eq(LeagueFinalsRules.zone(0, rules), "", "position zero sat in the finals")
	var chain := CompetitionProjectionTiebreakers.pick("ALM", rules)
	assert_eq(chain.size(), 12, "the RULES sheet does not list the twelve ladder steps")
	assert_eq([chain[0], chain[6], chain[11]], ["POINTS", "FEWEST FAIR PLAY POINTS",
		"SEEDED LOTS"], "the RULES ladder misplaces points, Fair Play or the lots")
	assert_eq(CompetitionProjectionTiebreakers.pick("ALM", {"tiebreak_order": ["odd_step"]}),
		["ODD_STEP"], "an unnamed ladder step is not shown as written")


func test_the_table_marks_the_finals_places_and_no_relegation() -> void:
	var season = _fresh("table_bands", SOLO_SNAP)
	var rules: Dictionary = season.save.rules_for("ALM")
	var bands := LeagueTableChrome.bands_for(rules)
	assert_eq(bands, ["finals_bye", "finals"], "the legend is not SF BYE then FINALS")
	assert_eq(LeagueTableChrome.labels_for(bands, false), ["SF BYE", "FINALS"],
		"the finals legend labels are wrong")
	var zones: Array = []
	for position in [1, 2, 3, 6, 7, 12]:
		zones.append(LeagueTableChrome.zone_for({"position": position}, rules))
	assert_eq(zones, ["finals_bye", "finals_bye", "finals", "finals", "", ""],
		"the table stripes do not mark two byes, four finalists and no relegation")
	assert_ne(LeagueChrome.zone_color("finals"), LeagueChrome.zone_color(""),
		"the finals stripe has no colour")
	assert_ne(LeagueChrome.zone_color("finals_bye"), LeagueChrome.zone_color("finals"),
		"a semi-final bye looks like an elimination final")
	assert_has(LeagueTableChrome.bands_for({"relegation_places": 3, "ucl_places": 4}),
		"relegation", "an open league lost its relegation band")
	var bold := UiTheme.bold()
	var drawn := ChromeDensity.read_size(9)
	assert_almost_eq(LeagueTableChrome.legend_width(bold, ["SF BYE", "FINALS"], 9),
		bold.get_string_size("SF BYE", HORIZONTAL_ALIGNMENT_LEFT, -1, drawn).x
		+ bold.get_string_size("FINALS", HORIZONTAL_ALIGNMENT_LEFT, -1, drawn).x
		+ LeagueTableChrome.GAP, 0.01, "the legend measures labels at a size it does not draw")


func test_the_ladder_tail_ranks_head_to_head_then_away_then_home() -> void:
	var season = _fresh("ladder_tail", SOLO_SNAP)
	var ids := _all_drawn()
	var a := str(ids[0])
	var b := str(ids[1])
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 2, away_goals = 0 "
		+ "WHERE id = (SELECT id FROM league_fixture WHERE competition_id = 'ALM' "
		+ "AND home_club_id = ? AND away_club_id = ? LIMIT 1);", [b, a])
	var rules: Dictionary = season.save.rules_for("ALM")
	var rows: Array = [{"club_id": a, "points": 10}, {"club_id": b, "points": 10}]
	assert_eq(LadderTiebreak.sort_table("ALM", rows, rules).map(
		func(row: Dictionary) -> String: return str(row["club_id"])), [b, a],
		"head-to-head points did not split level clubs")
	var tail := ["points", "away_gd", "away_goals_rate", "home_gd", "home_goals_rate"]
	var x := {"club_id": "X", "club_name": "X", "points": 5, "away_gf": 4, "away_ga": 2,
		"away_played": 4, "home_gf": 1, "home_ga": 0, "home_played": 1}
	var y := {"club_id": "Y", "club_name": "Y", "points": 5, "away_gf": 3, "away_ga": 1,
		"away_played": 2, "home_gf": 5, "home_ga": 0, "home_played": 2}
	assert_eq(str((LadderTiebreak.rank([x, y], tail, {}) as Array)[0]["club_id"]), "Y",
		"away goals per away match did not split equal away goal difference")
	y["away_played"] = 4
	y["away_gf"] = 4
	y["away_ga"] = 2
	assert_eq(str((LadderTiebreak.rank([x, y], tail, {}) as Array)[0]["club_id"]), "Y",
		"home goal difference did not split an equal away record")
	assert_false(LadderTiebreak.applies({"clubs": 20, "h2h_tiebreak": false}),
		"a league without a ladder order picked up the A-League ladder tail")


func _play_finals(season) -> int:
	var played := 0
	for _guard in range(12):
		var fx := PLDatabase.row("SELECT * FROM league_fixture WHERE competition_id = 'ALM' "
			+ "AND stage LIKE 'FINALS_%' AND status <> 'played' ORDER BY kickoff, id LIMIT 1;")
		if fx.is_empty():
			break
		season.watching_fixture = str(fx["id"])
		assert_false(LeagueSeasonWatch.settle_as_auto(season, str(fx["id"])).is_empty(),
			"a finals match did not settle")
		played += 1
	return played


func _ties(stage: String) -> Array:
	return PLDatabase.rows("SELECT * FROM cup_tie WHERE competition_id = 'ALM' AND round_id = ? "
		+ "ORDER BY tie_index;", [stage])


func test_the_finals_series_crowns_champions_apart_from_the_premiers() -> void:
	var season = _fresh("finals", SOLO_SNAP)
	_finish("ALM")
	season.record.standings.recompute()
	var table: Array = season.record.standings.table("ALM")
	var seat := {}
	for row in table:
		seat[str(row["club_id"])] = int(row["position"])
	assert_true(LeagueSplits.maybe_apply_for(season, "ALM"), "the finals did not install")
	assert_false(LeagueFinalsSeries.maybe_install(season, "ALM"), "the finals installed twice")
	assert_eq(int(LeagueFinalsRules.round_rule("ALM", "FINALS_SF").get("legs", 0)), 2,
		"the semi-finals are not two legs")
	assert_false(bool(LeagueFinalsRules.round_rule("ALM", "FINALS_GF").get("away_goals", true)),
		"the Grand Final counts away goals")
	assert_eq(LeagueFinalsRules.round_rule("PL", "FINALS_GF"), {},
		"the Premier League picked up a Finals Series")
	var ef := _ties("FINALS_EF")
	assert_eq(ef.size(), 2, "the elimination finals are not two ties")
	assert_eq(GeometryFinalsScopes.bracket_breaches(GeometryFinalsScopes.context(season, "ALM")),
		[], "the freshly drawn Finals Series breaches its geometry")
	assert_eq([seat[str(ef[0]["home_club_id"])], seat[str(ef[0]["away_club_id"])]], [3, 6],
		"3rd does not host 6th")
	assert_eq([seat[str(ef[1]["home_club_id"])], seat[str(ef[1]["away_club_id"])]], [4, 5],
		"4th does not host 5th")
	assert_eq(_play_finals(season), 7, "the Finals Series is not seven matches")
	var done := _ties("FINALS_EF")
	var winners: Array = [str(done[0]["winner_club_id"]), str(done[1]["winner_club_id"])]
	winners.sort_custom(func(a: String, b: String) -> bool: return seat[a] < seat[b])
	var sf := _ties("FINALS_SF")
	assert_eq(seat[str(sf[0]["away_club_id"])], 1, "1st does not host the second leg")
	assert_eq(str(sf[0]["home_club_id"]), str(winners[1]), "1st does not meet the lower EF winner")
	assert_eq(seat[str(sf[1]["away_club_id"])], 2, "2nd does not host the second leg")
	assert_eq(str(sf[1]["home_club_id"]), str(winners[0]), "2nd does not meet the higher EF winner")
	var gf := _ties("FINALS_GF")
	assert_eq(gf.size(), 1, "there is not one Grand Final")
	assert_lt(seat[str(gf[0]["home_club_id"])], seat[str(gf[0]["away_club_id"])],
		"the higher-placed finalist does not host the Grand Final")
	var honours := LeagueFinalsSeries.honours(season.save, "ALM")
	assert_eq(honours.size(), 1, "the Premiers and Champions were not recorded once")
	assert_eq(str(honours[0]["premiers"]), str(table[0]["club_id"]), "the Premiers are not 1st")
	assert_eq(str(honours[0]["champions"]), str(gf[0]["winner_club_id"]),
		"the Champions are not the Grand Final winner")
	assert_eq(GeometryFinalsScopes.bracket_breaches(GeometryFinalsScopes.context(season, "ALM")),
		[], "the crowned Finals Series breaches its geometry")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM club_ledger WHERE counterparty = "
		+ "'ALM:champions' AND club_id = ?;", [str(gf[0]["winner_club_id"])]).get("n", 0)), 1,
		"the Champions bonus was not paid once")
	var page := WikiFinalsHonours.league_blocks("ALM")
	assert_eq(page.size(), 2, "the league page has no Premiers and Champions table")
	if page.size() == 2:
		assert_eq(((page[1]["rows"] as Array)[0] as Dictionary)["cells"],
			["SEASON %d" % (int(honours[0]["season_index"]) + 1), _club_name(str(table[0]["club_id"])),
			_club_name(str(gf[0]["winner_club_id"]))], "the league page misnames the Premiers or Champions")
	var titles := WikiFinalsHonours.club_blocks(str(gf[0]["winner_club_id"]), "ALM")
	assert_eq(titles.size(), 2, "the Champions' club page has no honours")
	if titles.size() == 2:
		assert_eq(((titles[1]["items"] as Array)[1] as Array).slice(0, 2), ["CHAMPIONS", "1"],
			"the club page does not count the Champions title")
	assert_eq(WikiFinalsHonours.league_blocks("PL"), [], "a league without finals grew an honours table")
	assert_eq(WikiFinalsHonours.club_blocks(str(table[11]["club_id"]), "ALM"), [],
		"a club with no title grew an honours section")
	season.record.standings.recompute()
	for row in season.record.standings.table("ALM"):
		assert_eq(int(row["played"]), 26, "a finals match leaked into the ladder")
	assert_eq(_alm_fixtures(true).size(), 0, "the A-League did not finish after the Grand Final")
	var section := {"champion": {"club_id": str(table[0]["club_id"])}}
	LeagueFinalsSeries.decorate(season, "ALM", section)
	assert_eq(str(section["champions"]["club_id"]), str(gf[0]["winner_club_id"]),
		"the podium does not name the Champions")
	assert_eq(str(section["finalist"]["club_id"]),
		LeagueTieStore.runner_up_of("ALM", "FINALS_GF"), "the podium lost the losing finalist")
	assert_eq((section["finals"] as Array).size(), 3, "the podium bracket is not three rounds")
	var sheet := LeagueCupView.cup(season, "ALM", "")
	assert_false(bool(sheet["inactive"]), "the Finals Series sheet reads inactive")
	assert_true(str(sheet["name"]).ends_with("FINALS"), "the Finals Series sheet lost its title")
	assert_eq([(sheet["rounds"] as Array).size(), int(sheet["clubs"])], [3, 6],
		"the Finals Series sheet is not three rounds of six clubs")
	assert_eq(str(sheet["winner"]), _club_name(str(gf[0]["winner_club_id"])),
		"the Finals Series sheet does not crown the Grand Final winner")
	assert_eq(str((sheet["rounds"] as Array)[1]["name"]), "SEMI-FINAL",
		"the Finals Series sheet lost its round names")
	assert_true(bool(LeagueCupView.cup(season, "PL", "")["inactive"]),
		"a league without finals opened a Finals Series sheet")
	TestSeasonMint.mark_finished(season)
	assert_true(bool(_roll(season).get("ok", false)), "the rollover failed")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'ALM';")
		.get("n", 0)), 0, "the finals ties survived the rollover")


func test_the_australia_cup_crowns_one_winner_and_redraws_on_its_own_rollover() -> void:
	var season := TestCupMint.create("_auc_mixed", "generated", "fixture_days", 2605,
		["PL", "ALM"], true, ["Australia"])
	assert_not_null(season, "the mixed cup save was not created")
	opened.append(season)
	assert_eq(SeasonHemisphere.cups(season, SeasonHemisphere.AUSTRALIA), ["AUC"],
		"the Australia Cup does not ride the Australian cycle")
	TestCupMint.crown_cups(season, ["AUC"])
	var winner := LeagueCupState.winner("AUC")
	assert_ne(winner, "", "the Australia Cup crowned nobody")
	assert_ne(str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [winner])
		.get("country", "")), "NZL", "a New Zealand club won the Australia Cup")
	var stub := int(PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [winner])
		.get("stub", 0)) == 1
	assert_eq(CompetitionProjectionAfc.two_holder(season, [winner, "x", "y"]),
		winner if stub else "y", "a qualified cup winner did not pass ACL Two down the ladder")
	assert_eq(CompetitionProjectionAfc.two_holder(season, ["x", "y", "z", winner]), winner,
		"the Australia Cup winner did not hold ACL Two")
	var notes: Array = CompetitionProjection.project(season, "ALM")["notes"]
	if stub:
		assert_has(notes, "ACL TWO · %s · AUSTRALIA CUP WINNER" % _club_name(winner),
			"the stub cup winner is not named on the rules")
	assert_false(notes.has("ACL TWO · AUSTRALIA CUP WINNER TO BE DECIDED"),
		"a crowned Australia Cup still reads undecided")
	_finish("ALM")
	assert_true(SeasonCycleState.finished(season, SeasonHemisphere.AUSTRALIA),
		"the Australian cycle is not finished")
	var result := _roll(season)
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.AUSTRALIA,
		"the wrong cycle rolled")
	assert_eq(int(result.get("pools", 0)), 1, "the Australian rollover did not rebuild one pool")
	assert_eq(LeagueCupState.winner("AUC"), "", "last season's Australia Cup survived the rollover")
	var rows := PLDatabase.rows("SELECT kickoff FROM league_fixture "
		+ "WHERE competition_id = 'AUC' AND stage = 'R32';")
	assert_eq(rows.size(), 16, "the scoped rollover did not redraw the Australia Cup")
	for row in rows:
		assert_true(str(row["kickoff"]).begins_with("2027-07"),
			"the next Australia Cup round of 32 is not in July 2027")
	assert_eq(GeometryCupScopes.australia_cup_breaches(), [],
		"the rebuilt Australia Cup pool breaches its geometry")


func test_a_scoped_rollover_relists_eligible_players_while_the_window_is_open() -> void:
	var season = _fresh("mixed_europe_unlisted", MIXED_SNAP)
	_finish("PL")
	_finish("ALM")
	season.save.set_date("2027-05-23")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = 'PL' "
		+ "AND state = 'registered' ORDER BY player_id LIMIT 1;", [club]).get("player_id", ""))
	assert_true(club != "" and player != "", "no registered PL player was available to unlist")
	PLDatabase.execute("UPDATE player_registration SET state = 'unlisted' "
		+ "WHERE club_id = ? AND player_id = ? AND competition_id = 'PL';", [club, player])
	var prev := MarketConstraints.assert_on_breach
	MarketConstraints.assert_on_breach = false
	var result := _roll(season)
	var report := MarketConstraints.scan("world")
	MarketConstraints.assert_on_breach = prev
	assert_true(bool(result.get("ok", false)), "the scoped Europe rollover failed")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.EUROPE,
		"the wrong cycle rolled")
	var state := str(PLDatabase.row(
		"SELECT state FROM player_registration WHERE club_id = ? AND player_id = ? "
		+ "AND competition_id = 'PL';", [club, player]).get("state", ""))
	assert_eq(state, "registered",
		"the scoped rollover left an eligible player unlisted after the window opened")
	var listing := false
	for item in report.get("breaches", []):
		if str((item as Dictionary).get("id", "")) == "C-ELIG-12":
			listing = true
			break
	assert_false(listing, "the scoped rollover tripped C-ELIG-12: %s"
		% JSON.stringify(report.get("breaches", [])))


func test_the_landing_only_pulls_the_australian_cycle_back_to_june() -> void:
	var season = _fresh("landing", MIXED_SNAP)
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.AUSTRALIA, "2027-10-23"),
		"2027-06-15", "the Australian cycle did not land in mid-June")
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.AUSTRALIA, "2027-06-01"),
		"2027-06-01", "an earlier fixture was pushed later")
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.EUROPE, "2027-08-14"),
		"2027-08-14", "Europe was pulled back")
	assert_eq(SeasonHemisphere.landing(season, "", "2027-08-14"), "2027-08-14",
		"a two-cycle save landed on one cycle's day")
	assert_eq(SeasonHemisphere.landing(season, SeasonHemisphere.AUSTRALIA, ""), "",
		"an empty date gained a landing")
