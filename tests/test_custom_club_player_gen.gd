extends GdToolsTest


const FUZZ_SEED := 2697
const FUZZ_ROUNDS := 32
const NATIONS := ["ENG", "ESP", "BRA", "TUR", "JPN", "SCO"]
const CORE_FIELDS := ["name", "number", "role", "age", "nationality", "height", "ovr"]

var base_club: Dictionary = {}


func before_all() -> void:
	base_club = CustomClubDefaults.build("Gen Town", "established", "ENG", 17)


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for row in report.get("breaches", []):
		out.append(str((row as Dictionary).get("id", "")))
	return out


func _all_off_locks() -> Dictionary:
	var out := {}
	for field in CORE_FIELDS:
		out[str(field)] = false
	for key in FCRatings.sub_stat_keys():
		out[str(key)] = false
	return out


func _case(kind: String, club: Dictionary, index: int, locks: Dictionary,
		seed: int) -> Dictionary:
	var case := {"kind": kind, "club": club.duplicate(true), "locks": locks.duplicate(true),
		"seed": seed}
	if kind == "generate":
		case["after"] = CustomClubPlayerGen.generate(club, seed)
		case["again"] = CustomClubPlayerGen.generate(club, seed)
		return case
	var players: Array = club["players"]
	var before: Dictionary = (players[index] as Dictionary).duplicate(true)
	case["index"] = index
	case["before"] = before
	if kind == "randomize":
		case["after"] = CustomClubPlayerGen.randomize(before, club, index, locks, seed)
		case["again"] = CustomClubPlayerGen.randomize(before, club, index, locks, seed)
	else:
		case["after"] = CustomClubPlayerGen.randomize_sub_stats(before, club, index, locks,
			seed)
		case["again"] = CustomClubPlayerGen.randomize_sub_stats(before, club, index, locks,
			seed)
	return case


func _squad_check(club: Dictionary, after: Dictionary, index: int) -> Dictionary:
	var players: Array = (club["players"] as Array).duplicate(true)
	if index < 0:
		players.append(after.duplicate(true))
	else:
		players[index] = after.duplicate(true)
	var errors: Array = CustomClubPlayers.validate({"players": players})
	return {"ok": errors.is_empty(), "errors": errors}


func _age_from_dob(dob: String) -> int:
	var parts := dob.split("-")
	var ref := CustomClubSquad.REFERENCE_DATE.split("-")
	var age := int(ref[0]) - int(parts[0])
	if int(parts[1]) > int(ref[1]) \
			or (int(parts[1]) == int(ref[1]) and int(parts[2]) > int(ref[2])):
		age -= 1
	return age


func _height_band(role: String) -> Array:
	if role == "GK":
		return [185, 198]
	if ["RCB", "LCB", "CB"].has(role):
		return [181, 195]
	return [168, 188]


func _name_in_pool(name: String, nationality: String) -> bool:
	var pool := CustomClubSquad.name_pool(nationality)
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	var initials := {}
	for first in firsts:
		initials[str(first).substr(0, 1)] = true
	var lasts_set := {}
	for last in lasts:
		lasts_set[str(last)] = true
	var dot := name.find(". ")
	if dot != 1:
		return false
	return initials.has(name.substr(0, 1)) and lasts_set.has(name.substr(dot + 2))


func _assert_generated(after: Dictionary, club: Dictionary) -> void:
	var checked := _squad_check(club, after, -1)
	assert_true(checked["ok"], str(checked["errors"]))
	var role := str(after["role"])
	assert_true(Formations.CANONICAL_ROLES.has(role), "generated a non-canonical role")
	var strength := CustomClubStature.strength(str(club.get("stature", "")))
	assert_between(int(after["ovr"]), clampi(strength - 4, 40, 94),
		clampi(strength + 4, 40, 94), "generated overall is outside the stature band")
	assert_between(int(after["age"]), 18, 34, "generated age outside 18 to 34")
	assert_eq(_age_from_dob(str(after["date_of_birth"])), int(after["age"]),
		"generated date of birth is not synced to age")
	var band := _height_band(role)
	assert_between(int(after["height"]), int(band[0]), int(band[1]),
		"generated height is outside the role band")
	assert_eq(str(after["pos"]), FCRatings.position_for(role), "generated pos missed the role")
	var extras: Dictionary = after["extras"]
	assert_eq(int(extras.get("international_reputation", 0)), 1, "generated reputation is not 1")
	var expected_potential := clampi(int(after["ovr"]) + maxi(0, (24 - int(after["age"])) * 2),
		int(after["ovr"]), 94)
	assert_eq(int(extras.get("potential", -1)), expected_potential,
		"generated potential missed the formula")
	var card := FCRatings.card(after["subs"], role, 1)
	assert_eq(int(after["ovr"]), int(card["ovr"]), "generated overall missed its card")
	for face in CustomClubPlayers.FACE_COLUMNS:
		assert_eq(int(after[CustomClubPlayers.FACE_COLUMNS[face]]),
			int((card["face"] as Dictionary)[face]), "generated face bar missed its card")
	for key in CustomClubPlayers.KEEPER_COLUMNS:
		assert_eq(int(after[CustomClubPlayers.KEEPER_COLUMNS[key]]),
			int((card["gk"] as Dictionary)[key]), "generated keeper stat missed its card")
	var names := {}
	for raw in club["players"]:
		names[str((raw as Dictionary)["name"])] = true
	if names.has(str(after["name"])):
		var pool := CustomClubSquad.name_pool(str(after["nationality"]))
		var initials := {}
		for first in pool.get("first", ["Alex"]):
			initials[str(first).substr(0, 1)] = true
		var free := false
		for initial in initials:
			for last in pool.get("last", ["Novak"]):
				if not names.has("%s. %s" % [initial, str(last)]):
					free = true
		assert_false(free, "generated a duplicate name while a free pool name exists")
	assert_lte(int(str(after["id"]).length()), 40, "generated id is unbounded")


func test_default_locks_cover_seven_core_fields_and_all_34_sub_stats() -> void:
	assert_eq(CustomClubPlayerGen.CORE_FIELDS.size(), 7)
	assert_eq(FCRatings.sub_stat_keys().size(), 34)
	var locks := CustomClubPlayerGen.default_locks()
	assert_eq(locks.size(), 41)
	assert_true(bool(locks["number"]), "Shirt is not locked by default")
	for field in CORE_FIELDS:
		assert_true(CustomClubPlayerGen.is_lockable(str(field)), str(field))
		if str(field) != "number":
			assert_false(bool(locks[str(field)]), "%s locked by default" % str(field))
	for key in FCRatings.sub_stat_keys():
		assert_true(CustomClubPlayerGen.is_lockable(str(key)), str(key))
		assert_false(bool(locks[str(key)]), "%s locked by default" % str(key))
	assert_false(CustomClubPlayerGen.is_lockable("shirt"), "a wrong lock key was accepted")
	assert_false(CustomClubPlayerGen.all_locked(locks), "defaults read as all locked")
	assert_false(CustomClubPlayerGen.subs_all_locked(locks), "defaults read as all subs locked")
	var every := {}
	for key in locks:
		every[key] = true
	assert_true(CustomClubPlayerGen.all_locked(every), "every lock on was not all locked")
	assert_true(CustomClubPlayerGen.subs_all_locked(every), "every sub lock on was not all locked")


func test_generate_builds_valid_varied_players_that_cover_every_role() -> void:
	var roles := {}
	for seed in range(1, 161):
		var after := CustomClubPlayerGen.generate(base_club, seed)
		roles[str(after["role"])] = true
		_assert_generated(after, base_club)
		var names := {}
		for raw in base_club["players"]:
			names[str((raw as Dictionary)["name"])] = true
		if not names.has(str(after["name"])):
			assert_true(_name_in_pool(str(after["name"]), str(after["nationality"])),
				"generated name is not in the nation pool")
	for role in Formations.CANONICAL_ROLES:
		assert_true(roles.has(str(role)), "generation never rolled %s" % str(role))
	var first := CustomClubPlayerGen.generate(base_club, 9001)
	assert_eq(first, CustomClubPlayerGen.generate(base_club, 9001),
		"generation is not deterministic")
	assert_ne(first, CustomClubPlayerGen.generate(base_club, 9002),
		"a different seed produced the same player")
	var stamps := {}
	for seed in range(1, 41):
		stamps[CustomClubPlayerGen.generate(base_club, seed)["name"]] = true
	assert_gt(stamps.size(), 8, "generated names did not vary")


func test_generate_obeys_the_keeper_floor() -> void:
	var two := base_club.duplicate(true)
	var keepers := 0
	for raw in two["players"]:
		var row: Dictionary = raw
		if str(row["role"]) == "GK":
			keepers += 1
	assert_eq(keepers, 3, "the fixture lost its keepers")
	var one := base_club.duplicate(true)
	var seen_gk := 0
	for raw in one["players"]:
		var row: Dictionary = raw
		if str(row["role"]) == "GK":
			seen_gk += 1
			if seen_gk <= 2:
				row["role"] = "ST"
	var none := one.duplicate(true)
	for raw in none["players"]:
		var row: Dictionary = raw
		if str(row["role"]) == "GK":
			row["role"] = "ST"
	for seed in range(1, 25):
		assert_eq(str(CustomClubPlayerGen.generate(one, seed)["role"]), "GK",
			"a one-keeper squad rolled a non-keeper")
		assert_eq(str(CustomClubPlayerGen.generate(none, seed)["role"]), "GK",
			"a keeperless squad rolled a non-keeper")
	var other := {}
	for seed in range(1, 60):
		other[str(CustomClubPlayerGen.generate(two, seed)["role"])] = true
	assert_gt(other.size(), 1, "a three-keeper squad was locked to GK")


func test_generate_nation_mix_and_home_fallback() -> void:
	var home := 0
	for seed in range(1, 201):
		var after := CustomClubPlayerGen.generate(base_club, seed)
		assert_true(MarketNationalities.known(str(after["nationality"])),
			"generated an unknown nationality")
		if str(after["nationality"]) == "England":
			home += 1
	assert_between(home, 110, 175, "ENG home share drifted from about 70 percent")
	assert_eq(CustomClubSquad.home_nation("TUR"), MarketNationalities.display("TUR"),
		"the TUR display name broke")
	assert_true(MarketNationalities.known(CustomClubSquad.home_nation("TUR")),
		"the TUR home nation is unknown")
	assert_eq(CustomClubSquad.home_nation("ZZZ"), "England", "an unknown nation lost England")
	assert_eq(CustomClubSquad.home_nation("ESP"), "Spain", "a known code lost its name")
	assert_true(CustomClubSquad.abroad_nations("England").has("Spain"), "abroad lost Spain")
	assert_false(CustomClubSquad.abroad_nations("England").has("England"),
		"abroad included the home pool")
	assert_false(CustomClubSquad.abroad_nations("England").has(CustomClubSquad.DEFAULT_POOL),
		"abroad included the default pool")


func _roll_budget_ms() -> float:
	return 25.0 if GdToolsNativeCoverage._active else 5.0


func test_generate_is_fast() -> void:
	var budget_ms := _roll_budget_ms()
	CustomClubPlayerGen.generate(base_club, 1)
	var started := Time.get_ticks_usec()
	for seed in range(1, 21):
		CustomClubPlayerGen.generate(base_club, seed)
	var gen_ms := float(Time.get_ticks_usec() - started) / 20000.0
	assert_lt(gen_ms, budget_ms, "generation averaged %.2f ms" % gen_ms)
	var locks := CustomClubPlayerGen.default_locks()
	for i in range(0, 34, 2):
		locks[str(FCRatings.sub_stat_keys()[i])] = true
	var before: Dictionary = (base_club["players"][0] as Dictionary).duplicate(true)
	started = Time.get_ticks_usec()
	for seed in range(1, 21):
		CustomClubPlayerGen.randomize(before, base_club, 0, locks, seed)
	var roll_ms := float(Time.get_ticks_usec() - started) / 20000.0
	assert_lt(roll_ms, budget_ms, "randomize averaged %.2f ms" % roll_ms)
	started = Time.get_ticks_usec()
	for seed in range(1, 21):
		CustomClubPlayerGen.randomize_sub_stats(before, base_club, 0, locks, seed)
	var sub_ms := float(Time.get_ticks_usec() - started) / 20000.0
	assert_lt(sub_ms, budget_ms, "randomize sub-stats averaged %.2f ms" % sub_ms)


func test_randomize_preserves_every_locked_core_field_across_all_masks() -> void:
	var locks := CustomClubPlayerGen.default_locks()
	var players: Array = base_club["players"]
	for mask in range(128):
		var setup := locks.duplicate(true)
		for bit in range(7):
			setup[CORE_FIELDS[bit]] = (mask & (1 << bit)) != 0
		for i in range(0, 34, 2):
			setup[str(FCRatings.sub_stat_keys()[i])] = (mask % 3) == 0
		var all_on := true
		for key in setup:
			all_on = all_on and bool(setup[key])
		if all_on:
			continue
		for index in [0, 5]:
			var before: Dictionary = (players[index] as Dictionary).duplicate(true)
			var after := CustomClubPlayerGen.randomize(before, base_club, index, setup,
				5000 + mask * 2 + index)
			assert_eq(str(after["id"]), str(before["id"]), "randomize changed the player id")
			for field in ["name", "role", "nationality"]:
				if CustomClubPlayerGen.locked(setup, field):
					assert_eq(str(after[field]), str(before[field]),
						"locked %s changed under mask %d" % [field, mask])
			for field in ["number", "age", "height"]:
				if CustomClubPlayerGen.locked(setup, field):
					assert_eq(int(after[field]), int(before[field]),
						"locked %s changed under mask %d" % [field, mask])
			if CustomClubPlayerGen.locked(setup, "age"):
				assert_eq(str(after["date_of_birth"]), str(before["date_of_birth"]),
					"locked age changed the date of birth")
			if CustomClubPlayerGen.locked(setup, "role"):
				assert_eq(str(after["pos"]), str(before["pos"]),
					"locked role changed the position")
			var before_subs: Dictionary = before["subs"]
			var after_subs: Dictionary = after["subs"]
			for key in FCRatings.sub_stat_keys():
				if CustomClubPlayerGen.locked(setup, str(key)):
					assert_eq(int(after_subs[str(key)]), int(before_subs[str(key)]),
						"locked sub-stat %s changed under mask %d" % [str(key), mask])
			var checked := _squad_check(base_club, after, index)
			assert_true(checked["ok"], str(checked["errors"]))
			var role := str(after["role"])
			var card := FCRatings.card(after_subs, role,
				int((after["extras"] as Dictionary).get("international_reputation", 1)))
			assert_eq(int(after["ovr"]), int(card["ovr"]), "randomize ovr missed its card")
			if CustomClubPlayerGen.locked(setup, "ovr"):
				var interval := CustomClubPlayerGen.feasible_interval(after_subs, role,
					int((after["extras"] as Dictionary).get("international_reputation", 1)),
					setup)
				var goal := clampi(int(before["ovr"]), int(interval[0]), int(interval[1]))
				assert_eq(int(after["ovr"]), goal,
					"locked Target OVR missed %d under mask %d" % [goal, mask])
			var extras: Dictionary = after["extras"]
			var expected := clampi(int(after["ovr"]) + maxi(0,
				(24 - int(after["age"])) * 2), int(after["ovr"]), 94)
			assert_eq(int(extras.get("potential", -1)), expected,
				"randomize potential missed the formula")


func test_randomize_coupling_for_name_height_shirt_and_role() -> void:
	var players: Array = base_club["players"]
	var locks := _all_off_locks()
	var index := 0
	for seed in range(1, 61):
		var before: Dictionary = (players[index] as Dictionary).duplicate(true)
		var after := CustomClubPlayerGen.randomize(before, base_club, index, locks, seed)
		var role := str(after["role"])
		var band := _height_band(role)
		assert_between(int(after["height"]), int(band[0]), int(band[1]),
			"unlocked height left the effective role band")
		assert_true(_name_in_pool(str(after["name"]), str(after["nationality"])),
			"unlocked name left the effective nation pool")
		var taken := {}
		for i in range((base_club["players"] as Array).size()):
			if i != index:
				taken[str(((base_club["players"] as Array)[i] as Dictionary)["name"])] = true
		assert_false(taken.has(str(after["name"])),
			"a duplicate name passed while the pool had free names")
		assert_ne(int(after["number"]), int(before["number"]),
			"unlocked shirt number did not change")
		var shirt_count := 0
		for i in range((base_club["players"] as Array).size()):
			var row: Dictionary = (base_club["players"] as Array)[i]
			if int(row["number"]) == int(after["number"]) and i != index:
				shirt_count += 1
		assert_eq(shirt_count, 0, "unlocked shirt collided with another player")
		var locked_nation := locks.duplicate(true)
		locked_nation["nationality"] = true
		var kept := CustomClubPlayerGen.randomize(before, base_club, index, locked_nation, seed)
		assert_eq(str(kept["nationality"]), str(before["nationality"]),
			"locked nation changed")
		assert_true(_name_in_pool(str(kept["name"]), str(before["nationality"])),
			"name did not follow the locked effective nation")
		var locked_height := locks.duplicate(true)
		locked_height["height"] = true
		locked_height["role"] = false
		var tall := CustomClubPlayerGen.randomize(before, base_club, index, locked_height, seed)
		assert_eq(int(tall["height"]), int(before["height"]),
			"locked height changed while role was open")
	var gk_index := -1
	var keeper_total := 0
	for i in range(players.size()):
		if str((players[i] as Dictionary)["role"]) == "GK":
			keeper_total += 1
			if gk_index < 0:
				gk_index = i
	assert_eq(keeper_total, 3, "the fixture lost its keepers")
	var two := base_club.duplicate(true)
	for i in range((two["players"] as Array).size()):
		if i != gk_index \
				and str(((two["players"] as Array)[i] as Dictionary)["role"]) == "GK":
			((two["players"] as Array)[i] as Dictionary)["role"] = "ST"
			break
	for seed in range(1, 25):
		var gk: Dictionary = ((two["players"] as Array)[gk_index] as Dictionary).duplicate(true)
		var out := CustomClubPlayerGen.randomize(gk, two, gk_index, locks, seed)
		assert_eq(str(out["role"]), "GK", "a two-keeper squad dropped its only keeper")
	var field_index := 0
	for seed in range(1, 25):
		var outfield: Dictionary = ((two["players"] as Array)[field_index] as Dictionary) \
			.duplicate(true)
		var out := CustomClubPlayerGen.randomize(outfield, two, field_index, locks, seed)
		var after_club := two.duplicate(true)
		(after_club["players"] as Array)[field_index] = out
		assert_gte(CustomClubPlayers.keeper_count(after_club), 2,
			"unlocked role dropped the keeper floor")


func test_calibration_hits_target_or_closest_feasible_and_derives_the_card() -> void:
	for role in Formations.CANONICAL_ROLES:
		for target in [45, 62, 74, 88]:
			var base := FCRatings.synthesize_for(target, str(role), 0)
			var tuned := CustomClubPlayerGen.calibrate(base, str(role), 1, target, {})
			assert_eq(FCRatings.overall(tuned, str(role), 1), target,
				"%s missed %d" % [str(role), target])
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for _round in range(60):
		var pick_role := rng.randi_range(0, Formations.CANONICAL_ROLES.size() - 1)
		var role := str(Formations.CANONICAL_ROLES[pick_role])
		var target := rng.randi_range(45, 92)
		var subs := FCRatings.synthesize_for(target, role, 0)
		var mask := {}
		for key in FCRatings.sub_stat_keys():
			if rng.randf() < 0.45:
				mask[str(key)] = true
				subs[str(key)] = rng.randi_range(1, 99)
		var interval := CustomClubPlayerGen.feasible_interval(subs, role, 1, mask)
		var want := clampi(target, int(interval[0]), int(interval[1]))
		var tuned := CustomClubPlayerGen.calibrate(subs, role, 1, target, mask)
		assert_eq(FCRatings.overall(tuned, role, 1), want,
			"calibration missed the feasible goal %d" % want)
		for key in FCRatings.sub_stat_keys():
			if CustomClubPlayerGen.locked(mask, str(key)):
				assert_eq(int(tuned[str(key)]), int(subs[str(key)]),
					"calibration moved a locked sub-stat")
	for role in Formations.CANONICAL_ROLES:
		var subs := FCRatings.synthesize_for(70, str(role), 0)
		for key in FCRatings.sub_stat_keys():
			var low := subs.duplicate()
			low[str(key)] = maxi(1, int(low[str(key)]) - 1)
			var high := subs.duplicate()
			high[str(key)] = mini(99, int(high[str(key)]) + 1)
			assert_lte(absi(FCRatings.overall(low, str(role)) - FCRatings.overall(subs,
				str(role))), 1, "%s %s jumped the overall" % [str(role), str(key)])
	var constrained := {}
	for key in FCRatings.sub_stat_keys():
		constrained[str(key)] = 55
	var frozen := CustomClubPlayerGen.calibrate(constrained, "ST", 1, 90, constrained)
	assert_eq(FCRatings.overall(frozen, "ST", 1), FCRatings.overall(constrained, "ST", 1),
		"fully locked sub-stats moved toward an unreachable target")
	var locked_weight := CustomClubPlayerGen.default_locks()
	for key in FCRatings.sub_stat_keys():
		locked_weight[str(key)] = true
	locked_weight.erase("finishing")
	var one_open := FCRatings.synthesize_for(60, "ST", 0)
	one_open["finishing"] = 99
	var open_tuned := CustomClubPlayerGen.calibrate(one_open, "ST", 1, 90, locked_weight)
	var open_interval := CustomClubPlayerGen.feasible_interval(one_open, "ST", 1, locked_weight)
	assert_eq(FCRatings.overall(open_tuned, "ST", 1),
		clampi(90, int(open_interval[0]), int(open_interval[1])),
		"one unlocked stat missed the closest feasible overall")


func test_randomize_sub_stats_only_keeps_bio_identity_and_calibrates() -> void:
	var players: Array = base_club["players"]
	var index := 3
	for mask in range(4):
		var locks := _all_off_locks()
		if mask == 1:
			for i in range(0, 34, 2):
				locks[str(FCRatings.sub_stat_keys()[i])] = true
		elif mask == 2:
			for key in FCRatings.sub_stat_keys():
				locks[str(key)] = true
		else:
			locks["name"] = true
			locks["ovr"] = true
		var before: Dictionary = (players[index] as Dictionary).duplicate(true)
		var after := CustomClubPlayerGen.randomize_sub_stats(before, base_club, index, locks,
			700 + mask)
		if mask == 2:
			assert_eq(after, before, "all-locked sub-stats changed the player")
			continue
		assert_eq(str(after["id"]), str(before["id"]), "sub-stats-only changed the id")
		for field in ["name", "role", "nationality", "date_of_birth", "pos"]:
			assert_eq(str(after[field]), str(before[field]),
				"sub-stats-only changed %s" % field)
		for field in ["number", "age", "height"]:
			assert_eq(int(after[field]), int(before[field]),
				"sub-stats-only changed %s" % field)
		var before_subs: Dictionary = before["subs"]
		var after_subs: Dictionary = after["subs"]
		var changed := 0
		for key in FCRatings.sub_stat_keys():
			var name := str(key)
			if CustomClubPlayerGen.locked(locks, name):
				assert_eq(int(after_subs[name]), int(before_subs[name]),
					"sub-stats-only moved a locked sub-stat")
			elif int(after_subs[name]) != int(before_subs[name]):
				changed += 1
		if mask != 2:
			assert_gt(changed, 0, "sub-stats-only changed nothing")
		assert_eq(int(after["ovr"]), int(before["ovr"]),
			"sub-stats-only did not keep the current overall")
		var card := FCRatings.card(after_subs, str(after["role"]),
			int((after["extras"] as Dictionary).get("international_reputation", 1)))
		assert_eq(int(after["ovr"]), int(card["ovr"]), "sub-stats-only ovr missed its card")
		assert_eq(int((after["extras"] as Dictionary)["potential"]),
			clampi(int((before["extras"] as Dictionary)["potential"]), int(after["ovr"]), 94),
			"sub-stats-only broke the potential floor")
		var checked := _squad_check(base_club, after, index)
		assert_true(checked["ok"], str(checked["errors"]))


func test_all_locked_actions_are_no_ops() -> void:
	var before: Dictionary = (base_club["players"][2] as Dictionary).duplicate(true)
	var every := {}
	for field in CORE_FIELDS:
		every[str(field)] = true
	for key in FCRatings.sub_stat_keys():
		every[str(key)] = true
	assert_eq(CustomClubPlayerGen.randomize(before, base_club, 2, every, 99), before,
		"all-locked randomize changed the player")
	var subs_only := _all_off_locks()
	for key in FCRatings.sub_stat_keys():
		subs_only[str(key)] = true
	assert_eq(CustomClubPlayerGen.randomize_sub_stats(before, base_club, 2, subs_only, 99),
		before, "all-locked sub-stats changed the player")
	assert_eq(CustomClubPlayerGen.randomize_sub_stats(before, base_club, 2, every, 99),
		before, "core locks leaked into sub-stats-only")


func test_randomize_rolls_target_overall_within_the_stature_band() -> void:
	var locks := CustomClubPlayerGen.default_locks()
	var strength := CustomClubStature.strength(str(base_club["stature"]))
	var players: Array = base_club["players"]
	var seen := {}
	for seed in range(1, 61):
		var before: Dictionary = (players[4] as Dictionary).duplicate(true)
		var after := CustomClubPlayerGen.randomize(before, base_club, 4, locks, seed)
		assert_between(int(after["ovr"]), clampi(strength - 4, 40, 94),
			clampi(strength + 4, 40, 94), "unlocked overall left the stature band")
		seen[int(after["ovr"])] = true
	assert_gt(seen.size(), 4, "unlocked overall did not vary")


func test_oracle_c_setup_15_accepts_clean_cases_and_flags_broken_ones() -> void:
	var locks := CustomClubPlayerGen.default_locks()
	var cases: Array = [_case("generate", base_club, -1, {}, 101)]
	for index in [0, 4, 11]:
		cases.append(_case("randomize", base_club, index, locks, 200 + index))
		var half := locks.duplicate(true)
		for i in range(0, 34, 3):
			half[str(FCRatings.sub_stat_keys()[i])] = true
		cases.append(_case("randomize", base_club, index, half, 300 + index))
		cases.append(_case("sub_stats", base_club, index, locks, 400 + index))
		cases.append(_case("sub_stats", base_club, index, half, 500 + index))
	var every := locks.duplicate(true)
	for key in every:
		every[key] = true
	cases.append(_case("randomize", base_club, 1, every, 601))
	cases.append(_case("sub_stats", base_club, 1, every, 602))
	var clean := LeagueSetupConstraints.scan("custom_club", {"single_player_gen": cases})
	assert_false(_ids(clean).has("C-SETUP-15"), str(clean.get("breaches", [])))
	var name_locked := locks.duplicate(true)
	name_locked["name"] = true
	var bad_lock := _case("randomize", base_club, 0, name_locked, 701)
	(bad_lock["after"] as Dictionary)["name"] = "Z. Someone"
	_assert_flag([bad_lock], "a locked name change")
	var bad_card: Dictionary = (cases[0] as Dictionary).duplicate(true)
	(bad_card["after"] as Dictionary)["pac"] = int(bad_card["after"]["pac"]) + 2
	_assert_flag([bad_card], "a card mismatch")
	var bad_shirt: Dictionary = (cases[0] as Dictionary).duplicate(true)
	(bad_shirt["after"] as Dictionary)["number"] = int(
		(base_club["players"][0] as Dictionary)["number"])
	_assert_flag([bad_shirt], "a repeated shirt")
	var bad_dob: Dictionary = (cases[0] as Dictionary).duplicate(true)
	(bad_dob["after"] as Dictionary)["date_of_birth"] = "2000-01-01"
	_assert_flag([bad_dob], "a date of birth out of sync")
	var bad_det: Dictionary = (cases[0] as Dictionary).duplicate(true)
	(bad_det["again"] as Dictionary)["name"] = "Q. Other"
	_assert_flag([bad_det], "a non-deterministic result")
	var bad_leak: Dictionary = (cases[0] as Dictionary).duplicate(true)
	(bad_leak["after"] as Dictionary)["lock_state"] = {"number": true}
	_assert_flag([bad_leak], "leaked lock state")
	var bad_height: Dictionary = (cases[1] as Dictionary).duplicate(true)
	(bad_height["after"] as Dictionary)["height"] = 160
	_assert_flag([bad_height], "a height outside the role band")
	var bad_ovr: Dictionary = (cases[1] as Dictionary).duplicate(true)
	(bad_ovr["after"] as Dictionary)["ovr"] = 60
	_assert_flag([bad_ovr], "a wrong calibration overall")
	var bad_sub: Dictionary = _case("sub_stats", base_club, 2, locks, 801)
	(bad_sub["after"] as Dictionary)["name"] = "X. Changed"
	_assert_flag([bad_sub], "a sub-stats-only bio change")
	var bad_all: Dictionary = _case("randomize", base_club, 1, every, 802)
	(bad_all["after"] as Dictionary)["height"] = 200
	_assert_flag([bad_all], "an all-locked mutation")


func _assert_flag(cases: Array, label: String) -> void:
	var report := LeagueSetupConstraints.scan("custom_club", {"single_player_gen": cases})
	assert_true(_ids(report).has("C-SETUP-15"), "%s was not flagged: %s" % [label,
		str(report.get("breaches", []))])


func test_seeded_fuzz_generator_and_models_pass_c_setup_15() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var levels := CustomClubStature.ids()
	var cases: Array = []
	for round_index in range(FUZZ_ROUNDS):
		var stature := str(levels[rng.randi_range(0, levels.size() - 1)])
		var nation := str(NATIONS[rng.randi_range(0, NATIONS.size() - 1)])
		var club := CustomClubDefaults.build("Fuzz %d" % round_index, stature, nation,
			rng.randi())
		var locks := {}
		for field in CORE_FIELDS:
			locks[str(field)] = rng.randf() < 0.35
		for key in FCRatings.sub_stat_keys():
			locks[str(key)] = rng.randf() < 0.25
		var players: Array = club["players"]
		var index := rng.randi_range(0, players.size() - 1)
		var seed := rng.randi()
		cases.append(_case("generate", club, -1, {}, seed))
		cases.append(_case("randomize", club, index, locks, seed + 1))
		cases.append(_case("sub_stats", club, index, locks, seed + 2))
	var report := LeagueSetupConstraints.scan("custom_club", {"single_player_gen": cases})
	assert_false(_ids(report).has("C-SETUP-15"), str(report.get("breaches", [])))


func test_roll_extremes_cover_the_full_stature_range() -> void:
	var original := CustomClubStature.doc().duplicate(true)
	var levels: Array = []
	for pair in [["minnow", 45], ["modest", 55], ["established", 74], ["contender", 85],
			["giant", 92]]:
		levels.append({"id": str(pair[0]), "label": str(pair[0]).capitalize(),
			"strength": int(pair[1]), "capacity": 10000, "revenue_scale": 1.0,
			"academy": 3})
	CustomClubStature.install({"levels": levels})
	var results: Array = []
	for level in levels:
		var club := base_club.duplicate(true)
		club["stature"] = str(level["id"])
		var strength := int(level["strength"])
		for seed in range(1, 17):
			var after := CustomClubPlayerGen.generate(club, seed)
			results.append([strength, int(after["ovr"])])
	CustomClubStature.install(original)
	for pair in results:
		var strength := int(pair[0])
		assert_between(int(pair[1]), clampi(strength - 4, 40, 94),
			clampi(strength + 4, 40, 94), "strength %d rolled %d" % [strength, int(pair[1])])
