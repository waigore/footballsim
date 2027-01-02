extends GdToolsTest


const DAY := "2026-09-01"
const WINTER := "2027-02-02"

var fx = null


func before_all() -> void:
	fx = FastDetailFixture.new()
	fx.set_market_assert(false)
	fx.setup()
	assert_true(bool(fx.ok), "the fast-detail fixture base was not created")


func after_all() -> void:
	if fx != null:
		fx.set_market_assert(true)
		fx.teardown()
		fx = null


func _snapshot() -> Dictionary:
	var out := {}
	for raw in fx.rows(
			"SELECT p.id, p.club_id, p.number, c.competition_id FROM player p "
			+ "JOIN club c ON c.id = p.club_id WHERE c.stub = 0 "
			+ "AND c.competition_id IN ('PL', 'CH') ORDER BY p.id;"):
		var row: Dictionary = raw
		out[str(row["id"])] = {"club_id": str(row["club_id"]),
			"number": int(row["number"]), "competition_id": str(row["competition_id"])}
	return out


func _moved(before: Dictionary, after: Dictionary) -> Array:
	var out: Array = []
	for pid in after.keys():
		if not before.has(pid):
			continue
		if str(after[pid]["club_id"]) != str(before[pid]["club_id"]):
			out.append({"id": str(pid), "from": str(before[pid]["club_id"]),
				"to": str(after[pid]["club_id"]), "number": int(after[pid]["number"]),
				"old_number": int(before[pid]["number"])})
	return out


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str((item as Dictionary).get("id", ""))):
			out.append(str((item as Dictionary).get("id", "")))
	return out


func _markers(save) -> Dictionary:
	var raw := str(save.meta.get("fast_market_done", ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


func test_the_summer_checkpoint_moves_fast_players_and_marks_once() -> void:
	var season = fx.restore("summer")
	assert_not_null(season, "the summer save did not restore")
	var before := _snapshot()
	var seniors: int = fx.count(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'CH' AND c.stub = 0 AND p.roster = 'senior';")
	var out: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_true(bool(out.get("ok", false)), "the summer checkpoint failed")
	assert_gt(int(out.get("moved", 0)), 0, "the summer checkpoint moved no players")
	var after := _snapshot()
	var moved := _moved(before, after)
	assert_eq(moved.size(), int(out.get("moved", 0)),
		"the report count disagreed with the moved players")
	assert_lte(moved.size(), int(floor(float(seniors) * 0.2)),
		"the summer pool passed 20% of the league")
	var incoming := {}
	for raw in moved:
		var move: Dictionary = raw
		incoming[move["to"]] = int(incoming.get(str(move["to"]), 0)) + 1
	for cid in fx.club_ids_of("CH"):
		var count := int(incoming.get(str(cid), 0))
		assert_true(count >= 1 and count <= 3,
			"%s received %d summer moves" % [str(cid), count])
	for pid in before.keys():
		if str(before[pid]["competition_id"]) == "PL":
			assert_eq(str(after[pid]["club_id"]), str(before[pid]["club_id"]),
				"a Full club player moved in a Fast checkpoint")
	var markers := _markers(season.save)
	assert_eq(int(markers.get("ENG|2026-27-summer", -1)), moved.size(),
		"the summer marker was not persisted")
	var once := _snapshot()
	var again: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_eq(int(again.get("moved", -1)), 0, "the same day ran twice")
	assert_eq(JSON.stringify(_snapshot()), JSON.stringify(once), "the repeat changed the save")
	season.save.reload()
	var reloaded: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_eq(int(reloaded.get("moved", -1)), 0, "a reload ran the checkpoint again")


func test_moved_players_have_unique_numbers_contracts_and_history() -> void:
	var season = fx.restore("contracts")
	assert_not_null(season, "the contracts save did not restore")
	var before := _snapshot()
	FastMarketTransfers.run_day(season.save, DAY)
	var after := _snapshot()
	var moved := _moved(before, after)
	assert_gt(moved.size(), 0, "the contracts checkpoint moved no players")
	var ch_ids: Array = fx.club_ids_of("CH")
	var ch_set := {}
	for cid in ch_ids:
		ch_set[str(cid)] = true
	for raw in moved:
		var move: Dictionary = raw
		var pid := str(move["id"])
		assert_true(ch_set.has(str(move["to"])), "%s left the Fast league" % pid)
		var number := int(move["number"])
		assert_true(number >= 1 and number <= 99, "%s took shirt %d" % [pid, number])
		var same: int = fx.count(
			"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND number = ?;",
			[move["to"], number])
		assert_eq(same, 1, "%s duplicated shirt %d at %s" % [pid, number, str(move["to"])])
		var active: Array = fx.rows(
			"SELECT club_id, status FROM player_contract WHERE player_id = ? "
			+ "AND status = 'active';", [pid])
		assert_eq(active.size(), 1, "%s does not hold one active contract" % pid)
		assert_eq(str(active[0]["club_id"]), str(move["to"]),
			"%s active contract sits at the wrong club" % pid)
		if str(move["from"]) != "":
			var old: int = fx.count(
				"SELECT COUNT(*) AS n FROM player_contract WHERE player_id = ? "
				+ "AND status = 'moved' AND club_id = ?;", [pid, move["from"]])
			assert_true(old >= 1, "%s prior contract was not marked moved" % pid)
			var spells: int = fx.count(
				"SELECT COUNT(*) AS n FROM player_history WHERE player_id = ? "
				+ "AND kind = 'spell' AND club_id = ? AND to_date = ?;",
				[pid, move["from"], DAY])
			assert_eq(spells, 1, "%s lost its outgoing spell row" % pid)
		var stale: int = fx.count(
			"SELECT COUNT(*) AS n FROM league_absence WHERE player_id = ?;", [pid])
		stale += fx.count(
			"SELECT COUNT(*) AS n FROM league_discipline WHERE player_id = ?;", [pid])
		assert_eq(stale, 0, "%s kept a stale absence or discipline row" % pid)
	for cid in ch_ids:
		var counts: Array = fx.rows(
			"SELECT COUNT(*) AS total, COALESCE(SUM(CASE WHEN role = 'GK' THEN 1 "
			+ "ELSE 0 END), 0) AS gk FROM player WHERE club_id = ? AND roster = 'senior';",
			[cid])
		assert_true(int(counts[0]["total"]) >= 18,
			"%s dropped below 18 senior players" % str(cid))
		assert_true(int(counts[0]["gk"]) >= 2,
			"%s dropped below 2 senior goalkeepers" % str(cid))


func test_checkpoints_write_no_full_market_side_effects() -> void:
	var season = fx.restore("sidefx")
	assert_not_null(season, "the side-effect save did not restore")
	var tables := ["deal", "deal_event", "market_war", "market_bid", "club_ledger",
		"club_finance", "player_registration", "market_news", "interest_event"]
	var before_counts := {}
	for table in tables:
		before_counts[table] = fx.count("SELECT COUNT(*) AS n FROM %s;" % str(table))
	var before := _snapshot()
	var out: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_gt(int(out.get("moved", 0)), 0, "the side-effect checkpoint moved no players")
	for table in tables:
		assert_eq(fx.count("SELECT COUNT(*) AS n FROM %s;" % str(table)),
			int(before_counts[table]), "the checkpoint wrote %s rows" % str(table))
	var after := _snapshot()
	for pid in before.keys():
		if str(before[pid]["competition_id"]) == "PL":
			assert_eq(str(after[pid]["club_id"]), str(before[pid]["club_id"]),
				"a Full club player moved")


func test_live_deal_war_and_loan_players_are_skipped() -> void:
	var reference = fx.restore("live_ref")
	assert_not_null(reference, "the live reference save did not restore")
	var ref_before := _snapshot()
	FastMarketTransfers.run_day(reference.save, DAY)
	var ref_moved := _moved(ref_before, _snapshot())
	assert_true(ref_moved.size() >= 3, "not enough movers to plant a live entity on")
	var targets: Array = []
	for i in range(3):
		targets.append(str((ref_moved[i] as Dictionary)["id"]))
	var season = fx.restore("live_test")
	assert_not_null(season, "the live test save did not restore")
	var before := _snapshot()
	var other := str(fx.club_ids_of("CH")[0])
	fx.execute("INSERT OR REPLACE INTO deal (id, kind, season_index, state, from_club_id, "
		+ "to_club_id, player_id, opened_on) VALUES ('deal:live:1', 'permanent', 0, "
		+ "'proposed', ?, ?, ?, ?);",
		[before[targets[0]]["club_id"], other, targets[0], DAY])
	fx.execute("INSERT OR REPLACE INTO market_war (id, season_index, player_id, "
		+ "from_club_id, kind, state) VALUES ('war:live:1', 0, ?, ?, 'permanent', 'open');",
		[targets[1], before[targets[1]]["club_id"]])
	fx.execute("INSERT OR REPLACE INTO player_loan (id, player_id, parent_club_id, "
		+ "loanee_club_id, season_index, status) VALUES ('loan:live:1', ?, ?, ?, 0, 'active');",
		[targets[2], before[targets[2]]["club_id"], other])
	var out: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_gt(int(out.get("moved", 0)), 0, "the live test checkpoint moved no players")
	var moved_ids := {}
	for raw in _moved(before, _snapshot()):
		moved_ids[str((raw as Dictionary)["id"])] = true
	for pid in targets:
		assert_false(moved_ids.has(str(pid)),
			"%s moved while in a live deal, war or loan" % str(pid))


func test_the_winter_checkpoint_caps_one_move_per_club() -> void:
	var season = fx.restore("winter")
	assert_not_null(season, "the winter save did not restore")
	var before := _snapshot()
	var out: Dictionary = FastMarketTransfers.run_day(season.save, WINTER)
	assert_true(bool(out.get("ok", false)), "the winter checkpoint failed")
	var moved := _moved(before, _snapshot())
	assert_gt(moved.size(), 0, "the winter checkpoint moved no players")
	var incoming := {}
	for raw in moved:
		var move: Dictionary = raw
		incoming[move["to"]] = int(incoming.get(str(move["to"]), 0)) + 1
	var touched := 0
	var clubs: Array = fx.club_ids_of("CH")
	for cid in clubs:
		var count := int(incoming.get(str(cid), 0))
		assert_lte(count, 1, "%s received %d winter moves" % [str(cid), count])
		if count == 1:
			touched += 1
	assert_true(touched >= int(floor(float(clubs.size()) * 0.25))
		and touched <= int(ceil(float(clubs.size()) * 0.65)),
		"the winter checkpoint touched %d of %d clubs" % [touched, clubs.size()])
	assert_eq(int(_markers(season.save).get("ENG|2026-27-winter", -1)), moved.size(),
		"the winter marker was not persisted")


func test_checkpoints_are_deterministic_for_the_same_seed() -> void:
	var first = fx.restore("det_a")
	assert_not_null(first, "the first determinism save did not restore")
	var before_a := _snapshot()
	FastMarketTransfers.run_day(first.save, DAY)
	var after_a := _snapshot()
	var moved := _moved(before_a, after_a)
	assert_gt(moved.size(), 0, "the determinism checkpoint moved no players")
	var contracts_a := {}
	for raw in moved:
		var pid := str((raw as Dictionary)["id"])
		contracts_a[pid] = fx.rows(
			"SELECT club_id, wage, start_date, end_date FROM player_contract "
			+ "WHERE player_id = ? AND status = 'active';", [pid])
	var second = fx.restore("det_b")
	assert_not_null(second, "the second determinism save did not restore")
	FastMarketTransfers.run_day(second.save, DAY)
	var after_b := _snapshot()
	assert_eq(JSON.stringify(after_a), JSON.stringify(after_b),
		"the same seed produced different squads")
	for raw in moved:
		var pid := str((raw as Dictionary)["id"])
		var contracts_b: Array = fx.rows(
			"SELECT club_id, wage, start_date, end_date FROM player_contract "
			+ "WHERE player_id = ? AND status = 'active';", [pid])
		assert_eq(JSON.stringify(contracts_a[pid]), JSON.stringify(contracts_b),
			"%s got a different contract on the same seed" % pid)


func test_scotland_falls_back_to_default_windows() -> void:
	var season = fx.create_season("Fast Transfers Scotland", ["PL", "SPL"], 7711)
	assert_not_null(season, "the Scottish fallback save was not created")
	fx.mark_fast(season, ["SPL"])
	var out: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_true(bool(out.get("ok", false)), "the Scottish fallback checkpoint failed")
	assert_gt(int(out.get("moved", 0)), 0, "the Scottish fallback moved no players")
	var markers := _markers(season.save)
	assert_true(markers.has("SCO|2026-27-summer"),
		"Scotland did not use the default summer close: %s" % JSON.stringify(markers))
	assert_eq(int(markers["SCO|2026-27-summer"]), int(out.get("moved", 0)),
		"the Scottish marker count disagreed")
	season.close()


func test_market_tick_step_runs_the_checkpoint_when_ai_is_enabled() -> void:
	var season = fx.restore("hook")
	assert_not_null(season, "the hook save did not restore")
	MarketTick.step(season.save, DAY)
	var markers := _markers(season.save)
	assert_true(markers.has("ENG|2026-27-summer"),
		"MarketTick.step did not run the Fast checkpoint")
	assert_gt(int(markers.get("ENG|2026-27-summer", 0)), 0,
		"the ticked Fast checkpoint moved no players")
	var again: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_eq(int(again.get("moved", -1)), 0, "the ticked checkpoint ran twice")
	var disabled = fx.restore("hook_off")
	assert_not_null(disabled, "the disabled hook save did not restore")
	disabled.save.put_meta(MarketTick.AI_KEY, "off")
	MarketTick.step(disabled.save, DAY)
	assert_eq(str(disabled.save.meta.get("fast_market_done", "")), "",
		"a disabled market ticked Fast transfers")


func test_constraint_fast_catches_marker_and_contract_breaches() -> void:
	var season = fx.restore("oracle")
	assert_not_null(season, "the oracle save did not restore")
	_assert_constraint_breaches(season)


func test_the_checkpoint_stays_inside_the_query_budget() -> void:
	var season = fx.restore("budget")
	assert_not_null(season, "the budget save did not restore")
	QueryMeter.begin("fast_market")
	var started := Time.get_ticks_usec()
	var out: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	var spent := QueryMeter.end("fast_market")
	var elapsed := float(Time.get_ticks_usec() - started) / 1000.0
	assert_gt(int(out.get("moved", 0)), 0, "the budget checkpoint moved no players")
	assert_lte(spent, 10, "the checkpoint spent %d queries" % spent)
	if GdToolsNativeCoverage._active:
		return
	assert_lte(elapsed, 100.0, "the checkpoint took %.2f ms" % elapsed)


func _assert_constraint_breaches(season) -> void:
	var clean: Dictionary = fx.scan_world()
	assert_true(bool(clean.get("ok", false)),
		"a clean Fast world reported %s" % JSON.stringify(clean.get("breaches")))
	FastMarketTransfers.run_day(season.save, DAY)
	var after: Dictionary = fx.scan_world()
	assert_true(bool(after.get("ok", false)),
		"a fast checkpoint reported %s" % JSON.stringify(after.get("breaches")))
	fx.execute("INSERT OR REPLACE INTO save_meta (key, value) VALUES "
		+ "('fast_market_done', '');")
	assert_true(bool(fx.scan_world().get("ok", false)),
		"an empty marker was reported")
	fx.execute("INSERT OR REPLACE INTO save_meta (key, value) VALUES "
		+ "('fast_market_done', 'not-json');")
	var corrupt: Dictionary = fx.scan_world()
	assert_true(_ids(corrupt).has("C-FAST-01"), "a corrupted marker was not reported")
	fx.execute("INSERT OR REPLACE INTO save_meta (key, value) VALUES "
		+ "('fast_market_done', '{\"bad|key|extra\": 1, \"ENG|2026-27-summer\": \"bad\"}');")
	var malformed: Dictionary = fx.scan_world()
	assert_true(_ids(malformed).has("C-FAST-01"), "a malformed marker was not reported")
	fx.execute("INSERT OR REPLACE INTO save_meta (key, value) VALUES "
		+ "('fast_market_done', '{}');")
	var ids: Array = []
	for raw in fx.rows(
			"SELECT p.id FROM player p JOIN club c ON c.id = p.club_id WHERE "
			+ "c.competition_id = 'CH' AND c.stub = 0 AND p.roster = 'senior' "
			+ "ORDER BY p.id LIMIT 3;"):
		ids.append(str((raw as Dictionary)["id"]))
	fx.execute("UPDATE player_contract SET club_id = 'WRONG' WHERE player_id = ? "
		+ "AND status = 'active';", [ids[0]])
	var broken: Dictionary = fx.scan_world()
	assert_true(_ids(broken).has("C-FAST-01"),
		"a Fast contract mismatch was not reported")
	fx.execute("DELETE FROM player_contract WHERE player_id = ? AND status = 'active';",
		[ids[1]])
	var missing: Dictionary = fx.scan_world()
	assert_true(_ids(missing).has("C-FAST-01"), "a missing Fast contract was not reported")
	fx.execute("INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, "
		+ "start_date, end_date, wage, signing_bonus, agent_fee, release_clause, option_years, "
		+ "status, deal_id, declined) SELECT p.id, p.club_id, 0, '2020-01-01', '2025-01-01', "
		+ "1000, 0, 0, 0, 0, 'active', '', 0 FROM player p WHERE p.id = ?;", [ids[2]])
	var multi: Dictionary = fx.scan_world()
	assert_true(_ids(multi).has("C-FAST-01"),
		"a duplicated active Fast contract was not reported")


func test_the_fast_guards_and_windows_helpers_cover_edge_branches() -> void:
	assert_false(bool(FastMarketTransfers.run_day(null, DAY).get("ok", true)),
		"a null save was accepted")
	var season = fx.restore("guards")
	assert_not_null(season, "the guard save did not restore")
	assert_false(bool(FastMarketTransfers.run_day(season.save, "").get("ok", true)),
		"a blank day was accepted")
	var quiet_day: Dictionary = FastMarketTransfers.run_day(season.save, "2026-07-01")
	assert_true(bool(quiet_day.get("ok", false)), "a non-close window day was refused")
	assert_eq(int(quiet_day.get("moved", -1)), 0, "a non-close window day moved players")
	fx.execute("UPDATE save_competition SET detail = 'full' WHERE competition_id = 'CH';")
	season.save.reload()
	assert_eq(int(FastMarketTransfers.run_day(season.save, DAY).get("moved", -1)), 0,
		"a save with no Fast league moved players")
	season.save.actives = ["ZZ"]
	season.save.detail_by = {"ZZ": "fast"}
	assert_true(FastMarketTransfers._fast_leagues(season.save).is_empty(),
		"a non-shipped league was treated as Fast")
	season.save.meta["fast_market_done"] = "[]"
	assert_true(FastMarketTransfers._markers(season.save).is_empty(),
		"a non-object marker was accepted")
	var empty = fx.restore("empty_commit")
	assert_not_null(empty, "the empty commit save did not restore")
	var markers := {}
	var committed := FastMarketWrite.commit(empty.save, {}, [], {}, "ENG",
		{"window_id": "2026-27-empty"}, 0, DAY, markers)
	assert_true(committed, "an empty checkpoint failed to write its marker")
	assert_eq(int(markers.get("ENG|2026-27-empty", -1)), 0,
		"an empty checkpoint recorded the wrong marker")
	assert_eq(FastMarketWindows.assoc_code(""), "", "a blank country mapped to an association")
	assert_eq(FastMarketWindows.shipped_country("ZZ"), "", "an unknown league shipped")
	assert_eq(FastMarketWindows.dated(2026, "bad"), "", "a short month-day dated")
	assert_true(FastMarketWindows.windows("202", "SCO").is_empty(),
		"a short season label produced windows")
	var fallback := FastMarketWindows.windows("2026-27", "SCO")
	assert_eq(fallback.size(), 2, "the default windows did not yield two seasons")
	assert_eq(str(fallback[1]["open"]), "2027-01-01", "the winter window did not shift")
	var groups := FastMarketWindows.associations(["CH"],
		{"X": {"competition_id": "ZZ", "country": ""}})
	assert_false(groups.has("ZZ"), "an unrelated club joined an association")
	var orphan := FastMarketWindows.associations(["NOTREAL"], {})
	assert_true(orphan.has(""), "an unknown competition did not fall back")


func test_stale_absence_and_discipline_rows_are_cleared() -> void:
	var reference = fx.restore("stale_ref")
	assert_not_null(reference, "the stale reference save did not restore")
	var ref_before := _snapshot()
	FastMarketTransfers.run_day(reference.save, DAY)
	var moved := _moved(ref_before, _snapshot())
	assert_gt(moved.size(), 0, "the stale reference moved no players")
	var victim := str((moved[0] as Dictionary)["id"])
	var old_club := str((moved[0] as Dictionary)["from"])
	var season = fx.restore("stale_test")
	assert_not_null(season, "the stale test save did not restore")
	fx.execute("INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, "
		+ "kind, grade, days_left, matches_left) VALUES (?, 'CH', ?, 'injury', '', 5, 2);",
		[victim, old_club])
	fx.execute("INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, "
		+ "yellows, yellow_mark) VALUES (?, 'CH', ?, 2, 1);", [victim, old_club])
	FastMarketTransfers.run_day(season.save, DAY)
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM league_absence WHERE player_id = ?;",
		[victim]), 0, "a stale absence row survived")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM league_discipline WHERE player_id = ?;",
		[victim]), 0, "a stale discipline row survived")


func test_pick_helpers_cover_free_agent_and_edge_branches() -> void:
	var state := {"taken": {}, "senior": {"B": 19, "S": 20, "T": 18},
		"gk": {"B": 2, "S": 2, "T": 2},
		"buckets": {"B": {"GK": 2, "DEF": 8, "MID": 8, "FWD": 5}},
		"ovr_sum": {"B": 1500.0}, "club_squad": {"B": {}}, "numbers": {"B": {}},
		"max_ord": {"B": -1},
		"bucket_ids": {"GK": {}, "DEF": {}, "MID": {}, "FWD": {}}}
	var free := {"id": "free", "club_id": "", "bucket": "MID", "role": "RDM", "ovr": 60,
		"number": 0, "start": "", "abs": false, "disc": false}
	assert_true(FastMarketPlan._eligible(state, "B", free, 50.0, 70.0),
		"a free agent was not eligible")
	assert_false(FastMarketPlan._eligible(state, "B", free, 61.0, 70.0),
		"an out-of-band free agent was eligible")
	(state["taken"] as Dictionary)["free"] = true
	assert_false(FastMarketPlan._eligible(state, "B", free, 50.0, 70.0),
		"a taken player was eligible")
	(state["taken"] as Dictionary).erase("free")
	var same := {"id": "same", "club_id": "B", "bucket": "MID", "ovr": 60}
	assert_false(FastMarketPlan._eligible(state, "B", same, 50.0, 70.0),
		"a buyer's own player was eligible")
	var thin := {"id": "thin", "club_id": "T", "bucket": "MID", "ovr": 60}
	assert_false(FastMarketPlan._eligible(state, "B", thin, 50.0, 70.0),
		"a selling club below the senior floor could sell")
	var keeper := {"id": "gk", "club_id": "S", "bucket": "GK", "ovr": 60}
	assert_false(FastMarketPlan._eligible(state, "B", keeper, 50.0, 70.0),
		"a selling club below the keeper floor could sell")
	(state["gk"] as Dictionary)["S"] = 3
	assert_true(FastMarketPlan._eligible(state, "B", keeper, 50.0, 70.0),
		"a valid keeper sale was refused")
	var move := FastMarketPlan._apply(state, free, "B", "CH",
		{"B": {"competition_id": "CH"}})
	assert_eq(str(move["from_club"]), "", "a free agent move named a seller")
	assert_eq(int(move["number"]), 1, "the free agent did not take the first free shirt")
	assert_eq(FastMarketPlan._next_number(_full_numbers()), 99,
		"a full shirt list did not fall back")
	assert_eq(FastMarketPlan._median([]), 60, "an empty median did not default")
	assert_eq(FastMarketPlan._bucket("XYZ"), "MID", "an unknown role did not default")
	assert_true(FastMarketPlan._bucket_pick(state, "B", "GK", 50.0, 70.0, 60.0).is_empty(),
		"an empty bucket returned a player")
	assert_true(FastMarketPlan._bucket_pick(state, "B", "GK", 70.0, 50.0, 60.0).is_empty(),
		"an empty band returned a player")
	assert_true(FastMarketPlan._pick(state, "B", 50.0, 70.0, 60.0).is_empty(),
		"a pick with no buckets returned a player")


func test_plan_owner_backs_the_transfer_checkpoint() -> void:
	var season = fx.restore("owners")
	assert_not_null(season, "the owner save did not restore")
	assert_true(season.save.ensure_open(), "the owner save did not open")
	assert_eq(FastMarketTransfers.META_KEY, FastMarketWrite.META_KEY,
		"the transfers facade drifted from the write meta key")
	var fast_comps := FastMarketTransfers._fast_leagues(season.save)
	var clubs := FastMarketTransfers._clubs_of(fast_comps)
	var assocs := FastMarketWindows.associations(fast_comps, clubs)
	assert_true(assocs.has("ENG"), "the owner save did not group England")
	var group: Dictionary = assocs["ENG"]
	var players := FastMarketTransfers._load_players(group["clubs"] as Array)
	var state := FastMarketPlan.state(group, clubs, players)
	assert_false((state["cand_ids"] as Array).is_empty(),
		"the plan owner found no candidates")
	assert_eq((state["cand_ids"] as Array).size(), (state["pool"] as Dictionary).size(),
		"the plan owner indexed the wrong candidate pool")
	for raw in group["clubs"]:
		assert_true((state["senior"] as Dictionary).has(str(raw)),
			"the plan owner skipped a Fast club")
	var window: Dictionary = {}
	for raw in FastMarketWindows.windows("2026-27", "ENG"):
		if str((raw as Dictionary).get("close", "")) == DAY:
			window = raw
	assert_false(window.is_empty(), "the owner save had no summer close window")
	var moves := FastMarketPlan.plan(state, clubs, group, "ENG", window,
		int(str(season.save.meta.get("seed", "0"))))
	assert_gt(moves.size(), 0, "the plan owner planned no moves")
	for raw in moves:
		var move: Dictionary = raw
		assert_true((group["clubs"] as Array).has(str(move.get("to_club", ""))),
			"the plan owner moved a player to a non-Fast club")


func test_the_plan_state_seeds_free_agents_keepers_and_unknown_clubs() -> void:
	var group := {"competitions": ["CH"], "clubs": ["A", "B"]}
	var clubs := {"A": {"competition_id": "CH"}, "B": {"competition_id": "CH"}}
	var players := [
		{"id": "P1", "club_id": "", "role": "ST", "ovr": 55, "has_abs": 1},
		{"id": "P2", "club_id": "A", "role": "GK", "ovr": 60, "number": 9, "ord": 4},
		{"id": "P3", "club_id": "A", "role": "CM", "ovr": 58, "roster": "academy"},
		{"id": "P4", "club_id": "ZZ", "role": "CM", "ovr": 58},
		{"id": "P5", "club_id": "B", "role": "CB", "ovr": 63, "number": 0, "ord": 2,
			"start_date": "2026-07-01", "has_disc": 1},
	]
	var state := FastMarketPlan.state(group, clubs, players)
	assert_eq(state["cand_ids"] as Array, ["P1", "P2", "P5"],
		"the seeded candidate pool lost or reordered players")
	assert_eq(int((state["senior"] as Dictionary).get("A", 0)), 1,
		"the academy player counted as senior")
	assert_eq(int((state["gk"] as Dictionary).get("A", 0)), 1, "the keeper was not counted")
	assert_true(bool(((state["numbers"] as Dictionary)["A"] as Dictionary).get(9, false)),
		"the shirt number was not recorded")
	var free: Dictionary = (state["pool"] as Dictionary)["P1"]
	assert_eq(int(free.get("number", -1)), 0, "a free agent took a shirt number")
	assert_true(bool(free.get("abs", false)), "the absence flag was lost")
	assert_eq(((state["club_squad"] as Dictionary)["A"] as Dictionary).size(), 1,
		"the academy player entered the senior squad")
	assert_eq(int((state["comp_senior"] as Dictionary).get("CH", 0)), 2,
		"only senior club players count toward the competition")
	assert_eq(int((state["comp_medians"] as Dictionary).get("CH", 0)), 63,
		"the competition median ignored the senior pair")


func _full_numbers() -> Dictionary:
	var out := {}
	for number in range(1, 100):
		out[number] = true
	return out


func _rule_expected_clause(row: Dictionary, seed: int) -> int:
	var player_id := str(row.get("player_id", ""))
	var ovr := int(row.get("ovr", 0))
	var facts := {"id": player_id, "pos": str(row.get("pos", row.get("role", ""))),
		"role": str(row.get("role", "")), "ovr": ovr, "age": int(row.get("age", 0))}
	var potential := MarketClauses.resolve_potential(ovr, int(row.get("dev_potential", 0)),
		row.get("extras", null))
	var club := {"competition_id": str(row.get("competition_id", "")),
		"country": str(row.get("country", ""))}
	return MarketClauses.price(facts, club, str(row.get("start_date", "")),
		str(row.get("end_date", "")), seed, potential)


func _rule_contract_rows_after(low: int) -> Array:
	return fx.rows(
		"SELECT c.player_id, c.club_id, c.start_date, c.end_date, c.release_clause, "
		+ "p.pos, p.role, p.ovr, p.age, p.extras, COALESCE(d.potential, 0) AS dev_potential, "
		+ "COALESCE(cl.competition_id, '') AS competition_id, COALESCE(cl.country, '') AS country "
		+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
		+ "LEFT JOIN club cl ON cl.id = c.club_id "
		+ "LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE c.rowid > ? ORDER BY c.rowid;", [low])


func test_fast_market_write_records_the_helper_price() -> void:
	var season = fx.restore("clause_fast_market")
	assert_not_null(season, "the fast market clause save did not restore")
	var seed := int(str(season.save.meta.get("seed", "0")))
	var low := MarketClauses.top_rowid()
	var out: Dictionary = FastMarketTransfers.run_day(season.save, DAY)
	assert_true(bool(out.get("ok", false)), "the fast market checkpoint failed")
	assert_gt(int(out.get("moved", 0)), 0, "the fast market checkpoint moved no players")
	var rows := _rule_contract_rows_after(low)
	assert_gt(rows.size(), 0, "the fast market write recorded no new contracts")
	var checked := 0
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(int(row.get("release_clause", -1)), _rule_expected_clause(row, seed),
			"the fast market write stored clause drifted for %s"
			% str(row.get("player_id", "")))
		if str(row.get("start_date", "")) == DAY:
			checked += 1
	assert_gt(checked, 0, "no fast market contract carried the window day")


func test_fast_squad_replenish_records_the_helper_price() -> void:
	var season = fx.restore("clause_fast_replenish")
	assert_not_null(season, "the fast replenish clause save did not restore")
	var seed := int(str(season.save.meta.get("seed", "0")))
	var club_id := ""
	for raw in fx.rows(
			"SELECT id FROM club WHERE competition_id = 'CH' AND stub = 0 ORDER BY id;"):
		club_id = str((raw as Dictionary).get("id", ""))
		break
	assert_true(club_id != "", "the fast replenish save has no CH club")
	fx.thin_club(club_id, 13, 1)
	var low := MarketClauses.top_rowid()
	var date := str(season.save.current_date())
	var result: Dictionary = fx.apply_replenish(season, 1, date, ["CH"])
	assert_true(bool(result.get("ok", false)), "the fast replenish failed: %s"
		% str(result.get("reason", "")))
	assert_gt(int(result.get("players", 0)), 0, "the fast replenish minted no players")
	var rows := _rule_contract_rows_after(low)
	assert_gt(rows.size(), 0, "the fast replenish wrote no new contracts")
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(int(row.get("release_clause", -1)), _rule_expected_clause(row, seed),
			"the fast squad mint stored clause drifted for %s"
			% str(row.get("player_id", "")))


func test_the_write_fallback_loads_player_facts_and_rows() -> void:
	var season = fx.restore("facts_fallback")
	assert_not_null(season, "the fallback save did not restore")
	var pid := ""
	var buyer := ""
	for raw in fx.rows(
			"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = 'CH' AND c.stub = 0 AND p.roster = 'senior' "
			+ "ORDER BY p.id LIMIT 1;"):
		pid = str((raw as Dictionary).get("id", ""))
		buyer = str((raw as Dictionary).get("club_id", ""))
	assert_true(pid != "" and buyer != "", "the fallback fixture has no CH player")
	var facts: Dictionary = FastMarketWrite._player_facts([{"player_id": pid}])
	assert_true(facts.has(pid), "the fallback facts missed %s" % pid)
	var clubs := {buyer: {"competition_id": "CH", "capacity": 20000}}
	var move := {"player_id": pid, "to_club": buyer, "from_club": "", "start_date": DAY}
	var built: Dictionary = FastMarketWrite._rows(season.save, {"club_squad": {}}, [move],
		clubs, "ENG", "2026-27-summer", 6460, DAY)
	assert_eq((built["contracts"] as Array).size(), 1,
		"the fallback rows did not budget the move")
