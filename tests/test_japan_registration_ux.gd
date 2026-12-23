extends GdToolsTest


const SAVE_DIR := "saves_japan_registration_ux"
const CACHE_DIR := "cache_japan_registration_ux"

var season = null
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonBoot.create("_jpn_reg_ux", "generated", "", 2284, ["J1L", "J2L"])
	assert_not_null(season, "the Japanese registration save was not created")


func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _kv(out: Dictionary) -> Array:
	var items: Array = []
	for block in out["blocks"]:
		if str((block as Dictionary).get("k", "")) == "kv":
			items.append_array((block as Dictionary)["items"])
	return items


func test_the_encyclopedia_marks_partner_nations_and_the_matchday_cap() -> void:
	var club := str(PLDatabase.row("SELECT id FROM club WHERE competition_id = 'J2L' "
		+ "AND stub = 0 ORDER BY id LIMIT 1;").get("id", ""))
	var rows := MarketRegistration.rows_of(club, "J2L")
	assert_gt(rows.size(), 1, "the J2 club has no registrations")
	var partner := str(rows[0]["player_id"])
	var foreign := str(rows[1]["player_id"])
	PLDatabase.execute("UPDATE player SET nationality = 'Thailand' WHERE id = ?;", [partner])
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [foreign])
	PLDatabase.invalidate_caches()
	var flags := WikiRegistration.nation_flags(club, "J2L")
	assert_eq(str(flags.get(partner, "")), WikiRegistration.PARTNER_TAG)
	assert_eq(str(flags.get(foreign, "")), WikiRegistration.FOREIGN_TAG)
	assert_eq(WikiRegistration.nation_flags(club, "PL"), {})
	var out := {"blocks": []}
	WikiTeamRoster.append_registration(out, club)
	var items := _kv(out)
	var matchday: Array = items.filter(func(item): return str(item[0]) == "MATCHDAY")
	assert_eq(matchday.size(), 1, "the matchday cap is listed twice")
	assert_eq(str(matchday[0][1]), "MAX 4 FOREIGN · XI + BENCH · CUPS UNCAPPED")
	assert_true(items.any(func(item): return str(item[1]).contains("PARTNER NATIONS")),
		"the partner nations count is missing")
	assert_eq(WikiRegistration.japan_lines({"competition_id": "PL"}, club), [])
	var squad := {"blocks": []}
	WikiTeamRoster.append_squad_list(squad, club)
	var tagged: Array = []
	for block in squad["blocks"]:
		if str((block as Dictionary).get("k", "")) == "table":
			for row in (block as Dictionary)["rows"]:
				tagged.append(str((row as Dictionary)["cells"][3]))
	assert_true(tagged.has(WikiRegistration.PARTNER_TAG), "the squad list lost the PN badge")


func test_the_pre_match_card_counts_foreign_starters() -> void:
	var home := {"name": "Kashima"}
	var away := {"name": "Urawa"}
	var xi := [{"nationality": "Brazil"}, {"nationality": "Japan"}, {"nationality": "Thailand"}]
	var line := PreMatchModel.cap_notice("J1L", home, away, xi, [{"nationality": "Japan"}])
	assert_eq(line, "Foreign cap 5 per matchday squad, Partner Nations exempt — "
		+ "Kashima start 1, Urawa start 0.")
	assert_eq(PreMatchModel.cap_notice("PL", home, away, xi, []), "")
	assert_eq(PreMatchModel._joined(["", "a", "b"]), "a · b")
