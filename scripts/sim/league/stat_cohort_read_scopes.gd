class_name StatCohortReadScopes
extends RefCounted

const ID_READS := "C-STAT-01"
const ID_PERCENTILES := "C-STAT-02"
const ID_CACHE := "C-STAT-05"


static func reads(ctx: Dictionary) -> Array:
	var found: Array = []
	var writes := int(ctx.get("writes", 0))
	if writes > 0:
		found.append(ConstraintDomain.breach(ID_READS,
			"the stat reads wrote %d rows to the save" % writes))
	var index := StatCohortIndex.shared()
	if not index.available():
		return found
	var stamp := PLDatabase.write_stamp
	var epoch := PLDatabase.db_epoch
	var path := PLDatabase.current_path()
	var before := FileAccess.get_file_as_bytes(path) if path != "" else PackedByteArray()
	var archive_before := _archive_count()
	_exercise(index)
	if PLDatabase.write_stamp != stamp:
		found.append(ConstraintDomain.breach(ID_READS,
			"a stat read bumped the write stamp"))
	if PLDatabase.db_epoch != epoch:
		found.append(ConstraintDomain.breach(ID_READS,
			"a stat read bumped the database epoch"))
	var after := FileAccess.get_file_as_bytes(path) if path != "" else PackedByteArray()
	if after != before:
		found.append(ConstraintDomain.breach(ID_READS,
			"a stat read changed the database bytes"))
	if _archive_count() != archive_before:
		found.append(ConstraintDomain.breach(ID_READS,
			"a stat read changed the season archive"))
	return found


static func percentiles(ctx: Dictionary) -> Array:
	var found: Array = []
	if bool(ctx.get("bad_percentile", false)):
		found.append(ConstraintDomain.breach(ID_PERCENTILES,
			"a planted reading broke the tie-safe percentile formula"))
	_check_worked(found, [10.0, 20.0, 30.0, 40.0], 30.0, StatMetrics.HIGHER, 63, 2)
	_check_worked(found, [10.0, 10.0, 20.0], 10.0, StatMetrics.HIGHER, 33, 2)
	_check_worked(found, [10.0, 10.0, 20.0], 20.0, StatMetrics.HIGHER, 83, 1)
	_check_worked(found, [1.0, 2.0, 3.0, 4.0], 2.0, StatMetrics.LOWER, 63, 2)
	_check_worked(found, [5.0], 5.0, StatMetrics.HIGHER, -1, 1)
	var index := StatCohortIndex.shared()
	if not index.available():
		return found
	var scope_id := _first_scope(index, "league")
	var dist := index.distribution("club.capacity", "league", scope_id)
	if dist.is_empty():
		return found
	var sorted: Array = dist["sorted"]
	var values: Dictionary = dist["values"]
	for raw_id in values.keys():
		var value := float(values[raw_id])
		var expected_p := _percentile(value, sorted, StatMetrics.HIGHER)
		var expected_r := _rank(value, sorted, StatMetrics.HIGHER)
		var reading := index.reading("club.capacity", str(raw_id), "league")
		if int(reading.get("percentile", -99)) != expected_p:
			found.append(ConstraintDomain.breach(ID_PERCENTILES,
				"club %s percentile %d disagrees with the formula %d" % [
					str(raw_id), int(reading.get("percentile", -99)), expected_p]))
		if int(reading.get("rank", -1)) != expected_r:
			found.append(ConstraintDomain.breach(ID_PERCENTILES,
				"club %s rank %d disagrees with the formula %d" % [
					str(raw_id), int(reading.get("rank", -1)), expected_r]))
		if found.size() >= 8:
			break
	_check_page_partition(found, index)
	return found


static func cache(ctx: Dictionary) -> Array:
	var found: Array = []
	if bool(ctx.get("cache_stale", false)):
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a planted stale cache survived a write"))
	var index := StatCohortIndex.shared()
	if not index.available():
		return found
	index.invalidate()
	var scope_id := _first_scope(index, "league")
	var first := index.distribution("club.capacity", "league", scope_id)
	var after_first := PLDatabase.query_count
	var second := index.distribution("club.capacity", "league", scope_id)
	if PLDatabase.query_count != after_first:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated distribution issued %d new queries"
			% (PLDatabase.query_count - after_first)))
	if second != first:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated distribution returned different numbers"))
	var club := _first_entity(first)
	var first_reading := index.reading("club.capacity", club, "league")
	var after_reading := PLDatabase.query_count
	var second_reading := index.reading("club.capacity", club, "league")
	if PLDatabase.query_count != after_reading:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated reading issued %d new queries"
			% (PLDatabase.query_count - after_reading)))
	if second_reading != first_reading:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated reading returned different numbers"))
	var role_dist := index.distribution("player.overall", "league", scope_id, "ST")
	var role_queries := PLDatabase.query_count
	index.distribution("player.overall", "league", scope_id, "ST")
	if PLDatabase.query_count != role_queries:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated position distribution issued new queries"))
	var all_players := index.distribution("player.overall", "league", scope_id, "")
	if not role_dist.is_empty() and not all_players.is_empty() \
			and int(role_dist.get("count", -1)) == int(all_players.get("count", -2)):
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a position filter shared the all-positions cache entry"))
	var pages := index.leaderboard_page("player.overall", "league", scope_id, "", "", true, 0)
	var page_queries := PLDatabase.query_count
	for page in range(1, int(pages.get("total_pages", 0))):
		var page_result := index.leaderboard_page("player.overall", "league", scope_id,
			"", "", true, page)
		if (page_result.get("rows", []) as Array).size() > StatCohortIndex.PAGE_SIZE:
			found.append(ConstraintDomain.breach(ID_CACHE,
				"a leaderboard page exceeded 50 rows"))
	if PLDatabase.query_count != page_queries:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"turning leaderboard pages issued %d new queries"
			% (PLDatabase.query_count - page_queries)))
	index.leaderboard_page("player.overall", "league", scope_id, "", "a", true, 0)
	var filter_queries := PLDatabase.query_count
	index.leaderboard_page("player.overall", "league", scope_id, "", "a", true, 1)
	if PLDatabase.query_count != filter_queries:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a filtered leaderboard page turn issued new queries"))
	_cache_hub_checks(found, scope_id)
	return found


static func _cache_hub_checks(found: Array, scope_id: String) -> void:
	var hub := StatHubStore.shared()
	hub.invalidate()
	StatHubClubs.table("league", scope_id, 1, "table")
	var after_page := PLDatabase.query_count
	StatHubClubs.table("league", scope_id, 2, "table")
	if PLDatabase.query_count != after_page:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a curated page turn issued %d new queries"
			% (PLDatabase.query_count - after_page)))
	StatHubPlayers.season_leaders("league", scope_id, "goals", 1)
	var after_board := PLDatabase.query_count
	StatHubPlayers.season_leaders("league", scope_id, "goals", 2)
	if PLDatabase.query_count != after_board:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated curated board issued %d new queries"
			% (PLDatabase.query_count - after_board)))
	var snapshot := StatHubOverview.overview("league", scope_id)
	var after_overview := PLDatabase.query_count
	var again := StatHubOverview.overview("league", scope_id)
	if PLDatabase.query_count != after_overview:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated overview issued %d new queries"
			% (PLDatabase.query_count - after_overview)))
	if again != snapshot:
		found.append(ConstraintDomain.breach(ID_CACHE,
			"a repeated overview returned different cards"))


static func _check_page_partition(found: Array, index: StatCohortIndex) -> void:
	var league := _first_scope(index, "league")
	if league == "":
		return
	var full := index.leaderboard("player.overall", "league", league)
	if full.size() <= StatCohortIndex.PAGE_SIZE:
		return
	var rebuilt: Array = []
	var pages := ceili(float(full.size()) / float(StatCohortIndex.PAGE_SIZE))
	for page in range(pages):
		var result := index.leaderboard_page("player.overall", "league", league,
			"", "", true, page)
		if int(result.get("total", -1)) != full.size():
			found.append(ConstraintDomain.breach(ID_PERCENTILES,
				"leaderboard page {0} reported {1} rows instead of {2}".format([
					page, int(result.get("total", -1)), full.size()])))
			return
		var rows: Array = result.get("rows", [])
		if rows.size() > StatCohortIndex.PAGE_SIZE:
			found.append(ConstraintDomain.breach(ID_PERCENTILES,
				"leaderboard page {0} returned {1} rows".format([page, rows.size()])))
			return
		rebuilt.append_array(rows)
	if rebuilt.size() != full.size():
		found.append(ConstraintDomain.breach(ID_PERCENTILES,
			"leaderboard pages rebuilt {0} rows instead of {1}".format([
				rebuilt.size(), full.size()])))
		return
	for i in range(full.size()):
		var a: Dictionary = rebuilt[i]
		var b: Dictionary = full[i]
		if str(a.get("id", "")) != str(b.get("id", "")) \
				or int(a.get("percentile", -9)) != int(b.get("percentile", -8)) \
				or int(a.get("rank", -9)) != int(b.get("rank", -8)):
			found.append(ConstraintDomain.breach(ID_PERCENTILES,
				"leaderboard page order or ranking drifted at row {0}".format([i])))
			return
	var mid := mini(73, full.size() - 1)
	var target := str((full[mid] as Dictionary).get("id", ""))
	var landed := index.leaderboard_page("player.overall", "league", league,
		"", "", true, 0, StatCohortIndex.PAGE_SIZE, {"page": "player", "id": target})
	if int(landed.get("focus_index", -1)) != mid \
			or int(landed.get("focus_page", -1)) != mid / StatCohortIndex.PAGE_SIZE:
		found.append(ConstraintDomain.breach(ID_PERCENTILES,
			"focused leaderboard row {0} reported index {1} page {2}".format([
				mid, int(landed.get("focus_index", -1)),
				int(landed.get("focus_page", -1))])))


static func _exercise(index: StatCohortIndex) -> void:
	var scope_id := _first_scope(index, "league")
	if scope_id == "":
		return
	var club := ""
	var clubs := index.leaderboard("club.capacity", "league", scope_id)
	if not clubs.is_empty():
		club = str((clubs[0] as Dictionary).get("id", ""))
		index.reading("club.capacity", club, "league")
		index.reading("club.cash", club, "league")
		index.reading("club.uefa_five_year", club, "continent")
	var players := index.leaderboard("player.overall", "league", scope_id)
	if not players.is_empty():
		var pid := str((players[0] as Dictionary).get("id", ""))
		index.reading("player.overall", pid)
		index.reading("player.market_value", pid, "league")
	index.leaderboard("player.season_goals", "league", scope_id)
	var extra_metrics := ["player.season_goal_contributions", "player.season_clean_sheets",
		"player.career_goal_contributions", "player.career_clean_sheets", "player.ovr_change",
		"club.transfer_spend", "club.transfer_income", "club.net_spend",
		"club.wage_vs_position", "club.clean_sheets", "club.win_streak", "club.unbeaten_streak"]
	for metric_id in extra_metrics:
		index.leaderboard(metric_id, "league", scope_id)
	StatHubPlayers.season_leaders("league", scope_id, "goals", 1)
	StatHubPlayers.career_leaders("league", scope_id, "goals", 1)
	StatHubTalent.market("league", scope_id, "value", 1)
	StatHubTalent.rated("league", scope_id, "", 1)
	StatHubTalent.youngsters("league", scope_id, 1)
	StatHubTalent.risers("league", scope_id, 1)
	StatHubClubs.table("league", scope_id, 1, "table")
	StatHubClubs.attack_defense("league", scope_id, "goals_for", 1)
	StatHubClubs.splits("league", scope_id, "home", 1)
	StatHubClubs.streaks("league", scope_id, "current_win", 1)
	StatHubClubs.finances("league", scope_id, "cash", 1)
	StatHubClubs.wage_vs_position("league", scope_id, 1)
	StatHubRecords.biggest_wins("league", scope_id, 1)
	StatHubRecords.highest_scoring("league", scope_id, 1)
	StatHubRecords.longest_streaks("league", scope_id, "win", 1)
	StatHubBestXI.best_xi("league", scope_id)
	StatHubOverview.overview("league", scope_id)
	var radar := StatRadar.shared()
	if not players.is_empty():
		var radar_pid := str((players[0] as Dictionary).get("id", ""))
		radar.profile(radar_pid, "FACE")
		radar.profile(radar_pid, "GROUPS")
	if club != "":
		radar.squad_average(club, "CM", "FACE")
	radar.league_average(scope_id, "CM", "FACE")
	radar.league_average(scope_id, "GK", "GROUPS")


static func _archive_count() -> int:
	if not PLDatabase.table_exists("season_archive"):
		return -1
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM season_archive;").get("n", 0))


static func _first_scope(index: StatCohortIndex, scope: String) -> String:
	var ids: Array = index.scope_ids(scope)
	return str(ids[0]) if not ids.is_empty() else ""


static func _first_entity(dist: Dictionary) -> String:
	var values: Variant = dist.get("values", {})
	if not values is Dictionary:
		return ""
	var keys: Array = (values as Dictionary).keys()
	keys.sort()
	return str(keys[0]) if not keys.is_empty() else ""


static func _check_worked(found: Array, values: Array, target: float, direction: String,
		want_pct: int, want_rank: int) -> void:
	var sorted: Array = StatPercentiles.summarize(values)["sorted"]
	var pct := StatPercentiles.percentile_of(target, sorted, direction)
	var rank := StatPercentiles.rank_of(target, sorted, direction)
	if pct != want_pct or rank != want_rank:
		found.append(ConstraintDomain.breach(ID_PERCENTILES,
			"worked example %s %s gave %d/%d" % [
				str(values), str(target), pct, rank]))


static func _percentile(value: float, sorted: Array, direction: String) -> int:
	var count := sorted.size()
	if count <= 1:
		return -1
	var worse := 0
	var equal := 0
	for raw in sorted:
		var other := float(raw)
		if absf(other - value) <= 1e-6:
			equal += 1
		elif direction == StatMetrics.LOWER and other > value + 1e-6:
			worse += 1
		elif direction != StatMetrics.LOWER and other < value - 1e-6:
			worse += 1
	return clampi(roundi(100.0 * (float(worse) + 0.5 * float(equal)) / float(count)), 0, 100)


static func _rank(value: float, sorted: Array, direction: String) -> int:
	var better := 0
	for raw in sorted:
		var other := float(raw)
		if direction == StatMetrics.LOWER and other < value - 1e-6:
			better += 1
		elif direction != StatMetrics.LOWER and other > value + 1e-6:
			better += 1
	return better + 1
