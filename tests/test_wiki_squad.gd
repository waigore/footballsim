extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_wiki_squad_2771")
var CACHE_DIR := TestScratch.dir("cache_wiki_squad_2771")
const SEED := 2771

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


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
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	var season = MarketSandbox.open_cached(name, SEED, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))


func _warm_tables() -> void:
	for table in ["league_fixture", "player_registration", "league_player_stat",
			"player_contract", "player_form", "player_condition", "league_absence",
			"match_event"]:
		PLDatabase.table_exists(table)


func _squad_out(club_id: String, state: Dictionary) -> Dictionary:
	var out := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(out, club_id, {}, state)
	return out


func _squad_table(out: Dictionary) -> Dictionary:
	for block in out.get("blocks", []):
		if bool((block as Dictionary).get("squad_table", false)):
			return block
	return {}


func _row_for(table: Dictionary, player_id: String) -> Dictionary:
	for raw in table.get("rows", []):
		var row: Dictionary = raw
		var target: Dictionary = row.get("target", {})
		if str(target.get("id", "")) == player_id:
			return row
	return {}


func _cell(table: Dictionary, row: Dictionary, column: String) -> String:
	var cols: Array = table.get("cols", [])
	var index := cols.find(column)
	if index < 0:
		return ""
	var cells: Array = row.get("cells", [])
	return str(cells[index]) if index < cells.size() else ""


func test_the_merged_summary_sits_above_one_squad_table() -> void:
	_fresh("Squad Page")
	var club := _club()
	var out := _squad_out(club, WikiSquadColumns.default_state())
	var blocks: Array = out["blocks"]
	assert_eq(str((blocks[0] as Dictionary).get("text", "")), "SQUAD", "the squad heading moved")
	assert_eq(str((blocks[1] as Dictionary).get("k", "")), "door",
		"a comfortable club kept a registration summary above SQUAD")
	assert_true(bool((blocks[1] as Dictionary).get("squad_door", false)),
		"the COLUMNS door did not follow the SQUAD heading")
	var tables := 0
	for block in blocks:
		var row: Dictionary = block
		assert_false(str(row.get("text", "")) == "SQUAD LIST",
			"the club page still carries a SQUAD LIST heading")
		assert_false(str(row.get("text", "")) == "REGISTRATION",
			"the club page still carries a standalone REGISTRATION heading")
		if bool(row.get("squad_table", false)):
			tables += 1
	assert_eq(tables, 1, "the club page has more than one squad table")
	var table := _squad_table(out)
	assert_eq(table.get("cols", []), ["#", "PLAYER", "POS", "NAT", "AGE", "OVR", "COND",
		"AVG 5", "REG"], "the empty NOTE and STATUS columns did not auto-hide")
	var forced := WikiSquadColumns.normalize({"columns": WikiSquadColumns.DEFAULT_IDS,
		"forced": ["note", "status"]})
	var forced_out := _squad_out(club, forced)
	assert_eq(_squad_table(forced_out).get("cols", []),
		["#", "PLAYER", "POS", "NAT", "AGE", "OVR", "COND", "AVG 5", "REG", "NOTE", "STATUS"],
		"the forced default columns are out of order")
	table = _squad_table(forced_out)
	var seen := {}
	for raw in table.get("rows", []):
		var target: Dictionary = (raw as Dictionary).get("target", {})
		seen[str(target.get("id", ""))] = int(seen.get(str(target.get("id", "")), 0)) + 1
	for player_id in seen:
		assert_eq(int(seen[player_id]), 1, "a player row repeats in the squad table")
	var seniors := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND roster = 'senior';",
		[club]).get("n", 0))
	assert_eq(seen.size(), seniors, "the squad table lost or added a player")


func test_registration_note_and_status_read_plain_english() -> void:
	_fresh("Squad Columns")
	var club := _club()
	var listed := str(PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = 'PL' "
		+ "LIMIT 1;", [club]).get("player_id", ""))
	assert_true(listed != "", "the club has no registered player")
	var ovr := int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;",
		[listed]).get("ovr", 0))
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'unlisted', reason = 'list_full', "
		+ "permit_state = 'ineligible', permit_reason = 'permit', u21_exempt = 1 "
		+ "WHERE player_id = ? AND competition_id = 'PL';", [listed])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, "
		+ "grade, days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, '', ?, 'injury', 'knock', 5, 0, '2026-08-01', '2026-08-06', 1.0);",
		[listed, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_condition (player_id, condition, updated_on) "
		+ "VALUES (?, 0.8, '2026-08-01');", [listed])
	var out := _squad_out(club, WikiSquadColumns.default_state())
	var table := _squad_table(out)
	var row := _row_for(table, listed)
	assert_eq(_cell(table, row, "REG"), "UNLISTED", "REG lost the registration state")
	var note := _cell(table, row, "NOTE")
	assert_true(note.contains("PERMIT · %d / 72" % ovr),
		"the ineligible permit note is wrong: %s" % note)
	assert_true(note.contains("U21 EXEMPT"), "the under-21 exemption is missing: %s" % note)
	assert_false(note.contains("list_full"), "the NOTE column printed a raw reason code")
	var status := _cell(table, row, "STATUS")
	assert_true(status.contains("INJ"), "the STATUS column lost the injury label: %s" % status)
	assert_eq(_cell(table, row, "COND"), "GOOD", "the COND column read the wrong band")


func test_note_joins_labels_in_order_and_never_prints_codes() -> void:
	var cache := {
		"registration": true, "competition_id": "PL", "summary": {"permit_floor": 72},
		"roster": {"p1": {"state": "ineligible", "reason": "list_full", "u21_exempt": 1,
			"permit_state": "ineligible", "permit_reason": "permit"}},
		"stand_in": "", "absences": {},
	}
	var player := {"id": "p1", "ovr": 65, "nationality": "Brazil"}
	assert_eq(WikiSquadCells._note_text(player, cache), "PERMIT · 65 / 72 · U21 EXEMPT",
		"the permit note did not join its labels in order")
	cache["summary"] = {"permit_floor": 0}
	cache["roster"]["p1"]["permit_reason"] = "permit"
	assert_eq(WikiSquadCells._note_text(player, cache), "NO PERMIT · U21 EXEMPT",
		"a zero permit floor did not read NO PERMIT")
	cache["roster"]["p1"] = {"state": "unlisted", "reason": "list_full", "u21_exempt": 0,
		"permit_state": "ok", "permit_reason": ""}
	assert_eq(WikiSquadCells._note_text(player, cache), "THE LIST IS FULL",
		"a stored reason did not read through MarketDealCopy")
	cache["competition_id"] = "J2L"
	cache["roster"]["p1"] = {"state": "registered", "reason": "", "u21_exempt": 0,
		"permit_state": "ok", "permit_reason": ""}
	var thai := {"id": "p1", "ovr": 65, "nationality": "Thailand"}
	assert_eq(WikiSquadCells._note_text(thai, cache), "PARTNER NATION EXEMPT",
		"a Japan partner nation lost its plain note")
	player["nationality"] = "Wales"
	assert_eq(WikiSquadCells._note_text(player, cache), "FOREIGN",
		"a Japan foreign player lost the FOREIGN note")
	cache["roster"]["p1"]["reason"] = "registered"
	assert_eq(WikiSquadCells._note_text(player, cache), "FOREIGN",
		"a reason equal to the state still printed")


func test_optional_columns_auto_hide_unless_forced() -> void:
	var cache := {
		"squad": [{"id": "p1", "name": "A. Player", "number": 1, "pos": "ST", "ovr": 50,
			"age": 20, "nationality": "England"}],
		"registration": true, "show_condition": true, "conditions": {},
		"roster": {"p1": {"state": "registered", "reason": "", "u21_exempt": 0,
			"permit_state": "ok", "permit_reason": ""}},
		"summary": {"permit_floor": 0}, "competition_id": "PL", "stand_in": "", "absences": {},
		"save": true, "batches": {},
	}
	var state := WikiSquadColumns.normalize({"columns": WikiSquadColumns.DEFAULT_IDS,
		"forced": []})
	var cols := WikiSquadCache.visible_columns(cache, state)
	assert_false(cols.has("note"), "an empty NOTE column did not auto-hide")
	assert_false(cols.has("status"), "an empty STATUS column did not auto-hide")
	assert_true(cols.has("reg"), "the REG column hid with registration data present")
	var forced := WikiSquadColumns.normalize({"columns": WikiSquadColumns.DEFAULT_IDS,
		"forced": ["note", "status"]})
	cols = WikiSquadCache.visible_columns(cache, forced)
	assert_true(cols.has("note"), "a forced NOTE column still hid")
	assert_true(cols.has("status"), "a forced STATUS column still hid")
	cache["registration"] = false
	cols = WikiSquadCache.visible_columns(cache, forced)
	assert_false(cols.has("note"), "a forced NOTE column showed without registration data")
	assert_false(cols.has("reg"), "the REG column showed without registration data")
	cache["registration"] = true
	cache["show_condition"] = false
	cols = WikiSquadCache.visible_columns(cache, state)
	assert_false(cols.has("cond"), "the COND column showed without a bound season")


func test_nat_avg5_and_unknowns_format_the_cells() -> void:
	_fresh("Squad Cells")
	var club := _club()
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club]).get("id", ""))
	assert_true(player != "", "the club has no player")
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [player])
	var unknown := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND id <> ? ORDER BY id LIMIT 1;",
		[club, player]).get("id", ""))
	assert_true(unknown != "", "the club has no second player")
	PLDatabase.execute("UPDATE player SET nationality = 'Nowhere' WHERE id = ?;", [unknown])
	var kickoffs := ["2026-08-01", "2026-08-02", "2026-08-03", "2026-08-04",
		"2026-08-05", "2026-08-06"]
	var ratings := [5.0, 6.0, 7.0, 8.0, 9.0, 10.0]
	for i in range(kickoffs.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, 0, ?, 0, 0, 0, 0, 0, 'W');",
			[player, "fx%d" % i, str(kickoffs[i]), float(ratings[i])])
	var out := _squad_out(club, WikiSquadColumns.default_state())
	var table := _squad_table(out)
	var row := _row_for(table, player)
	assert_eq(_cell(table, row, "NAT"), "BRA", "the NAT column is not the country code")
	assert_eq(str(row.get("flag", "")), "BRA", "the NAT row lost its flag code")
	assert_eq(_cell(table, row, "AVG 5"), "8.0", "AVG 5 did not average the newest five rows")
	var other := _row_for(table, unknown)
	assert_eq(_cell(table, other, "NAT"), "—", "an unknown nationality did not read a dash")
	assert_eq(str(other.get("flag", "")), "", "an unknown nationality still carried a flag")
	assert_eq(_cell(table, other, "AVG 5"), "—", "a player with no form read a number")


func test_batched_reads_are_one_query_each_and_skip_when_off() -> void:
	_fresh("Squad Reads")
	_warm_tables()
	var club := _club()
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club]).get("id", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 0, 4, 2, 1, 1, 0);",
		[player, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) VALUES (?, 'UCL', ?, 0, 1, 1, 0, 0, 0);",
		[player, club])
	PLDatabase.execute("DELETE FROM player_contract WHERE player_id = ?;", [player])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
		+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
		+ "deal_id, declined) VALUES (?, ?, 0, '2026-08-01', '2028-06-30', 12000, 0, 0, 0, 0, "
		+ "'active', '', 0);", [player, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
		+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
		+ "deal_id, declined) VALUES (?, ?, 0, '2026-07-01', '2027-06-30', 9000, 0, 0, 0, 0, "
		+ "'active', '', 0);", [player, club])
	PLDatabase.query_count = 0
	var averages := PlayerForm.club_averages(club)
	assert_eq(PLDatabase.query_count, 1, "the AVG 5 read was not one batched query")
	assert_eq(averages.get(player, -1.0), -1.0, "a player without form gained an average")
	PLDatabase.query_count = 0
	var stats := LeagueLedger.club_stats(club, 0)
	assert_eq(PLDatabase.query_count, 1, "the season stats read was not one batched query")
	assert_eq(int((stats.get(player, {}) as Dictionary).get("apps", 0)), 5,
		"the season stats read did not sum every line")
	PLDatabase.query_count = 0
	var contracts := MarketContracts.active_by_player(club)
	assert_eq(PLDatabase.query_count, 1, "the contract read was not one batched query")
	assert_eq(int((contracts.get(player, {}) as Dictionary).get("wage", 0)), 12000,
		"the contract read took the older contract")


func test_toggling_columns_runs_only_the_new_batch() -> void:
	_fresh("Squad Toggle")
	_warm_tables()
	var club := _club()
	var base := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(base, club, {}, WikiSquadColumns.default_state())
	PLDatabase.query_count = 0
	var with_apps := WikiSquadColumns.normalize({"columns":
		WikiSquadColumns.DEFAULT_IDS + ["apps"], "forced": []})
	WikiSquad.refresh(base, with_apps)
	assert_eq(PLDatabase.query_count, 1, "adding APPS did not run exactly one batched read")
	var table := _squad_table(base)
	assert_in("APPS", table.get("cols", []), "the refreshed table lost APPS")
	PLDatabase.query_count = 0
	WikiSquad.refresh(base, with_apps)
	assert_eq(PLDatabase.query_count, 0, "a second refresh repeated the batched read")
	var with_wage := WikiSquadColumns.normalize({"columns":
		WikiSquadColumns.DEFAULT_IDS + ["wage"], "forced": []})
	PLDatabase.query_count = 0
	WikiSquad.refresh(base, with_wage)
	assert_eq(PLDatabase.query_count, 1, "adding WAGE did not run exactly one batched read")
	PLDatabase.query_count = 0
	WikiSquad.refresh(base, WikiSquadColumns.default_state())
	assert_eq(PLDatabase.query_count, 0, "turning columns off ran a read")


func test_the_avg5_query_is_skipped_without_the_column() -> void:
	_fresh("Squad Avg Skip")
	_warm_tables()
	var club := _club()
	var without := []
	for id in WikiSquadColumns.DEFAULT_IDS:
		if str(id) != "avg5":
			without.append(id)
	var no_state := WikiSquadColumns.normalize({"columns": without, "forced": []})
	var warm := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(warm, club, {}, no_state)
	PLDatabase.trace_enabled = true
	PLDatabase.trace_log.clear()
	var out := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(out, club, {}, no_state)
	var off_avg := _form_queries()
	PLDatabase.trace_log.clear()
	var with_out := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(with_out, club, {}, WikiSquadColumns.default_state())
	var on_avg := _form_queries()
	PLDatabase.trace_enabled = false
	assert_eq(off_avg, 0, "the AVG 5 read ran with the column off")
	assert_eq(on_avg, 1, "the AVG 5 column did not run exactly one batched read")


func _form_queries() -> int:
	var count := 0
	for sql in PLDatabase.trace_log:
		if str(sql).contains("player_form"):
			count += 1
	return count


func test_the_cond_query_is_skipped_without_the_column() -> void:
	_fresh("Squad Cond Skip")
	_warm_tables()
	var club := _club()
	var without := []
	for id in WikiSquadColumns.DEFAULT_IDS:
		if str(id) != "cond":
			without.append(id)
	var no_state := WikiSquadColumns.normalize({"columns": without, "forced": []})
	var warm := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(warm, club, {}, no_state)
	PLDatabase.trace_enabled = true
	PLDatabase.trace_log.clear()
	var out := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(out, club, {}, no_state)
	var off_cond := _condition_queries()
	PLDatabase.trace_log.clear()
	var with_out := {"blocks": [], "palette": WikiClubPalette.neutral()}
	WikiSquad.append(with_out, club, {}, WikiSquadColumns.default_state())
	var on_cond := _condition_queries()
	PLDatabase.trace_enabled = false
	assert_eq(off_cond, 0, "the COND read ran with the column off")
	assert_eq(on_cond, 1, "the COND column did not run exactly one batched read")
	assert_false((_squad_table(out).get("cols", []) as Array).has("COND"),
		"the COND column showed while off")
	assert_in("COND", _squad_table(with_out).get("cols", []),
		"the COND column was hidden in a bound season")


func _condition_queries() -> int:
	var count := 0
	for sql in PLDatabase.trace_log:
		if str(sql).contains("player_condition"):
			count += 1
	return count


func test_cells_format_attribute_and_stat_columns() -> void:
	var cache := {
		"stand_in": "p_gk", "show_condition": true,
		"batches": {"avg5": {"p1": 7.0}, "cond": {"p1": 0.8}},
	}
	var outfield := {
		"id": "p1", "number": 9, "name": "A. Player", "pos": "ST", "age": 22, "ovr": 70,
		"nationality": "Brazil", "role": "out", "pac": 76,
		"subs": {"dribbling": 75, "sprint_speed": 82},
		"extras": {"potential": 80, "weak_foot": 0, "skill_moves": 3,
			"international_reputation": 0},
	}
	var keeper := {"id": "p_gk", "number": 1, "name": "K. Keeper", "pos": "ST", "age": 30,
		"ovr": 68, "nationality": "Nowhere", "role": "GK",
		"gk": {"div": 77, "han": 74, "kic": 70, "ref": 72, "spd": 45}}
	assert_eq(WikiSquadCells.cell_text("num", outfield, cache), "9", "NUM lost the number")
	assert_eq(WikiSquadCells.cell_text("player", outfield, cache), "A. Player",
		"PLAYER lost the name")
	assert_eq(WikiSquadCells.cell_text("pos", outfield, cache), "ST", "POS lost the position")
	assert_eq(WikiSquadCells.cell_text("pos", keeper, cache), "GK",
		"the stand-in did not read GK")
	assert_eq(WikiSquadCells.cell_text("nat", outfield, cache), "BRA",
		"NAT lost the country code")
	assert_eq(WikiSquadCells.cell_text("nat", keeper, cache), "—",
		"an unknown nationality did not read a dash")
	assert_eq(WikiSquadCells.cell_text("age", outfield, cache), "22", "AGE lost the age")
	assert_eq(WikiSquadCells.cell_text("ovr", outfield, cache), "70", "OVR lost the rating")
	assert_eq(WikiSquadCells.cell_text("cond", outfield, cache),
		SeasonCondition.band(0.8), "COND read the wrong band")
	assert_eq(WikiSquadCells.cell_text("cond", outfield, {"show_condition": false}), "—",
		"COND showed without a bound season")
	assert_eq(WikiSquadCells.cell_text("avg5", outfield, cache), "7.0",
		"AVG 5 did not format the average")
	assert_eq(WikiSquadCells.cell_text("avg5", keeper, cache), "—",
		"a player without form read a number")
	assert_eq(WikiSquadCells.cell_text("pac", outfield, cache), "76",
		"a face attribute lost its value")
	assert_eq(WikiSquadCells.cell_text("pac", keeper, cache), "",
		"an outfield attribute painted on a keeper")
	assert_eq(WikiSquadCells.cell_text("div", keeper, cache), "77",
		"a keeper attribute lost its value")
	assert_eq(WikiSquadCells.cell_text("div", outfield, cache), "",
		"a keeper attribute painted on an outfield player")
	assert_eq(WikiSquadCells.cell_text("dribbling", outfield, cache), "75",
		"a detailed attribute lost its value")
	assert_eq(WikiSquadCells.cell_text("pot", outfield, cache), "80", "POT lost its value")
	assert_eq(WikiSquadCells.cell_text("wf", outfield, cache), "—",
		"an empty extra did not read a dash")
	assert_eq(WikiSquadCells.cell_text("sm", outfield, cache), "3", "SM lost its value")
	assert_eq(WikiSquadCells.cell_text("unknown", outfield, cache), "",
		"an unknown column painted text")


func test_cell_text_reads_season_contract_notes_and_status() -> void:
	var cache := {
		"registration": true, "competition_id": "PL", "summary": {"permit_floor": 0},
		"roster": {
			"p1": {"state": "registered", "reason": null, "u21_exempt": null,
				"permit_state": "ok", "permit_reason": ""},
			"p2": {"state": null, "reason": "", "u21_exempt": 0,
				"permit_state": "ineligible", "permit_reason": null},
		},
		"stand_in": "p_gk", "absences": {"p1": "INJ", "p_gk": "INJ"},
		"save": true,
		"batches": {
			"stats": {"p1": {"apps": 5, "goals": 2, "assists": 1, "yellow": 1, "red": 0}},
			"contract": {"p1": {"wage": 12000, "end_date": "2028-06-30"},
				"p3": {"wage": 1000, "end_date": ""}},
		},
	}
	var p1 := {"id": "p1", "ovr": 65, "nationality": "England"}
	var p2 := {"id": "p2", "ovr": 60, "nationality": "England"}
	var p3 := {"id": "p3", "ovr": 60, "nationality": "England"}
	var missing := {"id": "p9", "ovr": 50, "nationality": "England"}
	assert_eq(WikiSquadCells.cell_text("reg", p1, cache), "REGISTERED",
		"REG lost the registration state")
	assert_eq(WikiSquadCells.cell_text("reg", p2, cache), "REGISTERED",
		"a null roster state did not fall back to REGISTERED")
	assert_eq(WikiSquadCells.cell_text("reg", missing, cache), "REGISTERED",
		"a missing roster row did not fall back to REGISTERED")
	assert_eq(WikiSquadCells.cell_text("apps", p1, cache), "5", "APPS lost the season stat")
	assert_eq(WikiSquadCells.cell_text("apps", missing, cache), "0",
		"a player without a stat line did not read zero")
	assert_eq(WikiSquadCells.cell_text("wage", p1, cache), MarketWages.weekly(12000),
		"WAGE did not format the weekly pay")
	assert_eq(WikiSquadCells.cell_text("expires", p1, cache),
		"30/JUN/2028", "EXPIRES lost the contract date")
	assert_eq(WikiSquadCells.cell_text("expires", p3, cache), "—",
		"an empty contract date did not read a dash")
	assert_eq(WikiSquadCells.cell_text("expires", missing, cache), "—",
		"a missing contract did not read a dash")
	var unsaved := {"save": false}
	assert_eq(WikiSquadCells.cell_text("apps", p1, unsaved), "—",
		"season stats showed without a save")
	assert_eq(WikiSquadCells.cell_text("wage", p1, unsaved), "—",
		"a contract showed without a save")
	assert_eq(WikiSquadCells.cell_text("note", p1, cache), "",
		"a clean registered player gained a note")
	assert_eq(WikiSquadCells.cell_text("note", p2, cache),
		MarketDealCopy.reason(MarketRegistration.PERMIT),
		"an ineligible player lost the default permit note")
	assert_eq(WikiSquadCells.cell_text("note", missing, cache), "",
		"a player outside the roster gained a note")
	var unregistered := cache.duplicate(true)
	unregistered["registration"] = false
	assert_eq(WikiSquadCells.cell_text("note", p1, unregistered), "",
		"a note showed without registration data")
	assert_eq(WikiSquadCells.cell_text("status", p1, cache), "INJ",
		"STATUS lost the injury label")
	assert_eq(WikiSquadCells.cell_text("status", {"id": "p_gk"}, cache),
		"INJ" + WikiAbsence.SEPARATOR + "STAND-IN",
		"the stand-in did not join its status labels")
	var stand_only := {"stand_in": "p_gk", "absences": {}}
	assert_eq(WikiSquadCells.cell_text("status", {"id": "p_gk"}, stand_only), "STAND-IN",
		"a healthy stand-in lost its STAND-IN label")


func test_cache_hints_batches_and_default_competition() -> void:
	var state := WikiSquadColumns.default_state()
	assert_eq(WikiSquadCache.hint_of("age", {}, state), "",
		"a plain column gained a hint")
	var cond_hint := "" if SeasonCondition.enabled() else "SEASON ONLY"
	assert_eq(WikiSquadCache.hint_of("cond", {}, state), cond_hint,
		"a missing condition binding gave the wrong hint")
	var cache := {"club_id": "c1", "save": false, "show_condition": false, "batches": {}}
	WikiSquadCache.ensure_batches(cache, ["apps", "wage"])
	assert_eq(cache["batches"].get("stats", null), {},
		"an unsaved season batch did not stay empty")
	assert_eq(cache["batches"].get("contract", null), {},
		"an unsaved contract batch did not stay empty")
	_fresh("Squad Cache Default")
	var club := _club()
	var built := WikiSquadCache.build(club, {})
	assert_eq(str(built.get("competition_id", "")), "PL",
		"a build without summary data lost the club's competition")


func _reg(overrides: Dictionary = {}) -> Dictionary:
	var base := {
		"competition_id": "PL", "state": "registered", "homegrown_min": 8,
		"club_trained": 0, "club_trained_min": -1, "association": 0,
		"association_min": -1, "domestic": 0, "domestic_min": -1, "roster_min": -1,
		"non_local": 0, "non_local_cap": -1, "non_eu": 0, "non_eu_cap": -1,
		"senior_non_eu": 0, "senior_non_eu_cap": -1, "visa": 0, "visa_cap": -1,
		"visa_u20": 0, "visa_u20_cap": -1, "foreign": 0, "foreign_cap": -1,
		"senior_foreign": 0, "senior_foreign_cap": -1, "salary_cap": -1,
		"cap_used": 0, "cup_exemption": false,
	}
	for key in overrides:
		base[key] = overrides[key]
	return base


func _read(overrides: Dictionary = {}) -> Dictionary:
	var base := {
		"used": 20, "slots": 25, "homegrown": 20, "state": "registered",
		"projection": {"lapses": 0, "next_used": 20, "slots": 25, "over": 0, "date": ""},
	}
	for key in overrides:
		base[key] = overrides[key]
	return base


func _labels(lines: Array) -> Array:
	var out: Array = []
	for raw in lines:
		out.append(str((raw as Array)[0]))
	return out


func _values(lines: Array, label: String) -> Array:
	var out: Array = []
	for raw in lines:
		var pair: Array = raw
		if str(pair[0]) == label:
			out.append(str(pair[1]))
	return out


func _value_of(lines: Array, label: String) -> String:
	var found := _values(lines, label)
	return str(found[0]) if not found.is_empty() else ""


func _emphasis(lines: Array, label: String) -> bool:
	for raw in lines:
		var pair: Array = raw
		if str(pair[0]) == label:
			return bool(pair[2])
	return false


func test_list_status_only_replaces_registered() -> void:
	for state in ["registered", "REGISTERED"]:
		var lines := WikiRegistration.merged_lines(_reg({"state": state}),
			_read({"state": state}), "club")
		assert_false(_labels(lines).has("LIST STATUS"), "REGISTERED still printed a list status")
	for state in [MarketRegistration.SHORT, MarketRegistration.PROVISIONAL]:
		var lines := WikiRegistration.merged_lines(_reg({"state": state}),
			_read({"state": state}), "club")
		assert_eq(_value_of(lines, "LIST STATUS"), state.to_upper(),
			"the list status value is wrong")
		assert_true(_emphasis(lines, "LIST STATUS"), "the list status lost its emphasis")
		assert_false(_labels(lines).has("STATE"), "the old STATE row survived")


func test_slots_show_only_when_tight_full_over_or_projected() -> void:
	for used in [20, 21, 22]:
		var lines := WikiRegistration.merged_lines(_reg(), _read({"used": used}), "club")
		assert_false(_labels(lines).has("SLOTS"), "slots showed at %d / 25" % used)
	for used in [23, 24, 25, 26]:
		var lines := WikiRegistration.merged_lines(_reg(), _read({"used": used}), "club")
		var want := {23: "23 / 25 · 2 LEFT", 24: "24 / 25 · 1 LEFT", 25: "25 / 25",
			26: "26 / 25 · OVER LIMIT"}
		assert_eq(_value_of(lines, "SLOTS"), str(want[used]),
			"the %d-slot line is wrong" % used)
	var projected := WikiRegistration.merged_lines(_reg(),
		_read({"used": 20, "projection": {"lapses": 5, "next_used": 25, "slots": 25,
			"over": 0, "date": ""}}), "club")
	assert_eq(_value_of(projected, "SLOTS"), "20 / 25",
		"a projected slots row gained a suffix")
	var quiet := WikiRegistration.merged_lines(_reg(),
		_read({"used": 20, "projection": {"lapses": 1, "next_used": 21, "slots": 25,
			"over": 0, "date": ""}}), "club")
	assert_false(_labels(quiet).has("SLOTS"), "a comfortable projected list showed slots")


func test_homegrown_floor_prints_min_only_when_tight_or_breached() -> void:
	for count in [9, 8, 6]:
		var lines := WikiRegistration.merged_lines(_reg({"homegrown_min": 8}),
			_read({"homegrown": count}), "club")
		assert_eq(_value_of(lines, "HOMEGROWN"), "%d / MIN 8" % count,
			"the homegrown row is wrong at %d" % count)
	var comfortable := WikiRegistration.merged_lines(_reg({"homegrown_min": 8}),
		_read({"homegrown": 10}), "club")
	assert_false(_labels(comfortable).has("HOMEGROWN"),
		"a comfortable homegrown count still printed")
	var no_floor := WikiRegistration.merged_lines(_reg({"homegrown_min": 0}),
		_read({"homegrown": 0}), "club")
	assert_false(_labels(no_floor).has("HOMEGROWN"), "a zero floor printed homegrown")


func test_italy_prints_club_and_association_trained_floors_instead_of_homegrown() -> void:
	for pair in [[5, 9], [4, 8], [3, 7]]:
		var lines := WikiRegistration.merged_lines(_reg({"competition_id": "SA",
			"homegrown_min": 0, "club_trained_min": 4, "association_min": 8,
			"club_trained": int(pair[0]), "association": int(pair[1])}),
			_read({"homegrown": 1}), "club")
		assert_false(_labels(lines).has("HOMEGROWN"), "Italy printed a homegrown floor")
		assert_false(_labels(lines).has("ASSOCIATION"),
			"a domestic summary printed the UEFA association row")
		assert_eq(_value_of(lines, "CLUB-TRAINED"), "%d / MIN 4" % int(pair[0]),
			"the club-trained floor is wrong at %d" % int(pair[0]))
		assert_eq(_value_of(lines, "ASSOCIATION-TRAINED"), "%d / MIN 8" % int(pair[1]),
			"the association-trained floor is wrong at %d" % int(pair[1]))
	var helper := WikiRegistration.italy_lines(_reg({"competition_id": "SA",
		"homegrown_min": 0, "club_trained_min": 4, "association_min": 8,
		"club_trained": 4, "association": 8}))
	assert_eq(helper, [["CLUB-TRAINED", "4 / MIN 4", false],
		["ASSOCIATION-TRAINED", "8 / MIN 8", false]],
		"the Italy helper does not emit the MIN formats")
	var comfortable_reg := _reg({"competition_id": "SA", "homegrown_min": 0,
		"club_trained_min": 4, "association_min": 8, "club_trained": 6, "association": 10})
	var comfortable := WikiRegistration.merged_lines(comfortable_reg,
		_read({"homegrown": 1}), "club")
	assert_false(_labels(comfortable).has("CLUB-TRAINED"),
		"a comfortable club-trained count printed")
	assert_false(_labels(comfortable).has("ASSOCIATION-TRAINED"),
		"a comfortable association-trained count printed")
	assert_eq(WikiRegistration.italy_lines(comfortable_reg), [],
		"the Italy helper printed a comfortable list")


func test_turkish_floor_shows_only_at_or_within_one_above_the_floor() -> void:
	for count in [15, 14, 12]:
		var lines := WikiRegistration.merged_lines(_reg({"competition_id": "TSL",
			"domestic_min": 14, "domestic": count}), _read(), "club")
		assert_eq(_value_of(lines, "DOMESTIC"), "%d / MIN 14" % count,
			"the Turkish floor row is wrong at %d" % count)
	var comfortable := WikiRegistration.merged_lines(_reg({"competition_id": "TSL",
		"domestic_min": 14, "domestic": 16}), _read(), "club")
	assert_false(_labels(comfortable).has("DOMESTIC"),
		"a comfortable Turkish floor still printed")


func test_roster_min_and_australia_helper_emit_used_over_min() -> void:
	var tight := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"roster_min": 18, "visa_cap": 5, "visa_u20_cap": 2}),
		_read({"used": 19}), "club")
	assert_eq(_value_of(tight, "ROSTER MIN"), "19 / MIN 18 · AT LEAST 2 GOALKEEPERS",
		"the roster floor is wrong")
	var comfortable := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"roster_min": 18, "visa_cap": 5, "visa_u20_cap": 2}),
		_read({"used": 20}), "club")
	assert_false(_labels(comfortable).has("ROSTER MIN"),
		"a comfortable roster floor still printed")
	var lines := WikiRegistration.australia_lines(_reg({"roster_min": 18, "visa_cap": 5,
		"visa": 0, "visa_u20": 0, "visa_u20_cap": 2, "salary_cap": -1}),
		_read({"used": 18}))
	assert_eq(_labels(lines), ["ROSTER MIN"], "the Australia helper printed another row")
	assert_eq(WikiRegistration.australia_lines({"visa_cap": -1}, {}), [],
		"Australian lines leaked into another league")


func test_non_local_cap_shows_only_when_tight_or_over() -> void:
	for count in [7]:
		var lines := WikiRegistration.merged_lines(_reg({"competition_id": "ELS",
			"non_local_cap": 9, "non_local": count}), _read(), "club")
		assert_false(_labels(lines).has("NON-LOCAL"),
			"a comfortable non-local count printed")
	for pair in [[8, "8 / MAX 9"], [9, "9 / MAX 9"], [10, "10 / MAX 9 · OVER LIMIT"]]:
		var lines := WikiRegistration.merged_lines(_reg({"competition_id": "ELS",
			"non_local_cap": 9, "non_local": int(pair[0])}), _read(), "club")
		assert_eq(_value_of(lines, "NON-LOCAL"), str(pair[1]),
			"the non-local row is wrong at %d" % int(pair[0]))


func test_non_eu_cap_thresholds_and_the_senior_cap() -> void:
	var quiet := WikiRegistration.merged_lines(_reg({"competition_id": "GSL",
		"non_eu_cap": 8, "senior_non_eu_cap": 5, "non_eu": 6, "senior_non_eu": 0}),
		_read(), "club")
	assert_false(_labels(quiet).has("NON-EU"), "a comfortable non-EU count printed")
	var tight := WikiRegistration.merged_lines(_reg({"competition_id": "GSL",
		"non_eu_cap": 8, "senior_non_eu_cap": 5, "non_eu": 7, "senior_non_eu": 5}),
		_read(), "club")
	assert_eq(_value_of(tight, "NON-EU"), "7 / MAX 8 · SENIOR 5 / MAX 5",
		"the non-EU senior row is wrong")
	var senior_tight := WikiRegistration.merged_lines(_reg({"competition_id": "GSL",
		"non_eu_cap": 8, "senior_non_eu_cap": 5, "non_eu": 4, "senior_non_eu": 4}),
		_read(), "club")
	assert_eq(_value_of(senior_tight, "NON-EU"), "4 / MAX 8 · SENIOR 4 / MAX 5",
		"the senior non-EU threshold did not fire")
	var over := WikiRegistration.merged_lines(_reg({"competition_id": "GSL",
		"non_eu_cap": 8, "senior_non_eu_cap": 5, "non_eu": 9, "senior_non_eu": 6}),
		_read(), "club")
	assert_eq(_value_of(over, "NON-EU"),
		"9 / MAX 8 · SENIOR 6 / MAX 5 · OVER LIMIT", "the non-EU over limit is wrong")


func test_a_zero_non_eu_cap_names_the_zero_rule_only_with_a_non_eu_player() -> void:
	var clean := WikiRegistration.merged_lines(_reg({"competition_id": "BL",
		"non_eu_cap": 0, "non_eu": 0}), _read(), "club")
	assert_false(_labels(clean).has("NON-EU"), "a clean zero cap printed")
	var blocked := WikiRegistration.merged_lines(_reg({"competition_id": "BL",
		"non_eu_cap": 0, "non_eu": 1}), _read(), "club")
	assert_eq(_values(blocked, "NON-EU"),
		["1 / MAX 0 · OVER LIMIT", "NO NON-EU PLACE · A CAP OF ZERO"],
		"the zero cap did not name its words")


func test_visa_cap_shows_only_when_visa_or_u20_is_tight() -> void:
	var quiet := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"visa_cap": 5, "visa_u20_cap": 2, "visa": 3, "visa_u20": 0}), _read(), "club")
	assert_false(_labels(quiet).has("VISA"), "a comfortable visa count printed")
	var tight := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"visa_cap": 5, "visa_u20_cap": 2, "visa": 4, "visa_u20": 0}), _read(), "club")
	assert_eq(_value_of(tight, "VISA"), "4 / MAX 5 · U20 0 / MAX 2",
		"the visa row is wrong")
	var young := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"visa_cap": 5, "visa_u20_cap": 2, "visa": 2, "visa_u20": 1}), _read(), "club")
	assert_eq(_value_of(young, "VISA"), "2 / MAX 5 · U20 1 / MAX 2",
		"the U20 threshold did not fire")
	var over := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"visa_cap": 5, "visa_u20_cap": 2, "visa": 6, "visa_u20": 3}), _read(), "club")
	assert_eq(_value_of(over, "VISA"), "6 / MAX 5 · U20 3 / MAX 2 · OVER LIMIT",
		"the visa over limit is wrong")


func test_foreign_cap_shows_senior_and_over_limit_when_tight() -> void:
	var quiet := WikiRegistration.merged_lines(_reg({"competition_id": "TSL",
		"foreign_cap": 14, "senior_foreign_cap": 10, "foreign": 12, "senior_foreign": 8}),
		_read(), "club")
	assert_false(_labels(quiet).has("FOREIGN"), "a comfortable foreign count printed")
	var tight := WikiRegistration.merged_lines(_reg({"competition_id": "TSL",
		"foreign_cap": 14, "senior_foreign_cap": 10, "foreign": 13, "senior_foreign": 8}),
		_read(), "club")
	assert_eq(_value_of(tight, "FOREIGN"), "13 / MAX 14 · SENIOR 8 / MAX 10",
		"the foreign row is wrong")
	var over := WikiRegistration.merged_lines(_reg({"competition_id": "TSL",
		"foreign_cap": 14, "senior_foreign_cap": 10, "foreign": 15, "senior_foreign": 10}),
		_read(), "club")
	assert_eq(_value_of(over, "FOREIGN"),
		"15 / MAX 14 · SENIOR 10 / MAX 10 · OVER LIMIT", "the foreign over limit is wrong")
	var senior_over := WikiRegistration.merged_lines(_reg({"competition_id": "TSL",
		"foreign_cap": 14, "senior_foreign_cap": 10, "foreign": 13, "senior_foreign": 11}),
		_read(), "club")
	assert_eq(_value_of(senior_over, "FOREIGN"),
		"13 / MAX 14 · SENIOR 11 / MAX 10 · OVER LIMIT",
		"the senior foreign over limit is wrong")


func test_salary_cap_shows_at_ninety_percent_and_over() -> void:
	var quiet := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"salary_cap": 1500000, "cap_used": 1349999}), _read(), "club")
	assert_false(_labels(quiet).has("SALARY CAP"), "a salary cap below ninety percent printed")
	var tight := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"salary_cap": 1500000, "cap_used": 1350000}), _read(), "club")
	assert_eq(_value_of(tight, "SALARY CAP"), "%s / MAX %s" % [
		MarketCurrency.format(1350000, WikiRegistration.CAP_CURRENCY),
		MarketCurrency.format(1500000, WikiRegistration.CAP_CURRENCY)],
		"the salary cap row is wrong")
	assert_false(_emphasis(tight, "SALARY CAP"), "a legal salary cap printed emphasized")
	var over := WikiRegistration.merged_lines(_reg({"competition_id": "ALM",
		"salary_cap": 1500000, "cap_used": 1500001}), _read(), "club")
	assert_true(_value_of(over, "SALARY CAP").ends_with(" · OVER LIMIT"),
		"the salary cap over limit is missing")
	assert_true(_emphasis(over, "SALARY CAP"), "an over salary cap lost its emphasis")


func test_notes_gate_blocked_projection_and_cup_exemption() -> void:
	var blocked := WikiRegistration.merged_notes(_reg(), _read(), "homegrown_min")
	assert_true(str(blocked[0]).begins_with("BLOCKED BY "),
		"the blocking note stopped printing")
	var quiet := WikiRegistration.merged_notes(_reg(),
		_read({"projection": {"lapses": 1, "next_used": 21, "slots": 25, "over": 0,
			"date": ""}}), "")
	assert_eq(quiet, [], "a comfortable projected list printed a note")
	var tight := WikiRegistration.merged_notes(_reg(),
		_read({"projection": {"lapses": 3, "next_used": 23, "slots": 25, "over": 0,
			"date": ""}}), "")
	assert_eq(tight.size(), 1, "a tight projected list lost its note")
	assert_true(str(tight[0]).begins_with("NEXT LIST "), "the projected note lost its words")
	var healthy_cup := WikiRegistration.merged_notes(_reg({"cup_exemption": true}), _read(), "")
	assert_eq(healthy_cup, [], "a healthy Season 1 Turkish club printed the cup exemption")
	var short_cup := WikiRegistration.merged_notes(_reg({"cup_exemption": true}),
		_read({"state": MarketRegistration.SHORT}), "")
	assert_true(str(short_cup[0]).contains("SEASON 1 CUP EXEMPTION"),
		"a SHORT Season 1 Turkish club lost the cup exemption")
	var blocked_cup := WikiRegistration.merged_notes(_reg({"cup_exemption": true}), _read(),
		"domestic_min")
	assert_true(" ".join(PackedStringArray(blocked_cup)).contains("SEASON 1 CUP EXEMPTION"),
		"a blocked Season 1 Turkish club lost the cup exemption")


func test_uefa_lines_only_show_status_and_tight_trained() -> void:
	assert_eq(WikiRegistration.uefa_lines({"state": "registered", "trained": 6,
		"trained_min": 4}), [], "a healthy UEFA list drew a key-value block")
	for trained in [5, 4, 3]:
		assert_eq(WikiRegistration.uefa_lines({"state": "registered", "trained": trained,
			"trained_min": 4}), [["ASSOCIATION-TRAINED", "%d / MIN 4" % trained, false]],
			"the tight UEFA trained row is wrong at %d" % trained)
	assert_eq(WikiRegistration.uefa_lines({"state": "provisional", "trained": 6,
		"trained_min": 4}), [["LIST STATUS", "PROVISIONAL", true]],
		"a provisional UEFA list lost its status")
	assert_eq(WikiRegistration.uefa_lines({"state": "short", "trained": 4,
		"trained_min": 4}), [["LIST STATUS", "SHORT", true],
		["ASSOCIATION-TRAINED", "4 / MIN 4", false]],
		"a tight short UEFA list is wrong")


func test_summary_rendering_runs_no_sql() -> void:
	_fresh("Squad No SQL")
	var club := _club()
	var data := WikiTeamRoster.summary_data(club)
	PLDatabase.query_count = 0
	WikiRegistration.merged_lines(data["summary"], data["reading"], club)
	WikiRegistration.merged_notes(data["summary"], data["reading"], str(data["blocking"]))
	assert_eq(WikiTeamRoster.summary_blocks(club, data), [],
		"a comfortable club emitted a summary block")
	assert_eq(PLDatabase.query_count, 0, "formatting the summary ran SQL")
