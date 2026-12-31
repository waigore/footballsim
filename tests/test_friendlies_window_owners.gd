extends GdToolsTest


var save_dir := ""
var cache_dir := ""


func before_all() -> void:
	save_dir = TestScratch.new_dir("saves_friendlies_window_owners")
	cache_dir = TestScratch.new_dir("cache_friendlies_window_owners")
	FriendliesWindowFixture.bind(save_dir, cache_dir)


func after_all() -> void:
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	FriendliesWindowFixture.unbind()


func _club(cid: String, nation: String, comp: String, start: String, end: String) -> Dictionary:
	return {"id": cid, "nation": nation, "competition_id": comp,
		"window_start": start, "window_end": end, "stadium": cid + " Park"}


func _synthetic_ctx(clubs: Array) -> Dictionary:
	var by := {}
	for raw in clubs:
		by[str((raw as Dictionary)["id"])] = raw
	return {"clubs": clubs, "club_by": by, "ties": {}, "blocked": {}, "occupied": {},
		"day_counts": {}, "seed": 7, "season_index": 0, "venues": [], "all_venues": [],
		"start": "2026-08-01"}


func _day_of(date: String) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var data := FriendliesWindowPicker.prepare(_synthetic_ctx([]), [
		_club("a", "England", "PL", date, date),
	], rng)
	return int(data["min_day"])


func test_pair_key_is_order_independent() -> void:
	assert_eq(FriendliesWindowPicker.pair_key("b", "a"), "a|b", "the pair key did not sort")
	assert_eq(FriendliesWindowPicker.pair_key("a", "b"), "a|b", "the pair key changed order")
	assert_eq(FriendliesWindowPicker.pair_key("z", "Z"), "Z|z", "the pair key used locale order")


func test_mask_any_and_clear_mask_toggle_the_day_bit() -> void:
	var date := "2026-08-04"
	var base := _day_of(date) - 3
	var mask: Array = [1 << 3]
	var other: Array = [1 << 4]
	assert_true(FriendliesWindowPicker.mask_any(mask, mask), "a shared bit did not intersect")
	assert_false(FriendliesWindowPicker.mask_any(mask, other), "different bits intersected")
	FriendliesWindowPicker.clear_mask(mask, date, base)
	assert_eq(int(mask[0]), 0, "clear_mask left its bit set")
	assert_false(FriendliesWindowPicker.mask_any(mask, mask), "the cleared mask still matched")
	var untouched: Array = [1 << 4]
	FriendliesWindowPicker.clear_mask(untouched, date, base)
	assert_eq(int(untouched[0]), 1 << 4, "clear_mask touched another day's bit")
	FriendliesWindowPicker.clear_mask(untouched, "", base)
	assert_eq(int(untouched[0]), 1 << 4, "an empty date changed the mask")


func test_neediest_prefers_the_biggest_gap_then_rank() -> void:
	var ids := ["a", "b", "c"]
	var gaps := {"a": 2, "b": 0, "c": 1}
	assert_eq(FriendliesWindowPicker.neediest(ids, gaps, {"a": 1, "b": 9, "c": 5}, {}), "b",
		"neediest did not pick the largest gap")
	var level := {"a": 1, "b": 1, "c": 3}
	assert_eq(FriendliesWindowPicker.neediest(ids, level, {"a": 8, "b": 4, "c": 6}, {}), "b",
		"neediest ignored the rank on equal gaps")
	var capped := {"a": Friendlies.MAX_TIES, "b": 0, "c": 0}
	assert_eq(FriendliesWindowPicker.neediest(ids, capped, {"a": 1, "b": 2, "c": 3},
		{"c": true}), "b", "neediest picked an exhausted or capped club")
	assert_eq(FriendliesWindowPicker.neediest(["a"], {"a": Friendlies.MAX_TIES}, {"a": 1}, {}), "",
		"neediest returned a capped club")


func test_prepare_skips_clubs_without_a_usable_window() -> void:
	var ctx := _synthetic_ctx([])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var data := FriendliesWindowPicker.prepare(ctx, [
		_club("a", "England", "PL", "2026-08-01", "2026-08-05"),
		_club("b", "England", "PL", "2026-08-09", "2026-08-02"),
		{"id": "c", "nation": "Spain", "competition_id": "LL",
			"window_start": "", "window_end": "2026-08-05"},
		_club("d", "Spain", "LL", "2026-08-02", "2026-08-06"),
	], rng)
	assert_eq(data["ids"], ["a", "d"], "prepare kept a club with a bad window")
	assert_eq(int(data["min_day"]), _day_of("2026-08-01"),
		"prepare lost the earliest window day")
	assert_eq((data["masks_by"] as Dictionary).size(), 2, "prepare missed a mask row")


func test_neediest_and_pick_opponent_pair_inside_windows() -> void:
	var clubs := [
		_club("a", "England", "PL", "2026-08-01", "2026-08-05"),
		_club("b", "England", "PL", "2026-08-01", "2026-08-05"),
		_club("c", "Spain", "LL", "2026-08-01", "2026-08-05"),
	]
	var ctx := _synthetic_ctx(clubs)
	var rng := Friendlies.rng_for(7, 0, "owners")
	var data := FriendliesWindowPicker.prepare(ctx, clubs, rng)
	var ties := {"a": 0, "b": 0, "c": 0}
	var home := FriendliesWindowPicker.neediest(data["ids"], ties, data["rank"], {})
	assert_true(home != "", "neediest found no home club")
	var chosen := FriendliesWindowPicker.pick_opponent(ctx, home, data, ties, {}, {}, rng, 0)
	assert_true(not chosen.is_empty(), "pick_opponent found no pairing")
	assert_ne(str(chosen.get("away", "")), home, "pick_opponent paired a club with itself")
	var date := str(chosen.get("date", ""))
	assert_true(date >= "2026-08-01" and date <= "2026-08-05",
		"the paired date left the shared window")


func test_wants_cross_follows_top_flight_and_lower_tier_bands() -> void:
	var top := {"id": "top", "nation": "England", "competition_id": "PL", "tier_band": 0}
	var low := {"id": "low", "nation": "England", "competition_id": "CH", "tier_band": 1}
	assert_true(FriendliesWindowPicker.wants_cross(top, 0, 0),
		"a top-flight club did not want a cross-nation opener")
	assert_false(FriendliesWindowPicker.wants_cross(top, 1, 1),
		"a top-flight club over its first cross share still wanted cross")
	assert_true(FriendliesWindowPicker.wants_cross(top, 2, 1),
		"a top-flight club below half wanted domestic instead of cross")
	assert_false(FriendliesWindowPicker.wants_cross(top, 3, 2),
		"a top-flight club over 2 of 3 wanted another cross tie")
	assert_true(FriendliesWindowPicker.wants_cross(top, 4, 2),
		"a top-flight club did not want a third cross tie in five")
	assert_false(FriendliesWindowPicker.wants_cross(low, 2, 0),
		"a lower-tier club wanted cross before its fourth one-off")
	assert_true(FriendliesWindowPicker.wants_cross(low, 3, 0),
		"a lower-tier club did not want one cross tie on its fourth one-off")
	assert_false(FriendliesWindowPicker.wants_cross(low, 3, 1),
		"a lower-tier club wanted a second cross tie")
	assert_false(FriendliesWindowPicker.wants_cross(low, 4, 1),
		"a lower-tier club wanted more than one cross tie")


func test_pick_opponent_prefers_the_wanted_category_and_supply_cap() -> void:
	var clubs := [
		{"id": "home", "nation": "England", "competition_id": "PL",
			"window_start": "2026-08-01", "window_end": "2026-08-05", "stadium": "Home Park",
			"demand": true, "tier_band": 0},
		{"id": "dom", "nation": "England", "competition_id": "PL",
			"window_start": "2026-08-01", "window_end": "2026-08-05", "stadium": "Dom Park",
			"demand": true, "tier_band": 0},
		{"id": "cross", "nation": "Spain", "competition_id": "LL",
			"window_start": "2026-08-01", "window_end": "2026-08-05", "stadium": "Cross Park",
			"demand": true, "tier_band": 0},
		{"id": "guest", "nation": "Germany", "competition_id": "BL",
			"window_start": "2026-08-01", "window_end": "2026-08-05", "stadium": "Guest Park",
			"demand": false, "tier_band": 0},
	]
	var ctx := _synthetic_ctx(clubs)
	var rng := Friendlies.rng_for(7, 0, "owners")
	var data := FriendliesWindowPicker.prepare(ctx, clubs, rng)
	var ties := {"home": 0, "dom": 0, "cross": 0, "guest": 3}
	var cross_pick := FriendliesWindowPicker.pick_opponent(ctx, "home", data, ties, {},
		{}, rng, 0, {"home": {"n": 0, "f": 0}})
	var cross_away := str(cross_pick.get("away", ""))
	assert_true(cross_away == "guest" or cross_away == "cross",
		"a top-flight club did not prefer a cross-nation opponent: %s" % cross_away)
	var dom_pick := FriendliesWindowPicker.pick_opponent(ctx, "home", data, ties, {},
		{}, rng, 1, {"home": {"n": 1, "f": 1}})
	assert_eq(str(dom_pick.get("away", "")), "dom",
		"a top-flight club over its cross share did not prefer a domestic opponent")
	ties["guest"] = Friendlies.GUEST_MAX_TIES
	var capped := FriendliesWindowPicker.pick_opponent(ctx, "home", data, ties, {},
		{}, rng, 2, {"home": {"n": 0, "f": 0}})
	assert_ne(str(capped.get("away", "")), "guest",
		"pick_opponent ignored the supply guest cap")


func test_orient_balances_full_clubs_and_marks_top_flight_cross_neutral() -> void:
	var clubs := [
		{"id": "p1", "nation": "England", "competition_id": "PL", "demand": true,
			"tier_band": 0},
		{"id": "p2", "nation": "England", "competition_id": "PL", "demand": true,
			"tier_band": 0},
		{"id": "s1", "nation": "Spain", "competition_id": "LL", "demand": true,
			"tier_band": 0},
		{"id": "l1", "nation": "France", "competition_id": "FL2", "demand": false,
			"tier_band": 1},
	]
	var ctx := _synthetic_ctx(clubs)
	var pairs := [
		{"a": "p1", "b": "s1", "driver": "p1", "date": "2026-08-01"},
		{"a": "p1", "b": "l1", "driver": "p1", "date": "2026-08-02"},
		{"a": "s1", "b": "l1", "driver": "s1", "date": "2026-08-03"},
		{"a": "p2", "b": "l1", "driver": "p2", "date": "2026-08-04"},
	]
	var oriented := FriendliesWindowPairing._orient(ctx, pairs)
	var homes := {}
	var aways := {}
	for raw in oriented:
		var pair: Dictionary = raw
		homes[str(pair["home"])] = int(homes.get(str(pair["home"]), 0)) + 1
		aways[str(pair["away"])] = int(aways.get(str(pair["away"]), 0)) + 1
		var top_cross := str(pair["home"]) in ["p1", "s1", "p2"] \
			and str(pair["away"]) in ["p1", "s1", "p2"] \
			and (str(pair["home"]).begins_with("p") != str(pair["away"]).begins_with("p"))
		assert_eq(bool(pair.get("neutral", false)), top_cross,
			"a one-off pair mislabelled its neutral venue")
	assert_lte(absi(int(homes.get("p1", 0)) - int(aways.get("p1", 0))), 1,
		"p1 was left with skewed home and away one-offs")
	assert_lte(absi(int(homes.get("s1", 0)) - int(aways.get("s1", 0))), 1,
		"s1 was left with skewed home and away one-offs")


func test_orient_falls_back_to_balanced_when_greedy_skews() -> void:
	var clubs := [
		{"id": "a", "nation": "England", "competition_id": "PL", "demand": true,
			"tier_band": 0},
		{"id": "b", "nation": "Spain", "competition_id": "LL", "demand": true,
			"tier_band": 0},
		{"id": "s1", "nation": "England", "competition_id": "CH", "demand": false,
			"tier_band": 1},
		{"id": "s2", "nation": "Spain", "competition_id": "LL2", "demand": false,
			"tier_band": 1},
	]
	var ctx := _synthetic_ctx(clubs)
	var pairs := [
		{"a": "a", "b": "s1", "driver": "a", "date": "2026-08-01"},
		{"a": "b", "b": "s2", "driver": "b", "date": "2026-08-02"},
		{"a": "a", "b": "b", "driver": "a", "date": "2026-08-03"},
	]
	var oriented := FriendliesWindowPairing._orient(ctx, pairs)
	var homes := {}
	var aways := {}
	for raw in oriented:
		var pair: Dictionary = raw
		homes[str(pair["home"])] = int(homes.get(str(pair["home"]), 0)) + 1
		aways[str(pair["away"])] = int(aways.get(str(pair["away"]), 0)) + 1
	for club in ["a", "b"]:
		assert_lte(absi(int(homes.get(club, 0)) - int(aways.get(club, 0))), 1,
			"the balanced fallback left %s skewed" % club)


func test_context_owner_walks_the_club_stage_into_the_fixture_scan() -> void:
	FriendliesWindowFixture.reset_database()
	var save := LeagueSaveBoot.create("owners_context", {}, 7, ["PL"])
	assert_not_null(save, "could not create the context probe save")
	var state := {
		"ctx_stage": "clubs",
		"clubs": [
			_club("a", "England", "PL", "2026-08-01", "2026-08-05"),
			_club("b", "Spain", "LL", "2026-08-02", "2026-08-06"),
		],
	}
	FriendliesWindowContext.step(state)
	assert_eq(str(state.get("ctx_stage", "")), "fixtures",
		"the clubs stage did not advance to the fixture scan")
	var partial: Dictionary = state["ctx_partial"]
	assert_eq(str(partial.get("min_start", "")), "2026-08-01", "the partial lost min_start")
	assert_eq(str(partial.get("max_end", "")), "2026-08-06", "the partial lost max_end")
	assert_eq((partial.get("ties") as Dictionary).size(), 2, "the partial missed a club tie")
	assert_eq(str((partial.get("club_windows") as Dictionary).get("b", {}).get("start", "")),
		"2026-08-02", "the partial stored the wrong window start")
	FriendliesWindowContext.step(state)
	assert_eq(str(state.get("ctx_stage", "")), "reserved",
		"an empty fixture scan did not advance to the reservation merge")
	LeagueSaveBoot.discard(save.path)


func _guest_clubs() -> Array:
	return [
		{"id": "host", "nation": "England", "competition_id": "PL", "demand": true,
			"tier_band": 0},
		{"id": "p2", "nation": "England", "competition_id": "PL", "demand": true,
			"tier_band": 0},
		{"id": "s1", "nation": "Spain", "competition_id": "LL", "demand": true,
			"tier_band": 0},
		{"id": "s2", "nation": "Spain", "competition_id": "LL", "demand": true,
			"tier_band": 0},
		{"id": "g1", "nation": "Germany", "competition_id": "BL", "demand": false,
			"tier_band": 0},
		{"id": "i1", "nation": "Italy", "competition_id": "SA", "demand": false,
			"tier_band": 0},
		{"id": "low", "nation": "France", "competition_id": "FL2", "demand": false,
			"tier_band": 1},
	]


func test_select_pool_prefers_tier_and_distinct_nations() -> void:
	var clubs := _guest_clubs()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var picked := FriendlyPairing.select_pool(clubs, {}, 3, {
		"rng": rng, "host": "host", "avoid_nation": "England", "games": 2})
	assert_eq(picked.size(), 3, "the pool returned too few guests")
	var nations := {}
	var ids: Array = []
	for raw in picked:
		var club: Dictionary = raw
		assert_eq(int(club.get("tier_band", 0)), 0, "a lower-tier guest beat a top-flight club")
		assert_ne(str(club.get("id", "")), "host", "the host was picked as a guest")
		assert_ne(str(club.get("nation", "")), "England", "a guest repeated the host nation")
		nations[str(club.get("nation", ""))] = true
		ids.append(str(club.get("id", "")))
	assert_eq(nations.size(), 3, "the guests repeated a nation while distinct nations existed")
	var wider_rng := RandomNumberGenerator.new()
	wider_rng.seed = 19
	for raw in FriendlyPairing.select_pool(clubs, {}, 4, {
		"rng": wider_rng, "host": "host", "avoid_nation": "England", "games": 2}):
		assert_eq(int((raw as Dictionary).get("tier_band", 0)), 0,
			"a lower-tier guest entered while top-flight guests remained")
	var repeat_rng := RandomNumberGenerator.new()
	repeat_rng.seed = 19
	var repeat_ids: Array = []
	for raw in FriendlyPairing.select_pool(clubs, {}, 3, {
		"rng": repeat_rng, "host": "host", "avoid_nation": "England", "games": 2}):
		repeat_ids.append(str((raw as Dictionary)["id"]))
	assert_eq(ids, repeat_ids, "the same seed picked different guests")


func test_select_pool_enforces_the_tie_cap_as_a_hard_filter() -> void:
	var clubs := [
		{"id": "d1", "nation": "A", "competition_id": "L1", "demand": true,
			"tier_band": 0},
		{"id": "s3", "nation": "B", "competition_id": "L2", "demand": false,
			"tier_band": 0},
		{"id": "s4", "nation": "C", "competition_id": "L3", "demand": false,
			"tier_band": 0},
	]
	var ties := {"d1": 3, "s3": 3, "s4": 1}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var picked := FriendlyPairing.select_pool(clubs, ties, 3, {
		"rng": rng, "games": 2, "distinct_nations": true})
	var ids: Array = []
	for raw in picked:
		ids.append(str((raw as Dictionary)["id"]))
	assert_eq(picked.size(), 2, "the pool ignored the supply guest cap")
	assert_false(ids.has("s3"), "a supply guest above the four-tie cap was picked")
	assert_true(ids.has("d1") and ids.has("s4"), "the pool dropped a legal guest")


func test_select_pool_ranks_freshness_then_fewer_ties() -> void:
	var clubs := [
		{"id": "a", "nation": "A", "competition_id": "L1", "demand": true, "tier_band": 0},
		{"id": "b", "nation": "B", "competition_id": "L2", "demand": true, "tier_band": 0},
		{"id": "c", "nation": "C", "competition_id": "L3", "demand": true, "tier_band": 0},
	]
	var ties := {"a": 2, "b": 0, "c": 1}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ids: Array = []
	for raw in FriendlyPairing.select_pool(clubs, ties, 3, {
		"rng": rng, "games": 1, "distinct_nations": true}):
		ids.append(str((raw as Dictionary)["id"]))
	assert_eq(ids, ["b", "c", "a"], "freshness and fewer ties were ranked out of order")
