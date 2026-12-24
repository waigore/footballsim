extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_denmark_ux")
var CACHE_DIR := TestScratch.dir("cache_test_denmark_ux")
const SEED := 1920

var season = null


class StubState extends RefCounted:
	var rules := {}


class StubScreen extends Node:
	var state := StubState.new()
	var season = null
	var mode := "rules"
	var touch := false
	var save = null

	func refresh() -> void:
		pass


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	season = TestDenmarkMint.create("Denmark UX", SEED, ["DSL", "DSL2"], true,
		["Denmark"], true)
	assert_not_null(season, "the Danish UX season was not created")
	TestSeasonMint.mark_finished(season)
	GreeceSplitHarness.bind_save(season.save)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func test_danish_competition_labels_ship() -> void:
	var short := {"DSL": "3F SUPERLIGA", "DSL2": "BETINIA LIGA", "DBP": "DBU POKALEN"}
	for cid in short.keys():
		assert_eq(str(WikiCompetitions.SHORT.get(cid, "")), str(short[cid]),
			"%s has no encyclopedia short label" % cid)
	var narrow := {"DSL": "DEN", "DSL2": "DEN2", "DBP": "DBP"}
	for cid in narrow.keys():
		assert_eq(str(LeagueChromePicker.NARROW_LABELS.get(cid, "")), str(narrow[cid]),
			"%s has no narrow picker label" % cid)


func test_the_rules_sheet_offers_the_danish_playoff_and_cup_chips() -> void:
	var screen := StubScreen.new()
	screen.season = season
	screen.state.rules = {"target": "DSL", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
	var sheet := LeagueRulesSheet.new()
	var view := sheet.view(screen)
	var items: Array = sheet.layout(Vector2(1280, 760), view)
	var labels := {}
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "chip":
			labels[str(item.get("id", ""))] = str(item.get("label", ""))
	assert_true(labels.has("rules:playoff"), "the Superliga lost its play-off chip")
	assert_true(str(labels.get("rules:playoff", "")).begins_with("ECL PLAY-OFF"),
		"the play-off chip carries another label")
	assert_true(str(view.get("described", {}).get("special", [])).find(
		"6/6 FULL-POINTS SPLIT AFTER M22") >= 0, "the rules block lost its split note")
	assert_true(str(view.get("described", {}).get("special", [])).find(
		"2 RELEGATED TO DSL2") >= 0, "the rules block lost its two-down note")
	assert_true(labels.has("rules:cup:DBP"), "the Superliga lost its DBU Pokalen chip")
	assert_true(str(labels.get("rules:cup:DBP", "")).find("DBU POKALEN") >= 0,
		"the DBU Pokalen chip carries another label")
	assert_true(LeagueRulesDoors.press(screen, "rules:playoff"),
		"the Danish play-off chip did not answer")
	assert_eq(str(screen.state.rules.get("playoff", "")), "focus",
		"the play-off chip did not set the focus mode")
	screen.free()


func test_the_danish_setup_and_windows_ship() -> void:
	var choices := LeagueFloors.floor_choices("Denmark")
	assert_eq(choices.size(), 3, "Denmark does not ship its two floors and OFF")
	assert_true(LeagueFloors.floor_label("Denmark", "DSL2").find("BETINIA LIGA") >= 0,
		"the Danish floor picker does not read the Betinia Liga")
	assert_true(LeagueFloors.cups_eligible("Denmark", {"Denmark": "DSL2"}),
		"the Danish floor cannot turn its cups on")

