extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_wiki_player_interest")
var CACHE_DIR := TestScratch.dir("cache_test_wiki_player_interest")
var FIXTURE := TestScratch.dir("fixture_test_wiki_player_interest").path_join("world.sqlite")
const SEED := 2041

var season: LeagueSeason = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var script: Script = load("res://tools/market_sim/ui_fixture.gd")
	var built: Dictionary = script.run({"out": FIXTURE, "seed": str(SEED), "deals": "1"})
	assert_true(bool(built.get("ok", false)), "the wiki star fixture could not be written")
	var pristine := LeagueSeason.open(FIXTURE)
	assert_not_null(pristine, "the wiki star fixture did not open")
	TestSeasonMint.snapshot(pristine, SAVE_DIR)
	pristine.close()


func before_each() -> void:
	season = TestSeasonMint.restore(SAVE_DIR, "wiki_star", TestSeasonMint.PRISTINE, season)
	assert_not_null(season, "the pristine wiki save did not reopen")


func after_each() -> void:
	if season != null:
		season.close()
		season = null


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _a_player() -> String:
	return str(PLDatabase.row("SELECT id FROM player ORDER BY id LIMIT 1;").get("id", ""))


func _player_page(id: String) -> Dictionary:
	return {"page": WikiModel.PLAYER, "id": id}


func _team_page(id: String) -> Dictionary:
	return {"page": WikiModel.TEAM, "id": id}


func test_the_form_band_marks_green_neutral_and_red() -> void:
	assert_eq(WikiPlayer.form_band(8.0), "good", "a high rating is not green")
	assert_eq(WikiPlayer.form_band(6.5), "neutral", "a middling rating is not neutral")
	assert_eq(WikiPlayer.form_band(5.0), "poor", "a low rating is not red")


func test_the_star_door_recognises_a_player_page() -> void:
	assert_true(WikiInterest.is_player(_player_page("P-1")), "a player page is not a player")
	assert_false(WikiInterest.is_player(_team_page("ENG-MUN1")), "a team page read as a player")


func test_the_player_door_labels_star_and_clears_the_slot() -> void:
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var r := WikiInterest.rect(Vector2(660.0, 400.0), back, close)
	assert_gte(r.position.x, back.end.x + 8.0, "the star door crowds BACK")
	assert_eq(r.size.y, back.size.y, "the star door is not on the header row")
	assert_eq(WikiInterest.rect(Vector2(260.0, 400.0), back, close).size.x, 0.0,
		"a narrow sheet still placed the star door")
	var view := WikiChromeView.new()
	add_child(view)
	WikiInterest.show(view, r, "STARRED", true, false)
	WikiInterest.show(view, r, "STAR", false, false)
	view.queue_free()


func test_a_compact_star_door_is_a_finger_sized_icon() -> void:
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var wide := WikiInterest.rect(Vector2(660.0, 400.0), back, close)
	assert_eq(wide.size.x, WikiInterest.W, "a desktop star door changed width")
	var compact := WikiInterest.rect(Vector2(660.0, 400.0), back, close, true)
	assert_eq(compact.size.x, WikiInterest.COMPACT_W, "the compact star door is not 44 wide")
	assert_eq(compact.size.y, back.size.y, "the compact star door left the header row")
	assert_not_null(WikiInterest.star_texture(), "the star toggle has no PNG")
	var view := WikiChromeView.new()
	add_child(view)
	WikiInterest.show(view, compact, "STARRED", true, false, true)
	WikiInterest.show(view, compact, "STAR", false, false, true)
	view.queue_free()


func test_the_player_door_carries_a_player_address() -> void:
	var page := _player_page("P-1")
	var door := WikiInterest.door(page, null, Vector2(660.0, 400.0),
		Rect2(24.0, 10.0, 104.0, 34.0), Rect2(600.0, 10.0, 44.0, 34.0))
	assert_true(door.is_empty(), "a door appeared outside a season")
	assert_eq(WikiInterest.target(page, null), "", "a page outside a season carries a door")
	assert_eq(WikiInterest.player_label(null, "P-1"), "STAR",
		"a seasonless page lost its STAR label")
	assert_false(WikiInterest.starred(null, "P-1"), "a seasonless page read as starred")


func test_a_starred_player_leads_the_door_and_the_gold_set() -> void:
	var player_id := _a_player()
	assert_false(WikiInterest.starred(season, player_id), "a quiet save read as starred")
	assert_eq(WikiInterest.player_label(season, player_id), "STAR", "an unstarred label drifted")
	season.set_player_interest(player_id, true)
	assert_true(WikiInterest.starred(season, player_id), "the star did not persist")
	assert_eq(WikiInterest.player_label(season, player_id), "STARRED",
		"a starred label drifted")
	assert_true(WikiInterest.followed_set(season).has(player_id),
		"the gold set lost the starred player")
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var door := WikiInterest.door(_player_page(player_id), season, Vector2(660.0, 400.0),
		back, close)
	assert_eq(str(door.get("id", "")), "pstar:" + player_id, "the player door lost its address")
	assert_eq(str(door.get("text", "")), "STARRED", "the player door lost its label")
	season.set_interest("ENG-MUN1", true)
	var club := WikiInterest.door(_team_page("ENG-MUN1"), season, Vector2(660.0, 400.0),
		back, close)
	assert_eq(str(club.get("id", "")), "interest:ENG-MUN1", "the club door lost its address")
	assert_eq(str(club.get("text", "")), "FOLLOWING", "the club door lost its label")


func test_the_host_toggles_a_player_star() -> void:
	var player_id := _a_player()
	var host := WikiHost.new(null)
	host.season = season
	var screen := Control.new()
	add_child(screen)
	host.screen = screen
	host._on_player_interest_toggled(player_id)
	assert_true(season.record.player_interest.is_starred(player_id),
		"the host did not star the player")
	host._on_player_interest_toggled(player_id)
	assert_false(season.record.player_interest.is_starred(player_id),
		"the host did not unstar the player")
	host._on_player_interest_toggled("")
	host.season = null
	LeagueSeason.active = null
	host._on_player_interest_toggled(player_id)
	screen.queue_free()


func test_the_wiki_door_emits_a_player_star() -> void:
	var stub := _DoorScreen.new()
	assert_true(WikiDoors.press(stub, "pstar:P-1"), "the player star door was refused")
	assert_eq(stub.player_id, "P-1", "the player star door lost its id")


func test_the_player_page_reads_stored_form_rows() -> void:
	var player_id := _a_player()
	var before := _flatten(WikiPlayer.page(player_id))
	assert_false(before.contains("FORM"), "an empty form still drew a block")
	PlayerForm.upsert({"player_id": player_id, "fixture_id": "FORM-1",
		"kickoff": "2026-08-12", "season_index": 0, "rating": 7.2, "result": "W"})
	PlayerForm.upsert({"player_id": player_id, "fixture_id": "FORM-2",
		"kickoff": "2026-08-19", "season_index": 0, "rating": 8.0, "result": "W"})
	var after := _flatten(WikiPlayer.page(player_id))
	assert_true(after.contains("FORM"), "the stored form drew no block")
	assert_true(after.contains("7.6"), "the form block lost its average")
	assert_true(after.contains("7.2") and after.contains("8.0"), "the form block lost its pips")


func _flatten(page: Dictionary) -> String:
	var out := ""
	for block in page.get("blocks", []):
		var row: Dictionary = block
		out += " " + str(row.get("text", ""))
		out += " " + str(row.get("label", ""))
		for item in row.get("items", []):
			out += " " + str(item)
	return out


class _DoorScreen:
	signal player_interest_toggled(player_id: String)
	var player_id := ""
	var promote = null
	var ffp_clear = null
	var interest := InterestHold.new()

	func _init() -> void:
		player_interest_toggled.connect(func(id: String) -> void: player_id = id)


func test_the_search_lane_reserves_the_star_toggle() -> void:
	var season := _StarSeason.new()
	var page := {"page": WikiModel.PLAYER, "id": "P-1"}
	assert_eq(WikiSearch.lane(page, season, false, false),
		WikiInterest.W + WikiInterest.GAP + 12.0, "the desktop search lane lost the star")
	assert_eq(WikiSearch.lane(page, season, true, true),
		68.0 + 12.0 + WikiInterest.COMPACT_W + WikiInterest.GAP,
		"the phone search lane lost the compact star")
	assert_eq(WikiSearch.lane(page, null, false, false), 0.0,
		"a seasonless player page reserved a star lane")
	assert_eq(WikiSearch.lane({"page": WikiModel.LEAGUE, "id": "PL"}, season, false, false), 0.0,
		"a league page reserved a star lane")


class _StarSeason:
	var record = {}
