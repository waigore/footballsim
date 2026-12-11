extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_dev_ui_1359")
var CACHE_DIR := TestScratch.dir("cache_dev_ui_1359")
const SEED := 7359
const DATE := "2026-08-20"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_dev_ui_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the dev UI pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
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
