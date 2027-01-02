extends GdToolsTest


const PRISTINE := "_rules_ui_1490.sqlite"

var SAVE_DIR := TestScratch.dir("saves_rules_ui_1490")
var CACHE_DIR := TestScratch.dir("cache_rules_ui_1490")
var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestWorldCache.open("_rules_1490", "generated", "fixture_days", 9107,
		["PL"], true, [], true)
	assert_not_null(built, "_rules_1490 was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	pristine_ready = true


func after_all() -> void:
	pristine_ready = false
	for item in opened:
		item.close()
	opened.clear()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.save_dir = ""
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _season() -> LeagueSeasonClock:
	assert_true(pristine_ready, "_rules_1490 was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, "_rules_1490", PRISTINE)
	assert_not_null(season, "_rules_1490 was not restored")
	opened.append(season)
	return season


class StubTable extends RefCounted:
	var league_tab := ""


class StubBook extends RefCounted:
	var table := StubTable.new()


class StubSheets extends RefCounted:
	var book := StubBook.new()


class StubPages extends RefCounted:
	func push_page() -> void:
		pass


class StubScreen extends Node:
	var state := LeagueUiState.new()
	var refreshed := 0
	const MODE_TABLE := "table"
	const MODE_RULES := "rules"
	const MODE_EUROPE := "europe"
	const MODE_EUROPE_STAGE := "europe_stage"
	const MODE_CONMEBOL := "conmebol"
	const MODE_CONMEBOL_STAGE := "conmebol_stage"
	const MODE_AFC := "afc"
	const MODE_AFC_STAGE := "afc_stage"

	var season: LeagueSeasonClock = null
	var mode := "rules"
	var pages := StubPages.new()
	var sheets := StubSheets.new()
	var save = null
	var touch := false

	func refresh() -> void:
		refreshed += 1


func _described() -> Dictionary:
	return {
		"title": "Premier League",
		"subtitle": "ENGLAND · TIER 1",
		"points": {"win": 3, "draw": 1},
		"tiebreakers": ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"],
		"structure": {"clubs": 20, "matchdays": 38, "groups": 1},
		"special": ["RELEGATION HANDS THE BOTTOM PLACES TO CH"],
		"banners": [],
		"continental": {"on": true, "effective": 1,
			"slots": ["UCL · LEAGUE PHASE ×4 (PLACE)", "UEL · LEAGUE PHASE ×1 (FA CUP)"],
			"notes": ["LIVE EPS · ENG / ESP"]},
		"conmebol": {},
	}


func _rows() -> Array:
	var rows: Array = []
	for index in range(20):
		rows.append({
			"club_id": "C%d" % index,
			"name": "Club %d" % index,
			"club_name": "Club %d" % index,
			"position": index + 1,
			"band": "relegation" if index >= 17 else "",
			"destination": "UCL · LEAGUE PHASE" if index < 4 else "MID-TABLE",
			"reason": "PL %d" % (index + 1),
			"provisional": index == 5,
		})
	return rows


func _view(touch: bool, cups: Dictionary = {}) -> Dictionary:
	return {
		"described": _described(),
		"projected": {"ok": true, "rows": _rows(),
			"notes": ["ENTRY ROUNDS COME FROM THE LIVE ACCESS BINDING"], "banners": []},
		"target": "PL", "focus": "C5", "rank": 6, "cups": cups, "playoff": "",
		"what_if": true, "touch": touch,
	}


func test_the_sheet_lays_out_every_club_on_desktop_and_phone() -> void:
	var sheet := LeagueRulesSheet.new()
	for vp in [Vector2(1280, 760), Vector2(360, 640)]:
		var items: Array = sheet.layout(vp, _view(vp.x < 500.0))
		var heads := 0
		var rows := 0
		var chips: Array = []
		var back := false
		for item in items:
			var entry: Dictionary = item
			var rect: Rect2 = entry["rect"]
			assert_lte(rect.end.x, vp.x + 0.5, "an item runs off the right at %s" % vp)
			match str(entry.get("kind", "")):
				"rules_head":
					heads += 1
					assert_true(bool(entry.get("sticky", false)), "the head is not sticky")
				"rules_row":
					rows += 1
					var row: Dictionary = entry["row"]
					assert_true(str(row.get("club_name", "")) != "", "a row lost its club")
				"chip":
					chips.append(str(entry.get("id", "")))
				"button":
					back = back or str(entry.get("id", "")) == "back"
		assert_eq(heads, 1, "the sheet lost its column band at %s" % vp)
		assert_eq(rows, 20, "the sheet lost a club row at %s" % vp)
		assert_true(back, "the sheet lost its BACK door at %s" % vp)
		assert_true(chips.has("rules:rank:down"), "the rank stepper is missing")
		assert_true(chips.has("rules:rank:up"), "the rank stepper is missing")
		assert_true(chips.has("rules:reset"), "the reset chip is missing")


func test_a_long_tiebreak_chain_wraps_and_keeps_every_step() -> void:
	var chain := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "WINS", "HEAD-TO-HEAD POINTS",
		"HEAD-TO-HEAD GOAL DIFFERENCE", "FEWEST FAIR PLAY POINTS", "AWAY GOAL DIFFERENCE",
		"AWAY GOALS FOR", "AWAY WINS", "FEWEST RED CARDS", "DRAWING OF LOTS"]
	assert_eq(LeagueRulesSheet.chain_lines(["POINTS", "GOALS FOR"], 600.0),
		["TIEBREAK · POINTS › GOALS FOR"], "a short chain broke onto a second line")
	var sheet := LeagueRulesSheet.new()
	var font: Font = UiTheme.medium()
	for vp in [Vector2(1600, 900), Vector2(1280, 760), Vector2(360, 640)]:
		var view := _view(vp.x < 500.0)
		(view["described"] as Dictionary)["tiebreakers"] = chain
		var lines: Array = []
		for item in sheet.layout(vp, view):
			var entry: Dictionary = item
			if str(entry.get("kind", "")) != "note":
				continue
			var label := str(entry.get("label", ""))
			assert_lte(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				maxi(UiTheme.font_size(&"TypeCaption"), ChromeDensity.min_units())).x,
				(entry["rect"] as Rect2).size.x,
				"a note runs past its column at %s: %s" % [vp, label])
			if label.begins_with("TIEBREAK") or not lines.is_empty() \
					and str(lines[-1]).ends_with("›"):
				lines.append(label)
		assert_gt(lines.size(), 1, "the long chain stayed on one line at %s" % vp)
		var joined := " ".join(PackedStringArray(lines))
		for step in chain:
			assert_true(joined.contains(step), "%s fell off the chain at %s" % [step, vp])


func test_the_sheet_names_the_focused_club_and_its_cup_toggle() -> void:
	var sheet := LeagueRulesSheet.new()
	var items: Array = sheet.layout(Vector2(1280, 760), _view(false, {"FAC": "outside"}))
	var focused := 0
	var cup := ""
	for item in items:
		var entry: Dictionary = item
		if bool(entry.get("focused", false)):
			focused += 1
			assert_eq(str((entry["row"] as Dictionary).get("club_id", "")), "C5",
				"the focused row names another club")
		if str(entry.get("id", "")) == "rules:cup:FAC":
			cup = str(entry.get("label", ""))
			assert_true(bool(entry.get("selected", false)), "the chosen cup mode reads unset")
	assert_eq(focused, 1, "the sheet highlighted no club")
	assert_true(cup.find("OUTSIDE WINS") >= 0, "the cup chip does not name its mode: %s" % cup)


func test_the_board_paints_a_zone_for_every_club_name() -> void:
	var sheet := LeagueRulesSheet.new()
	var vp := Vector2(1280, 760)
	var items: Array = sheet.layout(vp, _view(false))
	sheet.settle(items, vp)
	var zones: Array = sheet.rules_layer().name_zones()
	assert_eq(zones.size(), 20, "the board lost a club name zone")
	for zone in zones:
		assert_true(str((zone as Dictionary).get("club_id", "")) != "", "a zone lost its club")


func test_the_column_band_paints_and_stays_while_the_rows_move() -> void:
	var sheet := LeagueRulesSheet.new()
	var vp := Vector2(1280, 760)
	sheet.layout(vp, _view(false))
	var board := sheet.rules_layer()
	var head: Rect2 = board.head_rect()
	assert_true(head.size.x > 0.0, "the column band painted nothing")
	print("HEAD LABELS: ", board.head_labels(), " rect ", board.head_rect())
	assert_has(board.head_labels(), "CLUB", "the column band lost its CLUB label")
	assert_has(board.head_labels(), "PROJECTED DESTINATION",
		"the column band lost its destination label")
	board.sync_sticky(140.0, 0.0)
	assert_almost_eq(board.head_rect().position.y, head.position.y + 140.0, 0.01,
		"the column band did not stick to the clip top")


func test_the_cup_chip_cycles_through_its_three_states() -> void:
	var screen := StubScreen.new()
	var cup := "rules:cup:FAC"
	assert_true(LeagueRulesDoors.press(screen, cup), "the cup chip did not answer")
	assert_eq(str((screen.state.rules["cups"] as Dictionary).get("FAC", "")), "cascade")
	LeagueRulesDoors.press(screen, cup)
	assert_eq(str((screen.state.rules["cups"] as Dictionary).get("FAC", "")), "focus")
	LeagueRulesDoors.press(screen, cup)
	assert_eq(str((screen.state.rules["cups"] as Dictionary).get("FAC", "")), "outside")
	LeagueRulesDoors.press(screen, cup)
	assert_false((screen.state.rules["cups"] as Dictionary).has("FAC"),
		"the fourth tap did not clear the cup")
	screen.free()


func _chip_ids(items: Array) -> Array:
	var out: Array = []
	for item in items:
		var entry: Dictionary = item
		if str(entry.get("kind", "")) == "chip":
			out.append(str(entry.get("id", "")))
	return out


func test_the_playoff_chip_follows_the_league_playoff_places() -> void:
	var sheet := LeagueRulesSheet.new()
	var view := _view(false)
	view["target"] = "ABL"
	(view["described"] as Dictionary)["places"] = {"europe_playoff_places": 4}
	assert_has(_chip_ids(sheet.layout(Vector2(1280, 760), view)), "rules:playoff",
		"the Bundesliga lost its Conference League play-off chip")
	assert_false(_chip_ids(sheet.layout(Vector2(1280, 760), _view(false))).has("rules:playoff"),
		"a league without play-off places grew a play-off chip")


func test_the_playoff_chip_and_the_reset_clear_the_what_if() -> void:
	var screen := StubScreen.new()
	assert_true(LeagueRulesDoors.press(screen, "rules:playoff"), "the play-off chip did not answer")
	assert_eq(str(screen.state.rules["playoff"]), "focus")
	LeagueRulesDoors.press(screen, "rules:playoff")
	assert_eq(str(screen.state.rules["playoff"]), "other")
	LeagueRulesDoors.press(screen, "rules:playoff")
	assert_eq(str(screen.state.rules["playoff"]), "")
	screen.state.rules["cups"] = {"FAC": "outside"}
	assert_true(LeagueRulesDoors.press(screen, "rules:reset"), "the reset chip did not answer")
	assert_true((screen.state.rules["cups"] as Dictionary).is_empty(), "reset kept the cup mode")
	screen.free()


func test_the_reading_builds_from_the_live_projection() -> void:
	var screen: StubScreen = null
	var season := _season()
	if season == null:
		return
	screen = StubScreen.new()
	screen.season = season
	screen.state.rules = {"target": "PL", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
	var view := LeagueRulesSheet.new().view(screen)
	var described: Dictionary = view.get("described", {})
	assert_true(bool(described.get("ok", false)), "the reading did not describe the league")
	assert_true(str(described.get("title", "")).to_upper().contains("PREMIER"),
		"the reading named another league: %s" % str(described.get("title", "")))
	var rows: Array = (view.get("projected", {}) as Dictionary).get("rows", [])
	assert_gte(rows.size(), 20, "the reading projected fewer than every club")
	screen.free()


func test_the_focus_and_the_stepper_move_inside_the_group() -> void:
	var season := _season()
	if season == null:
		return
	var rows: Array = CompetitionProjection.project(season, "PL").get("rows", [])
	if rows.is_empty():
		return
	var first := str((rows[0] as Dictionary).get("club_id", ""))
	var screen := StubScreen.new()
	screen.season = season
	screen.state.rules = {"target": "PL", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
	assert_true(LeagueRulesDoors.press(screen, "rules:focus:" + first), "the focus door did not answer")
	assert_eq(str(screen.state.rules["club_id"]), first, "the focus door named another club")
	assert_eq(int(screen.state.rules["rank"]), 1, "the focus door left the rank alone")
	assert_true(LeagueRulesDoors.press(screen, "rules:rank:up"), "the stepper did not answer")
	assert_eq(int(screen.state.rules["rank"]), 2, "the stepper did not step")
	LeagueRulesDoors.press(screen, "rules:rank:down")
	assert_eq(int(screen.state.rules["rank"]), 1, "the stepper did not step back")
	assert_gte(screen.refreshed, 3, "the doors did not refresh the screen")
	screen.free()


func test_the_open_doors_name_their_competition() -> void:
	var screen := StubScreen.new()
	assert_true(LeagueRulesDoors.press(screen, "europe:rank:IT1"), "the rank row did not answer")
	assert_eq(str(screen.state.rules["target"]), "IT1", "the rank row opened another association")
	assert_true(LeagueRulesDoors.press(screen, "rules:competition:UCL"), "the chip did not answer")
	assert_eq(str(screen.state.rules["target"]), "UCL", "the chip opened another competition")
	screen.state.rules["cups"] = {"FAC": "focus"}
	assert_true(LeagueRulesDoors.press(screen, "rules:open"), "the open door did not answer")
	assert_eq(str(screen.state.rules["target"]), "PL", "the open door did not fall back to the save")
	assert_true((screen.state.rules["cups"] as Dictionary).is_empty(),
		"a re-open kept the old cup state")
	screen.free()


func test_the_open_door_reads_the_table_tab() -> void:
	var screen := StubScreen.new()
	screen.mode = screen.MODE_TABLE
	screen.sheets.book.table.league_tab = "OBO"
	assert_true(LeagueRulesDoors.press(screen, "rules:open"), "the table RULES door did not answer")
	assert_eq(str(screen.state.rules["target"]), "OBO",
		"the table RULES door opened another league")
	screen.free()


func test_the_board_paints_every_kind_of_row() -> void:
	var sheet := LeagueRulesSheet.new()
	var view := _view(false, {"FAC": "focus"})
	view["playoff"] = "focus"
	(view.get("projected", {}) as Dictionary)["notes"] = ["ENTRY ROUNDS COME FROM THE BINDING",
		"UEFA OFF IN THIS SAVE"]
	(view.get("projected", {}) as Dictionary)["banners"] = ["WHAT-IF ACTIVE"]
	sheet.layout(Vector2(1280, 720), view)
	assert_gte(sheet.rules_layer().chip_labels().size(), 2, "the chips did not paint")
	assert_true(sheet.rules_layer().head_labels().has("CLUB"), "the band lost its columns")


func test_an_unknown_door_is_left_to_the_other_owners() -> void:
	var screen := StubScreen.new()
	assert_false(LeagueRulesDoors.press(screen, "tbl:mode:full"),
		"the rules doors swallowed a table door")
	screen.free()


func _chips(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		var entry: Dictionary = item
		if str(entry.get("kind", "")) == "chip" and str(entry.get("id", "")) != "":
			out[str(entry["id"])] = entry
	return out


func test_the_rank_stepper_dims_at_the_projection_limits_before_a_change_is_active() -> void:
	var sheet := LeagueRulesSheet.new()
	var view := _view(false)
	view["active"] = false
	view["focus"] = "C0"
	view["rank"] = 1
	var first := _chips(sheet.layout(Vector2(1280, 760), view))
	assert_true(bool((first["rules:rank:down"] as Dictionary).get("disabled", false)),
		"the minus stepper stayed lit at the first place before a change")
	assert_false(bool((first["rules:rank:up"] as Dictionary).get("disabled", false)),
		"the plus stepper dimmed at the first place before a change")
	view["rank"] = 20
	var last := _chips(sheet.layout(Vector2(1280, 760), view))
	assert_true(bool((last["rules:rank:up"] as Dictionary).get("disabled", false)),
		"the plus stepper stayed lit at the last place before a change")
	assert_false(bool((last["rules:rank:down"] as Dictionary).get("disabled", false)),
		"the minus stepper dimmed at the last place before a change")
	var grouped: Array = []
	for i in range(6):
		grouped.append({"club_id": "A%d" % i, "position": i + 1, "group": "A"})
	for i in range(6):
		grouped.append({"club_id": "B%d" % i, "position": i + 1, "group": "B"})
	view["focus"] = "B0"
	view["rank"] = 6
	(view["projected"] as Dictionary)["rows"] = grouped
	var edge := _chips(sheet.layout(Vector2(1280, 760), view))
	assert_true(bool((edge["rules:rank:up"] as Dictionary).get("disabled", false)),
		"the plus stepper stayed lit at the edge of a split group before a change")
	assert_false(bool((edge["rules:rank:down"] as Dictionary).get("disabled", false)),
		"the minus stepper dimmed inside the split group before a change")
	sheet.board.free()


func test_the_rank_stepper_dims_at_the_projection_limits() -> void:
	var plain: Array = _rows()
	assert_eq(LeagueRulesSheet.rank_limits(plain, "C0"), Vector2i(1, 20),
		"a full table lost its place range")
	var grouped: Array = []
	for i in range(6):
		grouped.append({"club_id": "A%d" % i, "position": i + 1, "group": "A"})
	for i in range(6):
		grouped.append({"club_id": "B%d" % i, "position": i + 1, "group": "B"})
	assert_eq(LeagueRulesSheet.rank_limits(grouped, "B5"), Vector2i(1, 6),
		"a split group lost its place range")
	var sheet := LeagueRulesSheet.new()
	var view := _view(false)
	view["focus"] = "C0"
	view["rank"] = 1
	view["active"] = true
	var first := _chips(sheet.layout(Vector2(1280, 760), view))
	assert_true(bool((first["rules:rank:down"] as Dictionary).get("disabled", false)),
		"the minus stepper stayed lit at the first place")
	assert_false(bool((first["rules:rank:up"] as Dictionary).get("disabled", false)),
		"the plus stepper dimmed at the first place")
	view["rank"] = 20
	var last := _chips(sheet.layout(Vector2(1280, 760), view))
	assert_true(bool((last["rules:rank:up"] as Dictionary).get("disabled", false)),
		"the plus stepper stayed lit at the last place")
	view["focus"] = "B0"
	view["rank"] = 6
	(view["projected"] as Dictionary)["rows"] = grouped
	sheet.layout(Vector2(1280, 760), view)
	var edge := _chips(sheet.layout(Vector2(1280, 760), view))
	assert_true(bool((edge["rules:rank:up"] as Dictionary).get("disabled", false)),
		"the plus stepper stayed lit at the edge of a split group")
	assert_false(bool((edge["rules:rank:down"] as Dictionary).get("disabled", false)),
		"the minus stepper dimmed inside the split group")
	var marks := 0
	for row in sheet.rules_layer()._rows:
		var panel := row["panel"] as Panel
		if not panel.visible:
			continue
		var mark := row["mark"] as Panel
		assert_true(mark.visible, "a rules row lost its round mark")
		var box := mark.get_theme_stylebox("panel") as StyleBoxFlat
		assert_eq(box.bg_color.a > 0.5, marks == 6,
			"the focused mark did not follow the focus")
		marks += 1
	assert_eq(marks, 12, "the grouped board lost rows")
	sheet.board.free()


func test_the_stepper_does_nothing_at_the_limit_and_the_sheet_exposes_holdable_names() -> void:
	var season := _season()
	if season == null:
		return
	var screen := StubScreen.new()
	screen.season = season
	screen.state.rules = {"target": "PL", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
	var rows: Array = CompetitionProjection.project(season, "PL").get("rows", [])
	if rows.is_empty():
		screen.free()
		return
	var first := str((rows[0] as Dictionary).get("club_id", ""))
	LeagueRulesDoors.press(screen, "rules:focus:" + first)
	var before: int = screen.refreshed
	assert_true(LeagueRulesDoors.press(screen, "rules:rank:down"),
		"the stepper did not consume the press")
	assert_eq(int(screen.state.rules["rank"]), 1, "the stepper moved below the first place")
	assert_eq(screen.refreshed, before, "a dimmed stepper refreshed the sheet")
	var sheet := LeagueRulesSheet.new()
	sheet.layout(Vector2(1280.0, 760.0), sheet.view(screen))
	assert_false(sheet.names.zones.is_empty(), "the rules sheet exposed no holdable club names")
	assert_eq(FollowTip.for_names(sheet.names, false)[0], "HOLD A CLUB NAME TO FOLLOW IT",
		"the rules sheet follow tip drifted")
	sheet.board.free()
	screen.free()


func _grid_described() -> Dictionary:
	var described := _described()
	described["conmebol"] = {"notes": [
		"CONMEBOL ENTRANT NOTE THAT IS LONG ENOUGH TO WRAP INSIDE A CELL"]}
	described["entrants"] = [{"name": "Club Carried", "competition": "UCL",
		"round_label": "Q1"}]
	return described


func _grid_view(touch: bool) -> Dictionary:
	var view := _view(touch)
	view["described"] = _grid_described()
	return view


func test_the_rules_info_blocks_flow_on_the_grid() -> void:
	var sheet := LeagueRulesSheet.new()
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var labels := ["RULES & BERTHS", "CONTINENTAL SLOTS", "CONMEBOL",
		"CARRIED OVER ENTRANTS"]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vi in range(viewports.size()):
			var vp: Vector2 = viewports[vi]
			var view := _grid_view(vp.x < 500.0)
			var items: Array = sheet.layout(vp, view)
			var grid := TestPanelGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, int(expected[vi]), "rules columns drifted at %s" % vp)
			var found: Array = []
			var heads := 0
			for raw in items:
				var item: Dictionary = raw
				var kind := str(item.get("kind", ""))
				var label := str(item.get("label", ""))
				if kind == "caption":
					for prefix in labels:
						if label.begins_with(prefix):
							found.append(item)
				if kind == "rules_head":
					heads += 1
				var rect: Rect2 = item["rect"]
				if kind == "rules_head" or kind == "rules_row":
					assert_almost_eq(rect.position.x, 24.0, 0.01,
						"a projected row left the margin at %s" % vp)
					assert_almost_eq(rect.size.x, vp.x - 48.0, 0.01,
						"a projected row lost its width at %s" % vp)
			assert_eq(found.size(), 4, "the rules sheet lost an info block at %s" % vp)
			assert_eq(heads, 1, "the rules sheet lost its projected head at %s" % vp)
			for i in range(found.size()):
				var rect: Rect2 = (found[i] as Dictionary)["rect"]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"an info block left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"an info block lost its cell width at %s" % vp)
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"an info block ran past the margin at %s" % vp)
				if i % cols > 0:
					assert_almost_eq(rect.position.y,
						((found[i - 1] as Dictionary)["rect"] as Rect2).position.y, 0.01,
						"an info block row split at %s" % vp)
				elif i > 0:
					assert_gt(rect.position.y,
						((found[i - cols] as Dictionary)["rect"] as Rect2).position.y,
						"the second info-block row overlaps at %s" % vp)
			var cell_notes := 0
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) != "note":
					continue
				var rect: Rect2 = item["rect"]
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"an info-block note ran past the margin at %s" % vp)
				if absf(rect.size.x - cell_w) < 0.01:
					cell_notes += 1
			assert_gt(cell_notes, 4, "the info blocks lost their notes at %s" % vp)
			row.append([cols, cell_w, ((found[0] as Dictionary)["rect"] as Rect2).position.x])
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the rules grid moved with display density")
	var plain: Array = sheet.layout(Vector2(1600, 900), _view(false))
	var plain_labels: Array = []
	for raw in plain:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "caption":
			plain_labels.append(str(item.get("label", "")))
	assert_false(plain_labels.has("CONMEBOL"), "an empty CONMEBOL block was laid out")
	assert_false(plain_labels.has("CARRIED OVER ENTRANTS"),
		"an empty entrants block was laid out")


func test_a_long_info_note_wraps_inside_its_grid_cell() -> void:
	var sheet := LeagueRulesSheet.new()
	var view := _grid_view(false)
	var described: Dictionary = view["described"]
	described["special"] = [
		"A VERY LONG SPECIAL NOTE THAT MUST WRAP ACROSS SEVERAL LINES ".repeat(4)]
	(described["continental"] as Dictionary)["notes"] = [
		"ANOTHER LONG CONTINENTAL NOTE THAT MUST STAY INSIDE ITS CELL TOO ".repeat(3)]
	described["banners"] = [
		"A BANNER LINE THAT IS LONG ENOUGH TO WRAP INSIDE A THREE-COLUMN CELL ".repeat(3)]
	var font: Font = UiTheme.medium()
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(411, 914)]:
		var grid := TestPanelGrid.layout(vp)
		var cell_w := float(grid["cell_w"])
		var items: Array = sheet.layout(vp, view)
		var cell_notes := 0
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) != "note":
				continue
			var rect: Rect2 = item["rect"]
			var label := str(item.get("label", ""))
			assert_lte(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				maxi(UiTheme.font_size(&"TypeCaption"), ChromeDensity.min_units())).x,
				rect.size.x + 0.01,
				"a rules note runs past its column at %s: %s" % [vp, label])
			if absf(rect.size.x - cell_w) < 0.01:
				cell_notes += 1
		assert_gt(cell_notes, 6, "the long info notes did not wrap at %s" % vp)
	sheet.board.free()
