extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_uefa_ledger")
var CACHE_DIR := TestScratch.dir("cache_uefa_ledger")
const SEED := 909091

var season = null
var played := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestUefaMint.create("_uefa_ledger", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(season, "no ledger season")


func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_settlement_writes_a_club_ledger() -> void:
	_play_once()
	var settled := LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	assert_true(bool(settled.get("ok", true)), "settlement refused a played competition")
	assert_gte(int(settled["written"]), 30, "settlement wrote no club rows")
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM uefa_club_coefficient WHERE season_index = 0;")
	assert_eq(int(total["n"]), int(settled["written"]), "the ledger row count drifted")
	for row in PLDatabase.rows(
			"SELECT club_id, total, match_points, bonus FROM uefa_club_coefficient "
			+ "WHERE season_index = 0;"):
		assert_gte(float(row["total"]), float(row["match_points"]),
			"%s earned less than its match points" % row["club_id"])
		assert_lte(float(row["total"]), float(row["match_points"]) + float(row["bonus"]) + 3.0,
			"%s total outran its parts by more than the minimum" % row["club_id"])


func test_the_association_coefficient_divides_by_clubs_entered() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var unmatched := 0
	for row in PLDatabase.rows(
			"SELECT association, club_points, clubs_entered, coefficient "
			+ "FROM uefa_association_coefficient WHERE season_index = 0;"):
		var expected := snappedf(float(row["club_points"]) /
			float(maxi(int(row["clubs_entered"]), 1)), 0.001)
		if absf(expected - float(row["coefficient"])) > 0.002:
			unmatched += 1
	assert_eq(unmatched, 0, "an association coefficient does not divide by clubs entered")


func test_the_five_seasons_window_is_never_short() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var five := LeagueUefaCoefficients.five_year(season.save, 0)
	assert_gte(five.size(), 50, "the five-season window lost associations")
	for iso in five.keys():
		assert_gt(float(five[iso]), 0.0, "%s read an empty five-season total" % iso)


func test_the_seeding_value_lifts_a_weak_club_to_the_association_floor() -> void:
	var club := float(2.0)
	var association := float(40.0)
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(club, association), 8.0, 0.0001,
		"the association floor did not lift a weak club")
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(association, club), 40.0, 0.0001,
		"a strong club took the floor instead of its own total")


func test_the_pots_read_monotonic_in_the_seeding_value() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM uefa_club_coefficient WHERE season_index = 0;"):
		clubs.append(str(row["club_id"]))
	var values := LeagueUefaCoefficients.seeding_values(season.save, 0)
	var order := LeagueUefaPots.ranked(season.save, "UCL", 0, clubs)
	for index in range(1, order.size()):
		var previous := float(values.get(str(order[index - 1]), 0.0))
		var current := float(values.get(str(order[index]), 0.0))
		assert_gte(previous + 0.0001, current,
			"the pot order climbs above a better seeding value at %d" % index)


func test_the_table_owner_reads_the_same_club_window() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var owned := LeagueUefaTable.club_five_year(season.save, 0)
	var delegated := LeagueUefaCoefficients.club_five_year(season.save, 0)
	assert_false(owned.is_empty(), "the table owner read no club window")
	assert_eq(owned, delegated, "the table owner and coefficients read different windows")


func test_the_window_sums_five_completed_seasons_before_and_after_settlement() -> void:
	_play_once()
	_clear_season_ledger(0)
	var before_assoc := LeagueUefaCoefficients.five_year(season.save, 0)
	var before_club := LeagueUefaCoefficients.club_five_year(season.save, 0)
	var prior_assoc := LeagueUefaCoefficients.five_year(season.save, -1)
	var prior_eng := PLDatabase.row(
		"SELECT COALESCE(SUM(coefficient), 0.0) AS total FROM uefa_association_prior "
		+ "WHERE association = 'ENG' AND season_index BETWEEN -5 AND -1;")
	var prior_mun := PLDatabase.row(
		"SELECT COALESCE(SUM(coefficient), 0.0) AS total FROM uefa_club_prior "
		+ "WHERE club_id = 'ENG-MUN1' AND season_index BETWEEN -5 AND -1;")
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var after_assoc := LeagueUefaCoefficients.five_year(season.save, 0)
	var after_club := LeagueUefaCoefficients.club_five_year(season.save, 0)
	var live_assoc := PLDatabase.row(
		"SELECT coefficient FROM uefa_association_coefficient "
		+ "WHERE season_index = 0 AND association = 'ENG';")
	var old_assoc := PLDatabase.row(
		"SELECT coefficient FROM uefa_association_prior "
		+ "WHERE association = 'ENG' AND season_index = -5;")
	assert_almost_eq(float(before_assoc.get("ENG", 0.0)), 57.10, 0.001,
		"pre-settlement England did not read 57.10")
	assert_almost_eq(float(before_assoc.get("ENG", 0.0)), float(prior_assoc.get("ENG", 0.0)),
		0.001, "the pre-settlement live window differed from the prior window")
	assert_almost_eq(float(before_assoc.get("ENG", 0.0)), float(prior_eng["total"]), 0.001,
		"the pre-settlement window did not sum five prior seasons")
	assert_almost_eq(float(before_club.get("ENG-MUN1", 0.0)), float(prior_mun["total"]), 0.001,
		"the pre-settlement club window did not sum five prior seasons")
	assert_almost_eq(float(after_assoc.get("ENG", 0.0)),
		float(before_assoc.get("ENG", 0.0)) - float(old_assoc["coefficient"])
			+ float(live_assoc["coefficient"]),
		0.002, "the settled association window did not age out the fifth prior season")
	var live_club := PLDatabase.row(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id LIMIT 1;")
	var club_id := str(live_club.get("club_id", ""))
	var kept_club := PLDatabase.row(
		"SELECT COALESCE(SUM(coefficient), 0.0) AS total FROM uefa_club_prior "
		+ "WHERE club_id = ? AND season_index BETWEEN -4 AND -1;", [club_id])
	assert_almost_eq(float(after_club.get(club_id, 0.0)),
		float(kept_club["total"]) + float(live_club["total"]), 0.002,
		"the settled club window did not age out the fifth prior season")


func test_the_quiet_window_cache_refreshes_after_settlement() -> void:
	_play_once()
	_clear_season_ledger(0)
	LeagueTieQuietCache.begin()
	var before := LeagueUefaCoefficients.five_year(season.save, 0)
	var before_club := LeagueUefaCoefficients.club_five_year(season.save, 0)
	assert_eq(before, LeagueUefaCoefficients.five_year(season.save, 0),
		"the quiet cache did not reproduce its first association read")
	LeagueTieQuietCache.end()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var live_club := PLDatabase.row(
		"SELECT club_id FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id LIMIT 1;")
	var club_id := str(live_club.get("club_id", ""))
	LeagueTieQuietCache.begin()
	var after := LeagueUefaCoefficients.five_year(season.save, 0)
	var after_club := LeagueUefaCoefficients.club_five_year(season.save, 0)
	LeagueTieQuietCache.end()
	assert_ne(before, after, "the quiet cache returned the stale pre-settlement association sum")
	assert_gt(float(after.get("ENG", 0.0)), float(before.get("ENG", 0.0)),
		"the post-settlement England sum did not rise")
	assert_ne(float(before_club.get(club_id, 0.0)), float(after_club.get(club_id, 0.0)),
		"the quiet cache returned the stale pre-settlement club sum")


func test_a_club_without_a_settled_season_row_ages_out_the_oldest_prior() -> void:
	var row := PLDatabase.row(
		"SELECT p.club_id FROM uefa_club_prior p WHERE p.season_index = -1 "
		+ "AND NOT EXISTS (SELECT 1 FROM uefa_club_coefficient c "
		+ "WHERE c.club_id = p.club_id AND c.season_index = 0) "
		+ "ORDER BY p.club_id LIMIT 1;")
	assert_false(row.is_empty(), "the seed lost a club without a settled season row")
	if row.is_empty():
		return
	var club_id := str(row["club_id"])
	var aged := LeagueUefaCoefficients.club_five_year(season.save, 1)
	var kept := PLDatabase.row(
		"SELECT COALESCE(SUM(coefficient), 0.0) AS total FROM uefa_club_prior "
		+ "WHERE club_id = ? AND season_index BETWEEN -4 AND -1;", [club_id])
	var dropped := PLDatabase.row(
		"SELECT coefficient FROM uefa_club_prior WHERE club_id = ? AND season_index = -5;",
		[club_id])
	assert_almost_eq(float(aged.get(club_id, 0.0)), float(kept["total"]), 0.001,
		"a non-entrant did not age out its oldest prior season")
	assert_gt(float(dropped.get("coefficient", 0.0)), 0.0,
		"the aging non-entrant carried no fifth prior season")


func test_a_zero_prior_club_falls_back_to_the_association_floor() -> void:
	var five := LeagueUefaCoefficients.five_year(season.save, 0)
	var floor_eng := 0.20 * float(five.get("ENG", 0.0))
	var missing := PLDatabase.row(
		"SELECT id FROM club WHERE country = 'ENG' "
		+ "AND id NOT IN (SELECT club_id FROM uefa_club_prior) ORDER BY id LIMIT 1;")
	assert_false(missing.is_empty(), "the seed lost a club without UEFA priors")
	if missing.is_empty():
		return
	var missing_id := str(missing["id"])
	var values := LeagueUefaCoefficients.seeding_values(season.save, 0, [missing_id])
	assert_almost_eq(float(values.get(missing_id, 0.0)), floor_eng, 0.001,
		"a zero-prior club did not fall back to the association floor")
	var low := PLDatabase.row(
		"SELECT p.club_id, c.country AS association, SUM(p.coefficient) AS total "
		+ "FROM uefa_club_prior p JOIN club c ON c.id = p.club_id "
		+ "WHERE p.season_index BETWEEN -5 AND -1 GROUP BY p.club_id, c.country "
		+ "ORDER BY total ASC, p.club_id LIMIT 1;")
	var low_id := str(low.get("club_id", ""))
	var low_value := maxf(float(low.get("total", 0.0)),
		0.20 * float(five.get(str(low.get("association", "")), 0.0)))
	assert_lt(low_value, floor_eng, "the comparison club does not sort under the England floor")
	var order := LeagueUefaPots.ranked(season.save, "UCL", 0, [missing_id, low_id])
	assert_eq(str(order[0]), missing_id,
		"a zero-prior club did not sort by its association floor in the pots")
	var pairs := LeagueEuropeDraws._seeded_pairs(season, [missing_id, low_id])
	assert_eq(str((pairs[0] as Dictionary).get("away", "")), missing_id,
		"a zero-prior club did not seed by its association floor in the draw")


func test_the_seeded_club_priors_are_differentiated_and_floor_selective() -> void:
	var seeded := _seed_prior_context()
	var data: Dictionary = seeded["seeded_priors"]
	var assoc: Dictionary = data["association_five"]
	var totals: Dictionary = data["club_totals"]
	assert_almost_eq(float(assoc.get("ENG", 0.0)), 57.10, 0.001,
		"England's seeded five-season prior total drifted")
	var floor_eng := float(assoc["ENG"]) * 0.20
	var seen := {}
	for club_id in ["ENG-MUN1", "ENG-MCI1", "ENG-ARS1", "ENG-LIV1"]:
		var total := float(totals.get(club_id, 0.0))
		assert_gt(total, floor_eng, "%s sits under the England association floor" % club_id)
		assert_false(seen.has(snappedf(total, 0.001)),
			"%s shares a five-season total" % club_id)
		seen[snappedf(total, 0.001)] = true
	var brighton := float(totals.get("ENG-BHA1", 0.0))
	assert_lt(brighton, floor_eng, "Brighton does not sit below the England floor")
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(brighton, float(assoc["ENG"])),
		floor_eng, 0.001, "Brighton was not lifted by the association floor")
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("club_priors", seeded)
	UefaAccessConstraints.assert_on_breach = true
	assert_true(bool(report.get("ok", false)),
		"the seeded club prior oracle reported %s" % str(report))


func test_the_club_prior_scan_ignores_mistyped_context_fields() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("club_priors", {"seeded_priors": {
		"association_five": "ENG", "club_totals": [], "club_association": 7,
		"direct": "ENG-MUN1", "weak": "ENG-BHA1", "reserve": 9}})
	UefaAccessConstraints.assert_on_breach = true
	assert_true(bool(report.get("ok", false)),
		"the club prior oracle reported %s" % str(report))


func _clear_season_ledger(season_index: int) -> void:
	PLDatabase.execute(
		"DELETE FROM uefa_club_coefficient WHERE season_index = ?;", [season_index])
	PLDatabase.execute(
		"DELETE FROM uefa_association_coefficient WHERE season_index = ?;", [season_index])


func _seed_prior_context() -> Dictionary:
	var assoc := {}
	for row in PLDatabase.rows(
			"SELECT association, SUM(coefficient) AS total FROM uefa_association_prior "
			+ "WHERE season_index BETWEEN -5 AND -1 GROUP BY association;"):
		assoc[str(row["association"])] = snappedf(float(row["total"]), 0.001)
	var totals := {}
	var assoc_of := {}
	for row in PLDatabase.rows(
			"SELECT p.club_id, c.country AS association, SUM(p.coefficient) AS total "
			+ "FROM uefa_club_prior p JOIN club c ON c.id = p.club_id "
			+ "WHERE p.season_index BETWEEN -5 AND -1 GROUP BY p.club_id, c.country;"):
		var club_id := str(row["club_id"])
		totals[club_id] = snappedf(float(row["total"]), 0.001)
		assoc_of[club_id] = str(row["association"])
	var entries := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT member_id FROM competition_member WHERE member_kind = 'club' "
			+ "AND competition_id IN ('UCL', 'UEL', 'UECL') AND role NOT LIKE 'drop:%';"):
		entries[str(row["member_id"])] = true
	var direct_set := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT member_id FROM competition_member WHERE member_kind = 'club' "
			+ "AND competition_id IN ('UCL', 'UEL') AND role = 'LP';"):
		direct_set[str(row["member_id"])] = true
	var weak_set := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT member_id FROM competition_member WHERE member_kind = 'club' "
			+ "AND competition_id = 'UECL' AND role NOT LIKE 'drop:%';"):
		weak_set[str(row["member_id"])] = true
	var direct: Array = []
	var weak: Array = []
	var reserve: Array = []
	for club_id in totals.keys():
		if direct_set.has(club_id):
			direct.append(club_id)
		elif weak_set.has(club_id):
			weak.append(club_id)
		elif not entries.has(club_id):
			reserve.append(club_id)
	return {"seeded_priors": {
		"association_five": assoc, "club_totals": totals, "club_association": assoc_of,
		"direct": direct, "weak": weak, "reserve": reserve,
	}}


func test_a_reload_reproduces_the_ledger() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var before := PLDatabase.rows(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id;")
	season.save.reload()
	var after := PLDatabase.rows(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id;")
	assert_eq(before.size(), after.size(), "a reload changed the ledger row count")
	for index in range(before.size()):
		assert_eq(float((before[index] as Dictionary)["total"]),
			float((after[index] as Dictionary)["total"]),
			"a reload changed a club's coefficient")


func _play_once() -> void:
	if played:
		return
	_play_through("UCL")
	played = true


func _play_through(competition_id: String) -> void:
	TestUefaMint.until_stage(season, competition_id, LeagueUefa.LEAGUE_STAGE)
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		_play(competition_id, round_id)


func _play(competition_id: String, round_id: String) -> void:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
		season.record.standings.recompute()
	else:
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id "
			+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
		if LeagueEurope.KO_ROUNDS.has(round_id):
			LeagueUefaKnockout.after_round(season, competition_id, round_id)
