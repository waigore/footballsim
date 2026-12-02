extends GdToolsTest


const HOME := "ENG-MUN1"
const AWAY := "ENG-MCI1"
const SIDES := ["home", "away"]


func _outfield_xi(club_id: String) -> Array:
	var team := TeamData.get_team(club_id)
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var out: Array = []
	for p in pool:
		if str(p.get("role", "")) != "GK":
			out.append(p)
	return out.slice(0, 11)


func _keeperless_sides() -> Dictionary:
	return {"home": _outfield_xi(HOME), "away": _outfield_xi(AWAY)}


func test_a_keeperless_kickoff_puts_a_named_stand_in_in_goal() -> void:
	var eng := MatchEngine.new(77, HOME, AWAY, Callable(), {}, _keeperless_sides())
	var keeper = eng._gk_of(0)
	assert_not_null(keeper, "the goal was left unguarded at kick-off")
	assert_ne(str(keeper.role), "GK", "a card keeper appeared with no keeper in the squad")
	assert_eq(str(keeper.pos_label), "GK", "the match card did not read the stand-in as a keeper")
	var markers := 0
	for p in eng.players:
		if p.team == 0 and p.is_gk:
			markers += 1
	assert_eq(markers, 1, "the engine marked %d keepers" % markers)


func test_the_stand_in_is_the_highest_defender_in_the_xi() -> void:
	var eng := MatchEngine.new(78, HOME, AWAY, Callable(), {}, _keeperless_sides())
	var keeper = eng._gk_of(0)
	var best_def := 0
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			assert_gte(int(keeper.attr["def"]), int(p.attr["def"]),
				"%s has more def than the stand-in" % p.name)
			best_def = maxi(best_def, int(p.attr["def"]))
	assert_gte(int(keeper.attr["def"]), best_def, "the stand-in is not the best defender")


func test_the_stand_in_order_is_def_then_phy_then_overall_then_shirt() -> void:
	var pool: Array = [
		{"id": "a", "role": "ST", "def": 40, "phy": 90, "ovr": 80, "number": 9},
		{"id": "b", "role": "CB", "def": 70, "phy": 60, "ovr": 70, "number": 5},
		{"id": "c", "role": "RCB", "def": 70, "phy": 80, "ovr": 60, "number": 4},
		{"id": "d", "role": "LCB", "def": 70, "phy": 80, "ovr": 75, "number": 6},
		{"id": "e", "role": "CB", "def": 70, "phy": 80, "ovr": 75, "number": 3},
		{"id": "f", "role": "GK", "def": 90, "phy": 90, "ovr": 90, "number": 1},
	]
	var named: Variant = KeeperNomination.stand_in(pool)
	assert_not_null(named, "the nomination named nobody")
	assert_eq(str((named as Dictionary)["id"]), "e",
		"the nomination order did not break the tie by shirt number")
	var first_three := pool.slice(0, 3)
	assert_eq(str((KeeperNomination.stand_in(first_three) as Dictionary)["id"]), "c",
		"the nomination order did not break the tie by overall")


func test_a_no_change_injury_is_covered_by_a_stand_in() -> void:
	var eng := MatchEngine.new(79, HOME, AWAY, Callable(), {})
	var before = eng._gk_of(0)
	assert_not_null(before, "the match started with no keeper")
	eng._send_off_injured(before)
	eng.teams[0]["subs_left"] = 0
	assert_null(eng._gk_of(0), "the injured keeper stayed in goal")
	var subs_before := int(eng.teams[0]["subs_made"])
	var windows_before := int(eng.teams[0]["windows_used"])
	assert_true(eng._cover_goal(0), "the goal was left unguarded with no change left")
	var after = eng._gk_of(0)
	assert_not_null(after, "no body reached the keeper slot")
	assert_ne(str(after.key), str(before.key), "the injured keeper kept the gloves")
	assert_eq(int(eng.teams[0]["subs_made"]), subs_before, "the promotion spent a change")
	assert_eq(int(eng.teams[0]["windows_used"]), windows_before, "the promotion spent a window")
	var found := false
	for e in eng.events:
		if str(e.get("type", "")) == "stand_in_keeper" and str(e.get("text", "")).find("ON THE GLOVES") >= 0:
			found = true
	assert_true(found, "the promotion wrote no typed event")


func test_a_no_bench_keeper_injury_is_covered_by_a_stand_in() -> void:
	var eng := MatchEngine.new(80, HOME, AWAY, Callable(), {})
	var data: Dictionary = eng.teams[0]["data"].duplicate(true)
	var bench: Array = []
	for b in data["bench"]:
		if str(b.get("role", "")) != "GK":
			bench.append(b)
	data["bench"] = bench
	eng.teams[0]["data"] = data
	var before = eng._gk_of(0)
	eng._send_off_injured(before)
	assert_true(eng._cover_goal(0), "the bench-less side left the goal open")
	var after = eng._gk_of(0)
	assert_not_null(after, "no stand-in reached the keeper slot")
	assert_ne(str(after.role), "GK", "a card keeper was fielded from nowhere")
	assert_eq(int(eng.teams[0]["subs_made"]), 0, "the promotion spent a change")


func test_a_bench_keeper_costs_one_change_and_no_window() -> void:
	var eng := MatchEngine.new(81, HOME, AWAY, Callable(), {})
	var before = eng._gk_of(0)
	eng._send_off_injured(before)
	assert_true(eng._cover_goal(0), "the bench keeper was never brought on")
	var after = eng._gk_of(0)
	assert_not_null(after, "the goal stayed open")
	assert_eq(str(after.role), "GK", "the bench keeper did not take the gloves")
	assert_ne(str(after.key), str(before.key), "the sent-off keeper kept the gloves")
	assert_eq(int(eng.teams[0]["subs_made"]), 1, "the bench keeper did not spend one change")
	assert_eq(int(eng.teams[0]["windows_used"]), 0, "the bench keeper spent a window")


func test_the_briefing_names_a_stand_in_only_when_no_card_keeper_starts() -> void:
	assert_ne(PreMatchModel._stand_in(_outfield_xi(HOME)), "",
		"the briefing did not name a stand-in")
	var normal: Array = TeamData.get_team(HOME)["starters"]
	assert_eq(PreMatchModel._stand_in(normal), "",
		"the briefing named a stand-in while the club's own keeper started")


func test_the_auto_path_prices_a_stand_in_as_the_outfielder_he_is() -> void:
	var team := TeamData.get_team(HOME)
	var xi: Array = []
	for p in team.get("starters", []):
		if str(p.get("role", "")) != "GK":
			xi.append(p)
	xi = xi.slice(0, 11)
	var plain := PoissonModel.team_strength({"starters": xi})
	var masked: Array = []
	for p in xi:
		var copy: Dictionary = (p as Dictionary).duplicate(true)
		copy["gk"] = {}
		masked.append(copy)
	var masked_strength := PoissonModel.team_strength({"starters": masked})
	assert_almost_eq(float(plain["defence"]), float(masked_strength["defence"]), 0.0001,
		"the Poisson path read a stand-in's keeper bars")
	var with_keeper := PoissonModel.team_strength(team)
	assert_ne(float(with_keeper["defence"]), float(plain["defence"]),
		"losing the keeper did not change the defensive weight")
