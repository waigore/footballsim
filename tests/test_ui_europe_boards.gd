extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var stage := LeagueEuropeStage.new()
var draw := LeagueEuropeDraw.new()


func before_all() -> void:
	add_child(stage.board)
	add_child(draw.board)


func after_all() -> void:
	if is_instance_valid(stage.board):
		stage.board.queue_free()
	if is_instance_valid(draw.board):
		draw.board.queue_free()


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func _stage_view(touch: bool = false) -> Dictionary:
	return {"touch": touch, "comp": "UCL", "short": "UCL", "stage": "Knockout play-off",
		"comps": [{"id": "UCL", "short": "UCL"}], "tabs": [{"id": "qualifying",
		"label": "QUALIFYING"}, {"id": "bracket", "label": "BRACKET"}],
		"tab": "qualifying", "qualifying": [
			{"id": "KOPO", "title": "KNOCKOUT PLAY-OFF", "date": "2026-09-01", "ties": [
				{"home": "A", "away": "B", "home_name": "Alpha", "away_name": "Beta",
					"agg": "1–0", "played": false, "watched": 0, "legs": []},
			]}], "draw_round": "", "interests": []}


func _draw_view(touch: bool = false) -> Dictionary:
	return {"touch": touch, "short": "UCL", "stage": "Q1", "title": "DRAW",
		"date": "2026-09-01", "revealed": 1, "done": false,
		"pots": [[{"name": "Alpha", "country": "EN"}, {"name": "Beta", "country": "ES"}]],
		"fixtures": [{"home_name": "Alpha", "away_name": "Beta", "matchday": 1},
			{"home_name": "Gamma", "away_name": "Delta", "matchday": 1}]}


func test_every_qualifying_tie_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items: Array = stage.layout(vp, _stage_view(vp == PHONE))
		var ties: Array = []
		for item in items:
			if str(item.get("kind", "")) == "eu_tie":
				ties.append(item)
		var shown := _shown(stage.board._ties)
		assert_eq(shown.size(), ties.size(), "a tie lost its Control at %s" % vp)
		for i in range(ties.size()):
			var rect: Rect2 = (ties[i] as Dictionary)["rect"]
			var panel := shown[i] as Control
			assert_eq(panel.position, rect.position, "tie %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "tie %d lost its size at %s" % [i, vp])


func test_a_tie_names_both_clubs_for_the_interest_zones() -> void:
	stage.layout(DESKTOP, _stage_view(false))
	var clubs: Array = []
	for zone in stage.names.zones:
		clubs.append(str(zone["club_id"]))
	assert_true(clubs.has("A"), "the home club has no name zone")
	assert_true(clubs.has("B"), "the away club has no name zone")


func test_the_competition_and_tab_chips_are_controls() -> void:
	stage.layout(DESKTOP, _stage_view(false))
	assert_gte(_shown(stage.board._chips).size(), 1, "the competition chip has no Control")
	assert_gte(_shown(stage.board._tabs).size(), 2, "the tabs have no Controls")


func test_a_draw_pot_and_row_land_as_controls() -> void:
	for vp in VIEWPORTS:
		var items: Array = draw.layout(vp, _draw_view(vp == PHONE))
		var pots: Array = []
		var rows: Array = []
		for item in items:
			if str(item.get("kind", "")) == "draw_pot":
				pots.append(item)
			elif str(item.get("kind", "")) == "draw_row":
				rows.append(item)
		assert_eq(_shown(draw.board._pots).size(), pots.size(),
			"a draw pot lost its Control at %s" % vp)
		assert_eq(_shown(draw.board._rows).size(), rows.size(),
			"a draw row lost its Control at %s" % vp)
		for i in range(pots.size()):
			var rect: Rect2 = (pots[i] as Dictionary)["rect"]
			var panel := _shown(draw.board._pots)[i] as Control
			assert_eq(panel.position, rect.position, "pot %d left its rect at %s" % [i, vp])


func test_the_draw_lists_its_pot_clubs() -> void:
	draw.layout(DESKTOP, _draw_view(false))
	var pot := _shown(draw.board._pots)[0] as Panel
	var clubs := pot.get_node("Clubs") as Control
	assert_eq(clubs.get_child_count(), 4, "the pot lost its club and country labels")
