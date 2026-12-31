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
	var wide := WikiBodyLayout.build(blocks, 1552.0, false)
	var wide_cells: Array = []
	for row in wide["rows"]:
		if str(row.get("k", "")) == "curve" and bool(row.get("mini", false)):
			wide_cells.append(row["rect"])
	assert_eq(wide_cells.size(), 4, "the wide examples lost a curve")
	var wide_xs := {}
	var wide_ys := {}
	for raw in wide_cells:
		var rect: Rect2 = raw
		wide_xs[snappedf(rect.position.x, 0.1)] = true
		wide_ys[snappedf(rect.position.y, 0.1)] = true
	assert_eq(wide_xs.size(), 3, "the wide examples are not three columns")
	assert_eq(wide_ys.size(), 2, "the wide examples are not 3 + 1 rows")
	var wide_w: float = (1552.0 - 24.0) / 3.0
	for i in range(wide_cells.size()):
		var rect: Rect2 = wide_cells[i]
		assert_almost_eq(rect.position.x, float(i % 3) * (wide_w + 12.0), 0.01,
			"a wide example left its grid column")
	var grades: Array = [{"k": "kv", "wrap": true, "stack_compact": true, "items": [
		["FACILITIES", "4 / 5", true, "Training ground quality."],
		["COACHING", "3 / 5", true, "Coaching quality."],
		["MENTORING", "2 / 5", true, "Mentoring quality."]]}]
	var wide_grades := WikiBodyLayout.build(grades, 1552.0, false)
	assert_eq(int((wide_grades["rows"][0] as Dictionary).get("cols", 0)), 3,
		"the wide grade block is not three columns")
	var stacked_grades := WikiBodyLayout.build(grades, 363.0, true)
	assert_eq(int((stacked_grades["rows"][0] as Dictionary).get("cols", 0)), 1,
		"the compact grade block did not stay one column")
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


func _academy_blocks(page: Dictionary) -> Array:
	var blocks: Array = page.get("blocks", [])
	var out: Array = []
	var inside := false
	for raw in blocks:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "section":
			if inside:
				break
			if str(block.get("text", "")).begins_with("ACADEMY"):
				inside = true
			continue
		if inside:
			out.append(block)
	return out


func test_the_club_academy_block_explains_grades_effects_and_mentors() -> void:
	var season := _fresh("Dev Academy Explain")
	var youth := _academy_player()
	var club_id := str(youth["club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club_id, "SIMPLIFIED")
	var section := _academy_blocks(page)
	assert_gt(section.size(), 0, "the ACADEMY section is missing")
	var grade_block := {}
	var facts_block := {}
	var notes: Array = []
	var has_table := false
	for raw in section:
		var block: Dictionary = raw
		var kind := str(block.get("k", ""))
		if kind == "kv":
			grade_block = block
		elif kind == "facts":
			facts_block = block
		elif kind == "note":
			notes.append(str(block.get("text", "")))
		elif kind == "table":
			has_table = true
	assert_false(grade_block.is_empty(), "the academy lost its grade block")
	assert_true(bool(grade_block.get("wrap", false)), "the grade block does not wrap")
	assert_true(bool(grade_block.get("stack_compact", false)),
		"the grade block does not stack on compact phones")
	var grades := DevelopmentView.grades(club_id)
	var items: Array = grade_block.get("items", [])
	assert_eq(items.size(), 3, "the academy lost a grade row")
	for i in range(AcademyGradeEffects.AXES.size()):
		var key := str(AcademyGradeEffects.AXES[i])
		var item: Array = items[i]
		assert_eq(str(item[0]), key.to_upper(), "%s label drifted" % key)
		assert_eq(str(item[1]), AcademyGradeEffects.dashboard_value(grades, key),
			"%s dashboard value drifted" % key)
		assert_eq(str(item[3]), AcademyGradeEffects.description(key),
			"%s description drifted" % key)
	assert_false(facts_block.is_empty(), "the academy lost its effect block")
	var day := str((season.save as Variant).current_date()) if season.save != null else ""
	var expected := AcademyGradeEffects.effect_rows(grades,
		DevelopmentView.club_players(club_id), false, day)
	var facts: Array = facts_block.get("items", [])
	assert_eq(facts.size(), 5, "the academy effect block lost a row")
	for i in range(5):
		var fact: Dictionary = facts[i]
		var want: Dictionary = expected[i]
		assert_eq(str(fact.get("label", "")), str(want["label"]).to_upper(),
			"effect label %d drifted" % i)
		assert_eq(str(fact.get("value", "")), str(want["value"]),
			"effect value %d drifted" % i)
	assert_has(notes, AcademyGradeEffects.mentor_note(false), "missing mentor rule note")
	assert_has(notes, AcademyGradeEffects.WHAT_CHANGES, "missing what-changes note")
	assert_true(has_table, "the existing youth table was lost")
	assert_gt(AcademyGradeEffects.WHAT_CHANGES.length(), 130,
		"the what-changes note should be longer than the old truncation limit")
	var built := WikiBodyLayout.build([{"k": "note",
		"text": AcademyGradeEffects.WHAT_CHANGES}], 300.0, true)
	assert_gt(((built["rows"][0] as Dictionary)["rect"] as Rect2).size.y,
		WikiBodyLayout.NOTE_H, "a long note did not grow its row")
	var compact := WikiBodyLayout.build(section, 360.0, true)
	var stacked := 0
	for raw in compact["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) == "kv":
			assert_eq(int(row.get("cols", 0)), 1, "compact grades did not stack")
			stacked += 1
	assert_eq(stacked, 3, "compact grades should stack one per row")


func test_the_academy_block_reads_zero_developing_players_cleanly() -> void:
	var season := _fresh("Dev Academy Zero")
	var youth := _academy_player()
	var club_id := str(youth["club_id"])
	PLDatabase.execute(
		"UPDATE player SET age = 40, date_of_birth = '1980-01-01' WHERE club_id = ?;",
		[club_id])
	var page := WikiModel.page(WikiModel.TEAM, club_id, "SIMPLIFIED")
	var value := ""
	for raw in _academy_blocks(page):
		var block: Dictionary = raw
		if str(block.get("k", "")) != "facts":
			continue
		for effect in block.get("items", []):
			if str((effect as Dictionary).get("label", "")) == "PLAYERS WITH A MENTOR NOW":
				value = str((effect as Dictionary).get("value", ""))
	assert_eq(value, "0 developing players",
		"zero developing players should not read 0 of 0")


func _summary_items(page: Dictionary) -> Array:
	for raw in _section_after(page, "DEVELOPMENT"):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "kv":
			return block.get("items", [])
	return []


func _expected_projection(row: Dictionary, role: String, club_id: String,
		from_age: float, to_age: float) -> Array:
	var subs: Dictionary = JSON.parse_string(str(row.get("sub_exact", "{}")))
	var ceiling: Dictionary = JSON.parse_string(str(row.get("sub_ceiling", "{}")))
	var floor_map: Dictionary = JSON.parse_string(str(row.get("sub_floor", "{}")))
	var player_id := str(row.get("player_id", ""))
	var facts := DevelopmentView.player_facts(player_id)
	var extras: Dictionary = {}
	var raw_extras: Variant = facts.get("extras", "{}")
	if raw_extras is Dictionary:
		extras = raw_extras
	elif str(raw_extras) != "":
		var parsed: Variant = JSON.parse_string(str(raw_extras))
		extras = parsed if parsed is Dictionary else {}
	var intl_rep := int(extras.get("international_reputation", 1))
	var free_agent := club_id == ""
	var has_mentor := false
	if not free_agent:
		has_mentor = DevelopmentTick.has_mentor(player_id,
			DevelopmentView.club_players(club_id))
	var cards := DevelopmentCurve.project_cards(subs, ceiling, floor_map,
		float(row.get("peak_age", 27.0)), role, DevelopmentBootstrap.grades(club_id),
		has_mentor, from_age, to_age, intl_rep, int(row.get("curve_seed", 0)),
		player_id, WikiPlayerDevelopment._save_seed(), free_agent)
	var out: Array = []
	for raw in cards:
		out.append({"age": float((raw as Dictionary).get("age", from_age)),
			"ovr": int((raw as Dictionary).get("ovr", 0))})
	return out


func test_the_development_summary_shows_proj_peak_between_current_and_potential() -> void:
	var season := _fresh("Dev Proj Peak")
	Prefs.save_dev_view("OVERVIEW")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var items := _summary_items(page)
	var keys: Array = []
	for item in items:
		keys.append(str((item as Array)[0]))
	assert_eq(keys.slice(0, 3), ["CURRENT", "PROJ. PEAK", "POTENTIAL"],
		"the summary lost the CURRENT / PROJ. PEAK / POTENTIAL order")
	var current := int(str((items[0] as Array)[1]))
	var projected_peak := int(str((items[1] as Array)[1]))
	assert_gte(projected_peak, current, "the projected peak slid under current")
	var curve := {}
	for raw in page["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "curve" and not bool(block.get("mini", false)):
			curve = block
			break
	assert_false(curve.is_empty(), "the overview lost its main curve")
	var expected := current
	for raw in curve.get("projection", []):
		expected = maxi(expected, int((raw as Dictionary).get("ovr", 0)))
	assert_eq(projected_peak, expected, "PROJ. PEAK disagrees with the projected curve")
	Prefs.save_dev_view("FAMILY")
	var family := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var family_items := _summary_items(family)
	assert_eq(str((family_items[1] as Array)[0]), "PROJ. PEAK",
		"the FAMILY view lost its PROJ. PEAK readout")
	assert_eq(str((family_items[1] as Array)[1]), str(projected_peak),
		"the FAMILY view shows a different projected peak")
	Prefs.save_dev_view("OVERVIEW")


func test_the_player_curve_carries_its_potential_ceiling_into_the_layout() -> void:
	var season := _fresh("Dev Curve Ceiling")
	Prefs.save_dev_view("OVERVIEW")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	var potential := 0
	for item in _summary_items(page):
		if str((item as Array)[0]) == "POTENTIAL":
			potential = int(str((item as Array)[1]))
	assert_gt(potential, 0, "the fixture player has no potential")
	var curve := {}
	for raw in page["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "curve" and not bool(block.get("mini", false)):
			curve = block
			break
	assert_false(curve.is_empty(), "the overview lost its main curve")
	assert_eq(int(curve.get("potential", 0)), potential,
		"the curve block did not carry the player's potential ceiling")
	assert_lte(int(curve.get("y_min", 0)), potential, "the ceiling fell under the y axis")
	assert_gte(int(curve.get("y_max", 0)), potential, "the ceiling rose over the y axis")
	var built := WikiBodyLayout.build(page["blocks"], 900.0, false)
	var laid_main := {}
	var minis: Array = []
	for raw in built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "curve":
			continue
		if bool(row.get("mini", false)):
			minis.append(row)
		else:
			laid_main = row
	assert_false(laid_main.is_empty(), "the layout lost the main curve")
	assert_eq(int(laid_main.get("potential", 0)), potential,
		"WikiChartLayout dropped the potential ceiling")
	assert_eq(minis.size(), 4, "the layout lost the example curves")
	for raw in minis:
		var node := WikiRow.new()
		add_child(node)
		node.size = Vector2(360.0, 120.0)
		node.show_row(raw as Dictionary, false)
		assert_null(node.get_node_or_null("PotentialLabel"),
			"a mini example card painted a POT label")
		for child in node.get_children():
			assert_false(str(child.name).begins_with("PotentialLine"),
				"a mini example card painted a ceiling hairline")
		node.queue_free()
	Prefs.save_dev_view("OVERVIEW")


func test_the_projection_matches_live_tick_helpers_and_reads_international_reputation() -> void:
	var season := _fresh("Dev Parity Rep")
	var target := ""
	var club_id := ""
	var role := ""
	for raw in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.role FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id "
			+ "WHERE p.club_id != '' ORDER BY p.id LIMIT 80;"):
		var candidate: Dictionary = raw
		var development := DevelopmentView.row(str(candidate["id"]))
		var subs := JSON.parse_string(str(development.get("sub_exact", "{}")))
		if not (subs is Dictionary) or (subs as Dictionary).is_empty():
			continue
		var card_role := str(candidate["role"])
		if int(FCRatings.card(subs, card_role, 4)["ovr"]) \
				== int(FCRatings.card(subs, card_role, 1)["ovr"]):
			continue
		target = str(candidate["id"])
		club_id = str(candidate["club_id"])
		role = card_role
		break
	assert_ne(target, "", "the fixture found no player whose reputation moves the card")
	var stored := str(PLDatabase.row(
		"SELECT extras FROM player WHERE id = ?;", [target]).get("extras", ""))
	var extras: Dictionary = {}
	if stored != "":
		var parsed: Variant = JSON.parse_string(stored)
		extras = parsed if parsed is Dictionary else {}
	extras["international_reputation"] = 4
	PLDatabase.execute("UPDATE player SET extras = ? WHERE id = ?;",
		[JSON.stringify(extras), target])
	var row := DevelopmentView.row(target)
	var high: Array = WikiPlayerDevelopment._projection(row, role, club_id, 17.0, 24.0)
	assert_gt(high.size(), 1, "the projection returned no points")
	assert_eq(high, _expected_projection(row, role, club_id, 17.0, 24.0),
		"the projection did not read the cell-extras reputation")
	var low_extras := extras.duplicate()
	low_extras["international_reputation"] = 1
	PLDatabase.execute("UPDATE player SET extras = ? WHERE id = ?;",
		[JSON.stringify(low_extras), target])
	var low: Array = WikiPlayerDevelopment._projection(row, role, club_id, 17.0, 24.0)
	assert_eq(low, _expected_projection(row, role, club_id, 17.0, 24.0),
		"the low-reputation projection drifted from the live-tick helpers")
	assert_ne(high, low, "international reputation never moved the projected curve")


func test_the_projection_matches_the_live_tick_for_declining_and_free_agent_players() -> void:
	var season := _fresh("Dev Parity Decline")
	var youth := _academy_player()
	var player_id := str(youth["id"])
	var club_id := str(youth["club_id"])
	var row := DevelopmentView.row(player_id)
	var facts := DevelopmentView.player_facts(player_id)
	var role := str(facts.get("role", ""))
	assert_false(row.is_empty(), "the fixture youth has no development row")
	var peak := float(row.get("peak_age", 27.0))
	var from_age := minf(peak + 2.0, 38.0)
	var to_age := minf(from_age + 4.0, 38.0)
	var declining: Array = WikiPlayerDevelopment._projection(row, role, club_id,
		from_age, to_age)
	assert_gt(declining.size(), 1, "the declining projection returned no points")
	assert_eq(declining, _expected_projection(row, role, club_id, from_age, to_age),
		"the declining projection drifted from the live-tick helpers")
	var free_points: Array = WikiPlayerDevelopment._projection(row, role, "", 16.0, 20.0)
	assert_gt(free_points.size(), 1, "the free-agent projection returned no points")
	assert_eq(free_points, _expected_projection(row, role, "", 16.0, 20.0),
		"the free-agent projection drifted from the live-tick helpers")
	var first := int((free_points[0] as Dictionary).get("ovr", 0))
	for raw in free_points:
		assert_eq(int((raw as Dictionary).get("ovr", -1)), first,
			"a free agent grew before the peak")


func test_a_free_agent_page_projects_no_growth_before_the_peak() -> void:
	var season := _fresh("Dev Free Agent Page")
	var youth := _academy_player()
	var player_id := str(youth["id"])
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	var page := WikiModel.page(WikiModel.PLAYER, player_id, "SIMPLIFIED")
	var curve := {}
	for raw in page["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "curve" and not bool(block.get("mini", false)):
			curve = block
			break
	assert_false(curve.is_empty(), "the free agent lost his curve")
	var peak := float(curve.get("peak", 0.0))
	var first := -1
	var before := 0
	for raw in curve.get("projection", []):
		var point: Dictionary = raw
		if float(point.get("age", 0.0)) >= peak - 1.0:
			continue
		before += 1
		var ovr := int(point.get("ovr", 0))
		if first < 0:
			first = ovr
			continue
		assert_eq(ovr, first, "the free-agent curve rose before its peak")
	assert_gt(before, 0, "the free-agent curve carried no pre-peak points")


func _sort_dev_table(page: Dictionary, table_id: String) -> Dictionary:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "table" \
				and str(block.get("table_id", "")) == table_id:
			return block
	return {}


func test_the_academy_table_sorts_by_role_and_phase_and_keeps_action_non_sortable() -> void:
	var season := _fresh("Dev Academy Sort")
	var youth := _academy_player()
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?",
		[str(youth["id"])])
	var club := str(youth["club_id"])
	var page := WikiModel.page(WikiModel.TEAM, club, "SIMPLIFIED")
	var tables := WikiTableChecks.tables(self, "team", page)
	var table := _sort_dev_table(page, "team.academy")
	assert_false(table.is_empty(), "the academy table lost its team.academy id")
	assert_eq(table.get("col_ids", []),
		["player", "role", "age", "ovr", "pot", "phase", "action"],
		"the academy table column ids drifted")
	assert_false(bool((table.get("sortable", []) as Array)[6]),
		"the academy action column became sortable")
	assert_true(WikiTableSort.next({}, [table], "team.academy", "action").is_empty(),
		"the academy action column produced a sort choice")
	WikiTableChecks.sorted_keys(self, table, "player", "asc")
	WikiTableChecks.sorted_keys(self, table, "role", "asc")
	WikiTableChecks.sorted_keys(self, table, "age", "desc")
	WikiTableChecks.sorted_keys(self, table, "ovr", "desc")
	WikiTableChecks.sorted_keys(self, table, "pot", "desc")
	WikiTableChecks.sorted_keys(self, table, "phase", "asc")
	for raw in table.get("rows", []):
		var key: Variant = ((raw as Dictionary)["sort_keys"] as Array)[5]
		if not WikiTableSort.is_empty(key):
			assert_true(int(key) >= 0 and int(key) <= 2, "a phase rank left GROW..DECL")
	var built := WikiBodyLayout.build(page.get("blocks", []), 900.0, false, false)
	var head := {}
	for raw in built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) == "thead" \
				and str(row.get("table_id", "")) == "team.academy":
			head = row
			break
	assert_false(head.is_empty(), "the academy header was not laid out")
	var node := WikiRow.new()
	add_child(node)
	node.size = Vector2(900.0, 22.0)
	node.show_row(head, false)
	assert_null(node.get_node_or_null("SortRule6"),
		"the academy ACTION header drew a sort underline")
	node.queue_free()
	assert_false(tables.is_empty(), "the club page tables were not checked")


func test_the_family_table_sorts_by_phase_and_trend_ranks() -> void:
	Prefs.save_dev_view("FAMILY")
	var season := _fresh("Dev Family Sort")
	var youth := _academy_player()
	var page := WikiModel.page(WikiModel.PLAYER, str(youth["id"]), "SIMPLIFIED")
	Prefs.save_dev_view("OVERVIEW")
	WikiTableChecks.tables(self, "player", page)
	var table := _sort_dev_table(page, "player.development")
	assert_false(table.is_empty(), "the family view lost its player.development table")
	assert_eq(table.get("col_ids", []), ["family", "avg", "peak", "phase", "trend"],
		"the family table column ids drifted")
	WikiTableChecks.sorted_keys(self, table, "family", "asc")
	WikiTableChecks.sorted_keys(self, table, "avg", "desc")
	WikiTableChecks.sorted_keys(self, table, "peak", "desc")
	WikiTableChecks.sorted_keys(self, table, "phase", "asc")
	WikiTableChecks.sorted_keys(self, table, "trend", "asc")
	WikiTableChecks.sorted_keys(self, table, "trend", "desc", false)
	var seen_empty := false
	for raw in table.get("rows", []):
		var key: Variant = ((raw as Dictionary)["sort_keys"] as Array)[4]
		if WikiTableSort.is_empty(key):
			seen_empty = true
			continue
		assert_false(seen_empty, "an empty trend sorted above a real trend")
		assert_true(int(key) >= 0 and int(key) <= 1, "a trend rank left the enum order")


func test_the_academy_and_family_keys_rank_every_phase() -> void:
	assert_eq(WikiTeamAcademy._phase_rank("GROW"), 0, "GROW did not rank 0")
	assert_eq(WikiTeamAcademy._phase_rank("PEAK"), 1, "PEAK did not rank 1")
	assert_eq(WikiTeamAcademy._phase_rank("DECL"), 2, "DECL did not rank 2")
	assert_null(WikiTeamAcademy._phase_rank("—"), "a missing phase did not stay empty")
	var season := _fresh("Dev Growth Ranks")
	var youth := _academy_player()
	var row := {"player_id": str(youth["id"]), "sub_exact": "{}"}
	var growing: Array = WikiPlayerDevelopment._families(row, "ST", 27.0, 20.0)
	var declining: Array = WikiPlayerDevelopment._families(row, "ST", 27.0, 40.0)
	for group in [growing, declining]:
		var table: Dictionary = (group as Array)[0]
		assert_eq(str(table.get("table_id", "")), "player.development",
			"a family table lost its table id")
		assert_gt((table.get("rows", []) as Array).size(), 0, "a family table lost its rows")
		for raw in table.get("rows", []):
			var keys: Array = (raw as Dictionary).get("sort_keys", [])
			assert_eq(keys.size(), 5, "a family row lost aligned sort keys")
			assert_true(keys[3] != null and int(keys[3]) >= 0 and int(keys[3]) <= 2,
				"a family phase rank left GROW..DECL")
	var growing_phases: Array = []
	var growing_trends: Array = []
	for raw in (growing[0] as Dictionary).get("rows", []):
		var keys: Array = (raw as Dictionary)["sort_keys"]
		growing_phases.append(keys[3])
		growing_trends.append(keys[4])
	assert_true(growing_phases.has(0), "the growing families did not rank GROW")
	assert_true(growing_trends.has(0), "the growing families did not rank their trend up")
	var declining_phases: Array = []
	var declining_trends: Array = []
	for raw in (declining[0] as Dictionary).get("rows", []):
		var keys: Array = (raw as Dictionary)["sort_keys"]
		declining_phases.append(keys[3])
		declining_trends.append(keys[4])
	assert_true(declining_phases.has(2), "the declining families did not rank DECL")
	assert_true(declining_trends.has(1), "the declining families did not rank their trend down")
