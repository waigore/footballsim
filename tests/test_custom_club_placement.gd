extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const SLOT_A := "ENG-ARS1"
const SLOT_B := "ENG-EVE1"
const RESERVE := "ENG-BUR1"
const FUZZ_SEED := 2271
const FUZZ_ROUNDS := 64

var SAVE_DIR := TestScratch.dir("saves_custom_club_placement")
var CACHE_DIR := TestScratch.dir("cache_custom_club_placement")
var folder := ""
var save: RefCounted = null
var club_a: Dictionary = {}
var club_b: Dictionary = {}
var placed: Dictionary = {}
var removed_player := ""
var seeded: Dictionary = {}
var before: Dictionary = {}
var after: Dictionary = {}


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestCustomClubFixture.use_dir(SAVE_DIR)
	folder = TestScratch.new_dir("custom_clubs_placement")
	CustomClubStore.dir = folder
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var seed_club: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	(seed_club["colours"] as Dictionary)["away_kits"] = [
		{"shirt": "#f4f4f2", "shorts": "#141a1f", "pattern": "solid"},
		{"shirt": "#6cabdd", "shorts": "#ffffff", "pattern": "hoops"},
	]
	(seed_club["players"][0] as Dictionary)["full_name"] = "Dominique André Brooks"
	club_a = CustomClubStore.write(seed_club)["club"]
	club_b = CustomClubStore.write(CustomClubDefaults.build("Harbour Rovers", "modest"))["club"]
	save = TestCustomClubFixture.create("Placed", 7, ["PL"])
	PLDatabase.execute("UPDATE club SET reserve_of = ? WHERE id = ?;", [SLOT_A, RESERVE])
	removed_player = str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ord LIMIT 1;", [SLOT_A]).get("id", ""))
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, apps) "
		+ "VALUES (?, 'PL', ?, 0, 1);", [removed_player, SLOT_A])
	PLDatabase.execute(
		"INSERT INTO player_season_archive (season_index, player_id, player_name, competition_id, "
		+ "club_id, apps) SELECT 0, id, name, 'PL', club_id, 1 FROM player WHERE id = ?;",
		[removed_player])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'test', '', '');",
		[removed_player, SLOT_A])
	PLDatabase.execute(
		"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating) "
		+ "VALUES (?, 'seed-fx', '2026-08-15', 0, 7.0);", [removed_player])
	before = _counts()
	placed = CustomClubRewrite.apply(save, _placements())
	after = _counts()
	seeded = SeasonBootstrap.seed_save(save, placed.get("plan", []))


func after_all() -> void:
	TestCustomClubFixture.close()
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)
	TestCustomClubFixture.reset_dir()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _placements() -> Array:
	return [{"slot_id": SLOT_A, "custom_club_id": str(club_a["id"])},
		{"slot_id": SLOT_B, "custom_club_id": str(club_b["id"])}]


func _counts() -> Dictionary:
	return CustomClubPlacement.counts(PLDatabase.rows(
		"SELECT competition_id FROM club WHERE stub = 0;"))


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for raw in report.get("breaches", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _has(text: Variant, part: String) -> void:
	assert_true(str(text).contains(part), str(text))


func _reopen() -> RefCounted:
	return TestCustomClubFixture.reopen(save.path)


func test_the_rewrite_keeps_the_slot_and_swaps_the_identity() -> void:
	assert_true(bool(placed["ok"]), str(placed))
	assert_true(bool(seeded["ok"]), str(seeded))
	save.ensure_open()
	var row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [SLOT_A])
	assert_eq(str(row["name"]), "Redwood Athletic")
	assert_eq(str(row["competition_id"]), "PL")
	assert_eq(str(row["formation_source"]), ManagerData.CUSTOM_SOURCE)
	assert_eq(str(row["stadium"]), "Pinewood Park")
	assert_eq(str(row["color"]), "#c8102e")
	var saved_kits: Array = JSON.parse_string(str(row["away_kits"]))
	assert_eq(saved_kits.size(), 2, "the rewrite lost away kits")
	assert_eq(str(saved_kits[1]["pattern"]), "hoops")
	var served: Dictionary = TestCustomClubFixture.club(SLOT_A)
	var served_kits: Array = served.get("away_kits", [])
	assert_eq(served_kits.size(), 2, "the repository dropped away kits")
	assert_eq(served_kits[1]["shirt"], Color("#6cabdd"), "away kit shirt is not typed")
	assert_eq(served_kits[1]["shorts"], Color("#ffffff"), "away kit shorts are not typed")
	assert_eq(str(served_kits[1]["pattern"]), "hoops")
	assert_eq(str(PLDatabase.row("SELECT reserve_of FROM club WHERE id = ?;",
		[RESERVE])["reserve_of"]), "")
	var squad := PLDatabase.rows("SELECT * FROM player WHERE club_id = ? AND roster = 'senior';",
		[SLOT_A])
	assert_eq(squad.size(), (club_a["players"] as Array).size())
	for player in squad:
		assert_eq(str(player["homegrown_club_id"]), SLOT_A)
	assert_false(PLDatabase.table_exists("fixture"), "the save kept the seed fixture table")
	for table in CustomClubRewrite.STAT_TABLES:
		assert_true(PLDatabase.table_exists(table), "the save lost %s" % table)
		var left := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM %s WHERE player_id = ?;" % table,
			[removed_player]).get("n", 0))
		assert_eq(left, 0, "%s kept the replaced player's row" % table)
	assert_eq(before, after, "a competition changed size")


func test_the_rewrite_persists_player_full_names() -> void:
	save.ensure_open()
	var rows := PLDatabase.rows(
		"SELECT name, full_name FROM player WHERE club_id = ? AND roster = 'senior';", [SLOT_A])
	assert_eq(rows.size(), (club_a["players"] as Array).size(), "the placed squad changed size")
	var custom := false
	for row in rows:
		assert_true(str(row["full_name"]).strip_edges() != "",
			"a placed player lost his full name")
		if str(row["name"]) == "D. Brooks" \
				and str(row["full_name"]) == "Dominique André Brooks":
			custom = true
	assert_true(custom, "the placement lost the player's full name")
	var players := PLDatabase.rows(
		"SELECT name, full_name FROM player WHERE club_id = ? AND roster = 'senior';", [SLOT_B])
	assert_eq(players.size(), (club_b["players"] as Array).size(),
		"the default-club squad changed size")
	for row in players:
		assert_true(str(row["full_name"]).strip_edges() != "",
			"a default-club player lost his full name")


func test_the_slot_carries_the_custom_manager_money_and_academy() -> void:
	save.ensure_open()
	var plan: Array = placed["plan"]
	var item: Dictionary = plan[0]
	var manager := JobPeople.manager(CustomClubStaff.seated(SLOT_A))
	assert_eq(str(manager["name"]), "Alan Pierce")
	assert_eq(str(manager["formation_source"]), ManagerData.CUSTOM_SOURCE)
	var money: Dictionary = item["finances"]
	var finance := TestCustomClubFixture.finance(SLOT_A)
	for key in CustomClubSchema.FINANCE_KEYS:
		assert_eq(int(finance[key]), int(money[key]), key)
	assert_eq(DevelopmentBootstrap.grades(SLOT_A), CustomClubStature.academy(club_a))
	var weekly := int(PLDatabase.row("SELECT COALESCE(SUM(c.wage), 0) AS w FROM player_contract c "
		+ "JOIN player p ON p.id = c.player_id WHERE c.club_id = ? AND c.status = 'active' "
		+ "AND p.roster = 'senior';", [SLOT_A])["w"])
	assert_true(weekly > 0 and weekly * 52 <= int(money["wage_budget"]), str(weekly))
	var profile := ManagerData.profile(SLOT_A)
	assert_eq(str(profile["trait"]), "steady hand")
	assert_eq(str(profile["name"]), "Alan Pierce")
	assert_false(ManagerData.has_persona(SLOT_A), "a custom club kept the shipped persona")
	assert_true(ManagerData.has_persona("ENG-MCI1"))
	var entries := CustomClubLoadCheck.entries(save)
	assert_eq(entries.size(), 2)
	assert_eq(str((entries[0] as Dictionary)["fingerprint"]), str(item["fingerprint"]))


func test_c_setup_09_no_replaced_people_survive() -> void:
	save.ensure_open()
	var removed: Array = placed["removed"]
	assert_true(removed.size() >= 18, "nothing was excised")
	var state := CustomClubRewrite.snapshot(removed, placed["plan"])
	var clean := LeagueSetupConstraints.scan("custom_club", {"excision": state})
	assert_false(_ids(clean).has("C-SETUP-09"), str(clean))
	var leaked := state.duplicate(true)
	(leaked["present"] as Array).append(str(removed[0]))
	(leaked["ties"] as Array).append([SLOT_A, "MGR-999999"])
	(leaked["seats"] as Dictionary)[SLOT_B] = "MGR-999999"
	var report := LeagueSetupConstraints.scan("custom_club", {"excision": leaked})
	assert_eq(_ids(report).count("C-SETUP-09"), 3, str(report))


func test_c_setup_08_rejects_bad_placements() -> void:
	save.ensure_open()
	var clubs := PLDatabase.rows("SELECT id, competition_id, stub FROM club;")
	var customs := [str(club_a["id"]), str(club_b["id"])]
	var good := {"placements": _placements(), "clubs": clubs, "actives": ["PL"],
		"customs": customs, "before": before, "after": after}
	assert_false(_ids(LeagueSetupConstraints.scan("custom_club",
		{"placement_cases": [good]})).has("C-SETUP-08"))
	var stub := str(PLDatabase.row("SELECT id FROM club WHERE stub = 1 LIMIT 1;")["id"])
	var bad := good.duplicate(true)
	bad["placements"] = [{"slot_id": SLOT_A, "custom_club_id": customs[0]},
		{"slot_id": SLOT_A, "custom_club_id": customs[0]},
		{"slot_id": stub, "custom_club_id": "nope"}, {"slot_id": RESERVE, "custom_club_id": customs[1]},
		{"slot_id": "XXX-NONE", "custom_club_id": customs[1]}]
	bad["after"] = {"PL": 21}
	assert_eq(_ids(LeagueSetupConstraints.scan("custom_club",
		{"placement_cases": [bad]})).count("C-SETUP-08"), 8)


func test_seeded_placement_fuzz_keeps_c_setup_08() -> void:
	save.ensure_open()
	var clubs := PLDatabase.rows("SELECT id, competition_id, stub FROM club ORDER BY id LIMIT 400;")
	var customs := ["a", "b", "c", "d"]
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for round_index in range(FUZZ_ROUNDS):
		var placements: Array = []
		var slots := {}
		var used := {}
		var valid := true
		for i in range(rng.randi_range(1, 4)):
			var club: Dictionary = clubs[rng.randi_range(0, clubs.size() - 1)]
			var custom := str(customs[rng.randi_range(0, customs.size() - 1)])
			var slot := str(club["id"])
			valid = valid and not slots.has(slot) and not used.has(custom)
			valid = valid and int(club["stub"]) == 0 and str(club["competition_id"]) == "PL"
			slots[slot] = true
			used[custom] = true
			placements.append({"slot_id": slot, "custom_club_id": custom})
		var report := LeagueSetupConstraints.scan("custom_club", {"placement_cases": [
			{"placements": placements, "clubs": clubs, "actives": ["PL"], "customs": customs}]})
		assert_eq(_ids(report).has("C-SETUP-08"), not valid, "round %d %s" % [round_index,
			str(placements)])


func test_placement_finance_overrides_seed_the_slot() -> void:
	var original_path: String = str(save.path)
	var extra := TestCustomClubFixture.create("Override Place", 19, ["PL"])
	assert_not_null(extra)
	var res := CustomClubRewrite.apply(extra, [{"slot_id": SLOT_A,
		"custom_club_id": str(club_a["id"]),
		"finance_overrides": {"cash": 123456789, "reputation": 77,
			"revenue_base": null, "wage_budget": null}}])
	assert_true(bool(res["ok"]), str(res.get("error", "")))
	var money: Dictionary = (res["plan"][0] as Dictionary)["finances"]
	assert_eq(int(money["cash"]), 123456789)
	assert_eq(int(money["reputation"]), 77)
	var seeded := SeasonBootstrap.seed_save(extra, res["plan"])
	assert_true(bool(seeded.get("ok", false)), str(seeded))
	var finance := TestCustomClubFixture.finance(SLOT_A)
	assert_eq(int(finance["cash"]), 123456789)
	assert_eq(int(finance["reputation"]), 77)
	extra.close()
	TestCustomClubFixture.adopt(null)
	save = TestCustomClubFixture.reopen(original_path)
	assert_not_null(save, TestCustomClubFixture.last_error())
	if save != null:
		TestCustomClubFixture.adopt(save)


func test_placement_overrides_reject_out_of_range_values() -> void:
	save.ensure_open()
	var clubs := PLDatabase.rows("SELECT id, competition_id, stub FROM club;")
	var bad := {"placements": [{"slot_id": SLOT_A, "custom_club_id": str(club_a["id"]),
		"finance_overrides": {"reputation": 120}}], "clubs": clubs, "actives": ["PL"],
		"customs": [str(club_a["id"]), str(club_b["id"])]}
	assert_true(_ids(LeagueSetupConstraints.scan("custom_club",
		{"placement_cases": [bad]})).has("C-SETUP-08"))
	var refused := CustomClubRewrite.apply(save, bad["placements"])
	assert_false(bool(refused["ok"]))
	_has(refused["error"], "finance_overrides.reputation")


func test_the_rewrite_refuses_unsafe_placements() -> void:
	save.ensure_open()
	assert_true(bool(CustomClubRewrite.apply(save, [])["ok"]))
	var twice := CustomClubRewrite.apply(save, [_placements()[0],
		{"slot_id": SLOT_A, "custom_club_id": str(club_b["id"])}])
	assert_false(bool(twice["ok"]))
	_has(twice["error"], "replaced twice")
	var ghost := CustomClubRewrite.apply(save, [{"slot_id": SLOT_A,
		"custom_club_id": CustomClubSchema.new_uuid()}])
	assert_false(bool(ghost["ok"]))
	_has(ghost["error"], "missing")
	assert_false(bool(CustomClubRewrite.apply(null, _placements())["ok"]))
	assert_true(CustomClubStaff.settle(save, []))
	assert_false(MarketFinanceFlows.restate("", {}))
	assert_false(CustomClubStaff.settle(null, placed["plan"]))
	var made := SeasonBootstrap.create("Refused", TestCustomClubFixture.rules(), 1, ["PL"],
		"in_progress", [{"slot_id": "XXX-NONE", "custom_club_id": str(club_a["id"])}])
	assert_null(made)
	_has(TestCustomClubFixture.last_error(), "custom clubs could not be placed")
	TestCustomClubFixture.adopt(save)
	save.ensure_open()


func test_eligible_and_prune_follow_the_active_leagues() -> void:
	save.ensure_open()
	var eligible := CustomClubPlacement.eligible(["PL"])
	assert_eq(eligible.size(), 20)
	for row in eligible:
		assert_eq(str(row["competition_id"]), "PL")
	var clubs := PLDatabase.rows("SELECT id, competition_id, stub FROM club WHERE stub = 0;")
	var mixed := [{"slot_id": SLOT_A, "custom_club_id": "a"},
		{"slot_id": RESERVE, "custom_club_id": "b"}]
	var pruned := CustomClubPlacement.prune(mixed, clubs, ["PL"])
	assert_eq((pruned["kept"] as Array).size(), 1)
	assert_eq(str(((pruned["dropped"] as Array)[0] as Dictionary)["slot_id"]), RESERVE)


func test_c_setup_08_rejects_a_fast_league_slot() -> void:
	var fast_save := LeagueSaveBoot.create("Fast Place", TestCustomClubFixture.rules(), 33,
		["PL", "CH"], "in_progress", ["PL"])
	assert_not_null(fast_save)
	LeagueSave.current = fast_save
	fast_save.ensure_open()
	assert_eq(fast_save.full_competition_ids(), ["PL"], "only PL stays Full")
	assert_eq(fast_save.fast_competition_ids(), ["CH"], "CH runs in Fast Sim")
	var clubs := PLDatabase.rows("SELECT id, competition_id, stub FROM club WHERE stub = 0;")
	var fast_slot := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'CH' AND stub = 0 ORDER BY id LIMIT 1;")["id"])
	var customs := [str(club_a["id"])]
	var placements := [{"slot_id": fast_slot, "custom_club_id": customs[0]}]
	var problems := CustomClubPlacement.problems(placements, clubs,
		fast_save.full_competition_ids(), customs, fast_save.fast_competition_ids())
	assert_eq(problems.size(), 1)
	_has(problems[0], "is in CHAMPIONSHIP (Fast Sim); custom clubs can only be placed in Full leagues")
	var eligible := CustomClubPlacement.eligible(fast_save.full_competition_ids())
	assert_eq(eligible.size(), 20, "eligible must keep only the Full league")
	for row in eligible:
		assert_eq(str(row["competition_id"]), "PL")
	var pruned := CustomClubPlacement.prune(placements, clubs, fast_save.full_competition_ids())
	assert_eq((pruned["kept"] as Array).size(), 0)
	var refused := CustomClubRewrite.apply(fast_save, placements)
	assert_false(bool(refused["ok"]), "a Fast slot must be refused")
	_has(refused["error"], "custom clubs can only be placed in Full leagues")
	_has(refused["error"], "(Fast Sim)")
	TestCustomClubFixture.adopt(save)
	save.ensure_open()


func test_loading_checks_the_custom_club_files() -> void:
	var opened := _reopen()
	assert_not_null(opened, TestCustomClubFixture.last_error())
	assert_eq(CustomClubLoadCheck.drift_for(opened), [])
	var edited := club_b.duplicate(true)
	(edited["identity"] as Dictionary)["nickname"] = "The Gulls"
	assert_true(bool(CustomClubStore.write(edited)["ok"]))
	opened = _reopen()
	assert_not_null(opened, TestCustomClubFixture.last_error())
	assert_eq(CustomClubLoadCheck.drift_for(opened), ["Harbour Rovers"])
	assert_eq(str(PLDatabase.row("SELECT nickname FROM club WHERE id = ?;",
		[SLOT_B])["nickname"]), "", "the drifted file rewrote the save")
	_has(CustomClubLoadCheck.drift_notice(CustomClubLoadCheck.drift_for(opened)), "\"Harbour Rovers\" was edited")
	CustomClubStore.delete(str(club_a["id"]))
	assert_null(_reopen())
	_has(TestCustomClubFixture.last_error(), "\"Redwood Athletic\" is missing")
	_has(TestCustomClubFixture.last_error(), "Cannot open \"Placed\"")
	CustomClubStore.write(club_a)
	CustomClubStore.write(club_b)
	save = _reopen()
	assert_not_null(save, TestCustomClubFixture.last_error())


func test_seeded_load_state_fuzz_keeps_c_setup_10() -> void:
	var entry: Dictionary = CustomClubRewrite.entries(placed["plan"])[0]
	var id := str(entry["custom_club_id"])
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var cases: Array = []
	for round_index in range(24):
		var doc := club_a.duplicate(true)
		var kind := rng.randi_range(0, 4)
		if kind == 1:
			(doc["identity"] as Dictionary)["city"] = "Town %d" % round_index
		elif kind == 2:
			doc["version"] = 2
		elif kind == 3:
			doc["id"] = CustomClubSchema.new_uuid()
		var path := CustomClubStore.path_for(id)
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(JSON.stringify(doc))
		out.close()
		if kind == 4:
			CustomClubStore.delete(id)
		var read := CustomClubStore.read(id)
		var verdict := CustomClubLoadCheck.judge(entry, read)
		var blocked: Array = []
		if verdict == CustomClubLoadCheck.BLOCKED:
			blocked.append({"club_name": entry["club_name"], "path": path,
				"reason": CustomClubLoadCheck.reason(read)})
		cases.append({"entry": entry, "read": read, "verdict": verdict, "mutated": false,
			"message": CustomClubLoadCheck.message(blocked)})
	CustomClubStore.write(club_a)
	var report := LeagueSetupConstraints.scan("custom_club", {"load_cases": cases})
	assert_false(_ids(report).has("C-SETUP-10"), str(report.get("breaches", [])))
	var verdicts := {}
	for case in cases:
		verdicts[str(case["verdict"])] = true
	assert_eq(verdicts.size(), 3, str(verdicts.keys()))
	var lying := (cases[0] as Dictionary).duplicate(true)
	lying["verdict"] = "nonsense"
	lying["mutated"] = true
	var caught := LeagueSetupConstraints.scan("custom_club", {"load_cases": [lying]})
	assert_true(_ids(caught).count("C-SETUP-10") >= 2)


func test_load_check_helpers_cover_edge_cases() -> void:
	assert_eq(CustomClubLoadCheck.entries(null), [])
	assert_eq(CustomClubLoadCheck.drift_for(null), [])
	CustomClubLoadCheck.remember(null, ["X"])
	var held := TestCustomClubFixture.blank("user://nowhere.sqlite")
	CustomClubLoadCheck.remember(held, ["X"])
	assert_eq(CustomClubLoadCheck.drift_for(held), ["X"])
	CustomClubLoadCheck.dismiss(held)
	CustomClubLoadCheck.dismiss(null)
	assert_eq(CustomClubLoadCheck.drift_for(held), [])
	var odd := TestCustomClubFixture.blank("", {CustomClubLoadCheck.META_KEY: "{not json"})
	assert_eq(CustomClubLoadCheck.entries(odd), [])
	assert_eq(CustomClubLoadCheck.reason({"errors": []}), "its id does not match this save")
	assert_eq(CustomClubLoadCheck.drift_notice([]), "")
	_has(CustomClubLoadCheck.drift_notice(["A", "B"]), "\"A\", \"B\" were")
	var mismatch := {"ok": true, "club": {"id": "x"}, "fingerprint": "f"}
	assert_eq(CustomClubLoadCheck.judge({"custom_club_id": "y", "fingerprint": "f"}, mismatch),
		CustomClubLoadCheck.BLOCKED)
	var shades := CustomClubRewrite.colours({"primary": "#ffff00", "shorts": "#000000",
		"gk": "#00ff00", "text": "#123456"})
	assert_eq(str(shades["text_color"]), "#123456")
	assert_eq(str(CustomClubRewrite.colours({"primary": "#ffff00", "shorts": "#000000",
		"gk": "#00ff00"})["text_color"]), "#000000")
