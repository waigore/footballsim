extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_dev_ui_1359")
var CACHE_DIR := TestScratch.dir("cache_dev_ui_1359")
const SEED := 7359
const DATE := "2026-08-20"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonCore.create("_dev_ui_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the dev UI pristine was not created")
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
	assert_true(open_ready, "the dev UI pristine was never minted")
	var restored := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func _ids(page: Dictionary) -> Array:
	var out: Array = []
	for block in page.get("blocks", []):
		for door in block.get("items", []) if str(block.get("k", "")) == "door" else []:
			out.append(str((door as Dictionary).get("id", "")))
	return out


func _section_after(page: Dictionary, title: String) -> Array:
	var out: Array = []
	var in_section := false
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section":
			if in_section:
				break
			if str(block.get("text", "")) == title:
				in_section = true
			continue
		if in_section:
			out.append(block)
	return out


func _academy_player() -> Dictionary:
	return PLDatabase.row(
		"SELECT id, club_id FROM player WHERE roster = 'academy' ORDER BY id LIMIT 1;")


func test_the_player_page_shows_the_squad_as_academy_for_youth() -> void:
	var season := _fresh("Dev Squad Label")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var squad := ""
	for block in page.get("blocks", []):
		if str(block.get("k", "")) != "kv":
			continue
		for item in block.get("items", []):
			if str((item as Array)[0]) == "SQUAD":
				squad = str((item as Array)[1])
	assert_eq(squad, "ACADEMY", "an academy player read %s" % squad)


func test_the_player_page_carries_a_development_section_and_curve() -> void:
	var season := _fresh("Dev Section")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var section := _section_after(page, "DEVELOPMENT")
	assert_gt(section.size(), 0, "the DEVELOPMENT section is missing")
	var kinds: Array = []
	for block in section:
		kinds.append(str(block.get("k", "")))
	assert_has(kinds, "kv", "the section lost its summary")
	assert_has(kinds, "curve", "the OVERVIEW lost its curve")
	assert_has(kinds, "door", "the section lost its view toggle")
	var ids := _ids(page)
	assert_has(ids, "dev_view:OVERVIEW", "the OVERVIEW door is missing")
	assert_has(ids, "dev_view:FAMILY", "the FAMILY door is missing")


func test_the_family_view_swaps_the_curve_for_a_table() -> void:
	Prefs.save_dev_view("FAMILY")
	var season := _fresh("Dev Family")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var section := _section_after(page, "DEVELOPMENT")
	var kinds: Array = []
	for block in section:
		kinds.append(str(block.get("k", "")))
	assert_has(kinds, "table", "the FAMILY view lost its table")
	assert_false(kinds.has("curve"), "the FAMILY view still paints the curve")
	Prefs.save_dev_view("OVERVIEW")


func test_an_academy_player_page_offers_the_promote_door() -> void:
	var season := _fresh("Dev Promote Door")
	var youth := _academy_player()
	PLDatabase.execute("UPDATE player SET age = 17, date_of_birth = '' WHERE id = ?;",
		[str(youth["id"])])
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var ids := _ids(page)
	assert_has(ids, "promote:%s" % str(youth["id"]), "the PROMOTE door is missing")


func test_a_too_young_academy_player_shows_a_blocked_label() -> void:
	var season := _fresh("Dev Promote Young")
	var youth := _academy_player()
	PLDatabase.execute("UPDATE player SET age = 15, date_of_birth = '' WHERE id = ?;",
		[str(youth["id"])])
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var section := _section_after(page, "DEVELOPMENT")
	var text := ""
	for block in section:
		if str(block.get("k", "")) != "door":
			continue
		for door in block.get("items", []):
			if str((door as Dictionary).get("text", "")) == "TOO YOUNG":
				text = "TOO YOUNG"
	assert_eq(text, "TOO YOUNG", "a blocked promotion lost its label")
	assert_false(_ids(page).any(func(id): return str(id).begins_with("promote:")),
		"a blocked promotion offered a live door")


func test_the_club_page_shows_the_academy_hub_after_the_squad() -> void:
	var season := _fresh("Dev Club Hub")
	var youth := _academy_player()
	var club := str(youth["club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club, "SIMPLIFIED")
	var titles: Array = []
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section":
			titles.append(str(block.get("text", "")))
	var squad_at := titles.find("SQUAD")
	var academy_at := -1
	for i in range(titles.size()):
		if str(titles[i]).begins_with("ACADEMY"):
			academy_at = i
			break
	assert_gte(squad_at, 0, "the club page lost its SQUAD section")
	assert_gt(academy_at, squad_at, "the ACADEMY hub does not follow SQUAD")
	var section := _section_after(page, str(titles[academy_at]))
	var kinds: Array = []
	for block in section:
		kinds.append(str(block.get("k", "")))
	assert_has(kinds, "kv", "the hub lost its grades")
	assert_has(kinds, "table", "the hub lost its youth table")
	var grades := 0
	for block in section:
		if str(block.get("k", "")) == "kv":
			for item in block.get("items", []):
				var key := str((item as Array)[0])
				if key in ["FACILITIES", "COACHING", "MENTORING"]:
					grades += 1
	assert_eq(grades, 3, "the hub does not show all three grades")


func test_the_academy_table_rows_carry_a_promote_action() -> void:
	var season := _fresh("Dev Academy Table")
	var youth := _academy_player()
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?",
		[str(youth["id"])])
	var club := str(youth["club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club, "SIMPLIFIED")
	var table := {}
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "table" and (block.get("cols", []) as Array).has("ACTION"):
			table = block
	assert_false(table.is_empty(), "the academy table lost its ACTION column")
	var live := 0
	for row in table.get("rows", []):
		var action: Dictionary = (row as Dictionary).get("action", {})
		if bool(action.get("enabled", false)):
			live += 1
			assert_true(str(action.get("id", "")).begins_with("promote:"),
				"a promote action carries the wrong id")
	assert_gt(live, 0, "no academy row offered a live promotion")


func test_a_stub_club_shows_no_academy_hub() -> void:
	var season := _fresh("Dev Stub Club")
	var stub := str(PLDatabase.row(
		"SELECT id FROM club WHERE stub = 1 ORDER BY id LIMIT 1;").get("id", ""))
	assert_ne(stub, "", "the probe found no stub club")
	var page := WikiModel.page(WikiModel.TEAM, stub, "SIMPLIFIED")
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section":
			assert_false(str(block.get("text", "")).begins_with("ACADEMY"),
				"a stub club shows an academy hub")


func _section_index(blocks: Array, title: String) -> int:
	for i in range(blocks.size()):
		var block: Dictionary = blocks[i]
		if str(block.get("k", "")) == "section" and str(block.get("text", "")) == title:
			return i
	return -1


func test_the_overview_shows_four_archetype_examples_after_promote() -> void:
	var season := _fresh("Dev Archetypes")
	Prefs.save_dev_view("OVERVIEW")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var blocks: Array = page["blocks"]
	var example_at := _section_index(blocks, "EXAMPLE CURVES")
	assert_gte(example_at, 0, "the OVERVIEW lost its EXAMPLE CURVES section")
	var promote_at := -1
	for i in range(blocks.size()):
		var block: Dictionary = blocks[i]
		if str(block.get("k", "")) != "door":
			continue
		for door in block.get("items", []):
			if str((door as Dictionary).get("id", "")).begins_with("promote:"):
				promote_at = i
	assert_gte(promote_at, 0, "the academy player lost the PROMOTE door")
	assert_lt(promote_at, example_at, "EXAMPLE CURVES buried the PROMOTE door")
	var intro := ""
	for raw in blocks.slice(example_at + 1):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "note":
			intro = str(block.get("text", ""))
			break
	assert_eq(intro, "HOW FOUR TYPICAL PLAYERS DEVELOP UNDER THE SAME MODEL",
		"the example intro drifted")
	var titles: Array = []
	for raw in blocks.slice(example_at + 1):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "curve" and bool(block.get("mini", false)):
			titles.append(str(block.get("title", "")))
	assert_eq(titles, ["WONDERKID · EARLY RISE", "AVERAGE STARTER · PRIME",
		"LATE BLOOMER · LATE PEAK", "DECLINING VETERAN · PAST PEAK"],
		"the four example cards drifted")
	var desktop := WikiBodyLayout.build(blocks, 1112.0, false)
	var mini: Array = []
	for row in desktop["rows"]:
		if str(row.get("k", "")) == "curve" and bool(row.get("mini", false)):
			mini.append(row)
	assert_eq(mini.size(), 4, "the desktop laid out the wrong number of examples")
	var xs := {}
	var ys := {}
	for row in mini:
		var rect: Rect2 = row["rect"]
		xs[snappedf(rect.position.x, 0.1)] = true
		ys[snappedf(rect.position.y, 0.1)] = true
	assert_eq(xs.size(), 2, "the desktop examples are not two columns")
	assert_eq(ys.size(), 2, "the desktop examples are not two rows")
	var compact := WikiBodyLayout.build(blocks, 400.0, true)
	mini.clear()
	ys.clear()
	for row in compact["rows"]:
		if str(row.get("k", "")) == "curve" and bool(row.get("mini", false)):
			mini.append(row)
			ys[snappedf((row["rect"] as Rect2).position.y, 0.1)] = true
	assert_eq(mini.size(), 4, "the phone laid out the wrong number of examples")
	assert_eq(ys.size(), 4, "the phone examples did not stack 1x4")
	for row in mini:
		assert_almost_eq((row["rect"] as Rect2).position.x, 0.0, 0.01,
			"a stacked phone example kept a grid column")
	Prefs.save_dev_view("OVERVIEW")


func test_the_family_view_omits_the_archetype_examples() -> void:
	var season := _fresh("Dev No Archetypes")
	Prefs.save_dev_view("FAMILY")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	assert_eq(_section_index(page["blocks"], "EXAMPLE CURVES"), -1,
		"the FAMILY view kept the example curves")
	Prefs.save_dev_view("OVERVIEW")


func test_the_player_curve_bounds_cover_its_history_and_projection() -> void:
	var season := _fresh("Dev Curve Bounds")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var curve := {}
	for block in page["blocks"]:
		if str(block.get("k", "")) == "curve" and not bool(block.get("mini", false)):
			curve = block
			break
	assert_false(curve.is_empty(), "the overview lost its curve")
	var values: Array = [int((curve["current"] as Array)[1])]
	for raw in curve.get("history", []):
		values.append(int((raw as Dictionary).get("ovr", 0)))
	for raw in curve.get("projection", []):
		values.append(int((raw as Dictionary).get("ovr", 0)))
	for raw in page["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) != "kv":
			continue
		for item in block.get("items", []):
			if str((item as Array)[0]) == "POTENTIAL":
				values.append(int(str((item as Array)[1])))
	assert_gte(int(curve["y_min"]), 0, "the curve has a negative floor")
	assert_gte(int(curve["y_max"]) - int(curve["y_min"]), 6, "the curve span is under six OVR")
	for raw_value in values:
		assert_lte(int(curve["y_min"]), int(raw_value), "a plotted value fell under the axis")
		assert_gte(int(curve["y_max"]), int(raw_value), "a plotted value rose over the axis")


func test_a_free_agent_notice_is_a_note_row_below_the_curve() -> void:
	var season := _fresh("Dev Free Agent Note")
	var youth := _academy_player()
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [str(youth["id"])])
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var blocks: Array = page["blocks"]
	var curve_at := -1
	for i in range(blocks.size()):
		var block: Dictionary = blocks[i]
		if str(block.get("k", "")) == "curve" and not bool(block.get("mini", false)):
			curve_at = i
			assert_eq(str(block.get("label", "")), "", "the note stayed inside the curve row")
			break
	assert_gte(curve_at, 0, "the free agent lost his curve")
	assert_eq(str((blocks[curve_at + 1] as Dictionary).get("k", "")), "note",
		"the free agent notice is not a note row below the curve")
	assert_eq(str((blocks[curve_at + 1] as Dictionary).get("text", "")),
		"NO CLUB ENVIRONMENT — PROJECTION ASSUMES NO GROWTH",
		"the free agent notice drifted")
