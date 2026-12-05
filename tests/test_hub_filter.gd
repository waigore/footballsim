extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const NARROW := Vector2(360, 780)
const CACHE_DIR := "cache_test_hub_filter"


class Fake extends Control:
	class Stub extends RefCounted:
		func is_open() -> bool:
			return false

		func list_open() -> bool:
			return false

	const MODE_HUB := LeagueScreen.MODE_HUB
	var mode := LeagueScreen.MODE_HUB
	var hub := LeagueSheet.new()
	var state := LeagueUiState.new()
	var touch := false
	var refreshes := 0
	var nav := LeagueNavStack.new()
	var deal_id := ""
	var season = null
	var body = null
	var pinned = null
	var search := Stub.new()
	var interest := Stub.new()
	var delete := Stub.new()
	var drag_from := Vector2(-10000, -10000)

	func _init() -> void:
		state.mode = mode

	func refresh() -> void:
		refreshes += 1


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _fx(id: String, comp: String, home: String = "", away: String = "",
		watched: int = 0) -> Dictionary:
	return {"id": id, "competition_id": comp, "matchday": 1, "kickoff": "2026-09-12",
		"kickoff_time": "15:00", "home_club_id": home, "away_club_id": away,
		"home_name": home, "away_name": away, "home_goals": 0, "away_goals": 0,
		"status": "pending", "watched": watched, "suggested": 0}


func _mixed_day() -> Array:
	return [_fx("p1", "PL", "PL-A", "PL-B", 1), _fx("p2", "PL", "PL-C", "PL-D"),
		_fx("l1", "LL", "LL-A", "LL-B"), _fx("l2", "LL", "LL-C", "LL-D"),
		_fx("l3", "LL", "LL-E", "LL-F")]


func _busy_day() -> Array:
	var plan: Array = []
	var comps := ["PL", "LL", "BL", "SA", "ER", "BSA", "APD", "LIB", "UCL"]
	for i in range(comps.size()):
		plan.append(_fx("f%d" % i, str(comps[i]), "H%d" % i, "A%d" % i))
	return plan


func _chips(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		if str(item.get("kind", "")) == "choice":
			out[str(item["id"])] = item
	return out


func _rect(items: Array, id: String) -> Rect2:
	for item in items:
		if str(item.get("id", "")) == id:
			return item["rect"]
	return Rect2()


func _state(plan: Array, extra: Dictionary = {}) -> Dictionary:
	var state := {"plan": plan, "interests": [], "can_suggest": false, "date": "2026-09-12",
		"played": 0, "total": 38, "filters": {"league": "", "interest": false}}
	state.merge(extra, true)
	return state


func test_a_mixed_day_offers_counted_competition_chips() -> void:
	var plan := _mixed_day()
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	assert_true(bool(flags["mixed"]), "a two-competition day did not read as mixed")
	var items: Array = LeagueHubFilters.strip(DESKTOP, flags, plan, false,
		LeagueChrome.HEADER, 0.0)["items"]
	var chips := _chips(items)
	assert_true(chips.has(LeagueHubFilters.ALL_CHIP), "a mixed day lost its ALL chip")
	assert_true(chips.has(LeagueHubFilters.ALL_CHIP + "PL"), "a mixed day lost its PL chip")
	assert_true(chips.has(LeagueHubFilters.ALL_CHIP + "LL"), "a mixed day lost its LL chip")
	assert_true(str(chips[LeagueHubFilters.ALL_CHIP]["label"]).contains("(5)"),
		"the ALL chip lost its whole-day count: %s" % chips[LeagueHubFilters.ALL_CHIP]["label"])
	assert_true(str(chips[LeagueHubFilters.ALL_CHIP + "LL"]["label"]).contains("(3)"),
		"the La Liga chip lost its count: %s" % chips[LeagueHubFilters.ALL_CHIP + "LL"]["label"])
	assert_true(bool(chips[LeagueHubFilters.ALL_CHIP]["selected"]),
		"a fresh hub did not start on ALL")
	assert_true(bool(chips[LeagueHubFilters.ALL_CHIP]["pinned"]),
		"a competition chip scrolls away with the fixtures")


func test_a_single_competition_day_hides_competition_chips() -> void:
	var plan: Array = [_fx("p1", "PL", "PL-A", "PL-B"), _fx("p2", "PL", "PL-C", "PL-D")]
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	assert_false(bool(flags["mixed"]), "a one-league day read as mixed")
	assert_true(LeagueHubFilters.strip(DESKTOP, flags, plan, false, LeagueChrome.HEADER,
		0.0)["items"].is_empty(), "a one-league day drew competition chips")
	var followed := LeagueHubFilters.flags(_state(plan, {"interests": ["PL-A"]}), plan)
	var chips := _chips(LeagueHubFilters.strip(DESKTOP, followed, plan, false,
		LeagueChrome.HEADER, 0.0)["items"])
	assert_false(chips.has(LeagueHubFilters.ALL_CHIP), "a one-league day kept an ALL chip")
	assert_true(chips.has(LeagueHubFilters.INTEREST_CHIP),
		"a followed club on a one-league day raised no FOLLOWED chip")


func test_followed_combines_with_a_competition_and_can_empty_the_list() -> void:
	var plan := _mixed_day()
	var view := _state(plan, {"interests": ["LL-A"],
		"filters": {"league": "PL", "interest": true}})
	var flags := LeagueHubFilters.flags(view, plan)
	assert_eq(LeagueHubFilters.shown(plan, flags).size(), 0,
		"FOLLOWED on a league with no followed club kept a fixture")
	var items: Array = LeagueSheet.new().hub_layout(DESKTOP, view)
	var empty := ""
	for item in items:
		if str(item.get("kind", "")) == "empty":
			empty = str(item["label"])
	assert_eq(empty, "No fixtures match these filters.",
		"an empty combined filter said nothing")
	assert_false(_chips(items).is_empty(),
		"an empty combined filter dropped the chip strip")
	assert_gt(_rect(items, "continue").size.x, 0.0,
		"an empty combined filter dropped CONTINUE")
	var both := LeagueHubFilters.flags(_state(plan, {"interests": ["LL-A"],
		"filters": {"league": "LL", "interest": true}}), plan)
	var kept := LeagueHubFilters.shown(plan, both)
	assert_eq(kept.size(), 1, "FOLLOWED did not combine with the La Liga chip")
	assert_eq(str((kept[0] as Dictionary)["id"]), "l1", "the combined filter kept the wrong tie")


func test_a_filter_leaves_continue_and_the_whole_day_hint() -> void:
	var plan := _mixed_day()
	var filtered := _state(plan, {"filters": {"league": "LL", "interest": false}})
	var items: Array = LeagueSheet.new().hub_layout(DESKTOP, filtered)
	var rows := 0
	var summary := ""
	for item in items:
		if str(item.get("kind", "")) == "row":
			rows += 1
		if str(item.get("kind", "")) == "hint" \
				and str(item.get("label", "")).begins_with("SHOWING"):
			summary = str(item["label"])
	assert_eq(rows, 3, "the LL chip kept the wrong number of hub rows")
	assert_eq(summary, "SHOWING 3 OF 5 TODAY · CONTINUE PLAYS ALL",
		"the filtered hub did not name the whole-day context")
	assert_eq(LeagueSheet.body_hint(filtered), "CONTINUE OPENS THE NEXT WATCH",
		"a watched game hidden by the filter stopped naming CONTINUE")
	var quiet := _state([_fx("p1", "PL", "PL-A", "PL-B"), _fx("l1", "LL", "LL-A", "LL-B")],
		{"filters": {"league": "LL", "interest": false}})
	assert_eq(LeagueSheet.body_hint(quiet), "CLICK A GAME TO SWITCH AUTO / WATCH",
		"a filtered hub with no watch lost its ordinary hint")


func test_narrow_chip_labels_stay_distinct_across_every_competition() -> void:
	var labels := {}
	var rows := PLRepository.shared().competitions()
	assert_eq(rows.size(), 38, "the shipped seed no longer has 38 competitions")
	for row in rows:
		var cid := str(row.get("id", ""))
		var label := LeagueChromePicker.competition_chip_label(row, 66.0)
		assert_false(label.strip_edges() == "", "%s has a blank narrow badge" % cid)
		assert_true(labels.get(label, "") == "",
			"%s and %s share the narrow badge %s" % [cid, labels.get(label, ""), label])
		labels[label] = cid
	assert_eq(labels.size(), rows.size(),
		"two competitions still collide on a narrow chip badge")


func test_a_busy_day_scrolls_its_strip_instead_of_squishing_chips() -> void:
	var plan := _busy_day()
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	var built: Dictionary = LeagueHubFilters.strip(NARROW, flags, plan, true,
		LeagueChrome.HEADER, 0.0)
	assert_gt(float(built["max_scroll"]), 0.0,
		"a nine-competition phone day fit without a scroll, so the chips were squished")
	for chip in _chips(built["items"]).values():
		var rect: Rect2 = chip["rect"]
		assert_gte(rect.size.y, UiChrome.TAP_H, "a strip chip is under a thumb")
		assert_gte(rect.size.x, LeagueHubFilters.CHIP_MIN_W, "a strip chip is too narrow to read")
	assert_true(bool((_chips(built["items"])[LeagueHubFilters.ALL_CHIP] as Dictionary)
		.get("in_band", false)), "a strip chip is not clipped to the pinned band")
	var scrolled: Array = LeagueHubFilters.strip(NARROW, flags, plan, true,
		LeagueChrome.HEADER, 120.0)["items"]
	assert_lt(_rect(scrolled, LeagueHubFilters.ALL_CHIP).position.x,
		_rect(built["items"], LeagueHubFilters.ALL_CHIP).position.x,
		"scrolling the strip did not shift its chips")


func test_the_strip_band_paints_only_inside_its_view() -> void:
	var plan := _mixed_day()
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	var built: Dictionary = LeagueHubFilters.strip(DESKTOP, flags, plan, false,
		LeagueChrome.HEADER, 0.0)
	var strip := PinnedStrip.new()
	add_child(strip)
	strip.settle(built["items"], DESKTOP)
	var band := strip.get_node("Band") as Control
	assert_not_null(band, "the strip lost its clipped band")
	assert_true(band.clip_contents, "the strip band does not clip its chips")
	assert_eq(band.position, (built["view"] as Rect2).position, "the band left its view")
	assert_almost_eq(band.size.x, (built["view"] as Rect2).size.x, 0.01,
		"the band took the wrong width")
	assert_gt(band.get_child_count(), 0, "the band pooled no chip")
	strip.queue_free()


func test_same_day_keeps_the_filter_and_a_new_day_resets_it() -> void:
	var fake := Fake.new()
	assert_false(LeagueHubFilters.sync(fake.state, "2026-09-12"), "the first sync moved a filter")
	fake.state.hub_filter = {"league": "LL", "interest": true}
	assert_false(LeagueHubFilters.sync(fake.state, "2026-09-12"),
		"a same-day refresh reset the filter")
	assert_eq(str(fake.state.hub_filter["league"]), "LL", "a same-day refresh lost the league")
	var entry := LeagueNavStack.snapshot(fake)
	assert_eq(str((entry["hub_filter"] as Dictionary)["league"]), "LL",
		"the nav snapshot dropped the hub filter")
	var restored := Fake.new()
	LeagueNavStack.restore(restored, entry)
	assert_eq(str(restored.state.hub_filter["league"]), "LL",
		"coming back to the hub lost the league filter")
	assert_true(bool(restored.state.hub_filter["interest"]),
		"coming back to the hub lost FOLLOWED")
	assert_true(LeagueHubFilters.sync(fake.state, "2026-09-13"),
		"a new calendar day kept the old filter")
	assert_eq(str(fake.state.hub_filter["league"]), "", "a new day kept the league chip")
	assert_false(bool(fake.state.hub_filter["interest"]), "a new day kept FOLLOWED")


func test_the_hub_chip_doors_toggle_and_clear_the_filter() -> void:
	var fake := Fake.new()
	fake.state.hub_filter = {"league": "", "interest": false}
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "LL"),
		"the LL chip took no press")
	assert_eq(str(fake.state.hub_filter["league"]), "LL", "the LL chip was not recorded")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "LL"),
		"the LL chip did not take a second press")
	assert_eq(str(fake.state.hub_filter["league"]), "", "the LL chip did not toggle back")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.INTEREST_CHIP),
		"FOLLOWED took no press")
	assert_true(bool(fake.state.hub_filter["interest"]), "FOLLOWED was not recorded")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.INTEREST_CHIP),
		"FOLLOWED did not take a second press")
	assert_false(bool(fake.state.hub_filter["interest"]), "FOLLOWED did not toggle off")
	fake.mode = LeagueScreen.MODE_TABLE
	assert_false(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "PL"),
		"a hub chip answered from another sheet")


func test_the_view_feeds_the_hub_its_filter_and_scroll() -> void:
	var fake := Fake.new()
	fake.state.hub_filter = {"league": "LL", "interest": true}
	fake.state.hub_scroll = 42.0
	var view: Dictionary = LeagueView.build(fake)
	assert_eq(str((view["filters"] as Dictionary)["league"]), "LL",
		"the hub view lost the league filter")
	assert_true(bool((view["filters"] as Dictionary)["interest"]),
		"the hub view lost FOLLOWED")
	assert_almost_eq(float(view["hub_scroll"]), 42.0, 0.01, "the hub view lost its strip scroll")


func test_a_wipe_resets_the_filter_and_the_strip_scroll() -> void:
	var fake := Fake.new()
	fake.state.hub_filter = {"league": "PL", "interest": true}
	fake.state.hub_scroll = 88.0
	fake.state.hub_filter_date = "2026-09-12"
	LeagueHubFilters.reset(fake.state)
	assert_eq(str(fake.state.hub_filter["league"]), "", "reset kept the league chip")
	assert_false(bool(fake.state.hub_filter["interest"]), "reset kept FOLLOWED")
	assert_eq(str(fake.state.hub_filter_date), "", "reset kept the tracked date")


func test_the_input_swipes_the_strip_only_inside_its_band() -> void:
	var fake := Fake.new()
	fake.hub.filter_max = 200.0
	fake.hub.filter_band = Rect2(24.0, LeagueChrome.HEADER, 300.0, 46.0)
	var input := LeagueScreenInput.new(fake)
	fake.drag_from = Vector2(100.0, LeagueChrome.HEADER + 10.0)
	input.scroll_by(0.0, 80.0)
	assert_almost_eq(float(fake.state.hub_scroll), 80.0, 0.01,
		"a swipe inside the band did not scroll the strip")
	fake.state.hub_scroll = 0.0
	fake.drag_from = Vector2(100.0, 700.0)
	input.scroll_by(0.0, 80.0)
	assert_almost_eq(float(fake.state.hub_scroll), 0.0, 0.01,
		"a swipe outside the band scrolled the strip")
