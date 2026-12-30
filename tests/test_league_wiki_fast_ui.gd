extends GdToolsTest


const SEED := 9903
const PRISTINE := "_pristine.sqlite"

var SAVE_DIR := TestScratch.dir("saves_league_wiki_fast_ui")
var CACHE_DIR := TestScratch.dir("cache_league_wiki_fast_ui")
var opened: Array = []


func before_all() -> void:
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	var built = LeagueSeason.create("Wiki Fast UI", "generated", "", SEED, ["PL", "LL"])
	assert_not_null(built, "the wiki fast UI save could not be created")
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id = 'LL';")
	built.save.reload()
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for raw in opened:
		if not is_instance_valid(raw):
			continue
		var season = raw
		if season != null:
			season.close()
	opened.clear()
	LeagueSeasonCore.active = null
	LeagueSaveBoot.close()
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	TestScratch.clear(SAVE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fresh(name: String):
	var season = TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "the wiki fast UI save did not restore: %s" % name)
	opened.append(season)
	return season


func _flatten(page: Dictionary) -> String:
	var texts: Array = []
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if block.has("text"):
			texts.append(str(block["text"]))
		for item in block.get("items", []):
			if item is Dictionary:
				texts.append(str((item as Dictionary).get("text", "")))
			else:
				texts.append(str(item))
		for row in block.get("rows", []):
			if row is Dictionary:
				var cells: Array = row.get("cells", []) as Array
				texts.append(" ".join(PackedStringArray(cells.map(
					func(cell): return str(cell)))))
	return " ".join(PackedStringArray(texts))


func test_encyclopedia_says_full_sim_and_fast_sim_and_orders_full_first() -> void:
	_fresh("wiki_detail")
	var fast_page := WikiModel.page(WikiModel.LEAGUE, "LL")
	assert_true(str(fast_page["subtitle"]).contains("FAST SIM"),
		"the fast league lost FAST SIM")
	var full_page := WikiModel.page(WikiModel.LEAGUE, "PL")
	assert_true(str(full_page["subtitle"]).contains("FULL SIM"),
		"the full league lost FULL SIM")
	var fast_club := str(PLRepository.shared().club_ids("LL")[0])
	var full_club := str(PLRepository.shared().club_ids("PL")[0])
	assert_true(_flatten(WikiModel.page(WikiModel.TEAM, fast_club)).contains(
		"SEASON  ·  FAST SIM"), "the fast club lost FAST SIM")
	assert_true(_flatten(WikiModel.page(WikiModel.TEAM, full_club)).contains(
		"SEASON  ·  FULL SIM"), "the full club lost FULL SIM")
	var index: Array = WikiCompetitions.index("PL").get("items", [])
	var pos_pl := -1
	var pos_ll := -1
	for i in range(index.size()):
		var entry: Dictionary = index[i]
		if str(entry.get("short", "")) == "PL":
			pos_pl = i
		elif str(entry.get("short", "")) == "LA LIGA":
			pos_ll = i
	assert_true(pos_pl >= 0 and pos_ll >= 0, "the encyclopedia index lost a league")
	assert_lt(pos_pl, pos_ll, "the encyclopedia listed a Fast league ahead of a Full one")


func test_cup_and_continental_helpers_and_fast_badges() -> void:
	var restored = _fresh("cup_detail")
	var save = restored.save
	assert_eq(str(LeagueCupView.card(restored, "FAC").get("detail", "")), "full",
		"an England cup did not read Full")
	assert_eq(str(LeagueCupView.card(restored, "CDR").get("detail", "")), "fast",
		"a Spain cup did not read Fast")
	assert_eq(LeagueContinental.detail_of(save, "UCL"), "full", "UEFA did not read Full")
	var card := CupCard.new()
	add_child(card)
	card.show_cup({"id": "CDR", "name": "COPA", "full": "Copa del Rey", "detail": "fast",
		"complete": false, "pending_draw": false, "stage_name": "FIRST", "clubs": 20})
	assert_true(card._badge.visible, "a fast cup card lost its FAST badge")
	assert_eq(card._badge.text, "FAST", "the cup badge says the wrong word")
	card.queue_free()
	var europe := EuropeCard.new()
	add_child(europe)
	europe.show_card(Rect2(0.0, 0.0, 300.0, 78.0),
		{"id": "UCL", "short": "CHAMPIONS LEAGUE", "name": "Champions League",
		"stage": "LEAGUE PHASE", "alive": 36, "entry": "Top 4", "next": "2026-09-15",
		"detail": "fast"})
	assert_true(europe._stage.text.begins_with("FAST"),
		"a fast continental card lost its FAST badge")
	europe.queue_free()
