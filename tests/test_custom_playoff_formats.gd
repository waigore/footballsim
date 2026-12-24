extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_custom_playoff_formats")
var CACHE_DIR := TestScratch.dir("cache_test_custom_playoff_formats")
const SEED := 2416
const TOP := "CTOP"
const SECOND := "CBOT"

var season = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	LeaguePyramidLinks.set_overlay([])


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	LeaguePyramidLinks.set_overlay([])
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			PLDatabase.reset()
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _mint(name: String, comps: Array):
	if season != null:
		season.close()
		season = null
	_clean()
	LeaguePyramidLinks.set_overlay([])
	PLDatabase.reset()
	var built = LeagueSeasonReport.create(name, "generated", "fixture_days", SEED, comps)
	assert_not_null(built, "%s was not created" % name)
	TestSeasonMint.mark_finished(built)
	season = built
	return built


func _relabel(old: String, new: String, overrides: Dictionary) -> void:
	var rules := LeagueRulesStore.declared(old).duplicate(true)
	for key in overrides.keys():
		rules[key] = overrides[key]
	rules["kind"] = "league"
	var row := PLDatabase.row("SELECT name, short_name, season_label FROM competition WHERE id = ?;",
		[old])
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, ?, ?, ?, 'Atlantis', ?);",
		[new, str(row.get("name", new)), str(row.get("short_name", new)),
			str(row.get("season_label", "")), JSON.stringify(rules)])
	for table in ["club", "league_fixture", "save_competition"]:
		PLDatabase.execute("UPDATE %s SET competition_id = ? WHERE competition_id = ?;" % table,
			[new, old])
	LeagueRulesStore.write(new, rules)


func _finish_relabel() -> void:
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	LeaguePyramidLinks.reload()
	season.save.reload()
	season.record.standings.recompute()


func test_a_custom_league_runs_the_portugal_playoff() -> void:
	_mint("Custom Portugal", ["LP1", "LP2"])
	_relabel("LP1", TOP, {"link": {"mode": "standalone", "chain": "CustomLand"}})
	_relabel("LP2", SECOND, {
		"playoff_format": "portugal_playoff",
		"link": {"mode": "attach_below", "parent": TOP},
	})
	_finish_relabel()
	assert_eq(LeagueTiers.above(SECOND), TOP, "the custom league has no parent")
	assert_true(PortugalPlayoff.runs(season, SECOND), "the custom pair skipped the play-off")
	assert_false(PortugalPlayoff.runs(season, TOP), "the custom top tier claimed the play-off")
	var bracket := LeaguePlayoffs.build(season, SECOND)
	assert_false(bracket.is_empty(), "the custom pair built no bracket")
	assert_eq(str(bracket.get("format", "")), PortugalPlayoff.FORMAT, "the bracket changed shape")
	assert_true(str(bracket.get("winner_club_id", "")) != "", "the bracket named no winner")
	var movers := LeaguePyramid.movers(season, {SECOND: bracket})
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 1, "the custom pair did not settle one link")
	var link: Dictionary = links[0]
	assert_eq(str(link.get("top", "")), TOP, "the custom link lost its top tier")
	assert_eq(str(link.get("bottom", "")), SECOND, "the custom link lost its lower tier")
	assert_eq((link.get("to_top") as Array).size(), (link.get("to_bottom") as Array).size(),
		"the custom link is unbalanced")


func test_a_custom_league_runs_the_relegation_tie() -> void:
	_mint("Custom Germany", ["BL", "BL2"])
	_relabel("BL", TOP, {"link": {"mode": "standalone", "chain": "CustomLand"}})
	_relabel("BL2", SECOND, {
		"playoff_format": "",
		"link": {"mode": "attach_below", "parent": TOP},
	})
	_finish_relabel()
	assert_eq(LeagueTiers.above(SECOND), TOP, "the custom league has no parent")
	assert_true(LeagueRelegation.runs(season.save.actives), "the custom pair skipped the tie")
	var pair := LeagueRelegation.pair_for(season)
	assert_eq(str(pair.get("top", "")), TOP, "the tie picked the wrong top tier")
	assert_eq(str(pair.get("second", "")), SECOND, "the tie picked the wrong lower tier")
	var tie := LeagueRelegation.build(season)
	assert_false(tie.is_empty(), "the custom pair built no relegation tie")
	assert_eq(str(tie.get("top_competition", "")), TOP, "the tie lost its top competition")
	assert_eq(str(tie.get("second_competition", "")), SECOND, "the tie lost its lower competition")
	var movers := LeaguePromotion.movers(season, tie)
	assert_false(movers.is_empty(), "the custom pair built no movers")
	assert_eq(str(movers.get("top", "")), TOP, "the movers lost their top tier")
	assert_true(LeaguePromotion.apply(season, movers), "the custom swap did not apply")
	for club_id in movers["to_top"]:
		assert_eq(LeaguePyramid.competition_of(str(club_id)), TOP,
			"%s did not move up into the custom top tier" % club_id)
	for club_id in movers["to_second"]:
		assert_eq(LeaguePyramid.competition_of(str(club_id)), SECOND,
			"%s did not move down into the custom lower tier" % club_id)
