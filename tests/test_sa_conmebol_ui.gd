extends GdToolsTest


const DIR := "user://sa_conmebol_ui_probe"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


class Fake extends RefCounted:
	var season: LeagueSeason = null
	var touch := false
	var mode := LeagueScreen.MODE_HUB
	var state := LeagueUiState.new()
	var pages = null
	var refreshes := 0

	func _init() -> void:
		pages = self
		state.europe = {"comp": "", "tab": "", "round": ""}

	func refresh() -> void:
		refreshes += 1

	func push_page() -> void:
		pass


func test_the_conmebol_hub_lays_out_its_cards() -> void:
	var sheet := LeagueConmebolSheet.new()
	var view := {"cards": [{"id": "LIB", "name": "Copa Libertadores", "short": "LIBERTADORES",
		"stage": "F1", "alive": 6, "next": "2026-02-03"}],
		"tonight": [], "touch": false, "date": "2026-02-03", "day": "3/FEB/2026",
		"interests": []}
	var items: Array = sheet.hub_layout(Vector2(1280, 720), view)
	var ids: Array = []
	for item in items:
		ids.append(str(item.get("id", "")))
	assert_true(ids.has("conmebol:comp:LIB"), "the hub lost the Libertadores card")
	assert_true(ids.has("continue"), "the hub lost CONTINUE")
	var empty: Array = sheet.hub_layout(Vector2(913, 411),
		{"cards": [], "tonight": [], "touch": true, "interests": []})
	assert_gte(empty.size(), 1, "an empty hub should still lay out a note")
	assert_eq(LeagueConmebolSheet.card_h(true), LeagueConmebolSheet.CARD_TOUCH_H,
		"touch cards should use the touch height")
	assert_eq(LeagueConmebolSheet.row_h(true), LeagueConmebolSheet.ROW_TOUCH_H,
		"touch rows should use the touch height")
	assert_not_null(sheet.europe_layer(), "the sheet lost its europe layer")
	assert_not_null(sheet.conmebol_layer(), "the sheet lost its conmebol layer")


func test_the_group_board_lays_out_eight_groups() -> void:
	var sheet := LeagueConmebolSheet.new()
	var rows: Array = []
	for i in range(4):
		rows.append({"club_id": "CLUB%d" % i, "position": i + 1, "played": 0, "won": 0,
			"drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0})
	var groups: Array = []
	for i in range(8):
		groups.append({"id": char(65 + i), "rows": rows})
	var view := {"comp": "LIB", "short": "LIBERTADORES", "stage": "GROUP STAGE", "groups": groups,
		"tabs": [{"id": "groups", "label": "GROUP STAGE"}, {"id": "bracket", "label": "BRACKET"}],
		"touch": false, "interests": []}
	var items: Array = sheet.stage_layout(Vector2(1280, 720), view)
	var captions := 0
	for item in items:
		if str(item.get("kind", "")) == "caption" and str(item.get("label", "")).begins_with("GROUP "):
			captions += 1
	assert_eq(captions, 8, "the board lost a group caption")
	var undrawn: Array = sheet.stage_layout(Vector2(1280, 720),
		{"comp": "LIB", "tabs": view["tabs"], "groups": [], "touch": false, "interests": []})
	var note := false
	for item in undrawn:
		if str(item.get("kind", "")) == "note":
			note = true
	assert_true(note, "an undrawn stage should say so")


func test_the_live_view_and_actions_open_the_hub() -> void:
	var season := LeagueSeasonBoot.create("conmebol_ui_live", "generated", "fixture_days", 714,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL UI save did not boot")
	var fake := Fake.new()
	fake.season = season
	var hub: Dictionary = LeagueConmebolView.hub(fake)
	assert_gte((hub.get("cards", []) as Array).size(), 1, "the live hub lost its cards")
	assert_true(hub.has("tonight"), "the live hub lost tonight")
	var stage: Dictionary = LeagueConmebolView.stage(fake)
	assert_eq(str(stage.get("comp", "")), "LIB", "the stage view should default to LIB")
	assert_eq((stage.get("tabs", []) as Array).size(), 2, "the stage view lost its tabs")
	LeagueConmebolActions.open(fake)
	assert_eq(fake.mode, LeagueScreen.MODE_CONMEBOL, "open did not enter the CONMEBOL hub")
	assert_eq(fake.refreshes, 1, "open did not refresh")
	assert_true(LeagueConmebolActions.press(fake, "conmebol:comp:LIB"),
		"pressing a competition card should open the stage")
	assert_eq(fake.mode, LeagueScreen.MODE_CONMEBOL_STAGE, "press did not enter the stage")
	assert_eq(str(fake.state.europe.get("comp", "")), "LIB", "press lost the competition id")
	assert_true(LeagueConmebolActions.press(fake, "conmebol:tab:groups"),
		"a tab press should be handled")
	assert_false(LeagueConmebolActions.press(fake, "other"), "an unknown id should not be handled")
	LeagueConmebolActions.open_stage(fake, "")
	assert_eq(str(fake.state.europe.get("comp", "")), "LIB",
		"an empty stage open should leave the competition alone")
	var blank := Fake.new()
	LeagueConmebolActions.open(blank)
	assert_eq(blank.mode, LeagueScreen.MODE_HUB, "a blank screen should not open CONMEBOL")
	var off := Fake.new()
	off.season = LeagueSeasonBoot.create("conmebol_ui_off", "generated", "fixture_days", 715,
		["BSA"], false, [], false, false)
	assert_not_null(off.season, "the off UI save did not boot")
	LeagueConmebolActions.open(off)
	assert_eq(off.mode, LeagueScreen.MODE_HUB, "an off save should not open CONMEBOL")
	var empty_hub: Dictionary = LeagueConmebolView.hub(off)
	assert_eq((empty_hub.get("cards", []) as Array).size(), 0, "an off save should have no cards")
	off.season.close()
	season.close()
