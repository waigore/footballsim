extends GdToolsTest


const FUZZ_SEED := 2269
const FUZZ_ROUNDS := 40
const SPAN := [400, 99354]
const NATIONS := ["ENG", "ESP", "BRA", "TUR", "JPN", "SCO", "ARG"]


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for row in report.get("breaches", []):
		var id := str((row as Dictionary).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out


func _case(club: Dictionary, cid: String = "PL", clubs: int = 20,
		overrides: Variant = null) -> Dictionary:
	return {"club": club, "competition_id": cid, "clubs": clubs, "overrides": overrides,
		"result": CustomClubStature.finances(club, cid, clubs, overrides),
		"academy": CustomClubStature.academy(club)}


func _valid(players: Array) -> Dictionary:
	var club := CustomClubDefaults.build("Fuzz Town", "established", "ENG", 1,
		"5d0c7a2e-3b1f-4c8a-9e6d-2f4b8a1c0e93")
	club["players"] = players
	return CustomClubSchema.validate(club)


func test_the_stature_table_matches_the_design() -> void:
	assert_eq(CustomClubStature.ids(), CustomClubSchema.STATURES)
	assert_eq(CustomClubStature.capacity("minnow"), 6000)
	assert_eq(CustomClubStature.strength("giant"), 85)
	assert_almost_eq(CustomClubStature.revenue_scale("contender"), 1.15, 0.0001)
	assert_eq(CustomClubStature.academy_defaults("modest"),
		{"facilities": 2, "coaching": 2, "mentoring": 2})
	assert_eq(CustomClubStature.label("giant"), "Giant")


func test_stature_strength_defaults_stay_in_range_and_never_drop() -> void:
	var last := CustomClubStature.MIN_STRENGTH - 1
	for id in CustomClubStature.ids():
		var target := CustomClubStature.strength(str(id))
		assert_between(target, CustomClubStature.MIN_STRENGTH,
			CustomClubStature.MAX_STRENGTH, str(id))
		assert_gte(target, last, "strength dropped at %s" % str(id))
		last = target
	var original := CustomClubStature.doc().duplicate(true)
	var broken: Dictionary = original.duplicate(true)
	for row in broken["levels"]:
		if str((row as Dictionary).get("id", "")) == "contender":
			(row as Dictionary)["strength"] = 60
	CustomClubStature.install(broken)
	var report := LeagueSetupConstraints.scan("custom_club",
		{"stature_cases": [_case(CustomClubDefaults.build("Broken Strength", "giant"))],
			"capacity_range": SPAN})
	CustomClubStature.install(original)
	assert_true(_ids(report).has("C-SETUP-07"), str(report.get("breaches", [])))
	assert_true(str(report.get("breaches", [])).contains("strength default drops"),
		str(report.get("breaches", [])))


func test_computed_finances_follow_the_market_formulas() -> void:
	var got := CustomClubStature.computed("contender", 45000, "PL", 20)
	var anchor := MarketWages.revenue_anchor({"capacity": 45000, "competition_id": "PL"})
	var revenue := int(round(float(anchor) * 1.15))
	assert_eq(int(got["revenue_base"]), revenue)
	assert_eq(int(got["wage_budget"]),
		int(round(float(revenue) * MarketRules.number("wage", "budget_share", 0.55))))
	assert_eq(int(got["cash"]), MarketPurse.opening(revenue, "PL", 20))
	assert_eq(int(got["reputation"]), MarketPurse.reputation(revenue, 0, 20))


func test_placement_overrides_win_verbatim_and_club_overrides_are_ignored() -> void:
	var club := CustomClubDefaults.build("Override FC", "modest", "ENG", 3)
	var overrides := {"cash": 1234567, "revenue_base": null, "wage_budget": 999,
		"reputation": 77}
	club["finance_overrides"] = {"cash": 999999999, "revenue_base": null,
		"wage_budget": 888888888, "reputation": 12}
	var plain := CustomClubStature.computed("modest", 15000, "CH", 24)
	var got := CustomClubStature.finances(club, "CH", 24, overrides)
	assert_eq(int(got["cash"]), 1234567)
	assert_eq(int(got["wage_budget"]), 999)
	assert_eq(int(got["reputation"]), 77)
	assert_eq(int(got["revenue_base"]), int(plain["revenue_base"]))
	var stray := CustomClubStature.finances(club, "CH", 24)
	assert_eq(int(stray["cash"]), int(plain["cash"]), "club-file override leaked into finances")
	assert_eq(int(stray["wage_budget"]), int(plain["wage_budget"]))
	assert_eq(int(stray["reputation"]), int(plain["reputation"]))


func test_the_stature_table_has_no_preview_block() -> void:
	assert_false(CustomClubStature.doc().has("preview"), "a preview block came back")


func test_explicit_academy_grades_beat_the_stature_default() -> void:
	var club := {"stature": "minnow", "academy": {"facilities": 4, "coaching": 9}}
	assert_eq(CustomClubStature.academy(club), {"facilities": 4, "coaching": 1, "mentoring": 1})
	assert_eq(CustomClubStature.academy({"stature": "giant", "academy": "x"})["mentoring"], 5)


func test_every_stature_default_sits_inside_the_seeded_envelope() -> void:
	var cases: Array = []
	for cid in ["PL", "CH", "LL", "TL1", "BSA"]:
		for level in CustomClubStature.ids():
			cases.append(_case(CustomClubDefaults.build("Env", str(level)), str(cid), 20))
	var report := LeagueSetupConstraints.scan("custom_club",
		{"stature_cases": cases, "capacity_range": SPAN})
	assert_false(_ids(report).has("C-SETUP-07"), str(report.get("breaches", [])))
	var seeded := LeagueSetupConstraints.scan("custom_club", {"stature_cases": [cases[0]]})
	assert_false(_ids(seeded).has("C-SETUP-07"), "the live seed envelope rejected a default")


func test_oracle_catches_a_dropped_override_and_a_wrong_academy() -> void:
	var club := CustomClubDefaults.build("Broken", "established")
	var overrides := {"cash": 5, "revenue_base": null, "wage_budget": null,
		"reputation": null}
	var case := _case(club, "PL", 20, overrides)
	(case["result"] as Dictionary)["cash"] = 6
	(case["academy"] as Dictionary)["coaching"] = 5
	var report := LeagueSetupConstraints.scan("custom_club",
		{"stature_cases": [case], "capacity_range": SPAN})
	var details := str(report.get("breaches", []))
	assert_true(_ids(report).has("C-SETUP-07"))
	assert_true(details.contains("override cash"), details)
	assert_true(details.contains("academy coaching"), details)
	var narrow := LeagueSetupConstraints.scan("custom_club",
		{"stature_cases": [_case(CustomClubDefaults.build("Big", "giant"))],
			"capacity_range": [400, 20000]})
	assert_true(_ids(narrow).has("C-SETUP-07"), "a giant outside a narrow envelope passed")
	var original := CustomClubStature.doc().duplicate(true)
	var previewed: Dictionary = original.duplicate(true)
	previewed["preview"] = {"competition_id": "PL", "clubs": 20}
	CustomClubStature.install(previewed)
	var preview_report := LeagueSetupConstraints.scan("custom_club",
		{"stature_cases": [_case(club)], "capacity_range": SPAN})
	CustomClubStature.install(original)
	assert_true(_ids(preview_report).has("C-SETUP-07"),
		"the oracle missed a hardcoded preview block")


func test_seeded_stature_and_override_fuzz_keeps_c_setup_07() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var levels := CustomClubStature.ids()
	var cases: Array = []
	for _round in range(FUZZ_ROUNDS):
		var club := {"stature": str(levels[rng.randi_range(0, levels.size() - 1)]),
			"stadium": {"capacity": rng.randi_range(400, 120000)}}
		var overrides := {}
		for key in CustomClubSchema.FINANCE_KEYS:
			if rng.randf() < 0.4:
				overrides[key] = rng.randi_range(1, 99) if key == "reputation" \
					else rng.randi_range(0, 900000000)
		if rng.randf() < 0.3:
			club["finance_overrides"] = {"cash": rng.randi_range(1, 999999999)}
		if rng.randf() < 0.5:
			club["academy"] = {"facilities": rng.randi_range(1, 5)}
		cases.append(_case(club, ["PL", "CH", "ED"][rng.randi_range(0, 2)],
			18 + rng.randi() % 7, overrides))
	var report := LeagueSetupConstraints.scan("custom_club",
		{"stature_cases": cases, "capacity_range": SPAN})
	assert_false(_ids(report).has("C-SETUP-07"), str(report.get("breaches", [])))


func test_roles_cover_every_formation_and_the_squad_needs() -> void:
	for formation in Formations.catalogue_ids():
		var lineup := CustomClubSquad.roles(str(formation))
		assert_eq(lineup.size(), CustomClubSquad.SIZE, str(formation))
		var groups := {}
		for role in lineup:
			var group := MarketNeeds.group_of(str(role))
			groups[group] = int(groups.get(group, 0)) + 1
		assert_eq(groups, CustomClubSquad.TARGETS, "%s group mix" % formation)
		for job in Formations.jobs(str(formation)):
			assert_true(lineup.has(job), "%s lost %s" % [formation, job])
		for group in MarketNeeds.required():
			assert_gte(int(groups.get(group, 0)), int(MarketNeeds.required()[group]))


func test_the_generator_is_deterministic_fast_and_valid() -> void:
	var started := Time.get_ticks_usec()
	var first := CustomClubSquad.generate(74, "ENG", "4-2-3-1", 48210)
	var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
	assert_lt(elapsed_ms, 100.0, "squad generation took %.1f ms" % elapsed_ms)
	assert_eq(first, CustomClubSquad.generate(74, "ENG", "4-2-3-1", 48210))
	assert_ne(first, CustomClubSquad.generate(74, "ENG", "4-2-3-1", 48211))
	var checked := _valid(first)
	assert_true(checked["ok"], str(checked["errors"]))
	var home := first.filter(func(p): return str(p["nationality"]) == "England").size()
	assert_between(home, 10, 22)
	var ages := first.map(func(p): return int(p["age"]))
	assert_gte(ages.min(), 18)
	assert_lte(ages.max(), 34)


func test_ovr_bands_track_strength() -> void:
	var squad := CustomClubSquad.generate(80, "ESP", "4-3-3", 7)
	for i in range(squad.size()):
		var ovr := int(squad[i]["ovr"])
		if i < 11:
			assert_between(ovr, 76, 86, "starter %d" % i)
		elif i >= squad.size() - CustomClubSquad.YOUNGSTERS:
			assert_between(ovr, 66, 78, "youngster %d" % i)
		else:
			assert_between(ovr, 70, 81, "bench %d" % i)


func test_seeded_generator_fuzz_always_passes_c_setup_06() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var formations := Formations.catalogue_ids()
	for round_index in range(12):
		var strength := rng.randi_range(CustomClubStature.MIN_STRENGTH,
			CustomClubStature.MAX_STRENGTH)
		var formation := str(formations[rng.randi_range(0, formations.size() - 1)])
		var nation := str(NATIONS[rng.randi_range(0, NATIONS.size() - 1)])
		var squad := CustomClubSquad.generate(strength, nation, formation, rng.randi())
		var checked := _valid(squad)
		assert_true(checked["ok"], "round %d (%d %s %s): %s" % [round_index, strength, nation,
			formation, str(checked["errors"])])


func test_presets_cover_the_design_and_stay_valid() -> void:
	assert_eq(CustomClubPresets.ORDER.size(), 6)
	for id in CustomClubPresets.ORDER:
		var manager := CustomClubPresets.manager(str(id), {"name": "M", "nation": "ENG",
			"date_of_birth": "1980-05-05"})
		var club := CustomClubDefaults.build("Preset", "modest", "ENG", 2)
		club["manager"] = manager
		club["tactics"].merge(CustomClubPresets.style(str(id)), true)
		var checked := CustomClubSchema.validate(club)
		assert_true(checked["ok"], "%s: %s" % [id, str(checked["errors"])])
		assert_ne(CustomClubPresets.label(str(id)), "")
	assert_eq(CustomClubPresets.manager("steady_hand")["trait"], ManagerData.DEFAULT["trait"])
	assert_false(CustomClubPresets.manager("possession_control",
		{"marking": "man"}).has("marking"), "a preset without marking kept an old value")


func test_defaults_build_a_complete_valid_club() -> void:
	for level in CustomClubStature.ids():
		var club := CustomClubDefaults.build("Harbour Rovers", str(level), "SCO", 11)
		var checked := CustomClubSchema.validate(club)
		assert_true(checked["ok"], "%s: %s" % [level, str(checked["errors"])])
		assert_eq(int(club["stadium"]["capacity"]), CustomClubStature.capacity(str(level)))
		assert_eq(club["academy"], CustomClubStature.academy_defaults(str(level)))
	assert_eq(CustomClubDefaults.abbr("Harbour Rovers"), "HR")
	assert_eq(CustomClubDefaults.abbr("Redwood Athletic Football Club X"), "RAFC")
	assert_eq(CustomClubDefaults.abbr("x"), "XXX")
	assert_eq(CustomClubDefaults.build("Odd", "huge")["stature"], "established")


func test_squad_helpers_share_home_abroad_pools_and_reference_dates() -> void:
	assert_eq(CustomClubSquad.home_nation("ESP"), "Spain", "known code lost its name")
	assert_eq(CustomClubSquad.home_nation("ZZZ"), "England", "unknown code lost England")
	assert_eq(CustomClubSquad.home_nation("ENG"), "England", "ENG lost England")
	var abroad := CustomClubSquad.abroad_nations("England")
	assert_true(abroad.has("Spain"), "abroad lost Spain")
	assert_false(abroad.has("England"), "abroad kept the home nation")
	assert_false(abroad.has(CustomClubSquad.DEFAULT_POOL), "abroad kept the default pool")
	assert_eq(abroad, CustomClubSquad.abroad_nations("England"), "abroad order is unstable")
	assert_true(CustomClubSquad.name_pool("Atlantis").has("first"), "unknown pool lost Default")
	assert_true(CustomClubSquad.name_pool("Spain").has("last"), "Spain lost its name pool")
	assert_eq(CustomClubSquad.birth_date(20, 8, 1), "2005-08-01", "after the reference date")
	assert_eq(CustomClubSquad.birth_date(20, 6, 1), "2006-06-01", "on or before the reference")
	assert_eq(CustomClubSquad.birth_date(24, 7, 1), "2002-07-01", "the reference date itself")


func test_regenerate_follows_strength_and_keeps_the_seed() -> void:
	var club := CustomClubDefaults.build("Regen", "minnow", "ENG", 5)
	var stronger := CustomClubDefaults.regenerate(club, 85)
	assert_gt(CustomClubPlayers.average_ovr(stronger), CustomClubPlayers.average_ovr(club) + 10)
	assert_eq(int(stronger["squad_seed"]), 5)
	assert_ne(club["players"], stronger["players"])
