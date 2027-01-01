extends GdToolsTest

const SEED := 291008
const PRISTINE := "_stat_pristine"
const PRISTINE_SNAP := "_pristine.sqlite"

var save_dir := TestScratch.dir("saves_stat_cohorts")
var cache_dir := TestScratch.dir("cache_stat_cohorts")
var seed_cache_dir := TestScratch.dir("cache_stat_cohorts_seed")
var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	StatCohortIndex.shared().invalidate()
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	TestScratch.clear(seed_cache_dir)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestSeasonMint._build_pristine(PRISTINE, SEED, ["PL", "BSA", "J1L"],
		save_dir, true, true, true)
	assert_true(built, "the stat pristine season was not created")
	pristine_ready = true


func after_all() -> void:
	PLDatabase.trace_enabled = false
	PLDatabase.trace_log.clear()
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.close()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	TestScratch.clear(seed_cache_dir)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatCohortIndex.shared().invalidate()


func _snapshot() -> void:
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.close()
	PLDatabase.cache_dir = seed_cache_dir
	TestScratch.save_dir = save_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatCohortIndex.shared().invalidate()
	assert_not_null(PLDatabase.get_db(), "the seed snapshot did not open")


func _fresh(name: String):
	assert_true(pristine_ready, "the stat pristine season was never snapped")
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	var season := TestSeasonMint.restore(save_dir, name, PRISTINE_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	StatCohortIndex.shared().invalidate()
	return season


func _season_index() -> int:
	return int(str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'season_index';").get("value", "0")))


func _current_date() -> String:
	return str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'current_date';").get("value", ""))


func _club_in(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[competition_id]).get("id", ""))


func _player_in(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT p.id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ? ORDER BY p.id LIMIT 1;",
		[competition_id]).get("id", ""))


func test_the_metric_catalogue_is_complete_and_consistent() -> void:
	assert_eq(StatMetrics.CLUB_METRICS.keys().size(), 38, "38 club metrics")
	assert_eq(StatMetrics.PLAYER_METRICS.keys().size(), 31, "31 player metrics")
	assert_eq(StatMetrics.DETAIL_KEYS.size(), 34, "34 detailed attributes")
	assert_eq(StatMetrics.all_ids().size(), 103, "103 metrics in all")
	for metric_id in StatMetrics.all_ids():
		var meta := StatMetrics.meta(str(metric_id))
		assert_false(meta.is_empty(), "%s has no metadata" % str(metric_id))
		assert_true(str(meta.get("label", "")) != "", "%s has no label" % str(metric_id))
		assert_true(StatMetrics.CLUB_FAMILIES.has(str(meta.get("family", "")))
			or StatMetrics.PLAYER_FAMILIES.has(str(meta.get("family", ""))),
			"%s has an unknown family" % str(metric_id))
		assert_true([StatMetrics.HIGHER, StatMetrics.LOWER, StatMetrics.NEUTRAL].has(
			str(meta.get("direction", ""))), "%s has an unknown direction" % str(metric_id))
		assert_true([StatMetrics.LEAGUE, StatMetrics.CONTINENT,
			StatMetrics.POSITION_LEAGUE].has(str(meta.get("default_scope", ""))),
			"%s has an unknown default scope" % str(metric_id))
		assert_true(str(meta.get("source", "")) != "", "%s has no source" % str(metric_id))
	assert_eq(StatMetrics.meta("player.crossing").get("label"), "CROSSING",
		"the detailed label should match the view title")
	assert_eq(StatMetrics.meta("player.crossing").get("family"), "attributes",
		"detailed attributes sit in the attributes family")
	assert_eq(StatMetrics.meta("club.uefa_five_year").get("default_scope"), "continent",
		"UEFA coefficients default to the continent")
	assert_eq(StatMetrics.meta("player.overall").get("default_scope"), "position_league",
		"player metrics default to the position league")


func test_snapshot_club_cohorts_and_scopes_resolve() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	assert_true(index.available(), "the snapshot database should be available")
	assert_eq(index.scope_ids("world"), [""], "the world scope has one empty key")
	assert_eq(index.scope_ids("continent"), ["europe", "south_america", "asia_oceania"],
		"the continent scope follows the authored region order")
	var countries: Array = index.scope_ids("country")
	assert_true(countries.has("ENG") and countries.has("TUR"),
		"the country scope lists mapped and ungrouped eligible countries")
	assert_lt(countries.find("ENG"), countries.find("ESP"), "authored order holds")
	var leagues: Array = index.scope_ids("league")
	assert_true(leagues.has("PL") and leagues.has("LL"), "every eligible league is listed")
	var club := _club_in("PL")
	assert_eq(index.scope_id_of("club.capacity", club, ""), "PL", "default id is the league")
	assert_eq(index.scope_id_of("club.capacity", club, "country"), "ENG", "ISO3 country id")
	assert_eq(index.scope_id_of("club.capacity", club, "continent"), "europe", "region id")
	var reading := index.reading("club.capacity", club)
	assert_false(reading.is_empty(), "the capacity reading should exist")
	assert_eq(reading.get("metric"), "club.capacity", "the reading keeps its metric")
	assert_eq(reading.get("kind"), "club", "the reading is a club reading")
	assert_eq(reading.get("scope"), "league", "the default scope is league")
	assert_eq(reading.get("scope_id"), "PL", "the scope id is the league")
	assert_eq(reading.get("cohort_label"), "PREMIER LEAGUE", "the label names the league")
	assert_eq(int(reading.get("count", 0)), 20, "the Premier League holds 20 clubs")
	assert_gte(int(reading.get("rank", 0)), 1, "rank at least one")
	assert_lte(int(reading.get("rank", 0)), 20, "rank inside the cohort")
	assert_gte(int(reading.get("percentile", -1)), 0, "percentile valid")
	assert_lte(int(reading.get("percentile", -1)), 100, "percentile valid")
	assert_gt(float(reading.get("median", 0.0)), 0.0, "median set")
	assert_gt(float(reading.get("mean", 0.0)), 0.0, "mean set")
	assert_eq(float(reading.get("value", 0.0)),
		float(PLDatabase.row("SELECT capacity FROM club WHERE id = ?;", [club]).get("capacity", -1)),
		"the value is the club capacity")
	var world := index.reading("club.capacity", club, "world")
	assert_eq(world.get("scope_id"), "", "world has no scope id")
	assert_eq(world.get("cohort_label"), "WORLD", "the world label reads WORLD")
	assert_gt(int(world.get("count", 0)), 1000, "world spans the leagues")


func test_snapshot_unmapped_country_keeps_other_scopes() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var league := index.reading("club.capacity", "TUR-ALA1", "league")
	assert_false(league.is_empty(), "the Super Lig club has a league reading")
	assert_eq(league.get("scope_id"), "TSL", "the club sits in the Super Lig")
	var country := index.reading("club.capacity", "TUR-ALA1", "country")
	assert_false(country.is_empty(), "the club keeps its country reading")
	assert_eq(country.get("scope_id"), "TUR", "the country scope is Turkey")
	assert_true(str(country.get("cohort_label", "")) != "", "the country label is set")
	assert_true(index.reading("club.capacity", "TUR-ALA1", "continent").is_empty(),
		"an unmapped country has no continent cohort")
	assert_eq(index.scope_id_of("club.capacity", "TUR-ALA1", "continent"), "",
		"an unmapped country has no continent scope id")
	assert_false(index.reading("club.capacity", "TUR-ALA1", "world").is_empty(),
		"the club still belongs to world")


func test_snapshot_missing_tables_return_nothing() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var absent := ["club.cash", "club.wage_bill", "club.wage_budget", "club.ffp_headroom",
		"club.reputation", "club.uefa_five_year", "club.uefa_seeding",
		"club.uefa_association", "club.conmebol_rank", "club.afc_rank",
		"club.academy_facilities", "player.wage", "player.career_cards"]
	for metric_id in absent:
		assert_true(index.distribution(str(metric_id), "league", "PL").is_empty(),
			"%s should be unavailable in the snapshot" % str(metric_id))
	var club := _club_in("PL")
	for metric_id in absent:
		assert_true(index.reading(str(metric_id), club).is_empty(),
			"%s should have no reading in the snapshot" % str(metric_id))
	var present := ["club.capacity", "club.season_points", "player.overall", "player.pac",
		"player.market_value", "player.wage_ask", "player.season_apps", "player.season_starts",
		"player.season_minutes", "player.career_apps"]
	for metric_id in present:
		var scope := "position_league" if StatMetrics.kind_of(str(metric_id)) == "player" else "league"
		assert_false(index.distribution(str(metric_id), scope, "PL").is_empty(),
			"%s should be available in the snapshot" % str(metric_id))


func test_snapshot_player_cohorts_and_position_family() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var pid := _player_in("PL")
	var raw_pos := str(PLDatabase.row("SELECT pos FROM player WHERE id = ?;", [pid]).get("pos", ""))
	var family := str(MarketValuation.FAMILY.get(raw_pos, raw_pos))
	var reading := index.reading("player.overall", pid)
	assert_false(reading.is_empty(), "the player overall reading should exist")
	assert_eq(reading.get("kind"), "player", "the reading is a player reading")
	assert_eq(reading.get("scope"), "position_league", "the default scope is position_league")
	assert_eq(reading.get("scope_id"), "PL", "the position league id is the league")
	assert_eq(reading.get("cohort_label"), "%s IN PREMIER LEAGUE" % family,
		"the label names the position inside the league")
	assert_eq(index.scope_id_of("player.overall", pid, ""), "PL", "the default scope id")
	assert_eq(index.scope_id_of("player.overall", pid, "country"), "ENG", "the country scope id")
	var explicit := index.reading("player.overall", pid, "league", family)
	assert_eq(int(explicit.get("percentile", -1)), int(reading.get("percentile", -2)),
		"the explicit position league matches the default")
	assert_eq(int(explicit.get("rank", 0)), int(reading.get("rank", -1)), "ranks match")
	assert_eq(int(explicit.get("count", 0)), int(reading.get("count", -1)), "counts match")
	var all_positions := index.reading("player.overall", pid, "league")
	assert_gt(int(all_positions.get("count", 0)), int(reading.get("count", 0)),
		"an unfiltered league cohort is larger than a position family")
	var rows := index.leaderboard("player.overall", "league", "PL", family)
	assert_gt(rows.size(), 1, "the position leaderboard holds a family")
	for row_entry in rows:
		assert_eq(row_entry.get("position_group"), family, "the row carries its family")
		assert_true(str(row_entry.get("name", "")) != "", "the row carries a name")
	var gk_dist := index.distribution("player.gk_div", "league", "PL")
	var gk_count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'PL' AND p.gk_div IS NOT NULL;").get("n", 0))
	assert_eq(int(gk_dist.get("count", 0)), gk_count,
		"the keeper glove cohort holds only keepers with glove values")
	var detailed := str(PLDatabase.row(
		"SELECT p.id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'PL' AND json_extract(p.subs, '$.\"crossing\"') IS NOT NULL "
		+ "ORDER BY p.id LIMIT 1;").get("id", ""))
	assert_true(detailed != "", "the seed holds a detailed attribute")
	assert_false(index.reading("player.crossing", detailed).is_empty(), "the attribute reads")
	var stat_pid := str(PLDatabase.row(
		"SELECT p.id FROM player p JOIN season_stat s ON s.player_id = p.id "
		+ "JOIN club c ON c.id = p.club_id WHERE c.competition_id = 'PL' "
		+ "ORDER BY p.id LIMIT 1;").get("id", ""))
	if stat_pid != "":
		var srow := PLDatabase.row(
			"SELECT matches, starts, minutes FROM season_stat WHERE player_id = ?;", [stat_pid])
		assert_eq(float(index.reading("player.season_apps", stat_pid, "league").get("value", -1.0)),
			float(srow.get("matches", -2)), "snapshot apps read season_stat.matches")
		assert_eq(float(index.reading("player.season_starts", stat_pid, "league").get("value", -1.0)),
			float(srow.get("starts", -2)), "snapshot starts read season_stat.starts")
		assert_eq(float(index.reading("player.season_minutes", stat_pid, "league").get("value", -1.0)),
			float(srow.get("minutes", -2)), "snapshot minutes read season_stat.minutes")
		var cstat := PLDatabase.row(
			"SELECT matches FROM career_stat WHERE player_id = ?;", [stat_pid])
		if not cstat.is_empty():
			assert_eq(float(index.reading("player.career_apps", stat_pid, "league").get("value", -1.0)),
				float(cstat.get("matches", -2)), "snapshot career apps read career_stat.matches")


func test_snapshot_ineligible_clubs_and_players_are_excluded() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var stub := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id IN ('FAC', 'UCL') ORDER BY id LIMIT 1;").get("id", ""))
	assert_true(stub != "", "the seed holds a cup or continental club")
	assert_true(index.reading("club.capacity", stub).is_empty(), "a cup club has no league reading")
	var world := index.distribution("club.capacity", "world", "")
	assert_false((world.get("values", {}) as Dictionary).has(stub), "a cup club misses world")
	var cup_player := str(PLDatabase.row(
		"SELECT p.id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('FAC', 'UCL') ORDER BY p.id LIMIT 1;").get("id", ""))
	assert_true(cup_player != "", "the seed holds a cup club player")
	assert_true(index.reading("player.overall", cup_player, "world").is_empty(),
		"a cup club player misses the world cohort")
	assert_false((index.distribution("player.overall", "world", "").get("values", {})
		as Dictionary).has(cup_player), "a cup club player is absent from world values")


func test_leaderboard_sorts_ties_and_filters_query() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var played := index.leaderboard("club.season_played", "league", "PL")
	assert_eq(played.size(), 20, "the league leaderboard holds every club")
	for i in range(played.size()):
		var row: Dictionary = played[i]
		assert_eq(int(row.get("rank", 0)), 1, "ties share rank one")
		assert_eq(int(row.get("percentile", -1)), 50, "ties sit at 50")
		if i > 0:
			var prev: Dictionary = played[i - 1]
			assert_true(str(prev.get("name", "")).to_lower() <= str(row.get("name", "")).to_lower(),
				"ties order by name")
	var flipped := index.leaderboard("club.season_played", "league", "PL", "", "", false)
	for i in range(played.size()):
		assert_eq(str(flipped[i].get("id", "")), str(played[i].get("id", "")),
			"ties keep name order when the sort flips")
	var capacity := index.leaderboard("club.capacity", "league", "PL")
	assert_gte(float(capacity[0].get("value", 0.0)),
		float(capacity[capacity.size() - 1].get("value", 0.0)), "biggest first")
	var reversed := index.leaderboard("club.capacity", "league", "PL", "", "", false)
	assert_lte(float(reversed[0].get("value", 0.0)),
		float(reversed[reversed.size() - 1].get("value", 0.0)), "smallest first")
	var ars := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND abbr = 'ARS';").get("id", ""))
	var full_row := {}
	for row in capacity:
		if str(row.get("id", "")) == ars:
			full_row = row
	assert_false(full_row.is_empty(), "Arsenal should be on the capacity board")
	var filtered := index.leaderboard("club.capacity", "league", "PL", "", "ars")
	assert_eq(filtered.size(), 1, "the query filters to one club")
	assert_eq(int(filtered[0].get("rank", 0)), int(full_row.get("rank", -1)), "query keeps rank")
	assert_eq(int(filtered[0].get("percentile", -1)), int(full_row.get("percentile", -2)),
		"query keeps percentile")
	var accent := index.leaderboard("club.capacity", "country", "ESP", "", "atletico")
	var found_accent := false
	for row in accent:
		if str(row.get("id", "")) == "ESP-ATM1":
			found_accent = true
	assert_true(found_accent, "the query folds accents")


func test_save_club_metrics_match_their_accessors() -> void:
	var season = _fresh("save_club_metrics")
	var save: Variant = season.save
	var index := StatCohortIndex.shared()
	var club := _club_in("PL")
	var finance := PLDatabase.row(
		"SELECT cash, wage_budget, reputation FROM club_finance WHERE club_id = ?;", [club])
	assert_eq(float(index.reading("club.cash", club).get("value", -1.0)),
		float(finance.get("cash", -2.0)), "cash matches the finance row")
	assert_eq(float(index.reading("club.wage_budget", club).get("value", -1.0)),
		float(finance.get("wage_budget", -2.0)), "the wage budget matches the finance row")
	assert_eq(float(index.reading("club.reputation", club).get("value", -1.0)),
		float(finance.get("reputation", -2.0)), "reputation matches the finance row")
	var wage_row := PLDatabase.row(
		"SELECT COALESCE(SUM(wage), 0) AS total FROM player_contract "
		+ "WHERE club_id = ? AND status = 'active';", [club])
	assert_almost_eq(float(index.reading("club.wage_bill", club).get("value", -1.0)),
		float(int(wage_row.get("total", 0)) * 52), 0.001, "the wage bill annualises contracts")
	assert_false(index.reading("club.ffp_headroom", club).is_empty(),
		"FFP headroom should be available in a save")
	var school := str(PLDatabase.row(
		"SELECT club_id FROM club_academy ORDER BY club_id LIMIT 1;").get("club_id", ""))
	if school != "":
		var grades := PLDatabase.row(
			"SELECT facilities FROM club_academy WHERE club_id = ?;", [school])
		assert_eq(float(index.reading("club.academy_facilities", school).get("value", -1.0)),
			float(grades.get("facilities", -2.0)), "academy facilities match the row")
	var season_index := _season_index()
	var five := LeagueUefaCoefficients.club_five_year(save, season_index)
	assert_false(five.is_empty(), "the UEFA window holds club coefficients")
	var uefa_club := ""
	for cid in five.keys():
		if index.reading("club.uefa_five_year", str(cid), "continent").size() > 0:
			uefa_club = str(cid)
			break
	assert_true(uefa_club != "", "an active club holds UEFA coefficients")
	if uefa_club != "":
		assert_almost_eq(float(index.reading("club.uefa_five_year", uefa_club,
			"continent").get("value", 0.0)), float(five[uefa_club]), 0.001,
			"five-season matches")
		var assoc_map := LeagueUefaCoefficients.five_year(save, season_index)
		var iso := index.scope_id_of("club.uefa_five_year", uefa_club, "country")
		assert_true(iso != "" and assoc_map.has(iso),
			"the association window holds %s" % iso)
		assert_almost_eq(float(index.reading("club.uefa_association", uefa_club,
			"continent").get("value", 0.0)), float(assoc_map.get(iso, -1.0)), 0.001,
			"association matches the completed window")
		var seeding := LeagueUefaCoefficients.seeding_value(float(five[uefa_club]),
			float(assoc_map.get(iso, 0.0)))
		assert_almost_eq(float(index.reading("club.uefa_seeding", uefa_club,
			"continent").get("value", 0.0)), seeding, 0.001,
			"seeding matches the completed window")
		var seeding_map := LeagueUefaCoefficients.seeding_values(save, season_index)
		assert_true(seeding_map.has(uefa_club), "the seeding map holds the club")
		assert_almost_eq(float(index.reading("club.uefa_seeding", uefa_club,
			"continent").get("value", 0.0)), float(seeding_map.get(uefa_club, -1.0)), 0.001,
			"seeding matches")
	var conmebol := index.distribution("club.conmebol_rank", "continent", "south_america")
	if not conmebol.is_empty():
		var score_rows := PLDatabase.rows(
			"SELECT club_id, score FROM conmebol_club_ranking ORDER BY score DESC, club_id;")
		var ranked_club := str((conmebol["values"] as Dictionary).keys()[0])
		var score := 0.0
		for row in score_rows:
			if str(row.get("club_id", "")) == ranked_club:
				score = float(row.get("score", 0.0))
				break
		var better := 0
		for row in score_rows:
			if float(row.get("score", 0.0)) > score:
				better += 1
		assert_eq(float((conmebol["values"] as Dictionary)[ranked_club]), float(better + 1),
			"the CONMEBOL rank counts strictly better scores")
	var afc := index.distribution("club.afc_rank", "continent", "asia_oceania")
	if not afc.is_empty():
		var afc_rank := float((afc["values"] as Dictionary).values()[0])
		assert_gte(afc_rank, 1.0, "the AFC order starts at one")
		assert_lte(afc_rank, 67.0, "the AFC order stays inside the authored pool")
	var table := LeagueLedger.club_record(club)
	assert_eq(float(index.reading("club.season_position", club).get("value", -1.0)),
		float(table.get("position", -2)), "the season position matches the ledger")
	assert_eq(float(index.reading("club.season_points", club).get("value", -1.0)),
		float(table.get("points", -2)), "the season points match the ledger")
	assert_eq(float(index.reading("club.season_gd", club).get("value", -1.0)),
		float(table.get("gf", 0)) - float(table.get("ga", 0)), "the goal difference matches")


func test_club_finance_metrics_skip_clubs_without_a_finance_row() -> void:
	_fresh("finance_row_gate")
	var index := StatCohortIndex.shared()
	var clubs: Dictionary = StatCohortReads.eligible_clubs()
	var candidates: Array = []
	for raw_id in clubs.keys():
		var cid := str(raw_id)
		if str((clubs[raw_id] as Dictionary).get("competition_id", "")) == "PL":
			candidates.append(cid)
	candidates.sort()
	assert_gte(candidates.size(), 3, "the Premier League holds enough clubs")
	var drop_both := str(candidates[0])
	var drop_finance := str(candidates[1])
	var zero_wage := str(candidates[2])
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id = ?;", [drop_both])
	PLDatabase.execute("DELETE FROM player_contract WHERE club_id = ?;", [drop_both])
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id = ?;", [drop_finance])
	PLDatabase.execute("DELETE FROM player_contract WHERE club_id = ?;", [zero_wage])
	var finance_metrics := ["club.cash", "club.wage_bill", "club.wage_budget",
		"club.ffp_headroom", "club.reputation"]
	for metric_id in finance_metrics:
		assert_true(index.reading(str(metric_id), drop_both).is_empty(),
			"%s omits a club without finance" % str(metric_id))
		assert_true(index.reading(str(metric_id), drop_finance).is_empty(),
			"%s omits a club without finance even with contracts" % str(metric_id))
	for metric_id in ["club.wage_bill", "club.ffp_headroom"]:
		var dist := index.distribution(str(metric_id), "league", "PL")
		var values: Dictionary = dist.get("values", {})
		assert_false(values.has(drop_both), "%s omits the no-finance club" % str(metric_id))
		assert_false(values.has(drop_finance),
			"%s omits the contracted no-finance club" % str(metric_id))
		assert_true(values.has(zero_wage), "%s keeps a financed club" % str(metric_id))
	var bill := index.reading("club.wage_bill", zero_wage)
	assert_false(bill.is_empty(), "a financed club without contracts keeps a wage bill")
	assert_eq(float(bill.get("value", -1.0)), 0.0, "the empty wage bill is a real zero")
	assert_false(index.reading("club.ffp_headroom", zero_wage).is_empty(),
		"a financed club keeps its FFP headroom")


func test_save_player_metrics_match_their_accessors() -> void:
	_fresh("save_player_metrics")
	var index := StatCohortIndex.shared()
	var pid := _player_in("PL")
	var contract := MarketContracts.active_of_player(pid)
	assert_false(contract.is_empty(), "the pristine player should hold an active contract")
	assert_eq(float(index.reading("player.wage", pid, "league").get("value", -1.0)),
		float(contract.get("wage", -2)), "the wage matches the active contract")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, ?, 4, 2, 1, 1, 0);",
		[pid, str(contract.get("club_id", "PL")), _season_index()])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) "
		+ "VALUES (9, ?, 'x', 'PL', ?, 10, 3, 2, 2, 1);",
		[pid, str(contract.get("club_id", "PL"))])
	assert_eq(float(index.reading("player.season_apps", pid, "league").get("value", -1.0)),
		4.0, "season apps sum the season rows")
	assert_eq(float(index.reading("player.season_cards", pid, "league").get("value", -1.0)),
		1.0, "season cards add yellow and red")
	assert_eq(float(index.reading("player.career_apps", pid, "league").get("value", -1.0)),
		14.0, "career apps sum the season and archive rows")
	assert_eq(float(index.reading("player.career_cards", pid, "league").get("value", -1.0)),
		4.0, "career cards add yellow and red across both sources")
	assert_true(index.distribution("player.season_starts", "league", "PL").is_empty(),
		"the save has no season starts column")
	var prow := PLDatabase.row("SELECT ovr, age, pos, role FROM player WHERE id = ?;", [pid])
	var srow := PLDatabase.row(
		"SELECT COALESCE(SUM(apps), 0) AS apps, COALESCE(SUM(goals), 0) AS goals, "
		+ "COALESCE(SUM(assists), 0) AS assists FROM league_player_stat "
		+ "WHERE player_id = ? AND season_index = ?;", [pid, _season_index()])
	var player := {"ovr": int(prow.get("ovr", 0)), "age": int(prow.get("age", 0)),
		"pos": str(prow.get("pos", prow.get("role", ""))),
		"season": {"matches": int(srow.get("apps", 0)), "goals": int(srow.get("goals", 0)),
			"assists": int(srow.get("assists", 0))}}
	var pot := DevelopmentView.potential(pid, int(prow.get("ovr", 0)))
	var worth := MarketValuation.value(player, contract, _current_date(), pot)
	var base := MarketValuation.base_value(player, contract, _current_date())
	assert_eq(float(index.reading("player.market_value", pid, "league").get("value", -1.0)),
		float(worth), "market value matches the valuation accessor")
	assert_eq(float(index.reading("player.wage_ask", pid, "league").get("value", -1.0)),
		float(MarketValuation.weekly_wage(base, int(contract.get("wage", 0)))),
		"the wage ask matches the weekly wage accessor")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
		+ "rating, goals, assists, yellow, red, own_goal, result) "
		+ "VALUES (?, 'plant-form', '2026-08-15', 0, 7.4, 1, 0, 0, 0, 0, 'W');", [pid])
	assert_almost_eq(float(index.reading("player.form", pid, "league").get("value", -1.0)),
		PlayerForm.average(pid), 0.001, "form matches the player form average")


func test_save_free_agents_appear_only_in_the_world_cohort() -> void:
	_fresh("free_agent")
	var index := StatCohortIndex.shared()
	var pid := _player_in("PL")
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [pid])
	assert_eq(index.scope_id_of("player.overall", pid, "league"), "", "a free agent has no league")
	assert_true(index.reading("player.overall", pid).is_empty(), "a free agent misses league")
	assert_true(index.reading("player.overall", pid, "country").is_empty(), "misses country")
	var world := index.reading("player.overall", pid, "world")
	assert_false(world.is_empty(), "a free agent belongs to the world cohort")
	assert_eq(world.get("cohort_label"), "WORLD", "the world label reads WORLD")
	var rows := index.leaderboard("player.overall", "world", "")
	var found := false
	for row in rows:
		if str(row.get("id", "")) == pid:
			found = true
			assert_eq(str(row.get("club_id", "")), "", "the free agent row has no club")
			assert_eq(str(row.get("club_name", "")), "", "the free agent row has no club name")
	assert_true(found, "the world leaderboard holds the free agent")


func test_snapshot_free_agent_appears_only_in_the_world_cohort() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var pid := _player_in("PL")
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [pid])
	assert_true(index.reading("player.overall", pid).is_empty(), "a snapshot free agent misses league")
	assert_false(index.reading("player.overall", pid, "world").is_empty(),
		"a snapshot free agent belongs to world")


func test_the_cache_reuses_and_invalidates() -> void:
	_fresh("cache_rules")
	var index := StatCohortIndex.shared()
	index.invalidate()
	var club := _club_in("PL")
	var before := PLDatabase.query_count
	var first := index.reading("club.cash", club)
	var after_first := PLDatabase.query_count
	assert_gt(after_first, before, "the first reading queries the database")
	assert_eq(index.reading("club.cash", club), first, "a repeated reading is identical")
	assert_eq(PLDatabase.query_count, after_first, "a repeated reading issues no SQL")
	index.distribution("club.cash", "league", "PL")
	var settled_queries := PLDatabase.query_count
	index.distribution("club.cash", "league", "PL")
	assert_eq(PLDatabase.query_count, settled_queries, "a repeated distribution issues no SQL")
	var stamp := PLDatabase.write_stamp
	var current := int(PLDatabase.row(
		"SELECT cash FROM club_finance WHERE club_id = ?;", [club]).get("cash", 0))
	PLDatabase.execute("UPDATE club_finance SET cash = ? WHERE club_id = ?;",
		[current + 500000000, club])
	assert_eq(PLDatabase.write_stamp, stamp + 1, "the write bumps the write stamp")
	assert_eq(float(index.reading("club.cash", club).get("value", -1.0)),
		float(current + 500000000), "the cache invalidates after a write")
	var role_dist := index.distribution("player.overall", "league", "PL", "ST")
	var all_dist := index.distribution("player.overall", "league", "PL", "")
	assert_lt(int(role_dist.get("count", 0)), int(all_dist.get("count", 0)),
		"a position filter defines a smaller cohort")


func test_world_player_cohort_is_built_only_on_request() -> void:
	_fresh("lazy_world")
	var index := StatCohortIndex.shared()
	index.invalidate()
	var pid := _player_in("PL")
	PLDatabase.trace_enabled = true
	PLDatabase.trace_log.clear()
	index.reading("player.overall", pid)
	var free_query := false
	for sql in PLDatabase.trace_log:
		if str(sql).find("club_id = ''") >= 0:
			free_query = true
	assert_false(free_query, "a default player reading must not build the world cohort")
	PLDatabase.trace_log.clear()
	index.leaderboard("player.overall", "world", "")
	var world_free := false
	for sql in PLDatabase.trace_log:
		if str(sql).find("club_id = ''") >= 0:
			world_free = true
	assert_true(world_free, "the world leaderboard includes free agents")
	PLDatabase.trace_enabled = false
	PLDatabase.trace_log.clear()


func test_reads_leave_the_database_untouched() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	var club := _club_in("PL")
	var pid := _player_in("PL")
	var stamp := PLDatabase.write_stamp
	var epoch := PLDatabase.db_epoch
	var path := PLDatabase.current_path()
	var before_bytes := FileAccess.get_file_as_bytes(path)
	index.reading("club.capacity", club)
	index.leaderboard("club.capacity", "league", "PL")
	index.reading("player.overall", pid)
	index.leaderboard("player.season_goals", "league", "PL")
	assert_eq(PLDatabase.write_stamp, stamp, "a snapshot read bumped the write stamp")
	assert_eq(PLDatabase.db_epoch, epoch, "a snapshot read bumped the database epoch")
	assert_true(FileAccess.get_file_as_bytes(path) == before_bytes, "snapshot bytes changed")
	_fresh("zero_write_save")
	club = _club_in("PL")
	pid = _player_in("PL")
	stamp = PLDatabase.write_stamp
	epoch = PLDatabase.db_epoch
	path = PLDatabase.current_path()
	before_bytes = FileAccess.get_file_as_bytes(path)
	index.reading("club.cash", club)
	index.leaderboard("club.cash", "league", "PL")
	index.reading("player.wage", pid)
	index.leaderboard("player.season_goals", "league", "PL")
	assert_eq(PLDatabase.write_stamp, stamp, "a save read bumped the write stamp")
	assert_eq(PLDatabase.db_epoch, epoch, "a save read bumped the database epoch")
	assert_true(FileAccess.get_file_as_bytes(path) == before_bytes, "save bytes changed")


func test_switching_saves_clears_cached_readings() -> void:
	_fresh("cache_save_a")
	var index := StatCohortIndex.shared()
	var club := _club_in("PL")
	var pristine_cash := float(index.reading("club.cash", club).get("value", -1.0))
	PLDatabase.execute("UPDATE club_finance SET cash = 987654321 WHERE club_id = ?;", [club])
	assert_eq(float(index.reading("club.cash", club).get("value", -1.0)), 987654321.0,
		"the modified save reads its new cash")
	_fresh("cache_save_b")
	assert_eq(float(index.reading("club.cash", club).get("value", -1.0)), pristine_cash,
		"the second save does not read the first save's cache")


func test_every_metric_distribution_is_consistent() -> void:
	_fresh("all_metrics")
	var index := StatCohortIndex.shared()
	for metric_id in StatMetrics.all_ids():
		var meta := StatMetrics.meta(str(metric_id))
		var scope := str(meta.get("default_scope", ""))
		var bucket := "continent" if scope == "continent" else "league"
		var ids: Array = index.scope_ids(bucket)
		var scope_id := str(ids[0]) if not ids.is_empty() else ""
		var dist := index.distribution(str(metric_id), scope, scope_id)
		if dist.is_empty():
			continue
		var values: Dictionary = dist["values"]
		assert_eq(int(dist.get("count", 0)), values.size(), "%s counts each value" % str(metric_id))
		assert_eq((dist.get("sorted", []) as Array).size(), values.size(),
			"%s sorted matches values" % str(metric_id))
		var first_id := str(values.keys()[0])
		var read_scope := "league" if scope == "position_league" else scope
		var reading := index.reading(str(metric_id), first_id, read_scope)
		assert_false(reading.is_empty(), "%s reads its first entity" % str(metric_id))
		assert_eq(int(reading.get("count", 0)), values.size(),
			"%s reading count matches distribution" % str(metric_id))


func test_new_club_metrics_match_their_sources() -> void:
	var season = _fresh("new_club_metrics")
	var index := StatCohortIndex.shared()
	var club := _club_in("PL")
	var other := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND id <> ? ORDER BY id LIMIT 1;",
		[club]).get("id", ""))
	assert_true(other != "", "the league needs two clubs")
	var sidx := int(season.save.season_index())
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-20', ?, 'fee', -1000000);", [sidx, club])
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-21', ?, 'fee', 400000);", [sidx, club])
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-22', ?, 'gate', -9999999);", [sidx, club])
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-23', ?, 'fee', -777777);", [sidx - 1, club])
	assert_eq(float(index.reading("club.transfer_spend", club).get("value", -1.0)),
		1000000.0, "transfer spend sums negative fees")
	assert_eq(float(index.reading("club.transfer_income", club).get("value", -1.0)),
		400000.0, "transfer income sums positive fees")
	assert_eq(float(index.reading("club.net_spend", club).get("value", -1.0)),
		600000.0, "net spend is spend minus income")
	assert_eq(float(index.reading("club.transfer_spend", other).get("value", -1.0)), 0.0,
		"a financed club with no fees keeps a real zero spend")
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, home_goals, away_goals, result_kind) "
		+ "VALUES ('nm-f1', 'PL', 1, '2026-09-01', '15:00', ?, ?, 'played', 2, 0, '');",
		[club, other])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, home_goals, away_goals, result_kind) "
		+ "VALUES ('nm-f2', 'PL', 2, '2026-09-02', '15:00', ?, ?, 'played', 1, 0, '');",
		[other, club])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, home_goals, away_goals, result_kind) "
		+ "VALUES ('nm-f3', 'PL', 3, '2026-09-03', '15:00', ?, ?, 'played', 0, 0, '');",
		[club, other])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, home_goals, away_goals, result_kind) "
		+ "VALUES ('nm-f4', 'PL', 4, '2026-09-04', '15:00', ?, ?, 'played', 3, 1, '');",
		[club, other])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, home_goals, away_goals, result_kind) "
		+ "VALUES ('nm-f5', 'PL', 5, '2026-09-05', '15:00', ?, ?, 'played', 0, 0, 'forfeit');",
		[club, other])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, home_goals, away_goals, result_kind) "
		+ "VALUES ('nm-f6', 'PL', 6, '2026-09-06', '15:00', ?, ?, 'pending', 0, 0, '');",
		[club, other])
	assert_eq(float(index.reading("club.clean_sheets", club).get("value", -1.0)), 2.0,
		"clean sheets count non-abandoned shutouts")
	assert_eq(float(index.reading("club.clean_sheets", other).get("value", -1.0)), 2.0,
		"clean sheets count the away side shutouts")
	assert_eq(float(index.reading("club.win_streak", club).get("value", -1.0)), 1.0,
		"win streak counts the current run only")
	assert_eq(float(index.reading("club.unbeaten_streak", club).get("value", -1.0)), 2.0,
		"unbeaten streak counts the current run only")
	assert_eq(float(index.reading("club.win_streak", other).get("value", -1.0)), 0.0,
		"a losing club has no win streak")
	PLDatabase.execute(
		"UPDATE league_table SET played = 5, points = rowid WHERE competition_id = 'PL';")
	var position := int(LeagueLedger.club_record(club).get("position", 0))
	var bills := StatCohortReads.club_wage_bill()
	var mine := float(bills.get(club, 0.0))
	var better := 0
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL';"):
		if float(bills.get(str(row["id"]), 0.0)) > mine:
			better += 1
	assert_eq(float(index.reading("club.wage_vs_position", club).get("value", 999.0)),
		float(better + 1 - position), "wage vs position is wage rank minus table place")
	PLDatabase.execute("UPDATE league_table SET played = 0 WHERE club_id = ?;", [club])
	assert_true(index.reading("club.wage_vs_position", club).is_empty(),
		"a club with zero played matches has no wage-vs-position value")
	PLDatabase.execute("UPDATE league_table SET played = 5 WHERE club_id = ?;", [club])
	PLDatabase.execute("UPDATE league_table SET played = 0 WHERE club_id = ?;", [other])
	assert_false(index.distribution("club.wage_vs_position", "league", "PL").get(
		"values", {}).has(other), "a zero-played club is left out of wage-vs-position")


func test_new_player_metrics_match_their_sources() -> void:
	var season = _fresh("new_player_metrics")
	var index := StatCohortIndex.shared()
	var club := _club_in("PL")
	var sidx := int(season.save.season_index())
	var keeper := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role = 'GK' ORDER BY id LIMIT 1;",
		[club]).get("id", ""))
	var keeper2 := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role = 'GK' AND id <> ? "
		+ "ORDER BY id LIMIT 1;", [club, keeper]).get("id", ""))
	var outfield := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role <> 'GK' ORDER BY id LIMIT 1;",
		[club]).get("id", ""))
	assert_true(keeper != "" and keeper2 != "" and outfield != "",
		"the club needs two keepers and an outfield player")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (?, 'PL', ?, ?, 3, 2, 1, 0, 0, 5);", [outfield, club, sidx])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (?, 'PL', ?, ?, 4, 0, 0, 0, 0, 2);", [keeper, club, sidx])
	assert_eq(float(index.reading("player.season_goal_contributions", outfield).get(
		"value", -1.0)), 3.0, "goal contributions add goals and assists")
	assert_eq(float(index.reading("player.season_clean_sheets", keeper).get(
		"value", -1.0)), 2.0, "season clean sheets read the keeper column")
	assert_true(index.reading("player.season_clean_sheets", outfield).is_empty(),
		"an outfielder is never included in the clean sheet metric")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (9, ?, 'x', 'PL', ?, 10, 5, 4, 0, 0, 4);", [outfield, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (9, ?, 'x', 'PL', ?, 10, 0, 0, 0, 0, 3);", [keeper, club])
	assert_eq(float(index.reading("player.career_goal_contributions", outfield).get(
		"value", -1.0)), 12.0, "career goal contributions add season and archive")
	assert_eq(float(index.reading("player.career_clean_sheets", keeper).get(
		"value", -1.0)), 5.0, "career clean sheets add season and archive")
	assert_true(index.reading("player.career_clean_sheets", outfield).is_empty(),
		"career clean sheets never include an outfielder")
	var month := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture;").get("d", "")).substr(0, 7)
	assert_eq(month.length(), 7, "the season start month is available")
	for row in [["early", outfield], ["later", keeper2]]:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
			+ "curve_seed, base_ovr) VALUES (?, 80, 27.0, 1, 60);", [str((row as Array)[1])])
		PLDatabase.execute("DELETE FROM player_development_history WHERE player_id = ?;",
			[str((row as Array)[1])])
	PLDatabase.execute(
		"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
		+ "VALUES (?, '2000-01', 25.0, 70);", [outfield])
	PLDatabase.execute(
		"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
		+ "VALUES (?, ?, 25.0, 75);", [outfield, month])
	PLDatabase.execute(
		"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
		+ "VALUES (?, '2099-01', 25.0, 90);", [outfield])
	PLDatabase.execute(
		"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
		+ "VALUES (?, '2099-02', 25.0, 78);", [keeper2])
	PLDatabase.execute(
		"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
		+ "VALUES (?, '2099-03', 25.0, 80);", [keeper2])
	PLDatabase.execute("UPDATE player SET ovr = 82 WHERE id = ?;", [outfield])
	PLDatabase.execute("UPDATE player SET ovr = 80 WHERE id = ?;", [keeper2])
	assert_eq(float(index.reading("player.ovr_change", outfield).get("value", 999.0)),
		7.0, "ovr change uses the latest history on or before the season start")
	assert_eq(float(index.reading("player.ovr_change", keeper2).get("value", 999.0)),
		2.0, "ovr change falls back to the earliest history row")
	var no_dev := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role <> 'GK' AND id <> ? "
		+ "ORDER BY id LIMIT 1;", [club, outfield]).get("id", ""))
	PLDatabase.execute("DELETE FROM player_development WHERE player_id = ?;", [no_dev])
	assert_true(index.reading("player.ovr_change", no_dev).is_empty(),
		"a player without development records has no ovr change")
	var day_one := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND id NOT IN (?, ?, ?) ORDER BY id LIMIT 1;",
		[club, outfield, keeper2, no_dev]).get("id", ""))
	assert_true(day_one != "", "the squad needs another player")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
		+ "curve_seed, base_ovr) VALUES (?, 80, 27.0, 1, 74);", [day_one])
	PLDatabase.execute("DELETE FROM player_development_history WHERE player_id = ?;",
		[day_one])
	PLDatabase.execute(
		"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
		+ "VALUES (?, ?, 25.0, 74);", [day_one, month])
	PLDatabase.execute("UPDATE player SET ovr = 74 WHERE id = ?;", [day_one])
	assert_eq(float(index.reading("player.ovr_change", day_one).get("value", 999.0)), 0.0,
		"day one before a development tick has zero ovr change")


func test_new_metrics_are_unavailable_without_save_tables() -> void:
	_snapshot()
	var index := StatCohortIndex.shared()
	for metric_id in ["player.season_clean_sheets", "player.career_clean_sheets",
			"club.clean_sheets", "club.win_streak", "club.unbeaten_streak",
			"club.transfer_spend", "club.wage_vs_position", "player.ovr_change"]:
		var meta := StatMetrics.meta(str(metric_id))
		var scope := "league"
		var scope_id := "PL"
		assert_true(index.distribution(str(metric_id), scope, scope_id).is_empty(),
			"%s invented values without save tables" % str(metric_id))
		assert_eq(str(meta.get("default_scope", "")), "position_league"
			if str(meta.get("kind", "")) == StatMetrics.PLAYER else "league",
			"%s default scope drifted" % str(metric_id))


func test_leaderboard_pages_partition_the_full_leaderboard() -> void:
	_fresh("paged_leaderboard")
	var index := StatCohortIndex.shared()
	var full: Array = index.leaderboard("player.overall", "league", "PL")
	assert_gt(full.size(), 50, "the PL player cohort should span multiple pages")
	var expected_pages := int(ceil(float(full.size()) / 50.0))
	var rebuilt: Array = []
	for page in range(expected_pages):
		var result := index.leaderboard_page("player.overall", "league", "PL", "", "", true, page)
		assert_eq(int(result.get("total", 0)), full.size(), "a page reported the wrong total")
		assert_eq(int(result.get("page", -1)), page, "a page reported the wrong index")
		assert_eq(int(result.get("total_pages", 0)), expected_pages,
			"a page reported the wrong page count")
		var slice: Array = result.get("rows", [])
		assert_lte(slice.size(), 50, "a page returned more than 50 rows")
		assert_gt(slice.size(), 0, "an in-range page came back empty")
		rebuilt.append_array(slice)
	assert_eq(rebuilt.size(), full.size(), "the pages lost rows")
	for i in range(full.size()):
		var got: Dictionary = rebuilt[i]
		var want: Dictionary = full[i]
		assert_eq(str(got.get("id", "")), str(want.get("id", "")),
			"row order drifted at index %d" % i)
		assert_eq(float(got.get("value", 0.0)), float(want.get("value", 0.0)),
			"row value drifted at index %d" % i)
		assert_eq(int(got.get("rank", 0)), int(want.get("rank", 0)),
			"row rank drifted at index %d" % i)
		assert_eq(int(got.get("percentile", -1)), int(want.get("percentile", -2)),
			"row percentile drifted at index %d" % i)
	var clamped := index.leaderboard_page("player.overall", "league", "PL", "", "", true, 9999)
	assert_eq(int(clamped.get("page", -1)), expected_pages - 1,
		"an oversized page request was not clamped to the last page")
	var capped := index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0, 500)
	assert_lte((capped.get("rows", []) as Array).size(), 50,
		"the cohort service returned more than 50 rows")
	var target: Dictionary = full[73]
	var focus := {"page": "player", "id": str(target.get("id", ""))}
	var landing := index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0, 50, focus)
	assert_eq(int(landing.get("focus_index", -1)), 73, "the focus index was not reported")
	assert_eq(int(landing.get("focus_page", -1)), 1, "the focus page was not reported")
	assert_eq(int(landing.get("page", -1)), 0, "the requested page was not returned")
	var missing := index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0, 50,
		{"page": "player", "id": "nobody"})
	assert_eq(int(missing.get("focus_index", -1)), -1, "a missing entity reported an index")
	assert_eq(int(missing.get("focus_page", -1)), 0, "a missing entity reported a page")
	var filtered_full: Array = index.leaderboard("player.overall", "league", "PL", "", "a")
	var filtered_page := index.leaderboard_page("player.overall", "league", "PL", "", "a", true, 0)
	assert_eq(int(filtered_page.get("total", 0)), filtered_full.size(),
		"a query page reported the wrong total")
	var filtered_rows: Array = filtered_page.get("rows", [])
	for i in range(mini(filtered_rows.size(), 50)):
		assert_eq(str((filtered_rows[i] as Dictionary).get("id", "")),
			str((filtered_full[i] as Dictionary).get("id", "")),
			"a filtered page did not preserve the full leaderboard order")


func test_leaderboard_page_turns_issue_no_extra_queries() -> void:
	_fresh("paged_queries")
	var index := StatCohortIndex.shared()
	index.invalidate()
	var first := index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0)
	assert_gt(int(first.get("total_pages", 0)), 1, "the fixture needs several pages")
	var settled := PLDatabase.query_count
	for page in range(1, int(first.get("total_pages", 0))):
		var turned := index.leaderboard_page("player.overall", "league", "PL", "", "", true, page)
		assert_gt((turned.get("rows", []) as Array).size(), 0, "page %d came back empty" % page)
		assert_eq(PLDatabase.query_count, settled, "page turn %d queried the database" % page)
	var filtered := index.leaderboard_page("player.overall", "league", "PL", "", "a", true, 0)
	var after_filter := PLDatabase.query_count
	assert_eq(after_filter, settled, "a search query re-queried the database")
	for page in range(1, int(filtered.get("total_pages", 0))):
		index.leaderboard_page("player.overall", "league", "PL", "", "a", true, page)
		assert_eq(PLDatabase.query_count, after_filter, "filtered page turn %d queried" % page)
	var first_rows: Array = first.get("rows", [])
	if not first_rows.is_empty():
		(first_rows[0] as Dictionary)["focus"] = true
	var again := index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0)
	assert_false(bool((((again.get("rows", []) as Array)[0]) as Dictionary).get("focus", false)),
		"a page slice aliased the cached rows")
	var stamp := PLDatabase.write_stamp
	PLDatabase.execute("UPDATE club_finance SET cash = cash + 1 WHERE club_id = ?;", [_club_in("PL")])
	assert_eq(PLDatabase.write_stamp, stamp + 1, "the fixture write did not bump the write stamp")
	PLDatabase.trace_enabled = true
	PLDatabase.trace_log.clear()
	index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0)
	assert_gt(PLDatabase.trace_log.size(), 0, "a write stamp change kept cached rows")
	PLDatabase.trace_log.clear()
	PLDatabase.db_epoch = PLDatabase.db_epoch + 1
	index.leaderboard_page("player.overall", "league", "PL", "", "", true, 0)
	assert_gt(PLDatabase.trace_log.size(), 0, "an epoch change kept cached rows")
	PLDatabase.trace_enabled = false
	PLDatabase.trace_log.clear()
