extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_league_europe_speed")
var CACHE_DIR := TestScratch.dir("cache_league_europe_speed")
const SEED := 424242

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestUefaMint.create("_europe_pristine", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(built, "the Europe pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	open_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _season(name: String = "Europe"):
	assert_true(open_ready, "the Europe pristine was never minted")
	var previous = TestUefaMint.active()
	var season := TestSeasonMint.restore(SAVE_DIR, name, TestSeasonMint.PRISTINE, previous)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _settle(season, competition_id: String, round_id: String) -> void:
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
	if round_id == LeagueUefa.LEAGUE_STAGE:
		season.record.standings.recompute()
	else:
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id, "
			+ "pens_home = -1, pens_away = -1, extra_time = 0 "
			+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
		if LeagueEurope.KO_ROUNDS.has(round_id):
			LeagueUefaKnockout.after_round(season, competition_id, round_id)
	LeagueUefaState.advance(season, competition_id, round_id)


func _run_to(season, competition_id: String, last: String) -> void:
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		_settle(season, competition_id, round_id)
		if round_id == last:
			return


func test_the_hub_reads_three_competitions_and_their_pending_draws() -> void:
	var season = _season()
	var save = season.save
	var cards: Array = []
	for cid in LeagueEurope.active_ids(save):
		cards.append(LeagueEurope.card(save, str(cid)))
	assert_eq(cards.size(), 3, "Europe did not read three competitions")
	for card in cards:
		assert_true(str(card["stage"]).begins_with("QUALIFYING"), "a card has no qualifying stage")
		assert_gte(int(card["alive"]), 2, "a competition has no clubs alive")
		assert_true(str(card["next"]) != "", "a competition has no next UEFA night")
	assert_eq(str(save.current_date()), "2026-07-07", "the shared clock does not open on UEFA Q1")
	var opening := LeagueEuropeDraws.pending_draws(save).size()
	assert_gte(opening, 3, "the first-round draws are not pending")
	LeagueEuropeDraws.mark_seen(save, "UCL", "Q1")
	assert_eq(LeagueEuropeDraws.pending_draws(save).size(), opening - 1,
		"a shown draw is still pending")
	assert_eq(str(LeagueEurope.stage_of("UCL")), "Q1", "the UCL stage is not its first round")
	assert_eq(str(LeagueEurope.stage_label("UCL")), "QUALIFYING Q1", "the stage label is not Q1")
	assert_eq(str(LeagueEurope.stage_label("")), "NOT DRAWN", "an empty competition still has a stage")
	assert_eq(str(LeagueEurope.next_night(null)), "", "a missing save still names a UEFA night")
	assert_eq(LeagueEurope.tonight(null), [], "a missing save still lists tonight's ties")
	assert_eq(int(LeagueEurope.alive("")), 0, "an empty competition still has clubs alive")
	var data := LeagueEuropeDraws.draw_data(save, "UCL", "Q1")
	assert_true(str(data["title"]).contains("FIRST QUALIFYING ROUND"), "the draw lost its round")
	assert_eq((data["pots"] as Array).size(), 1, "a qualifying draw is not one pool")
	var ties := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'UCL' AND round_id = 'Q1';")
	assert_eq((data["fixtures"] as Array).size(), int(ties["n"]), "the draw lost a tie")
	var first: Dictionary = (data["fixtures"] as Array)[0]
	assert_true(str(first["home_name"]) != "", "a drawn pair has no home name")
	assert_true(str(first["away_name"]) != "", "a drawn pair has no away name")
	assert_true(LeagueEuropeDraws.seen(save, "UCL", "Q1"), "a shown round is not marked")
	assert_false(LeagueEuropeDraws.seen(save, "UCL", "Q2CH"), "an unseen round reads as shown")
	season.close()


func test_qualifying_drops_and_the_bracket_keep_their_reading() -> void:
	var season = _season()
	_run_to(season, "UCL", "KOPO")
	assert_true(LeagueUefa.has_stage("UCL", "KOPO"), "the UCL knockout play-off never opened")
	assert_true(LeagueEuropeDraws.pending_draws(season.save).size() >= 1, "the knockout draw is not pending")
	var drops := 0
	for round in LeagueEuropeTies.qualifying("UCL"):
		for tie in round["ties"]:
			if not (tie["drop"] as Dictionary).is_empty():
				drops += 1
				assert_true(LeagueEuropeTies.drop_label(tie["drop"]).begins_with("↓"),
					"a drop badge has no arrow")
	assert_gte(drops, 1, "no UCL tie carries a drop badge")
	var arrivals := LeagueEuropeTies.arrivals("UEL", "Q3CH")
	assert_false(arrivals.is_empty(), "nothing arrived in the UEL Q3 champions path")
	for club_id in arrivals:
		var label := LeagueEuropeTies.arrival_label(arrivals[club_id])
		assert_true(label.begins_with("←"), "an arrival badge has no arrow")
		assert_true(label.contains("UCL"), "an arrival does not name its source")
	var rounds: Array = LeagueEuropeTies.bracket("UCL")
	assert_gte(rounds.size(), 1, "the bracket has no round")
	var first: Dictionary = rounds[0]
	assert_eq(str(first["id"]), "KOPO", "the bracket does not start at the play-off")
	assert_eq((first["ties"] as Array).size(), 8, "the knockout play-off is not eight ties")
	for tie in first["ties"]:
		assert_eq((tie["legs"] as Array).size(), 2, "a two-legged tie lost a leg")
		assert_true(str(tie["agg"]) != "", "a tie has no aggregate")
		assert_true(str(tie["fixture"]) != "", "a tie has no fixture to watch")
	assert_gte(int(LeagueEurope.alive("UCL")), 16, "the play-off left too few clubs")
	var knockout := LeagueEurope.stage_of("UCL")
	assert_true(LeagueEurope.KO_ROUNDS.has(knockout), "the bracket left the knockout path")
	assert_eq(str(LeagueEurope.stage_label("UCL")), LeagueEurope.badge(knockout),
		"an open knockout stage has the wrong label")
	season.close()
	season = _season("Europe League Phase")
	_run_to(season, "UCL", "POLP")
	assert_true(str(LeagueEurope.stage_label("UCL")).begins_with("LEAGUE PHASE"),
		"the league phase label is wrong while it runs")
	assert_gte(int(LeagueEurope.alive("UCL")), 30, "the league phase lost its clubs")
	season.close()


func test_a_watched_tie_aggregates_both_legs() -> void:
	var season = _season()
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'UCL' AND round_id = 'Q1' AND tie_index = 0;")
	assert_false(tie.is_empty(), "the UCL Q1 has no first tie")
	var home := str(tie["home_club_id"])
	var away := str(tie["away_club_id"])
	var leg_one := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-1';")
	var leg_two := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-2';")
	assert_false(leg_one.is_empty(), "the UCL Q1 tie has no first leg")
	assert_false(leg_two.is_empty(), "the UCL Q1 tie has no second leg")
	LeagueUefaState.record_auto(season, leg_one, 2, 1)
	var after_one := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'UCL' AND round_id = 'Q1' AND tie_index = 0;")
	assert_eq(int(after_one["home_goals"]), 2, "the first leg was not added to the aggregate")
	assert_eq(str(after_one["winner_club_id"]), "", "a half-played tie named a winner")
	LeagueUefaState.record_auto(season, leg_two, 0, 1)
	var after_two := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'UCL' AND round_id = 'Q1' AND tie_index = 0;")
	assert_eq(int(after_two["home_goals"]), 3, "the second leg was added to the wrong side")
	assert_eq(int(after_two["away_goals"]), 1, "the second leg gave the away side the wrong goals")
	assert_eq(str(after_two["winner_club_id"]), home, "the aggregate did not settle the tie")
	assert_true(str(after_two["winner_club_id"]) != away, "the losing side was called the winner")
	season.close()


func test_a_club_with_no_coefficient_reads_the_association_floor() -> void:
	var season = _season()
	var save = season.save
	var values := LeagueUefaCoefficients.seeding_values(save, save.season_index())
	var assoc := LeagueUefaCoefficients.five_year(save, save.season_index())
	assert_gte(values.size(), 30, "the seeding values lost the field")
	var measured := 0
	for club_id in values.keys():
		var club_five := LeagueUefaCoefficients.club_five_year(save, save.season_index())
		var iso := LeagueUefa.association_of(str(club_id))
		var floor_value := 0.20 * float(assoc.get(iso, 0.0))
		var expected := maxf(float(club_five.get(club_id, 0.0)), floor_value)
		assert_almost_eq(float(values[club_id]), expected, 0.0001,
			"%s seeding value is not max(club, 0.20 x association)" % club_id)
		if floor_value > float(club_five.get(club_id, 0.0)):
			measured += 1
	assert_gte(measured, 1, "no club was lifted by the association floor")
	season.close()


func test_strength_falls_back_to_the_top_eleven_seniors() -> void:
	var season = _season("Strength Fallback")
	var row := PLDatabase.row(
		"SELECT club_id FROM player WHERE squad = 'starter' GROUP BY club_id LIMIT 1;")
	var club := str(row.get("club_id", ""))
	assert_true(club != "", "the fixture had no starter squad to measure")
	var starter := PLDatabase.row(
		"SELECT AVG(ovr) AS s FROM player WHERE club_id = ? AND squad = 'starter';", [club])
	assert_true(absf(LeagueEuropePicks.strength(club) - float(starter.get("s", 0.0))) < 0.001,
		"the measured strength drifted from the starter average")
	PLDatabase.execute("UPDATE player SET squad = '' WHERE club_id = ?;", [club])
	var top := PLDatabase.row(
		"SELECT AVG(ovr) AS s FROM (SELECT ovr FROM player WHERE club_id = ?"
		+ PlayerRoster.senior() + " ORDER BY ovr DESC LIMIT 11);", [club])
	assert_true(absf(LeagueEuropePicks.strength(club) - float(top.get("s", 0.0))) < 0.001,
		"the fallback strength did not use the top eleven seniors")


func test_eps_picks_walk_the_archived_places_before_strength() -> void:
	var season = _season("EPS Places")
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 3;")
	assert_eq(rows.size(), 3, "the fixture lacks Premier League clubs")
	var entered := str(rows[0]["id"])
	var first := str(rows[1]["id"])
	var second := str(rows[2]["id"])
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id IN (?, ?, ?);",
		[entered, first, second])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, "
		+ "role) VALUES ('UCL', 'club', ?, 'LS');", [entered])
	var taken := {first: true}
	var places: Array = [entered, first, second]
	assert_eq(LeagueEuropePicks.best_unentered("ENG", taken, places), second,
		"the EPS pick did not follow the archived place order")
	var holder := LeagueEuropePicks.draw("ENG", "PO", "eps", "place", places, taken,
		"PL", "UCL")
	assert_eq(str(holder.get("club", "")), second,
		"the EPS draw did not take the highest ranked unentered place")
	assert_eq(str(holder.get("source", "")), "EPS", "the EPS draw lost its source label")
	assert_ne(LeagueEuropePicks.best_unentered("SUI", {}, [entered]), entered,
		"the EPS pick did not skip a non-Swiss club")
	assert_eq(LeagueEuropePicks.strength("NO-SUCH-CLUB"), 0.0,
		"a missing club measured a non-zero strength")
	season.close()


func test_a_complete_bracket_keeps_its_table_and_names_three_winners() -> void:
	var season = _season()
	for cid in LeagueUefa.IDS:
		_run_to(season, str(cid), "F")
	var values := LeagueUefaCoefficients.seeding_values(season.save, season.save.season_index())
	var pots := LeagueEuropeDraws.pots(season.save, "UCL", LeagueUefa.LEAGUE_STAGE)
	assert_eq(pots.size(), 4, "the league phase is not four pots")
	var last := 999999.0
	for pot in pots:
		for club in pot:
			var value := float(values.get(str((club as Dictionary)["id"]), 0.0))
			assert_lte(value, last + 0.0001, "a pot places a stronger club below a weaker one")
			last = value
	var matches := LeagueUefa.league_matches("UCL")
	var knockout := PLDatabase.row(
		"SELECT home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = 'UCL' AND stage = 'KOPO' LIMIT 1;")
	assert_false(knockout.is_empty(), "the UCL knockout play-off has no fixture")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 3, away_goals = 0 WHERE id = ?;",
		[str(PLDatabase.row("SELECT id FROM league_fixture WHERE competition_id = 'UCL' "
			+ "AND stage = 'KOPO' LIMIT 1;")["id"])])
	season.record.standings.recompute()
	for row in PLDatabase.rows(
			"SELECT played FROM league_table WHERE competition_id = 'UCL';"):
		assert_eq(int(row["played"]), matches,
			"a knockout leg was counted in the UCL league table")
	var honours: Array = LeagueEurope.honours(season.save)
	assert_eq(honours.size(), 3, "the podium does not name three continental winners")
	for row in honours:
		assert_true(str(row["winner_name"]) != "", "a continental winner has no name")
		assert_true(str(row["runner_up_name"]) != "", "a continental runner-up has no name")
		assert_true(LeagueEurope.score_line(row).contains("–"), "a final has no score line")
		assert_true(str(LeagueEurope.stage_of(str(row["id"]))) == "F",
			"a completed competition is not at its final")
		assert_eq(int(LeagueEurope.alive(str(row["id"]))), 2, "a final does not list two clubs")
		assert_eq(str(LeagueEurope.stage_label(str(row["id"]))), "FINAL · COMPLETE",
			"a finished final has the wrong stage label")
	assert_eq(str(LeagueEurope.next_night(season.save, "UCL")), "",
		"a finished UCL still has a night ahead")
	assert_eq(str(LeagueEurope.stage_label("UCL")), "FINAL · COMPLETE",
		"UCL did not read as a finished final")
	season.close()


func test_pot_reads_reuse_the_cached_club_identity() -> void:
	var row := PLDatabase.row(
		"SELECT id, name, short, country FROM club WHERE competition_id = 'PL' AND stub = 0 "
		+ "ORDER BY name LIMIT 1;")
	assert_false(row.is_empty(), "the Premier League has no club")
	var club_id := str(row["id"])
	LeagueEuropeDraws.pot([club_id])
	PLDatabase.query_count = 0
	var pot := LeagueEuropeDraws.pot([club_id])
	assert_eq(PLDatabase.query_count, 0, "a warm club identity was re-queried")
	var entry: Dictionary = pot[0]
	assert_eq(str(entry.get("id", "")), club_id, "the pot lost the club id")
	assert_eq(str(entry.get("name", "")), str(row["name"]), "the pot lost the club name")
	assert_eq(str(entry.get("short", "")), str(row["short"]), "the pot lost the club short")
	assert_eq(str(entry.get("country", "")), str(row["country"]), "the pot lost the club country")
	var unknown: Dictionary = LeagueEuropeDraws.pot(["NO_SUCH_CLUB"])[0]
	assert_eq(str(unknown.get("name", "")), "NO_SUCH_CLUB", "a pot invented a club name")
	assert_eq(str(unknown.get("short", "")), "NO_SUCH_CLUB", "a pot invented a club short")
	assert_eq(str(unknown.get("country", "")), "", "a pot invented a club country")


func test_the_batched_stage_states_match_the_single_round_reads() -> void:
	var season = _season("Europe States")
	for cid in LeagueUefa.IDS:
		var states := LeagueUefa.stage_states(str(cid))
		for rid in LeagueUefa.round_ids(str(cid)):
			var round_id := str(rid)
			var state: Dictionary = states.get(round_id, {})
			assert_eq(bool(state.get("has", false)), LeagueUefa.has_stage(str(cid), round_id),
				"%s %s presence differs from the single read" % [cid, round_id])
			assert_eq(bool(state.get("complete", false)),
				LeagueUefa.stage_complete(str(cid), round_id),
				"%s %s completion differs from the single read" % [cid, round_id])
		assert_eq(LeagueEurope.stage_of(str(cid)),
			LeagueEurope.stage_of(str(cid), states), "stage_of ignored the supplied states")
		assert_eq(LeagueEurope.stage_label(str(cid)),
			LeagueEurope.stage_label(str(cid), states),
			"stage_label ignored the supplied states")
	season.close()


func test_the_batched_membership_drops_and_bands_match_their_single_reads() -> void:
	var season = _season("Europe Batches")
	var save = season.save
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id "
		+ "WHERE competition_id = 'UCL' AND round_id = 'Q1' AND tie_index = 0;")
	var roles := LeagueMembership.members_by_role("UCL")
	for rid in LeagueUefa.round_ids("UCL"):
		assert_eq(roles.get(str(rid), []), LeagueMembership.members("UCL", str(rid)),
			"the batched UCL membership lost the %s row" % str(rid))
	var indexed := LeagueContinentalDrops.losers_by_round(LeagueUefa.IDS)
	for cid in LeagueUefa.IDS:
		for rid in LeagueUefa.round_ids(str(cid)):
			var got: Array = (indexed.get(str(cid), {}) as Dictionary).get(str(rid), [])
			assert_eq(got, LeagueContinentalDrops.losers(str(cid), str(rid)),
				"%s %s losers differ from the batched index" % [cid, str(rid)])
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM league_table WHERE competition_id = 'UCL' "
			+ "UNION SELECT DISTINCT member_id FROM competition_member "
			+ "WHERE competition_id = 'UCL' AND member_kind = 'club' ORDER BY 1;"):
		clubs.append(str(row["club_id"]))
	var bands := LeagueUefaPots.bands(save, "UCL", save.season_index(), clubs)
	for i in range(mini(clubs.size(), 4)):
		var club_id := str(clubs[i])
		assert_eq(int(bands.get(club_id, -1)),
			LeagueUefaPots.band(save, "UCL", save.season_index(), clubs, club_id),
			"%s reads another band than its single lookup" % club_id)
	var rows := LeagueEuropeEntries.entrants(save, "UCL")
	assert_gte(rows.size(), 36, "the entrants list lost its rows")
	for row in rows:
		var club_id := str((row as Dictionary)["club"])
		assert_eq(int((row as Dictionary)["band"]),
			int(bands.get(club_id, LeagueUefaPots.POTS)),
			"%s entrant band differs from the batch" % club_id)
	season.close()


func test_the_entrant_open_batches_its_queries() -> void:
	var season = _season("Europe Entrant Queries")
	var save = season.save
	PLDatabase.invalidate_caches()
	PLDatabase.query_count = 0
	var rows := LeagueEuropeEntries.entrants(save, "UCL")
	var used := PLDatabase.query_count
	assert_gte(rows.size(), 36, "the entrants list lost its rows")
	assert_lte(used, 30, "entrants opened %d queries; the batch should stay small" % used)
	season.close()
