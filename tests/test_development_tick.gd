extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_development_1357")
var CACHE_DIR := TestScratch.dir("cache_development_1357")
const SEED := 1357
const DATE := "2026-08-20"
const MONTH := "2026-09-01"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestWorldCache.open("_development_pristine", "generated", "fixture_days",
		SEED, ["PL"], false)
	assert_not_null(built, "the development pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	open_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonCore:
	assert_true(open_ready, "the development pristine was never minted")
	var restored := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func test_the_families_partition_all_thirty_four_sub_stats() -> void:
	var keys := FCRatings.sub_stat_keys()
	var seen := {}
	for key in DevelopmentFamilies.keys():
		assert_false(seen.has(str(key)), "%s is in two families" % str(key))
		seen[str(key)] = true
	assert_eq(DevelopmentFamilies.keys().size(), 34, "the partition is not thirty-four keys")
	for key in keys:
		assert_true(seen.has(str(key)), "%s maps to no family" % str(key))
		assert_true(DevelopmentFamilies.family_of(str(key)) != "",
			"%s has no family lookup" % str(key))


func test_the_family_offsets_match_the_agreed_curve() -> void:
	assert_almost_eq(DevelopmentFamilies.offset(DevelopmentFamilies.PACE), -2.0, 0.0001,
		"pace and physic must peak early")
	assert_almost_eq(DevelopmentFamilies.offset(DevelopmentFamilies.FINISH), 0.0, 0.0001,
		"finishing must peak on the mean")
	assert_almost_eq(DevelopmentFamilies.offset(DevelopmentFamilies.PASS), 1.0, 0.0001,
		"passing must peak late")
	assert_almost_eq(DevelopmentFamilies.offset(DevelopmentFamilies.DEFEND), 1.5, 0.0001,
		"defending must peak latest")
	assert_almost_eq(DevelopmentFamilies.offset(DevelopmentFamilies.GLOVES), 1.0, 0.0001,
		"gloves must peak late for keepers")


func test_outfield_gloves_freeze_and_keepers_tick() -> void:
	for key in DevelopmentFamilies.MEMBERS[DevelopmentFamilies.GLOVES]:
		assert_true(DevelopmentFamilies.frozen(str(key), "ST"), "%s should freeze" % str(key))
		assert_false(DevelopmentFamilies.frozen(str(key), "GK"), "%s must tick for a keeper"
			% str(key))
	assert_false(DevelopmentFamilies.frozen("finishing", "ST"), "an outfield stat froze")


func test_peak_age_stays_inside_the_role_band() -> void:
	for i in range(60):
		var player_id := "P-%03d" % i
		var outfield := DevelopmentSeed.peak_age(player_id, "ST", SEED + i)
		var keeper := DevelopmentSeed.peak_age(player_id, "GK", SEED + i)
		assert_between(outfield, 23.0, 33.0, "an outfield peak left its band")
		assert_between(keeper, 25.0, 35.0, "a keeper peak left its band")


func test_the_same_seed_draws_the_same_peak() -> void:
	var first := DevelopmentSeed.peak_age("P-001", "CB", SEED)
	var second := DevelopmentSeed.peak_age("P-001", "CB", SEED)
	assert_almost_eq(first, second, 0.000001, "the peak draw is not deterministic")


func test_the_phase_windows_hold_a_plateau() -> void:
	var peak := 27.0
	assert_eq(DevelopmentCurve.phase(20.0, peak) > 0.0, true, "a young player is not growing")
	assert_almost_eq(DevelopmentCurve.phase(27.0, peak), 0.0, 0.0001, "the peak is not flat")
	assert_almost_eq(DevelopmentCurve.phase(26.0, peak), 0.0, 0.0001,
		"one year before the peak should be flat")
	assert_eq(DevelopmentCurve.phase(32.0, peak) < 0.0, true, "an old player is not declining")
	assert_eq(DevelopmentCurve.band(20.0, peak), "GROWING", "the band missed growth")
	assert_eq(DevelopmentCurve.band(27.0, peak), "PEAK", "the band missed the peak")
	assert_eq(DevelopmentCurve.band(33.0, peak), "DECLINING", "the band missed decline")


func test_grades_move_the_environment_between_one_and_their_bounds() -> void:
	assert_almost_eq(DevelopmentCurve.env_up(1, 1), 0.70, 0.0001, "the low growth environment moved")
	assert_almost_eq(DevelopmentCurve.env_up(5, 5), 1.30, 0.0001, "the high growth environment moved")
	assert_almost_eq(DevelopmentCurve.env_down(1, 1), 1.15, 0.0001, "the slow decline moved")
	assert_almost_eq(DevelopmentCurve.env_down(5, 5), 0.85, 0.0001, "the fast decline moved")


func test_the_bootstrap_seeds_grades_and_development_rows() -> void:
	var season := _fresh("bootstrap")
	var seed := int(str(season.save.meta.get("seed", "0")))
	var clubs := int(PLDatabase.row("SELECT COUNT(*) AS n FROM club_academy;").get("n", 0))
	var players := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_development;").get("n", 0))
	assert_gt(clubs, 0, "no club gained academy grades")
	assert_gt(players, 0, "no player gained a development row")
	for row in PLDatabase.rows("SELECT * FROM club_academy;"):
		for key in ["facilities", "coaching", "mentoring"]:
			assert_between(int(row.get(key, 0)), 1, 5, "%s grade left one to five" % key)
	var again := DevelopmentBootstrap.ensure(season.save)
	assert_eq(int(again.get("clubs", -1)), clubs, "the bootstrap rewrote the grades")
	assert_eq(int(again.get("players", -1)), 0, "the bootstrap rewrote the players")
	assert_eq(seed, int(str(season.save.meta.get("seed", "0"))), "the seed drifted")


func test_a_growth_tick_raises_the_subs_and_rederives_the_card() -> void:
	var season := _fresh("growth")
	var target := _youngest()
	assert_true(target != "", "no young player to develop")
	var before := PLDatabase.row("SELECT ovr, subs FROM player WHERE id = ?;", [target])
	var report := DevelopmentTick.month(season.save, MONTH)
	assert_true(bool(report.get("ok", false)), "the tick refused: %s" % JSON.stringify(report))
	var after := PLDatabase.row("SELECT ovr, subs, pac, sho, pas, dri, def, phy, gk_div FROM player WHERE id = ?;", [target])
	var subs: Dictionary = JSON.parse_string(str(after.get("subs", "{}")))
	var card := FCRatings.card(subs, _role_of(target), 1)
	assert_eq(int(after.get("ovr", -1)), int(card["ovr"]), "the ovr did not re-derive")
	var face: Dictionary = card["face"]
	assert_eq(int(after.get("pac", -1)), int(face.get("pace", -2)), "the pace bar drifted")
	assert_eq(int(after.get("sho", -1)), int(face.get("shooting", -2)), "the shooting bar drifted")
	assert_true(int(after.get("ovr", 0)) >= int(before.get("ovr", 0)),
		"a growing player lost overall")
	for key in subs:
		assert_between(int(subs[key]), 1, 99, "%s left one to ninety-nine" % str(key))


func test_repeating_a_month_is_a_no_op() -> void:
	var season := _fresh("idempotent")
	var target := _youngest()
	DevelopmentTick.month(season.save, MONTH)
	var first := PLDatabase.row("SELECT ovr, subs FROM player WHERE id = ?;", [target])
	var report := DevelopmentTick.month(season.save, MONTH)
	assert_true(bool(report.get("skipped", false)), "a repeat month was not skipped")
	var second := PLDatabase.row("SELECT ovr, subs FROM player WHERE id = ?;", [target])
	assert_eq(str(first.get("subs", "")), str(second.get("subs", "")),
		"a repeat month moved the subs")
	assert_eq(int(first.get("ovr", -1)), int(second.get("ovr", -2)),
		"a repeat month moved the overall")


func test_a_fixed_seed_walks_up_then_down_across_seasons() -> void:
	var season := _fresh("trajectory")
	var target := _youngest()
	var start := int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;", [target]).get("ovr", 0))
	DevelopmentTick.month(season.save, MONTH)
	var peak := _peak_of(target)
	var grown := 0
	var months := ["2026-10-01", "2026-11-01", "2026-12-01", "2027-01-01"]
	for day in months:
		DevelopmentTick.month(season.save, day)
		grown = int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;", [target]).get("ovr", 0))
	assert_gte(grown, start, "the card did not rise before its peak")
	var old := _age_years(target, "2050-01-01")
	assert_gt(old, peak, "the fixture player never passed its peak")
	var late := _phase_at(target, peak, old)
	assert_true(late < 0.0, "a player past its peak does not decline")


func test_free_agents_stagnate_before_the_peak_and_decline_after() -> void:
	var season := _fresh("free_agent")
	var target := _youngest()
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [target])
	var before := _subs_of(target)
	var young := _age_years(target, MONTH)
	assert_gt(_peak_of(target), young + 1.0, "the fixture player is not before its peak")
	DevelopmentTick.month(season.save, MONTH)
	var after := _subs_of(target)
	assert_eq(before, after, "a free agent grew before the peak")


func test_the_projection_reads_without_mutating() -> void:
	var season := _fresh("projection")
	var target := _youngest()
	var row := PLDatabase.row("SELECT * FROM player_development WHERE player_id = ?;", [target])
	var subs: Dictionary = JSON.parse_string(str(
		PLDatabase.row("SELECT subs FROM player WHERE id = ?;", [target]).get("subs", "{}")))
	var ceiling: Dictionary = JSON.parse_string(str(row.get("sub_ceiling", "{}")))
	var floor_map: Dictionary = JSON.parse_string(str(row.get("sub_floor", "{}")))
	var before := str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;", [target]).get("subs", ""))
	var curve := DevelopmentCurve.project(subs, ceiling, floor_map, float(row.get("peak_age", 27.0)),
		_role_of(target), {"facilities": 4, "coaching": 4, "mentoring": 3}, true, 18.0, 34.0,
		int(row.get("curve_seed", 0)), target, SEED)
	assert_gte(curve.size(), 17, "the projection skipped ages")
	var after := str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;", [target]).get("subs", ""))
	assert_eq(before, after, "the projection mutated the database")


func test_the_tick_keeps_the_potential_and_the_exact_subs_persisted() -> void:
	var season := _fresh("persistence")
	var target := _youngest()
	var row := PLDatabase.row("SELECT potential FROM player_development WHERE player_id = ?;",
		[target])
	DevelopmentTick.month(season.save, MONTH)
	var extras: Dictionary = JSON.parse_string(str(
		PLDatabase.row("SELECT extras FROM player WHERE id = ?;", [target]).get("extras", "{}")))
	assert_eq(int(extras.get("potential", -1)), int(row.get("potential", -2)),
		"the tick did not sync the potential into the card extras")
	var exact: Dictionary = JSON.parse_string(str(
		PLDatabase.row("SELECT sub_exact FROM player_development WHERE player_id = ?;",
			[target]).get("sub_exact", "{}")))
	assert_eq(exact.size(), 34, "the exact sub-stat map lost keys")
	for key in exact:
		assert_true(float(exact[key]) >= 1.0, "%s fell under one" % str(key))
		assert_true(float(exact[key]) <= 99.0, "%s rose over ninety-nine" % str(key))


func test_the_family_helpers_read_labels_and_averages() -> void:
	assert_eq(DevelopmentFamilies.LABEL[DevelopmentFamilies.PACE], "PACE & PHY",
		"the pace label drifted")
	assert_eq(DevelopmentFamilies.family_of("gk_diving"), DevelopmentFamilies.GLOVES,
		"a glove stat maps to the wrong family")
	assert_eq(DevelopmentFamilies.family_of("not_a_stat"), "", "an unknown stat found a family")
	assert_almost_eq(DevelopmentFamilies.offset("not_a_family"), 0.0, 0.0001,
		"an unknown family carries an offset")
	assert_eq(DevelopmentFamilies.families_for("GK").size(), 5, "a keeper family list is short")
	assert_eq(DevelopmentFamilies.families_for("GK")[0], DevelopmentFamilies.GLOVES,
		"gloves must lead a keeper's families")
	assert_eq(DevelopmentFamilies.families_for("ST").size(), 4, "an outfield family list is long")
	var subs := {"gk_diving": 80, "gk_handling": 70, "gk_kicking": 60, "gk_positioning": 50,
		"gk_reflexes": 40}
	assert_eq(DevelopmentFamilies.average(subs, DevelopmentFamilies.GLOVES), 60,
		"the family average is wrong")
	assert_eq(DevelopmentFamilies.average(subs, "not_a_family"), 0,
		"an unknown family averaged a value")


func test_the_seed_helpers_stay_deterministic_and_bounded() -> void:
	var first := DevelopmentSeed.curve_seed("P-007", SEED)
	var second := DevelopmentSeed.curve_seed("P-007", SEED)
	assert_eq(first, second, "the curve seed is not deterministic")
	var potential := DevelopmentSeed.potential(50, 28.0, 18.0, SEED, "P-007")
	assert_between(potential, 50, 99, "the potential left the card range")
	var capped := DevelopmentSeed.potential(99, 30.0, 17.0, SEED, "P-008")
	assert_eq(capped, 99, "the potential overran the hard cap")
	var dob := DevelopmentSeed.fallback_dob("P-007", 0, SEED, "2026-08-20")
	assert_eq(dob.length(), 10, "the fallback date of birth is malformed")
	assert_eq(dob.substr(4, 1), "-", "the fallback date of birth is not dashed")
	var aged := DevelopmentSeed.fallback_dob("P-007", 22, SEED, "2026-08-20")
	assert_gt(aged.substr(0, 4).to_int(), 0, "the fallback year was dropped")


func test_month_starts_lists_each_first_of_month_once() -> void:
	var months := DevelopmentTick.month_starts("2026-08-20", "2026-12-15")
	assert_eq(months, ["2026-09-01", "2026-10-01", "2026-11-01", "2026-12-01"],
		"the month starts are wrong")
	var none := DevelopmentTick.month_starts("2026-08-20", "2026-08-31")
	assert_eq(none, [], "a month start leaked inside a single month")


func _role_of(player_id: String) -> String:
	return str(PLDatabase.row("SELECT role FROM player WHERE id = ?;", [player_id]).get("role", "ST"))


func _subs_of(player_id: String) -> Dictionary:
	var text := str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;",
		[player_id]).get("subs", "{}"))
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


func _peak_of(player_id: String) -> float:
	return float(PLDatabase.row("SELECT peak_age FROM player_development WHERE player_id = ?;",
		[player_id]).get("peak_age", 27.0))


func _age_years(player_id: String, day: String) -> float:
	var dob := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
		[player_id]).get("date_of_birth", ""))
	if dob == "":
		return float(PLDatabase.row("SELECT age FROM player WHERE id = ?;",
			[player_id]).get("age", 24))
	return float(CalendarArithmetic.days_from(day) - CalendarArithmetic.days_from(dob)) / 365.25


func _phase_at(_player_id: String, peak: float, age: float) -> float:
	return DevelopmentCurve.phase(age, peak)


func _youngest() -> String:
	var row := PLDatabase.row(
		"SELECT d.player_id FROM player_development d JOIN player p ON p.id = d.player_id "
		+ "JOIN club c ON c.id = p.club_id JOIN save_competition s ON s.competition_id = c.competition_id "
		+ "WHERE s.active = 1 AND p.age BETWEEN 16 AND 21 ORDER BY p.age ASC, d.player_id ASC LIMIT 1;")
	return str(row.get("player_id", ""))


func test_the_archetype_examples_are_deterministic_and_cached() -> void:
	var first := DevelopmentArchetypes.fresh()
	var second := DevelopmentArchetypes.fresh()
	assert_eq(JSON.stringify(first), JSON.stringify(second),
		"two fresh archetype runs diverged")
	assert_eq(JSON.stringify(DevelopmentArchetypes.curves()), JSON.stringify(first),
		"the cached archetypes diverged from a fresh run")
	assert_eq(DevelopmentArchetypes.curves(), DevelopmentArchetypes.curves(),
		"the cached archetype list was rebuilt")
	assert_eq(DevelopmentArchetypes.keys(), ["wonderkid", "average_starter",
		"late_bloomer", "declining_veteran"], "the archetype keys drifted")
	assert_eq(first.size(), 4, "the gallery does not hold four archetypes")
	assert_false(DevelopmentArchetypes.example("wonderkid").is_empty(),
		"the wonderkid example is missing")
	assert_true(DevelopmentArchetypes.example("nobody").is_empty(),
		"an unknown archetype produced an example")
	DevelopmentArchetypes.clear_cache()
	assert_eq(JSON.stringify(DevelopmentArchetypes.curves()), JSON.stringify(first),
		"rebuilding the cache changed the examples")


func test_the_archetype_inputs_stay_inside_the_agreed_bounds() -> void:
	var expected := {
		"wonderkid": [17.0, 18.0, 35.0, 26.0, 5, true],
		"average_starter": [18.0, 25.0, 36.0, 27.0, 3, false],
		"late_bloomer": [21.0, 24.0, 37.0, 31.5, 2, false],
		"declining_veteran": [20.0, 32.0, 37.0, 27.0, 3, false],
	}
	for key in DevelopmentArchetypes.keys():
		var preset := DevelopmentArchetypes.preset(str(key))
		assert_eq(str(preset.get("role", "")), "CM", "%s is not an outfield example" % str(key))
		assert_eq(float(preset["start_age"]), float(expected[key][0]), "%s start age" % str(key))
		assert_eq(float(preset["now_age"]), float(expected[key][1]), "%s now age" % str(key))
		assert_eq(float(preset["end_age"]), float(expected[key][2]), "%s end age" % str(key))
		assert_eq(float(preset["peak_age"]), float(expected[key][3]), "%s peak age" % str(key))
		assert_between(float(preset["peak_age"]), 23.0, 33.0, "%s peak left the outfield band" % str(key))
		var grade := int(preset.get("grade", 0))
		assert_eq(grade, int(expected[key][4]), "%s grade" % str(key))
		assert_between(grade, 1, 5, "%s grade left 1..5" % str(key))
		assert_eq(bool(preset.get("has_mentor", false)), bool(expected[key][5]),
			"%s mentor flag" % str(key))
		var subs: Dictionary = preset["subs"]
		var ceiling: Dictionary = preset["ceiling"]
		var floor_map: Dictionary = preset["floor_map"]
		assert_eq(subs.size(), 34, "%s preset lost sub-stats" % str(key))
		assert_eq(ceiling.size(), 34, "%s ceiling lost sub-stats" % str(key))
		for stat in DevelopmentConstraints.SUB_KEYS:
			assert_true(subs.has(stat) and ceiling.has(stat) and floor_map.has(stat),
				"%s preset misses %s" % [str(key), str(stat)])
			assert_between(int(subs[stat]), 1, 99, "%s start %s" % [str(key), str(stat)])
			assert_between(int(ceiling[stat]), 1, 99, "%s ceiling %s" % [str(key), str(stat)])
			assert_gte(int(ceiling[stat]), int(subs[stat]), "%s ceiling below start %s" % [str(key), str(stat)])
			assert_almost_eq(float(floor_map[stat]),
				clampf(0.55 * float(subs[stat]), 20.0, 55.0), 0.0001,
				"%s floor %s" % [str(key), str(stat)])
			if DevelopmentFamilies.frozen(str(stat), "CM"):
				assert_eq(int(subs[stat]), DevelopmentArchetypes.GLOVE_VALUE,
					"%s glove preset moved" % str(key))
				assert_eq(int(ceiling[stat]), int(subs[stat]),
					"%s glove ceiling is not frozen" % str(key))


func test_the_archetype_points_match_the_card_and_stay_bounded() -> void:
	for raw_curve in DevelopmentArchetypes.curves():
		var curve: Dictionary = raw_curve
		var key := str(curve["key"])
		var subs: Dictionary = curve["subs"]
		var ceiling: Dictionary = curve["ceiling"]
		var points: Array = curve["points"]
		assert_gte(points.size(), 17, "%s lost points" % key)
		for raw_point in points:
			var point: Dictionary = raw_point
			var point_subs: Dictionary = point["subs"]
			assert_eq(point_subs.size(), 34, "%s point is not 34 sub-stats" % key)
			for stat in DevelopmentConstraints.SUB_KEYS:
				var value: Variant = point_subs[stat]
				assert_true(typeof(value) == TYPE_INT, "%s %s is not an integer" % [key, str(stat)])
				assert_between(int(value), 1, 99, "%s %s left 1..99" % [key, str(stat)])
				assert_lte(int(value), int(ceiling[stat]), "%s %s passed its ceiling" % [key, str(stat)])
				if DevelopmentFamilies.frozen(str(stat), "CM"):
					assert_eq(int(value), int(subs[stat]), "%s moved a frozen glove" % key)
			var card := FCRatings.card(point_subs, "CM", 1)
			assert_eq(int(point["ovr"]), int(card["ovr"]),
				"%s plotted OVR disagrees with the card" % key)
		var history: Array = curve["history"]
		var projection: Array = curve["projection"]
		var current: Array = curve["current"]
		assert_eq(float(current[0]), float(curve["now_age"]), "%s NOW age" % key)
		assert_eq(float((history[history.size() - 1] as Dictionary)["age"]),
			float(curve["now_age"]), "%s history does not reach NOW" % key)
		assert_eq(float((projection[0] as Dictionary)["age"]),
			float(curve["now_age"]), "%s projection does not start at NOW" % key)
		var values: Array = []
		for raw_point in points:
			values.append(int((raw_point as Dictionary)["ovr"]))
		var bounds := DevelopmentCurve.bounds(values)
		assert_eq(int(curve["y_min"]), int(bounds["y_min"]), "%s y_min" % key)
		assert_eq(int(curve["y_max"]), int(bounds["y_max"]), "%s y_max" % key)
		assert_gte(int(curve["y_max"]) - int(curve["y_min"]), 6, "%s chart span" % key)
		assert_gte(int(curve["y_min"]), 1, "%s y_min left the card" % key)
		assert_lte(int(curve["y_max"]), 99, "%s y_max left the card" % key)


func test_the_archetype_curves_read_as_four_different_career_stages() -> void:
	var curves := {}
	for raw_curve in DevelopmentArchetypes.curves():
		curves[str((raw_curve as Dictionary)["key"])] = raw_curve
	var wonder: Dictionary = curves["wonderkid"]
	var starter: Dictionary = curves["average_starter"]
	var late: Dictionary = curves["late_bloomer"]
	var vet: Dictionary = curves["declining_veteran"]
	assert_between(int(wonder["points"][0]["ovr"]), 70, 74, "the wonderkid is not a low-70s teen")
	assert_between(int(wonder["potential"]), 88, 92, "the wonderkid ceiling drifted")
	assert_lt(int(wonder["points"][0]["ovr"]), int((wonder["current"] as Array)[1]),
		"the wonderkid cannot climb from his first year")
	var wonder_peak := _peak_ovr(wonder)
	assert_gt(wonder_peak, int((wonder["current"] as Array)[1]), "the wonderkid never climbs")
	assert_between(int(starter["points"][0]["ovr"]), 64, 66, "the average starter is not mid-60s")
	assert_between(int(starter["potential"]), 73, 78, "the average starter ceiling is not mid-70s")
	assert_gte(_peak_ovr(starter), int(starter["points"][0]["ovr"]) + 2,
		"the average starter never climbs")
	assert_lt(int(starter["points"][starter["points"].size() - 1]["ovr"]), _peak_ovr(starter),
		"the average starter does not fade")
	assert_between(int(late["points"][0]["ovr"]), 64, 67, "the late bloomer start drifted")
	assert_lt(int((late["current"] as Array)[1]), _peak_ovr(late),
		"the late bloomer already peaked before NOW")
	var late_peak_age := _peak_age(late)
	assert_gte(late_peak_age, 25, "the late bloomer peaked too early")
	assert_lt(int(late["points"][late["points"].size() - 1]["ovr"]), _peak_ovr(late),
		"the late bloomer never declines")
	assert_lt(float(vet["peak_age"]), float(vet["now_age"]),
		"the declining veteran is not past his peak age")
	assert_lte(int((vet["current"] as Array)[1]), _peak_ovr(vet),
		"the declining veteran climbed after his peak")
	assert_lt(int(vet["points"][vet["points"].size() - 1]["ovr"]),
		int((vet["current"] as Array)[1]), "the declining veteran does not slope down")


func test_the_projection_steps_twelve_monthly_ticks_per_year() -> void:
	var subs := _proj_subs("ST", 60)
	var ceiling := _proj_ceiling(subs, "ST", 20)
	var floor_map := _proj_floor(subs)
	var grades := {"facilities": 4, "coaching": 3, "mentoring": 4}
	var points := DevelopmentCurve.project(subs, ceiling, floor_map, 27.0, "ST", grades,
		true, 18.0, 22.0, 77, "P-PARITY", 1234)
	assert_eq(points.size(), 5, "four years should emit the start plus four points")
	assert_almost_eq(float((points[0] as Dictionary)["age"]), 18.0, 0.0001,
		"the first point is not at from_age")
	var first_subs: Dictionary = (points[0] as Dictionary)["subs"]
	for key in subs:
		assert_almost_eq(float(first_subs[key]), float(subs[key]), 0.000001,
			"the first point stepped %s" % str(key))
	var oracle := _monthly_oracle(subs, ceiling, floor_map, 27.0, "ST", grades, true,
		18.0, 22.0, false)
	_assert_curves_match(points, oracle, subs, "the horizon parity drifted")
	assert_eq(DevelopmentCurve.project(subs, ceiling, floor_map, 27.0, "ST", grades,
		false, 25.0, 24.0), [], "a reversed horizon returned points")
	var zero := DevelopmentCurve.project(subs, ceiling, floor_map, 27.0, "ST", grades,
		false, 25.0, 25.0)
	assert_eq(zero.size(), 1, "a zero-year horizon should emit only the start point")


func test_free_agents_stagnate_ignore_mentoring_and_decline_faster() -> void:
	var subs := _proj_subs("ST", 58)
	var ceiling := _proj_ceiling(subs, "ST", 16)
	var floor_map := _proj_floor(subs)
	var grades := {"facilities": 5, "coaching": 5, "mentoring": 5}
	var free_points := DevelopmentCurve.project(subs, ceiling, floor_map, 26.0, "ST", grades,
		true, 20.0, 31.0, 811, "P-FA", 42, true)
	var free_no_mentor := DevelopmentCurve.project(subs, ceiling, floor_map, 26.0, "ST",
		grades, false, 20.0, 31.0, 811, "P-FA", 42, true)
	assert_eq(JSON.stringify(free_points), JSON.stringify(free_no_mentor),
		"a free agent projection applied mentoring")
	var rose := ""
	for index in range(1, free_points.size()):
		var prev: Dictionary = (free_points[index - 1] as Dictionary)["subs"]
		var cur: Dictionary = (free_points[index] as Dictionary)["subs"]
		for key in subs:
			if DevelopmentFamilies.frozen(str(key), "ST"):
				assert_almost_eq(float(cur[key]), float(prev[key]), 0.000001,
					"a free agent moved a frozen glove")
				continue
			if float(cur[key]) > float(prev[key]) + 0.000001:
				rose = str(key)
	assert_eq(rose, "", "a free agent grew at %s" % rose)
	var peak_point: Dictionary = (free_points[6] as Dictionary)["subs"]
	var tail_point: Dictionary = (free_points[free_points.size() - 1] as Dictionary)["subs"]
	var fell := false
	for key in subs:
		if DevelopmentFamilies.frozen(str(key), "ST"):
			continue
		if float(tail_point[key]) < float(peak_point[key]) - 0.000001:
			fell = true
	assert_true(fell, "a free agent did not decline after the peak")
	var oracle := _monthly_oracle(subs, ceiling, floor_map, 26.0, "ST", grades, true,
		20.0, 31.0, true)
	_assert_curves_match(free_points, oracle, subs, "free-agent parity drifted")


func test_project_cards_round_half_up_and_read_international_reputation() -> void:
	var rounded := DevelopmentCurve.round_subs({"acceleration": 70.4, "sprint_speed": 70.5,
		"agility": 0.2, "balance": 199.0})
	assert_eq(int(rounded["acceleration"]), 70, "70.4 should round down")
	assert_eq(int(rounded["sprint_speed"]), 71, "70.5 should round half up")
	assert_eq(int(rounded["agility"]), 1, "a low value should clamp to one")
	assert_eq(int(rounded["balance"]), 99, "a high value should clamp to ninety-nine")
	var subs := _proj_subs("CM", 61)
	var ceiling := _proj_ceiling(subs, "CM", 18)
	var floor_map := _proj_floor(subs)
	var grades := {"facilities": 4, "coaching": 4, "mentoring": 3}
	var plain := DevelopmentCurve.project_cards(subs, ceiling, floor_map, 27.0, "CM", grades,
		true, 20.0, 24.0, 1, 321, "P-CARD", 77)
	var rep := DevelopmentCurve.project_cards(subs, ceiling, floor_map, 27.0, "CM", grades,
		true, 20.0, 24.0, 4, 321, "P-CARD", 77)
	assert_eq(plain.size(), rep.size(), "the international-rep card changed the horizon")
	var differed := false
	for index in range(plain.size()):
		var low: Dictionary = plain[index]
		var high: Dictionary = rep[index]
		var low_subs: Dictionary = low["subs"]
		var high_subs: Dictionary = high["subs"]
		for key in subs:
			assert_true(typeof(low_subs[key]) == TYPE_INT, "%s is not an integer" % str(key))
			assert_between(int(low_subs[key]), 1, 99, "%s left one to ninety-nine" % str(key))
			if DevelopmentFamilies.frozen(str(key), "CM"):
				assert_eq(int(low_subs[key]), int(subs[key]), "a projected glove moved")
		assert_eq(int(low["ovr"]), int(FCRatings.card(low_subs, "CM", 1)["ovr"]),
			"the projected OVR disagrees with the plain card")
		assert_eq(int(high["ovr"]), int(FCRatings.card(high_subs, "CM", 4)["ovr"]),
			"the projected OVR disagrees with the high-reputation card")
		if int(low["ovr"]) != int(high["ovr"]):
			differed = true
	assert_true(differed, "a high international reputation never moved the projected OVR")


func test_the_projection_matches_monthly_ticks_across_seeds() -> void:
	for seed_value in range(8):
		var role := "GK" if seed_value % 3 == 0 else "CM"
		var subs := {}
		for index in range(DevelopmentConstraints.SUB_KEYS.size()):
			var key := str(DevelopmentConstraints.SUB_KEYS[index])
			subs[key] = 45 + ((seed_value * 7 + index * 5) % 30)
		var ceiling := {}
		for key in subs:
			ceiling[key] = mini(99, int(subs[key]) + 12 + (seed_value % 5))
			if DevelopmentFamilies.frozen(str(key), role):
				ceiling[key] = subs[key]
		var floor_map := {}
		for key in subs:
			floor_map[key] = clampf(0.55 * float(subs[key]), 20.0, 55.0)
		var grades := {"facilities": 1 + (seed_value % 5), "coaching": 1 + ((seed_value + 2) % 5),
			"mentoring": 1 + ((seed_value + 3) % 5)}
		var peak := 23.0 + float(seed_value % 11)
		var from_age := 17.0 + float(seed_value % 4)
		var to_age := from_age + 3.0
		var has_mentor := seed_value % 2 == 0
		var free_agent := seed_value % 4 == 1
		var points := DevelopmentCurve.project(subs, ceiling, floor_map, peak, role, grades,
			has_mentor, from_age, to_age, 500 + seed_value, "FUZZ-%02d" % seed_value,
			9000 + seed_value, free_agent)
		var oracle := _monthly_oracle(subs, ceiling, floor_map, peak, role, grades, has_mentor,
			from_age, to_age, free_agent)
		_assert_curves_match(points, oracle, subs, "seed %d parity drifted" % seed_value)


func test_player_facts_include_extras_and_has_mentor_reuses_the_index() -> void:
	var season := _fresh("player_facts")
	assert_not_null(season, "the facts pristine was not restored")
	var target := _youngest()
	var facts := DevelopmentView.player_facts(target)
	assert_true(facts.has("extras"), "player facts dropped extras")
	var players := [_p("S1", "A", "ST", 27, 80), _p("Y1", "A", "ST", 20, 70)]
	assert_true(DevelopmentTick.has_mentor("Y1", players), "has_mentor missed a mentor")
	assert_false(DevelopmentTick.has_mentor("S1", players), "a senior mentored himself")
	assert_false(DevelopmentTick.has_mentor("Y1", []), "an empty list returned a mentor")
	assert_false(DevelopmentTick.has_mentor("", players), "an empty id returned a mentor")


func _proj_subs(role: String, level: int) -> Dictionary:
	var out := {}
	for raw_key in DevelopmentFamilies.keys():
		var key := str(raw_key)
		out[key] = DevelopmentArchetypes.GLOVE_VALUE \
			if DevelopmentFamilies.frozen(key, role) else level
	return out


func _proj_ceiling(subs: Dictionary, role: String, room: int) -> Dictionary:
	var out := {}
	for raw_key in subs:
		var key := str(raw_key)
		var start := int(subs[key])
		out[key] = start if DevelopmentFamilies.frozen(key, role) \
			else mini(FCRatings.MAX, start + room)
	return out


func _proj_floor(subs: Dictionary) -> Dictionary:
	var out := {}
	for raw_key in subs:
		var key := str(raw_key)
		out[key] = clampf(0.55 * float(subs[key]), 20.0, 55.0)
	return out


func _monthly_oracle(subs: Dictionary, ceiling: Dictionary, floor_map: Dictionary,
		peak_age: float, role: String, grades: Dictionary, has_mentor: bool,
		from_age: float, to_age: float, free_agent: bool) -> Array:
	if from_age > to_age + 0.0001:
		return []
	var up := DevelopmentCurve.env_up(int(grades.get("facilities", 3)),
		int(grades.get("coaching", 3)))
	var down := DevelopmentCurve.env_down(int(grades.get("facilities", 3)),
		int(grades.get("coaching", 3)))
	var mentor_value := DevelopmentCurve.MENTOR_BASE \
		if free_agent else DevelopmentCurve.mentor(int(grades.get("mentoring", 3)), has_mentor)
	var current := {}
	for raw_key in subs:
		current[str(raw_key)] = float(subs[raw_key])
	var out: Array = [{"age": from_age, "subs": current.duplicate()}]
	var years := int(floor(to_age - from_age + 0.0001))
	for year in range(years):
		for month in range(1, 13):
			var step_age := from_age + float(year * 12 + month) / 12.0
			for raw_key in current:
				var key := str(raw_key)
				if DevelopmentFamilies.frozen(key, role):
					continue
				var family := DevelopmentFamilies.family_of(key)
				var f_peak := DevelopmentCurve.family_peak(peak_age, family)
				var value := DevelopmentCurve.phase(step_age, f_peak)
				if free_agent and value > 0.0:
					continue
				var env := up if value > 0.0 \
					else (DevelopmentCurve.FREE_AGENT_DOWN if free_agent else down)
				current[key] = DevelopmentCurve.step_sub(float(current[key]),
					float(ceiling.get(key, DevelopmentCurve.MAX_SUB)),
					float(floor_map.get(key, DevelopmentCurve.MIN_SUB)), value, env,
					mentor_value, 1.0)
		out.append({"age": from_age + float(year + 1), "subs": current.duplicate()})
	return out


func _assert_curves_match(actual: Array, oracle: Array, subs: Dictionary, message: String) -> void:
	assert_eq(actual.size(), oracle.size(), "%s: point count" % message)
	for index in range(mini(actual.size(), oracle.size())):
		var a: Dictionary = actual[index]
		var o: Dictionary = oracle[index]
		assert_almost_eq(float(a["age"]), float(o["age"]), 0.0001, "%s: age" % message)
		var a_subs: Dictionary = a["subs"]
		var o_subs: Dictionary = o["subs"]
		for key in subs:
			assert_almost_eq(float(a_subs[key]), float(o_subs[key]), 0.000001,
				"%s at age %s key %s" % [message, str(a["age"]), str(key)])


func _peak_ovr(curve: Dictionary) -> int:
	var high := 0
	for raw_point in curve["points"]:
		high = maxi(high, int((raw_point as Dictionary)["ovr"]))
	return high


func _peak_age(curve: Dictionary) -> int:
	var high := 0
	var at := 0
	for raw_point in curve["points"]:
		var point: Dictionary = raw_point
		if int(point["ovr"]) > high:
			high = int(point["ovr"])
			at = int(point["age"])
	return at


func test_the_mentor_index_matches_every_other_teammate_rule() -> void:
	var season := _fresh("mentor_rule")
	var players := PLDatabase.rows(
		"SELECT id, club_id, role, age, ovr FROM player WHERE club_id = "
		+ "(SELECT club_id FROM player WHERE club_id != '' ORDER BY club_id LIMIT 1);")
	assert_gt(players.size(), 0, "the fixture has no players")
	var index := DevelopmentTick.mentor_index(players)
	for raw in players:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var family := str(MarketValuation.FAMILY.get(str(row.get("role", "")), ""))
		var expected := false
		for other_raw in players:
			var other: Dictionary = other_raw
			if str(other.get("club_id", "")) != club:
				continue
			if str(other.get("id", "")) == str(row.get("id", "")):
				continue
			if int(other.get("age", 0)) < DevelopmentTick.MENTOR_MIN_AGE:
				continue
			if str(MarketValuation.FAMILY.get(str(other.get("role", "")), "")) != family:
				continue
			var other_ovr := int(other.get("ovr", 0))
			if other_ovr >= DevelopmentTick.MENTOR_MIN_OVR \
					or other_ovr >= int(row.get("ovr", 0)) + DevelopmentTick.MENTOR_OVR_GAP:
				expected = true
				break
		assert_eq(bool(index.get(str(row.get("id", "")), false)), expected,
			"mentor flag drifted for %s" % str(row.get("id", "")))
	var solo := DevelopmentTick.mentor_index([
		{"id": "S1", "club_id": "A", "role": "ST", "age": 27, "ovr": 80}])
	assert_false(bool(solo.get("S1", true)), "a sole senior mentored himself")


func _p(id: String, club: String, role: String, age: int, ovr: int,
		peak: float = 27.0) -> Dictionary:
	return {"id": id, "club_id": club, "role": role, "age": age, "ovr": ovr,
		"date_of_birth": "", "peak_age": peak}


func _naive_mentors(players: Array) -> Dictionary:
	var out := {}
	for raw in players:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var family := str(MarketValuation.FAMILY.get(str(row.get("role", "")), ""))
		var found := false
		if club != "":
			for other_raw in players:
				var other: Dictionary = other_raw
				if str(other.get("club_id", "")) != club:
					continue
				if str(other.get("id", "")) == str(row.get("id", "")):
					continue
				if int(other.get("age", 0)) < 26:
					continue
				if str(MarketValuation.FAMILY.get(str(other.get("role", "")), "")) != family:
					continue
				var other_ovr := int(other.get("ovr", 0))
				if other_ovr >= 75 or other_ovr >= int(row.get("ovr", 0)) + 3:
					found = true
					break
		out[str(row.get("id", ""))] = found
	return out


func test_grade_words_clamp_and_default() -> void:
	var expected := {1: "Poor", 2: "Basic", 3: "Average", 4: "Good", 5: "Elite"}
	for value in expected:
		assert_eq(AcademyGradeEffects.word(int(value)), str(expected[value]),
			"grade %d word drifted" % int(value))
	assert_eq(AcademyGradeEffects.grade({}, "facilities"), 3, "a missing grade defaulted wrong")
	assert_eq(AcademyGradeEffects.grade({"coaching": 0}, "coaching"), 1, "a low grade clamped wrong")
	assert_eq(AcademyGradeEffects.grade({"mentoring": 99}, "mentoring"), 5, "a high grade clamped wrong")
	assert_eq(AcademyGradeEffects.wizard_value({"facilities": 3}, "facilities"), "3 · Average",
		"wizard stepper display drifted")
	assert_eq(AcademyGradeEffects.dashboard_value({"coaching": 4}, "coaching"),
		"4 / 5 · GOOD", "dashboard grade display drifted")
	assert_eq(AcademyGradeEffects.defaults_summary({"facilities": 4, "coaching": 4, "mentoring": 4}),
		"Facilities 4/5 (Good) · Coaching 4/5 (Good) · Mentoring 4/5 (Good)",
		"stature academy defaults summary drifted")
	assert_eq(AcademyGradeEffects.defaults_summary({"facilities": 0, "coaching": 99}),
		"Facilities 1/5 (Poor) · Coaching 5/5 (Elite) · Mentoring 3/5 (Average)",
		"stature academy defaults summary clamping drifted")
	assert_eq(AcademyGradeEffects.defaults_note(),
		"Grades run 1 (Poor) to 5 (Elite). Facilities and Coaching shape youth intake ratings, potential and whole-squad growth or decline; Mentoring boosts developing players with a senior mentor. Edit each grade on Step 8 (Academy).",
		"stature academy helper note drifted")
	assert_eq(AcademyGradeEffects.description("facilities"),
		"Training ground quality. Adds to Coaching to lift youth starting ratings, potential, and whole-squad growth.",
		"facilities description drifted")
	assert_eq(AcademyGradeEffects.description("coaching"),
		"Coaching staff quality. Counts equally with Facilities; the two grades are added together.",
		"coaching description drifted")
	assert_eq(AcademyGradeEffects.description("mentoring"),
		"How much a senior mentor speeds up a developing teammate. Only helps players who have a mentor.",
		"mentoring description drifted")


func test_percent_keeps_up_to_two_decimals_without_trailing_zeros() -> void:
	assert_eq(AcademyGradeEffects.percent(3.75), "3.75", "3.75 drifted")
	assert_eq(AcademyGradeEffects.percent(7.5), "7.5", "7.5 drifted")
	assert_eq(AcademyGradeEffects.percent(11.25), "11.25", "11.25 drifted")
	assert_eq(AcademyGradeEffects.percent(15.0), "15", "15 drifted")
	assert_eq(AcademyGradeEffects.percent(22.5), "22.5", "22.5 drifted")
	assert_eq(AcademyGradeEffects.percent(4.0), "4", "4 drifted")
	assert_eq(AcademyGradeEffects.percent(0.0), "0", "zero drifted")
	assert_eq(AcademyGradeEffects.percent(-0.0001), "0", "negative zero leaked")


func test_every_facilities_and_coaching_pair_matches_the_curve() -> void:
	for facilities in range(1, 6):
		for coaching in range(1, 6):
			var grades := {"facilities": facilities, "coaching": coaching, "mentoring": 3}
			var total := facilities + coaching
			var up := DevelopmentCurve.env_up(facilities, coaching) \
				- DevelopmentCurve.env_up(3, 3)
			var growth := AcademyGradeEffects.growth_speed(grades)
			if total == 6:
				assert_eq(growth, "Average", "3+3 should read Average")
			else:
				var growth_expected := "%s%% %s than average" % [
					AcademyGradeEffects.percent(absf(up * 100.0)),
					"faster" if up > 0.0 else "slower"]
				assert_eq(growth, growth_expected, "growth at %d+%d drifted" % [
					facilities, coaching])
			var down := DevelopmentCurve.env_down(facilities, coaching) \
				- DevelopmentCurve.env_down(3, 3)
			var decline := AcademyGradeEffects.decline_after_peak(grades)
			if total == 6:
				assert_eq(decline, "Average", "3+3 decline should read Average")
			else:
				var decline_expected := "%s%% %s than average" % [
					AcademyGradeEffects.percent(absf(down * 100.0)),
					"slower" if down < 0.0 else "faster"]
				assert_eq(decline, decline_expected, "decline at %d+%d drifted" % [
					facilities, coaching])
			var outlook := DevelopmentSeed.youth_potential_outlook(facilities, coaching)
			var expected_by_sum := {
				2: [7, 11, "1.1"], 3: [8, 12, "1.4"], 4: [9, 13, "1.7"],
				5: [9, 13, "2.0"], 6: [10, 14, "2.3"], 7: [11, 15, "2.7"],
				8: [12, 16, "3.0"], 9: [12, 16, "3.3"], 10: [13, 17, "3.6"],
			}
			var expected: Array = expected_by_sum[total]
			var potential := AcademyGradeEffects.new_youth_potential(grades)
			assert_eq(potential,
				"Usually +%d to +%d above start (~%s%% chance of a rare elite prospect, cap 99)"
					% [int(expected[0]), int(expected[1]), str(expected[2])],
				"youth potential at %d+%d drifted" % [facilities, coaching])
			assert_eq(int(outlook["low"]), int(expected[0]),
				"outlook low at %d+%d drifted" % [facilities, coaching])
			assert_eq(int(outlook["high"]), int(expected[1]),
				"outlook high at %d+%d drifted" % [facilities, coaching])


func test_known_effect_figures_match_the_issue() -> void:
	assert_eq(AcademyGradeEffects.growth_speed({"facilities": 3, "coaching": 3}),
		"Average", "3+3 growth")
	assert_eq(AcademyGradeEffects.growth_speed({"facilities": 4, "coaching": 3}),
		"7.5% faster than average", "4+3 growth")
	assert_eq(AcademyGradeEffects.growth_speed({"facilities": 1, "coaching": 1}),
		"30% slower than average", "1+1 growth")
	assert_eq(AcademyGradeEffects.growth_speed({"facilities": 5, "coaching": 5}),
		"30% faster than average", "5+5 growth")
	assert_eq(AcademyGradeEffects.decline_after_peak({"facilities": 4, "coaching": 3}),
		"3.75% slower than average", "4+3 decline")
	assert_eq(AcademyGradeEffects.decline_after_peak({"facilities": 1, "coaching": 1}),
		"15% faster than average", "1+1 decline")
	assert_eq(AcademyGradeEffects.decline_after_peak({"facilities": 5, "coaching": 5}),
		"15% slower than average", "5+5 decline")
	assert_eq(AcademyGradeEffects.new_youth_potential({"facilities": 1, "coaching": 1}),
		"Usually +7 to +11 above start (~1.1% chance of a rare elite prospect, cap 99)",
		"1+1 potential")
	assert_eq(AcademyGradeEffects.new_youth_potential({"facilities": 3, "coaching": 3}),
		"Usually +10 to +14 above start (~2.3% chance of a rare elite prospect, cap 99)",
		"3+3 potential")
	assert_eq(AcademyGradeEffects.new_youth_potential({"facilities": 5, "coaching": 5}),
		"Usually +13 to +17 above start (~3.6% chance of a rare elite prospect, cap 99)",
		"5+5 potential")
	assert_eq(AcademyGradeEffects.mentor_boost({"mentoring": 3}),
		"Mentored players improve 12% faster", "mentoring 3")
	assert_eq(AcademyGradeEffects.mentor_boost({"mentoring": 1}),
		"Mentored players improve 4% faster", "mentoring 1")
	assert_eq(AcademyGradeEffects.mentor_boost({"mentoring": 5}),
		"Mentored players improve 20% faster", "mentoring 5")


func test_every_mentoring_grade_matches_the_curve() -> void:
	for mentoring in range(1, 6):
		var grades := {"facilities": 3, "coaching": 3, "mentoring": mentoring}
		var gain := DevelopmentCurve.mentor(mentoring, true) - DevelopmentCurve.MENTOR_BASE
		assert_almost_eq(gain, 0.04 * float(mentoring), 0.000001,
			"mentor curve at %d drifted" % mentoring)
		assert_eq(AcademyGradeEffects.mentor_boost(grades),
			"Mentored players improve %s%% faster" % AcademyGradeEffects.percent(gain * 100.0),
			"mentor boost at %d drifted" % mentoring)
		assert_eq(AcademyGradeEffects.mentor_boost(grades),
			"Mentored players improve %d%% faster" % (4 * mentoring),
			"mentor boost figure at %d drifted" % mentoring)


func test_the_named_youth_constants_drive_youth_potential() -> void:
	assert_eq(DevelopmentSeed.YOUTH_CORE_BASE, 7.0, "YOUTH_CORE_BASE")
	assert_eq(DevelopmentSeed.YOUTH_CORE_SPAN, 6.0, "YOUTH_CORE_SPAN")
	assert_eq(DevelopmentSeed.YOUTH_CORE_JITTER, 4.0, "YOUTH_CORE_JITTER")
	assert_eq(DevelopmentSeed.YOUTH_COMPRESS_ABOVE, 62.0, "YOUTH_COMPRESS_ABOVE")
	assert_eq(DevelopmentSeed.YOUTH_COMPRESS_RATE, 0.35, "YOUTH_COMPRESS_RATE")
	for seed_value in range(40):
		var player_id := "P-%03d" % seed_value
		for grades in [[1, 1], [3, 3], [5, 5]]:
			var facilities := int(grades[0])
			var coaching := int(grades[1])
			var grade := clampf(float(facilities + coaching - 2) / 8.0, 0.0, 1.0)
			var core := (float(MarketSeed.mix(seed_value, player_id, 141) % 10000)
				+ float(MarketSeed.mix(seed_value, player_id + "|b", 143) % 10000)) / 20000.0
			var ovr := 48 + (seed_value % 25)
			for nationality in ["", "Brazil"]:
				var tilt := DevelopmentSeed.youth_nation_tilt(nationality)
				var core_pot := float(ovr) + maxf(3.0, 7.0 + 6.0 * grade + 4.0 * core
					- maxf(0.0, (float(ovr) - 62.0) * 0.35))
				var weight := (0.30 + 0.70 * grade) * float(tilt["tail"])
				var roll := float(MarketSeed.mix(seed_value, player_id + "|rr", 145) % 10000) / 10000.0
				var unit := float(MarketSeed.mix(seed_value, player_id + "|sss", 147) % 10000) / 10000.0
				if roll < 0.006 * weight:
					core_pot = maxf(core_pot + 12.0, 84.0 + 11.0 * grade + 4.5 * unit)
				elif roll < 0.036 * weight:
					core_pot = maxf(core_pot + 8.0, 79.0 + 10.0 * grade + 5.0 * unit)
				elif roll < 0.146 * weight:
					core_pot += 5.0 + 4.0 * unit
				var expected := clampi(roundi(core_pot + float(tilt["points"])), ovr, FCRatings.MAX)
				assert_eq(DevelopmentSeed.youth_potential(ovr, facilities, coaching, seed_value,
					player_id, nationality), expected,
					"youth potential at seed %d %d+%d %s drifted" % [seed_value, facilities, coaching, nationality])


func test_the_youth_potential_outlook_matches_the_grade_ladder() -> void:
	var low := DevelopmentSeed.youth_potential_outlook(1, 1)
	assert_almost_eq(float(low["base"]), 7.0, 0.000001, "1+1 base")
	assert_eq(int(low["low"]), 7, "1+1 low")
	assert_eq(int(low["high"]), 11, "1+1 high")
	assert_almost_eq(float(low["elite_pct"]), 1.08, 0.0001, "1+1 elite share")
	var mid := DevelopmentSeed.youth_potential_outlook(3, 3)
	assert_almost_eq(float(mid["base"]), 10.0, 0.000001, "3+3 base")
	assert_eq(int(mid["low"]), 10, "3+3 low")
	assert_eq(int(mid["high"]), 14, "3+3 high")
	assert_almost_eq(float(mid["elite_pct"]), 2.34, 0.0001, "3+3 elite share")
	var top := DevelopmentSeed.youth_potential_outlook(5, 5)
	assert_almost_eq(float(top["base"]), 13.0, 0.000001, "5+5 base")
	assert_eq(int(top["low"]), 13, "5+5 low")
	assert_eq(int(top["high"]), 17, "5+5 high")
	assert_almost_eq(float(top["elite_pct"]), 3.6, 0.0001, "5+5 elite share")


func test_youth_potential_tails_and_nation_tilt_are_reachable() -> void:
	var reached_95 := false
	var reached_99 := false
	var below_80 := false
	var neutral_total := 0
	var brazil_total := 0
	var samples := 0
	for seed_value in range(1, 61):
		for i in range(24):
			var player_id := "T%d-%03d" % [seed_value, i]
			var pot := DevelopmentSeed.youth_potential(66, 5, 5, seed_value, player_id)
			if pot >= 95:
				reached_95 = true
			if pot >= 99:
				reached_99 = true
			neutral_total += DevelopmentSeed.youth_potential(60, 4, 4, seed_value, player_id)
			brazil_total += DevelopmentSeed.youth_potential(60, 4, 4, seed_value, player_id, "Brazil")
			if DevelopmentSeed.youth_potential(48, 1, 1, seed_value, player_id, "Brazil") < 80:
				below_80 = true
			samples += 1
	assert_true(reached_95, "the generational 95+ tail never surfaced")
	assert_true(reached_99, "the 99 ceiling never surfaced")
	assert_true(below_80, "Brazilian youth hit an 80+ hard floor")
	assert_gt(brazil_total, neutral_total, "Brazil did not lift above neutral")
	assert_lte(brazil_total - neutral_total, samples * 6, "Brazil lifted far too steeply")
	assert_eq(float((DevelopmentSeed.youth_nation_tilt("Brazil") as Dictionary)["points"]), 3.0,
		"Brazil tilt points")
	assert_eq(float((DevelopmentSeed.youth_nation_tilt("Paraguay") as Dictionary)["points"]), 1.0,
		"Paraguay tilt points")
	assert_eq(float((DevelopmentSeed.youth_nation_tilt("England") as Dictionary)["points"]), 0.0,
		"neutral tilt points")
	assert_eq(float((DevelopmentSeed.youth_nation_tilt("Brazil") as Dictionary)["tail"]), 1.35,
		"Brazil tail multiplier")


func test_mentor_eligibility_excludes_self_and_uses_the_seven_groups() -> void:
	var solo := [_p("S1", "A", "ST", 26, 80)]
	assert_false(bool(DevelopmentTick.mentor_index(solo).get("S1", true)),
		"a sole senior mentored himself")
	var pair := [_p("S1", "A", "ST", 26, 80), _p("Y1", "A", "ST", 20, 70)]
	var index := DevelopmentTick.mentor_index(pair)
	assert_false(bool(index.get("S1", true)), "the senior still counted himself")
	assert_true(bool(index.get("Y1", false)), "the sole senior did not mentor his teammate")
	var weak_pair := [_p("S2", "A", "ST", 26, 74), _p("Y2", "A", "ST", 20, 70)]
	index = DevelopmentTick.mentor_index(weak_pair)
	assert_false(bool(index.get("S2", true)), "a 74-rated senior mentored himself")
	assert_true(bool(index.get("Y2", false)), "a senior 3 above did not mentor")
	var too_weak := [_p("S3", "A", "ST", 26, 73), _p("Y3", "A", "ST", 20, 71)]
	assert_false(bool(DevelopmentTick.mentor_index(too_weak).get("Y3", true)),
		"a 73-rated senior mentored a 71-rated teammate")
	var cross := [_p("G1", "A", "GK", 30, 90), _p("Y4", "A", "ST", 20, 65)]
	index = DevelopmentTick.mentor_index(cross)
	assert_false(bool(index.get("Y4", false)), "a keeper mentored an outfield player")
	assert_false(bool(index.get("G1", true)), "a sole keeper mentored himself")
	var groups := {
		"GK": ["GK"], "FB": ["RB", "LB"], "CB": ["RCB", "CB", "LCB"],
		"PIVOT": ["RDM", "LDM", "CDM", "CM"], "WING": ["RW", "LW", "RM", "LM"],
		"CAM": ["CAM"], "ST": ["ST"],
	}
	assert_eq(groups.size(), 7, "the issue names seven mentor groups")
	for family in groups:
		var roles: Array = groups[family]
		var senior := _p("S-" + str(family), "A", str(roles[0]), 27, 80)
		var mate := _p("Y-" + str(family), "A", str(roles[roles.size() - 1]), 19, 65)
		var other_family := "GK" if str(family) != "GK" else "ST"
		var outsider := _p("O-" + str(family), "A", other_family, 19, 65)
		index = DevelopmentTick.mentor_index([senior, mate, outsider])
		assert_true(bool(index.get(str(mate["id"]), false)),
			"%s teammates did not share a mentor group" % str(family))
		assert_false(bool(index.get(str(outsider["id"]), false)),
			"%s mentored a player outside the group" % str(family))
	var free := [_p("F1", "", "ST", 30, 90), _p("F2", "", "ST", 19, 60)]
	index = DevelopmentTick.mentor_index(free)
	assert_false(bool(index.get("F1", true)), "a free agent mentored himself")
	assert_false(bool(index.get("F2", true)), "a free agent was mentored")


func test_mentor_index_matches_the_rule_on_mixed_squads() -> void:
	var players := [
		_p("A1", "A", "ST", 30, 80), _p("A2", "A", "ST", 27, 76),
		_p("A3", "A", "ST", 20, 73), _p("A4", "A", "CM", 30, 88),
		_p("A5", "A", "CM", 18, 60), _p("A6", "A", "GK", 29, 79),
		_p("B1", "B", "CB", 26, 75), _p("B2", "B", "CB", 25, 74),
		_p("B3", "B", "CB", 19, 72), _p("B4", "B", "CAM", 24, 74),
		_p("F1", "", "ST", 31, 90),
	]
	var index := DevelopmentTick.mentor_index(players)
	var expected := _naive_mentors(players)
	assert_eq(index, expected, "the indexed mentor rule drifted from a full scan")


func _fresh_player(id: String, club: String, role: String, age: int, ovr: int,
		peak: float) -> Dictionary:
	var row := _p(id, club, role, age, ovr, peak)
	row["date_of_birth"] = ""
	return row


func test_players_with_mentor_counts_only_growing_players() -> void:
	var players := [
		_fresh_player("Y1", "A", "ST", 20, 70, 27.0),
		_fresh_player("S1", "A", "ST", 27, 80, 30.0),
		_fresh_player("P1", "A", "CB", 26, 70, 27.0),
	]
	var live := AcademyGradeEffects.players_with_mentor(players, false, "")
	assert_eq(int(live["developing"]), 2, "the live developing count drifted")
	assert_eq(int(live["mentored"]), 1, "the live mentored count drifted")
	assert_eq(str(live["text"]), "1 of 2 developing players", "the live count text drifted")
	var estimated := AcademyGradeEffects.players_with_mentor(players, true, "")
	assert_eq(int(estimated["developing"]), 1,
		"the estimated count used seeded peaks instead of mean peaks")
	assert_eq(str(estimated["text"]), "1 of 1 developing players (est.)",
		"the estimated count text drifted")


func test_draft_club_scope_counts_teammates_without_club_ids() -> void:
	var players := [
		_fresh_player("Y1", "", "ST", 20, 70, 27.0),
		_fresh_player("S1", "", "ST", 27, 80, 30.0),
		_fresh_player("Y2", "", "ST", 19, 65, 27.0),
	]
	var unscoped := AcademyGradeEffects.players_with_mentor(players, true, "")
	assert_eq(int(unscoped["mentored"]), 0, "free agents without a club were mentored")
	var scoped := AcademyGradeEffects.players_with_mentor(players, true, "", "draft-club")
	assert_eq(int(scoped["developing"]), 2, "the draft developing count drifted")
	assert_eq(int(scoped["mentored"]), 2, "draft teammates were not counted")
	assert_eq(str(scoped["text"]), "2 of 2 developing players (est.)",
		"the draft mentor count text drifted")
	var lone := [
		_fresh_player("Y3", "", "ST", 20, 70, 27.0),
		_fresh_player("S3", "X", "ST", 28, 85, 30.0),
	]
	var isolated := AcademyGradeEffects.players_with_mentor(lone, true, "", "draft-club")
	assert_eq(int(isolated["mentored"]), 0,
		"a scoped draft player borrowed another club's senior")


func test_zero_developing_players_reads_zero_developing_players() -> void:
	var old_rows := [
		_fresh_player("O1", "A", "ST", 35, 70, 27.0),
		_fresh_player("O2", "A", "GK", 36, 70, 29.5),
	]
	for estimated in [false, true]:
		var counts := AcademyGradeEffects.players_with_mentor(old_rows, estimated, "")
		assert_eq(int(counts["developing"]), 0, "an old squad has developing players")
		assert_eq(int(counts["mentored"]), 0, "an old squad has mentored players")
		assert_eq(str(counts["text"]), "0 developing players",
			"zero developing players must not read 0 of 0")
	var keeper := [_fresh_player("G1", "A", "GK", 28, 70, 0.0)]
	assert_eq(int(AcademyGradeEffects.players_with_mentor(keeper, true, "")["developing"]), 1,
		"a 28-year-old keeper should still be growing on the mean peak")
	keeper = [_fresh_player("G2", "A", "GK", 29, 70, 0.0)]
	assert_eq(int(AcademyGradeEffects.players_with_mentor(keeper, true, "")["developing"]), 0,
		"a 29-year-old keeper should be at the mean peak")


func test_player_age_uses_the_date_of_birth_when_a_day_is_given() -> void:
	var row := {"age": 99, "date_of_birth": "2006-08-20"}
	assert_almost_eq(AcademyGradeEffects.player_age(row, "2026-08-20"), 20.0, 0.01,
		"the current-date age ignored the date of birth")
	assert_almost_eq(AcademyGradeEffects.player_age(row, ""), 99.0, 0.01,
		"without a day the stored age should be used")
	var unknown := {"age": 21, "date_of_birth": ""}
	assert_almost_eq(AcademyGradeEffects.player_age(unknown, "2026-08-20"), 21.0, 0.01,
		"a blank date of birth should fall back to the stored age")


func test_effect_rows_and_notes_are_shared() -> void:
	var grades := {"facilities": 4, "coaching": 3, "mentoring": 2}
	var players := [_fresh_player("Y1", "A", "ST", 20, 70, 27.0),
		_fresh_player("S1", "A", "ST", 27, 80, 30.0)]
	var rows := AcademyGradeEffects.effect_rows(grades, players, false, "")
	assert_eq(rows.size(), 5, "the effect block lost a row")
	assert_eq(str((rows[0] as Dictionary)["label"]), "Growth speed", "first effect label drifted")
	assert_eq(str((rows[0] as Dictionary)["value"]), "7.5% faster than average",
		"first effect value drifted")
	assert_eq(str((rows[1] as Dictionary)["value"]), "3.75% slower than average",
		"second effect value drifted")
	assert_eq(str((rows[2] as Dictionary)["value"]),
		"Usually +11 to +15 above start (~2.7% chance of a rare elite prospect, cap 99)",
		"third effect value drifted")
	assert_eq(str((rows[3] as Dictionary)["value"]), "Mentored players improve 8% faster",
		"fourth effect value drifted")
	assert_eq(str((rows[4] as Dictionary)["value"]), "1 of 2 developing players",
		"fifth effect value drifted")
	assert_eq(AcademyGradeEffects.mentor_note(false),
		"A mentor is another teammate aged 26+ in the same position group (GK, FB, CB, CM/DM, Wing, CAM or ST) rated 75+, or 3+ above him.",
		"the dashboard mentor note drifted")
	assert_true(AcademyGradeEffects.mentor_note(true).ends_with(
		"Developing count uses average peak ages until a save starts."),
		"the wizard mentor note lost its estimate sentence")
	assert_gt(AcademyGradeEffects.what_changes().length(), 130,
		"the what-changes note should exercise wrapping")
	assert_eq(AcademyGradeEffects.what_changes(),
		"Facilities and Coaching shape the whole squad plus new youth starting ratings and potential (up to +6 starting rating from Poor to Elite). How many youth arrive each season still depends on club reputation.",
		"the what-changes note drifted")
