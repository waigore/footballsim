extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_stats")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLSimStats.clear()

func after_all() -> void:
	PLSimStats.clear()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_rating_uses_the_player_card_weights() -> void:
	var plain := PLSimStats.rating({})
	assert_almost_eq(plain, 6.0, 0.001, "an empty match line should rate six")
	var scorer := PLSimStats.rating({"goals": 1, "assists": 1})
	assert_almost_eq(scorer, 7.9, 0.001, "goals and assists no longer carry their weight")
	assert_lte(PLSimStats.rating({"fouls": 40}), 6.0, "fouls should cost rating")

func test_a_finished_match_updates_players_and_clubs() -> void:
	PLSimStats.clear()
	var ok := PLSimStats.record(_summary([TestSquad.id_of("ENG-MUN1", "B. Fernandes"), TestSquad.id_of("ENG-MUN1", "B. Mbeumo")], [2, 1]))
	assert_true(ok, "the match was not recorded")
	var fernandes := PLRepositoryCatalogue.shared().sim_player(TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	assert_eq(int(fernandes["apps"]), 1, "the appearance did not land")
	assert_eq(int(fernandes["goals"]), 2, "the goals did not land")
	assert_eq(int(fernandes["passes_ok"]), 18, "the passing line did not land")
	var home := PLRepositoryCatalogue.shared().sim_club("ENG-MUN1")
	assert_eq(int(home["played"]), 1, "the club record did not land")
	assert_eq(int(home["won"]), 1, "a 2-1 win was not a win")
	assert_eq(int(home["points"]), 3, "a win is worth three points")
	assert_eq(int(home["gf"]), 2, "goals for did not land")
	var away := PLRepositoryCatalogue.shared().sim_club("ENG-MCI1")
	assert_eq(int(away["lost"]), 1, "the away side did not take the loss")
	assert_eq(int(away["points"]), 0, "the away side took a point it did not earn")

func test_a_second_match_accumulates() -> void:
	PLSimStats.clear()
	PLSimStats.record(_summary([TestSquad.id_of("ENG-MUN1", "B. Fernandes")], [1, 0]))
	PLSimStats.record(_summary([TestSquad.id_of("ENG-MUN1", "B. Fernandes")], [1, 3]))
	var p := PLRepositoryCatalogue.shared().sim_player(TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	assert_eq(int(p["apps"]), 2, "appearances do not accumulate")
	assert_eq(int(p["goals"]), 2, "goals do not accumulate")
	var club := PLRepositoryCatalogue.shared().sim_club("ENG-MUN1")
	assert_eq(int(club["played"]), 2, "the club record does not accumulate")
	assert_eq(int(club["won"]), 1, "a win was lost in accumulation")
	assert_eq(int(club["lost"]), 1, "a loss was lost in accumulation")
	assert_eq(int(club["points"]), 3, "points do not accumulate")

func test_the_dashboards_see_the_ledger() -> void:
	PLSimStats.clear()
	PLSimStats.record(_summary([TestSquad.id_of("ENG-MUN1", "B. Fernandes")], [2, 0]))
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var text := _flatten(page)
	assert_true(text.contains("IN FOOTBALLSIM"), "the club page does not show the sim ledger")
	assert_true(text.contains(TestSquad.id_of("ENG-MUN1", "B. Fernandes")) or text.contains("B. Fernandes"), "the scorer chart is empty")
	var league := _flatten(WikiModel.page(WikiModel.LEAGUE, ""))
	assert_true(league.contains("IN-SIM"), "the league page does not show in-sim scorers")
	var player := _flatten(WikiModel.page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes")))
	assert_true(player.contains("IN FOOTBALLSIM"), "the player page does not show its sim line")

func test_a_seed_version_bump_drops_the_ledger() -> void:
	PLSimStats.clear()
	PLSimStats.record(_summary([TestSquad.id_of("ENG-MUN1", "B. Fernandes")], [1, 0]))
	assert_eq(int(PLRepositoryCatalogue.shared().sim_club("ENG-MUN1")["played"]), 1, "no ledger to flush")

	var stale := CACHE_DIR.path_join("pl_seed_v%d.sqlite" % PLDatabase.seed_version())
	assert_true(FileAccess.file_exists(stale), "the current cache copy is missing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(stale))
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	assert_true(PLRepositoryCatalogue.shared().sim_club("ENG-MUN1").is_empty(), "an old ledger survived a cache flush")

func test_record_match_skips_keyless_players_and_needs_a_live_season() -> void:
	PLSimStats.clear()
	var facts := TestMatchEnvelope.record_match_fixture(2077, "ENG-MUN1", "ENG-MCI1")
	assert_true(bool(facts["recorded"]), "a keyed squad did not record")
	assert_true(PLRepositoryCatalogue.shared().sim_player(str(facts["kept_key"])).size() > 0,
		"a keyed starter lost his sim line")
	assert_false(bool(facts["empty"]), "an empty appearance list recorded")
	PLSimStats.clear()


func _summary(player_ids: Array, score: Array) -> Dictionary:
	var lines: Array = []
	for id in player_ids:
		lines.append({
			"player_id": str(id), "minutes": 90, "goals": int(score[0]),
			"assists": 1, "shots": 4, "passes": 24, "passes_ok": 18,
			"tackles": 2, "saves": 0, "yellow": 0, "red": 0, "rating": 8.2,
		})
	return {"home": "ENG-MUN1", "away": "ENG-MCI1", "score": score, "players": lines}

func _flatten(page: Dictionary) -> String:
	var text := "%s %s" % [page.get("title", ""), page.get("subtitle", "")]
	for block in page.get("blocks", []):
		text += " " + str(block.get("text", ""))
		for row in block.get("rows", []):
			text += " " + " ".join(PackedStringArray(row.get("cells", [])))
		for item in block.get("items", []):
			text += " " + str(item)
	return text

func test_the_seed_carries_every_competition() -> void:
	var all := PLCompetitions.all()
	assert_eq(all.size(), 33, "the shipped seed should carry the whole pyramid")
	var ids: Array = []
	for comp in all:
		ids.append(str(comp["id"]))
	assert_has(ids, "PL", "the seed's Premier League is missing")
	assert_has(ids, "LL", "the seed's La Liga is missing")
	assert_has(ids, "BL", "the seed's Bundesliga is missing")
	assert_has(ids, "BL2", "the seed's 2. Bundesliga is missing")
	assert_has(ids, "SA", "the seed's Serie A is missing")
	assert_has(ids, "SB", "the seed's Serie B is missing")
	assert_eq(int(PLCompetitions.clubs("SA")), 20, "the Serie A club count is wrong")
	assert_eq(int(PLCompetitions.clubs("SB")), 20, "the Serie B club count is wrong")

	for cid in ["CH", "L1", "L2", "NL"]:
		assert_has(ids, cid, "the seed's English tier %s is missing" % cid)
		assert_eq(int(PLCompetitions.clubs(cid)), 24, "%s club count is wrong" % cid)
	assert_eq(int(PLCompetitions.clubs("PL")), 20, "the Premier League club count is wrong")
	assert_eq(int(PLCompetitions.clubs("LL")), 20, "the La Liga club count is wrong")
	assert_eq(int(PLCompetitions.clubs("BL")), 18, "the Bundesliga club count is wrong")
	assert_eq(int(PLCompetitions.clubs("BL2")), 18, "the 2. Bundesliga club count is wrong")
	assert_eq(PLCompetitions.default_id(), "PL", "the default competition is not the seed's")
	assert_eq(str(PLCompetitions.one("PL").get("season_label", "")), "2026-27", "season label drifted")
	assert_true(PLCompetitions.one("NOPE").is_empty(), "an unknown competition resolved")
	assert_eq(PLCompetitions.active_ids(), ActiveCompetitions.active_ids(),
		"the PLCompetitions active forwarder drifted")
	assert_eq(PLCompetitions.active(), ActiveCompetitions.active(),
		"the PLCompetitions active forwarder drifted")

func test_the_shipped_hub_names_its_competition() -> void:
	var page := WikiModel.league_page()
	assert_eq(str(page["id"]), "PL", "the hub lost its competition id")
	assert_eq(str(page["title"]), "PREMIER LEAGUE", "the hub title is not the competition's")
	assert_true(str(page["subtitle"]).contains("20 CLUBS"), "the hub's club count is hard-coded")
	var index := _chips(page)
	assert_eq(index.size(), _index_size(), "the competition index should hold every league and cup")
	assert_true(_chip_target(index, "LA LIGA", "LL"),
		"the Premier League hub does not offer La Liga")
	assert_true(_chip_target(index, "BUNDESLIGA", "BL"),
		"the Premier League hub does not offer the Bundesliga")
	assert_true(_chip_target(index, "SERIE A", "SA"),
		"the Premier League hub does not offer Serie A")
	var badge := 0
	for item in index:
		if str(item.get("text", "")) == "PREMIER LEAGUE":
			badge += 1
			assert_true((item as Dictionary).get("target", {}).is_empty(),
				"the league you are reading should be a badge, not a door to itself")
	assert_eq(badge, 1, "the index lost the competition being read")

func test_a_club_and_its_players_point_at_their_competition() -> void:
	var club := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var targets := _targets(club)
	assert_true(_has_target(targets, WikiModel.LEAGUE, "PL"), "a club page does not link its league")
	var player := WikiModel.page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	var player_targets := _targets(player)
	assert_true(_has_target(player_targets, WikiModel.LEAGUE, "PL"),
		"a player page does not link its league")

func test_every_competition_gets_its_own_hub() -> void:
	var all := PLCompetitions.all()
	assert_eq(all.size(), 33, "the competitions were not all read")
	assert_eq(PLCompetitions.default_id(), "PL", "the default competition moved")
	assert_eq(PLCompetitions.clubs("LL"), 20, "La Liga's club count is wrong")

	var theirs := WikiModel.page(WikiModel.LEAGUE, "LL")
	assert_eq(str(theirs["title"]), "LA LIGA", "the second hub is not its own competition")
	assert_true(str(theirs["subtitle"]).contains("20 CLUBS"),
		"the second hub kept the first's club count")
	assert_eq(_rows_in(theirs, "LEAGUE TABLE"), 20, "the second hub shows the wrong table")
	var index := _chips(theirs)
	assert_eq(index.size(), _index_size(), "the index does not list every competition")
	assert_true(_chip_target(index, "PREMIER LEAGUE", "PL"),
		"the second hub does not offer the Premier League")

	var german := WikiModel.page(WikiModel.LEAGUE, "BL")
	assert_eq(str(german["title"]), "BUNDESLIGA", "the German hub is not its own competition")
	assert_true(str(german["subtitle"]).contains("18 CLUBS"),
		"the German hub reads the wrong club count")
	assert_eq(_rows_in(german, "LEAGUE TABLE"), 18, "the German hub shows the wrong table")
	var lower := WikiModel.page(WikiModel.LEAGUE, "BL2")
	assert_eq(str(lower["title"]), "2. BUNDESLIGA", "the second German hub is missing")
	assert_eq(_rows_in(lower, "LEAGUE TABLE"), 18, "the second German hub shows the wrong table")

	var ours := WikiModel.page(WikiModel.LEAGUE, "PL")
	assert_eq(_rows_in(ours, "LEAGUE TABLE"), 20, "the Premier League hub picked up another league")
	assert_true(_chip_target(_chips(ours), "LA LIGA", "LL"),
		"the Premier League hub does not offer the second league")
	assert_true(_chip_target(_chips(ours), "2. BUNDESLIGA", "BL2"),
		"the Premier League hub does not offer the second German tier")

	var club := WikiModel.page(WikiModel.TEAM, "ESP-RMA1")
	assert_eq(str(club["title"]), "REAL MADRID", "the second league's club page is missing")
	var club_targets := _targets(club)
	assert_true(_has_target(club_targets, WikiModel.LEAGUE, "LL"),
		"the club does not link its own league")

func test_an_unknown_competition_is_rejected() -> void:
	assert_false(WikiModel.has_page(WikiModel.LEAGUE, "NOPE"), "a made-up competition resolved")
	assert_eq(WikiModel.label(WikiModel.LEAGUE, ""), "PREMIER LEAGUE",
		"the crumb numbers the wrong league")


func test_a_cup_reads_a_hub_with_a_bracket_not_a_table() -> void:
	assert_true(WikiModel.has_page(WikiModel.CUP, "FAC"), "the encyclopedia rejects a cup")
	assert_false(WikiModel.has_page(WikiModel.CUP, "PL"), "a league resolved as a cup")
	assert_eq(WikiModel.label(WikiModel.CUP, "FAC"), "FA CUP", "the cup crumb names nothing")
	var page := WikiModel.page(WikiModel.CUP, "FAC")
	assert_eq(str(page["title"]), "FA CUP", "the cup hub is not the cup's own page")
	var sections: Array = []
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) == "section":
			sections.append(str((block as Dictionary).get("text", "")))
	assert_false(sections.has("LEAGUE TABLE"), "a cup hub carried a league table")
	var cups := 0
	var cup_targets := 0
	for item in _chips(page):
		if str((item as Dictionary).get("text", "")) == "FA CUP":
			cups += 1
			assert_true((item as Dictionary).get("target", {}).is_empty(),
				"the cup you are reading should be a badge, not a door to itself")
		var target: Dictionary = (item as Dictionary).get("target", {})
		if str(target.get("page", "")) == WikiModel.CUP:
			cup_targets += 1
	assert_eq(cups, 1, "the index lost the cup being read")
	assert_gt(cup_targets, 0, "the index offers no door into another cup")
	assert_true(sections.has("THE DRAW"), "the cup hub does not read its draw")


func _index_size() -> int:
	return PLCompetitions.all().size() + PLRepositoryCatalogue.shared().cups().size()


func _chips(page: Dictionary) -> Array:
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "chips":
			return block.get("items", [])
	return []


func _chip_target(items: Array, text: String, id: String) -> bool:
	for item in items:
		if str(item.get("text", "")) != text:
			continue
		var target: Dictionary = item.get("target", {})
		return str(target.get("page", "")) == WikiModel.LEAGUE and str(target.get("id", "")) == id
	return false

func _has_target(targets: Array, page: String, id: String) -> bool:
	for target in targets:
		if str(target.get("page", "")) == page and str(target.get("id", "")) == id:
			return true
	return false

func _targets(page: Dictionary) -> Array:
	var out: Array = []
	for block in page.get("blocks", []):
		for row in block.get("rows", []):
			if row.has("target"):
				out.append(row["target"])
		for item in block.get("items", []):
			if item is Dictionary and item.has("target"):
				out.append(item["target"])
	return out

func _rows_in(page: Dictionary, section: String) -> int:
	var seen := false
	for block in page.get("blocks", []):
		if str(block.get("k")) == "section" and str(block.get("text")) == section:
			seen = true
			continue
		if seen and str(block.get("k")) == "table":
			return block["rows"].size()
		if seen and str(block.get("k")) == "section":
			return 0
		if seen and str(block.get("k")) != "table":
			return 0
	return 0
