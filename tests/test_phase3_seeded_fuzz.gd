extends GdToolsTest


const SEEDS: Array = [5150, 5191]
const SEASONS := 5
const PLANNED: Array = ["full", "fast", "full", "fast", ""]
const CUSTOM_INDEX := 4
const FULL_ID := "DSL"
const FAST_ID := "DSL2"

var roll := TestRolloverFixtures.new(TestScratch.dir("saves_phase3_fuzz_2888"),
	TestScratch.dir("cache_phase3_fuzz_2888"))


func after_all() -> void:
	roll.teardown()


func test_seeded_five_season_fast_world_holds_the_phase_three_invariants() -> void:
	roll.setup(false)
	for seed in SEEDS:
		var season = roll.track(TestRolloverFixtures.create(
			"phase3_fuzz_%d" % int(seed), "generated", "fixture_days", int(seed),
			[FULL_ID, FAST_ID], false, [], false, false, ""))
		assert_not_null(season, "the Phase 3 fuzz save %d was not created" % int(seed))
		var save = season.save
		_strip_fast(save, [FAST_ID])
		_mark_fast(save, [FAST_ID])
		var date := str(save.current_date())
		var moved_total := 0
		var dev_players := 0
		for index in range(SEASONS):
			var fast_season: bool = save.is_fast(FAST_ID)
			if fast_season:
				moved_total += _run_checkpoints(save, str(save.season_label()))
				var gloves := _glove_snapshot(save)
				var subs := _sub_snapshot(save)
				var developed: Dictionary = FastDevelopment.apply(save, index, date,
					[FAST_ID], "", false)
				dev_players += _assert_development(save, developed, index, gloves, subs,
					date)
			var planned := str(PLANNED[index])
			if planned != "":
				var queued: Dictionary = SimulationDetail.queue_competition(save, FAST_ID,
					planned)
				assert_true(bool(queued.get("ok", false)),
					"seed %d season %d could not queue %s to %s: %s"
					% [int(seed), index, FAST_ID, planned, JSON.stringify(queued)])
				assert_eq(save.pending_detail_of(FAST_ID), planned,
					"seed %d season %d lost its pending switch" % [int(seed), index])
			var host := ""
			if index == CUSTOM_INDEX:
				host = _first_club(FULL_ID)
				assert_ne(host, "", "seed %d season %d found no custom host"
					% [int(seed), index])
				_move_club(save, host, FAST_ID)
				_place_custom_club(save, host)
			var next_date: String = FixtureCalendar.add_years(date, 1)
			var next_label: String = SeasonCalendar.next_label(str(save.season_label()))
			var switched: Dictionary = SimulationDetail.apply_rollover(season, "", [],
				index + 1, next_date)
			_assert_switch(save, switched, index, host, int(seed))
			save.set_season(index + 1, next_label)
			save.set_date(next_date)
			SeasonAgeing.age_everyone(next_date)
			save.reload()
			if fast_season:
				_assert_cards(save)
			_assert_fast_constraints(save)
			if index == 0 or index == 2:
				MarketFinanceFlows.month(next_date)
			if index == 0 or index == CUSTOM_INDEX:
				_assert_bootstrap(save, FAST_ID)
			if index == 1 or index == 3:
				_assert_downgrade_keeps(save, next_date)
			date = next_date
		assert_gt(moved_total, 0, "seed %d made no Fast window moves" % int(seed))
		assert_gt(dev_players, 0, "seed %d developed no Fast player" % int(seed))


func _strip_fast(save, ids: Array) -> void:
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = []
	for raw in ids:
		binds.append(str(raw))
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE stub = 0 AND competition_id IN (" + marks + ");",
			binds):
		clubs.append(str((row as Dictionary)["id"]))
	if clubs.is_empty():
		return
	var club_marks := ConstraintCommon.marks(clubs.size())
	for table in ["club_finance", "club_academy", "club_seat", "player_registration"]:
		PLDatabase.execute(
			"DELETE FROM %s WHERE club_id IN (%s);" % [table, club_marks], clubs.duplicate())
	for table in ["player_development_history", "player_development"]:
		PLDatabase.execute(
			"DELETE FROM %s WHERE player_id IN (SELECT id FROM player WHERE club_id IN (%s));"
			% [table, club_marks], clubs.duplicate())
	PLDatabase.execute(
		"UPDATE player SET squad = '' WHERE club_id IN (" + club_marks + ");",
		clubs.duplicate())
	PLDatabase.execute(
		"UPDATE club SET formation = '' WHERE id IN (" + club_marks + ");",
		clubs.duplicate())
	PLRepository.shared().invalidate()


func _mark_fast(save, ids: Array) -> void:
	for raw in ids:
		PLDatabase.execute(
			"UPDATE save_competition SET detail = 'fast' WHERE competition_id = ?;",
			[str(raw)])
	save.reload()
	MarketTick.invalidate()
	MarketShortlist.reset()


func _run_checkpoints(save, label: String) -> int:
	var assoc := FastMarketWindows.assoc_code(
		FastMarketWindows.shipped_country(FAST_ID))
	if assoc == "":
		assoc = "ENG"
	var moved := 0
	for raw in FastMarketWindows.windows(label, assoc):
		var window: Dictionary = raw
		var close_on := str(window.get("close", ""))
		if close_on == "":
			continue
		var counts := _side_effects()
		var full_players := _player_snapshot(FULL_ID)
		var out: Dictionary = FastMarketTransfers.run_day(save, close_on)
		assert_true(bool(out.get("ok", false)),
			"the Fast checkpoint %s refused" % close_on)
		assert_eq(_player_snapshot(FULL_ID), full_players,
			"the Fast checkpoint %s moved a Full club player" % close_on)
		assert_eq(JSON.stringify(_side_effects()), JSON.stringify(counts),
			"the Fast checkpoint %s wrote Full-only side effects" % close_on)
		moved += int(out.get("moved", 0))
		var markers := _markers(save)
		assert_true(markers.has("%s|%s" % [assoc, str(window.get("window_id", ""))]),
			"the Fast checkpoint %s left no marker" % close_on)
		_assert_fast_constraints(save)
		var again: Dictionary = FastMarketTransfers.run_day(save, close_on)
		assert_eq(int(again.get("moved", -1)), 0,
			"the Fast checkpoint %s ran twice" % close_on)
	return moved


func _assert_switch(save, switched: Dictionary, index: int, host: String,
		seed: int) -> void:
	assert_true(bool(switched.get("ok", false)),
		"seed %d season %d detail_switch refused: %s"
		% [seed, index, JSON.stringify(switched)])
	assert_eq(save.pending_detail_of(FAST_ID), "",
		"seed %d season %d kept a pending switch" % [seed, index])
	assert_true(bool(switched.get("full_first", false)),
		"seed %d season %d broke Full-first ordering" % [seed, index])
	assert_gt(int(switched.get("full_count", 0)), 0,
		"seed %d season %d left no Full league" % [seed, index])
	assert_true((switched.get("missing_bootstrap", []) as Array).is_empty(),
		"seed %d season %d reported a missing bootstrap" % [seed, index])
	if index == 0 or index == 2:
		assert_true((switched.get("upgraded", []) as Array).has(FAST_ID),
			"seed %d season %d did not upgrade %s" % [seed, index, FAST_ID])
		assert_true(save.is_full(FAST_ID),
			"seed %d season %d left %s Fast after its upgrade" % [seed, index, FAST_ID])
	elif index == 1 or index == 3:
		assert_true((switched.get("downgraded", []) as Array).has(FAST_ID),
			"seed %d season %d did not downgrade %s" % [seed, index, FAST_ID])
		assert_true(save.is_fast(FAST_ID),
			"seed %d season %d left %s Full after its downgrade"
			% [seed, index, FAST_ID])
	else:
		assert_true((switched.get("custom_promoted", []) as Array).has(FAST_ID),
			"seed %d season %d did not promote the custom host league" % [seed, index])
		assert_true((switched.get("upgraded", []) as Array).has(FAST_ID),
			"seed %d season %d did not upgrade the custom host league"
			% [seed, index])
		assert_true(save.is_full(FAST_ID),
			"seed %d season %d left the custom host league Fast" % [seed, index])
		assert_eq(_club_competition(host), FAST_ID,
			"seed %d season %d did not relegate the custom host" % [seed, index])


func _assert_development(save, result: Dictionary, index: int, gloves: Dictionary,
		subs: Dictionary, date: String) -> int:
	assert_true(bool(result.get("ok", false)),
		"season %d Fast development refused: %s" % [index, JSON.stringify(result)])
	assert_gt(int(result.get("evaluated", 0)), 0,
		"season %d Fast development evaluated no player" % index)
	assert_eq(str(save.meta.get("fast_dev_season_single", "")), str(index),
		"season %d did not record the Fast development guard" % index)
	var after_gloves := _glove_snapshot(save)
	for player_id in gloves.keys():
		if after_gloves.has(player_id):
			assert_eq(JSON.stringify(after_gloves[player_id]),
				JSON.stringify(gloves[player_id]),
				"season %d moved an outfield glove for %s" % [index, str(player_id)])
	var repeat: Dictionary = FastDevelopment.apply(save, index, date, [FAST_ID], "", false)
	assert_true(bool(repeat.get("skipped", false)),
		"season %d Fast development did not skip on repeat" % index)
	return _changed_subs(save, subs)


func _assert_fast_constraints(save) -> void:
	var breaches: Array = ConstraintFast.check({})
	assert_true(breaches.is_empty(), "Fast constraints broke: %s" % JSON.stringify(breaches))
	var clubs := PLDatabase.rows(
		"SELECT c.id, COUNT(p.id) AS senior, "
		+ "COALESCE(SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END), 0) AS gk "
		+ "FROM club c JOIN save_competition s ON s.competition_id = c.competition_id "
		+ "AND s.active = 1 AND s.detail = 'fast' "
		+ "LEFT JOIN player p ON p.club_id = c.id AND p.roster = 'senior' "
		+ "WHERE c.stub = 0 GROUP BY c.id HAVING senior < 18 OR gk < 2 ORDER BY c.id;")
	assert_true(clubs.is_empty(), "Fast clubs below the floor: %s" % JSON.stringify(clubs))
	var dupes := PLDatabase.rows(
		"SELECT p.club_id, p.number, COUNT(*) AS n FROM player p "
		+ "JOIN club c ON c.id = p.club_id "
		+ "JOIN save_competition s ON s.competition_id = c.competition_id "
		+ "WHERE s.active = 1 AND s.detail = 'fast' AND c.stub = 0 AND p.number > 0 "
		+ "GROUP BY p.club_id, p.number HAVING n > 1 ORDER BY p.club_id, p.number LIMIT 5;")
	assert_true(dupes.is_empty(), "Fast clubs reused a shirt number: %s" % JSON.stringify(dupes))
	MarketTick.invalidate()
	var ticks: Array = MarketTick.clubs()
	assert_false(ticks.is_empty(), "MarketTick.clubs returned no club")
	var wrong := PLDatabase.rows(
		"SELECT c.id FROM club c "
		+ "JOIN save_competition s ON s.competition_id = c.competition_id "
		+ "WHERE c.id IN (" + ConstraintCommon.marks(ticks.size()) + ") "
		+ "AND (s.active <> 1 OR s.detail <> 'full') LIMIT 5;", ticks)
	assert_true(wrong.is_empty(), "MarketTick.clubs kept Fast clubs: %s"
		% JSON.stringify(wrong))


func _assert_cards(_save) -> void:
	for raw in PLDatabase.rows(
			"SELECT p.id, p.role, p.ovr, p.pac, p.sho, p.pas, p.dri, p.def, p.phy, "
			+ "p.gk_div, p.gk_han, p.gk_kic, p.gk_ref, p.gk_spd, p.subs, p.extras "
			+ "FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ? ORDER BY p.id;", [FAST_ID]):
		var player: Dictionary = raw
		var subs: Dictionary = _json(player.get("subs"))
		assert_eq(subs.size(), 34, "%s lost sub-stats" % str(player.get("id", "")))
		for key in DevelopmentConstraints.SUB_KEYS:
			var value: Variant = subs.get(key, null)
			assert_true(value != null and absf(float(value) - float(int(value))) < 0.0001,
				"%s has a non-integer %s" % [str(player.get("id", "")), key])
			assert_between(int(value), 1, 99,
				"%s has %s at %d" % [str(player.get("id", "")), key, int(value)])
		var extras: Dictionary = _json(player.get("extras"))
		var card: Dictionary = FCRatings.card(subs, str(player.get("role", "")),
			int(extras.get("international_reputation", 1)))
		assert_eq(int(card.get("ovr", -1)), int(player.get("ovr", -2)),
			"%s overall disagrees with its card" % str(player.get("id", "")))
		var face: Dictionary = card.get("face", {})
		var gk: Dictionary = card.get("gk", {})
		assert_eq([int(face.get("pace", -1)), int(face.get("shooting", -1)),
			int(face.get("passing", -1)), int(face.get("dribbling", -1)),
			int(face.get("defending", -1)), int(face.get("physic", -1))],
			[int(player.get("pac", -2)), int(player.get("sho", -2)),
			int(player.get("pas", -2)), int(player.get("dri", -2)),
			int(player.get("def", -2)), int(player.get("phy", -2))],
			"%s face bars disagree with its card" % str(player.get("id", "")))
		assert_eq([int(gk.get("div", -1)), int(gk.get("han", -1)),
			int(gk.get("kic", -1)), int(gk.get("ref", -1)), int(gk.get("spd", -1))],
			[int(player.get("gk_div", -2)), int(player.get("gk_han", -2)),
			int(player.get("gk_kic", -2)), int(player.get("gk_ref", -2)),
			int(player.get("gk_spd", -2))],
			"%s keeper bars disagree with its card" % str(player.get("id", "")))


func _assert_bootstrap(save, competition_id: String) -> void:
	var clubs := _count(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[competition_id])
	assert_gt(clubs, 0, "%s lost its clubs" % competition_id)
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_finance f JOIN club c "
		+ "ON c.id = f.club_id WHERE c.competition_id = ?;", [competition_id]), clubs,
		"%s clubs lost their finance rows" % competition_id)
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_academy a JOIN club c "
		+ "ON c.id = a.club_id WHERE c.competition_id = ?;", [competition_id]), clubs,
		"%s clubs lost their academy rows" % competition_id)
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_seat s JOIN club c "
		+ "ON c.id = s.club_id WHERE c.competition_id = ?;", [competition_id]), clubs,
		"%s clubs lost their manager seats" % competition_id)
	assert_gt(_count("SELECT COUNT(*) AS n FROM player_development d "
		+ "JOIN player p ON p.id = d.player_id JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ?;", [competition_id]), 0,
		"%s players lost their development rows" % competition_id)
	assert_gt(_count("SELECT COUNT(*) AS n FROM player_registration r "
		+ "JOIN club c ON c.id = r.club_id WHERE c.competition_id = ?;",
		[competition_id]), 0, "%s clubs lost their registrations" % competition_id)
	assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE competition_id = ? "
		+ "AND stub = 0 AND formation <> '';", [competition_id]), clubs,
		"%s clubs lost their lineup" % competition_id)
	assert_gt(_count("SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ? AND p.squad = 'starters';", [competition_id]), 0,
		"%s clubs lost their starters" % competition_id)


func _assert_downgrade_keeps(save, next_date: String) -> void:
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_finance f JOIN club c "
		+ "ON c.id = f.club_id WHERE c.competition_id = ?;", [FAST_ID]),
		_count("SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
			[FAST_ID]), "the downgrade dropped finance history")
	assert_gt(_count("SELECT COUNT(*) AS n FROM club_academy a JOIN club c "
		+ "ON c.id = a.club_id WHERE c.competition_id = ?;", [FAST_ID]), 0,
		"the downgrade dropped academy rows")
	assert_gt(_count("SELECT COUNT(*) AS n FROM club_seat s JOIN club c "
		+ "ON c.id = s.club_id WHERE c.competition_id = ?;", [FAST_ID]), 0,
		"the downgrade dropped manager seats")
	assert_gt(_count("SELECT COUNT(*) AS n FROM club_ledger l JOIN club c "
		+ "ON c.id = l.club_id WHERE c.competition_id = ?;", [FAST_ID]), 0,
		"the downgrade dropped ledger history")
	assert_gt(_count("SELECT COUNT(*) AS n FROM player_contract pc "
		+ "JOIN player p ON p.id = pc.player_id JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ? AND pc.status = 'active';", [FAST_ID]), 0,
		"the downgrade dropped active contracts")
	var fast_club := _first_club(FAST_ID)
	var full_club := _first_club(FULL_ID)
	assert_true(MarketTick.clubs().has(full_club), "MarketTick.clubs lost a Full club")
	assert_false(MarketTick.clubs().has(fast_club), "MarketTick.clubs kept a Fast club")
	var finance_before := JSON.stringify(PLDatabase.row(
		"SELECT * FROM club_finance WHERE club_id = ?;", [fast_club]))
	var ledger_before := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ?;", [fast_club])
	var probe_day: String = FixtureCalendar.add_days(next_date, 1)
	MarketFinanceFlows.month(probe_day)
	assert_eq(JSON.stringify(PLDatabase.row(
		"SELECT * FROM club_finance WHERE club_id = ?;", [fast_club])), finance_before,
		"the month tick touched a downgraded club's finance")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ?;",
		[fast_club]), ledger_before, "the month tick posted for a downgraded club")
	var seats := {}
	for club_id in [fast_club, full_club]:
		var seat: Dictionary = PLDatabase.row(
			"SELECT state, manager_id, caretaker_id, vacant_since FROM club_seat "
			+ "WHERE club_id = ?;", [club_id])
		seats[club_id] = seat
		PLDatabase.execute(
			"UPDATE club_seat SET state = 'vacant', manager_id = '', caretaker_id = '', "
			+ "vacant_since = ? WHERE club_id = ?;", [probe_day, club_id])
	var vacant: Array = JobSeat.all_vacant()
	var vacant_ids: Array = []
	for raw in vacant:
		vacant_ids.append(str((raw as Dictionary).get("club_id", "")))
	assert_true(vacant_ids.has(full_club), "JobSeat.all_vacant lost a Full club")
	assert_false(vacant_ids.has(fast_club), "JobSeat.all_vacant kept a Fast club")
	vacant_ids.clear()
	JobTick.advance(save, probe_day, FixtureCalendar.add_days(probe_day, 1))
	assert_eq(JobSeat.desperation(fast_club), 0,
		"the daily job tick searched a Fast club")
	assert_true(PLDatabase.rows("SELECT club_id FROM job_search WHERE club_id = ?;",
		[fast_club]).is_empty(), "the daily job tick opened a Fast club search")
	for club_id in seats.keys():
		var seat: Dictionary = seats[club_id]
		PLDatabase.execute(
			"UPDATE club_seat SET state = ?, manager_id = ?, caretaker_id = ?, "
			+ "vacant_since = ? WHERE club_id = ?;",
			[str(seat.get("state", "")), str(seat.get("manager_id", "")),
				str(seat.get("caretaker_id", "")), str(seat.get("vacant_since", "")),
				str(club_id)])


func _move_club(save, club_id: String, competition_id: String) -> void:
	PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;",
		[competition_id, club_id])
	PLRepository.shared().invalidate()


func _place_custom_club(save, host: String) -> void:
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": host, "custom_club_id": "club-1", "club_name": "Redbridge FC"}]))


func _first_club(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1;",
		[competition_id]).get("id", ""))


func _markers(save) -> Dictionary:
	var parsed: Variant = JSON.parse_string(str(save.meta.get("fast_market_done", "{}")))
	return parsed if parsed is Dictionary else {}


func _side_effects() -> Dictionary:
	var out := {}
	for table in ["deal", "deal_event", "market_war", "market_bid", "club_ledger",
			"club_finance", "player_registration", "market_news", "interest_event"]:
		out[table] = _count("SELECT COUNT(*) AS n FROM %s;" % str(table))
	return out


func _player_snapshot(competition_id: String) -> String:
	return JSON.stringify(PLDatabase.rows(
		"SELECT p.id, p.club_id, p.number FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ? AND c.stub = 0 ORDER BY p.id;", [competition_id]))


func _glove_snapshot(_save) -> Dictionary:
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT p.id, p.role, p.subs FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ? AND p.roster = 'senior' ORDER BY p.id;",
			[FAST_ID]):
		var row: Dictionary = raw
		if str(row.get("role", "")) == "GK":
			continue
		var subs := _json(row.get("subs"))
		var gloves := {}
		for key in DevelopmentFamilies.MEMBERS[DevelopmentFamilies.GLOVES]:
			gloves[str(key)] = int(subs.get(str(key), 0))
		out[str(row.get("id", ""))] = gloves
	return out


func _sub_snapshot(_save) -> Dictionary:
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT p.id, p.subs FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ? AND p.roster = 'senior' ORDER BY p.id;",
			[FAST_ID]):
		var row: Dictionary = raw
		out[str(row.get("id", ""))] = str(row.get("subs", ""))
	return out


func _changed_subs(_save, before: Dictionary) -> int:
	var changed := 0
	for raw in PLDatabase.rows(
			"SELECT p.id, p.subs FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ? AND p.roster = 'senior' ORDER BY p.id;",
			[FAST_ID]):
		var row: Dictionary = raw
		var player_id := str(row.get("id", ""))
		if not before.has(player_id):
			continue
		if str(before[player_id]) != str(row.get("subs", "")):
			changed += 1
	return changed


func _club_competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _count(sql: String, binds: Array = []) -> int:
	return int(PLDatabase.row(sql, binds).get("n", 0))


func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}
