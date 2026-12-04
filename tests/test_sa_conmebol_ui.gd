extends GdToolsTest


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
		"tabs": [{"id": "groups", "label": "GROUP STAGE"}], "touch": false, "interests": []}
	var items: Array = sheet.stage_layout(Vector2(1280, 720), view)
	var captions := 0
	for item in items:
		if str(item.get("kind", "")) == "caption" and str(item.get("label", "")).begins_with("GROUP "):
			captions += 1
	assert_eq(captions, 8, "the board lost a group caption")
