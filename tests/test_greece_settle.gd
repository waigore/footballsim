extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_greece_settle")
var CACHE_DIR := TestScratch.dir("cache_test_greece_settle")
const SEED := 8126
const PRISTINE := "_pristine.sqlite"

var slug := ""


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("Greek Pyramid Pair", "generated", "fixture_days", SEED,
		["GSL", "GSL2"])
	assert_not_null(built, "the Greek pair season was not created")
	slug = built.save.slug
	TestSeasonMint.mark_finished(built)
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE)
	assert_not_null(season, "the Greek pair did not reopen")
	TestSeasonMint.mark_finished(season)
	return season


func _first_filial(competition_id: String) -> String:
	for club_id in TeamData.team_ids(competition_id):
		if ReserveBTeams.is_filial(str(club_id)):
			return str(club_id)
	return ""


func test_the_direct_swap_skips_a_reserve_side_and_links_both_tiers() -> void:
	var current := _fresh()
	assert_true(LeagueDirectSwap.runs(["GSL", "GSL2"]),
		"the Greek pair is not a direct swap")
	var filial := _first_filial("GSL2")
	assert_true(filial != "", "the seed ships no Super League 2 reserve side")
	PLDatabase.execute(
		"UPDATE league_table SET points = 9999, gf = 99, ga = 0 "
		+ "WHERE club_id = ? AND competition_id = 'GSL2';", [filial])
	var movers := LeagueDirectSwap.build(current)
	var link := _greek_link(movers)
	assert_false(link.is_empty(), "the Greek pair produced no direct link")
	assert_eq(str(link.get("top", "")), "GSL", "the link top is not Super League 1")
	assert_eq((link.get("to_top", []) as Array).size(), 2, "the link does not promote two")
	assert_eq((link.get("to_bottom", []) as Array).size(), 2, "the link does not relegate two")
	assert_false((link.get("to_top", []) as Array).has(filial),
		"a reserve B side took a promotion place")
	current.close()


func test_settle_swaps_the_tiers_drops_a_filial_and_refills_to_sixteen() -> void:
	var current := _fresh()
	GreekSplit.clear(current)
	var filial := _first_filial("GSL2")
	var senior := ReserveBTeams.senior_of(filial)
	var other := ""
	for club_id in TeamData.team_ids("GSL"):
		if str(club_id) != senior and _first_filial_for(str(club_id)) == "":
			other = str(club_id)
			break
	assert_true(senior != "" and other != "", "no parent or second club was found")
	PLDatabase.execute("UPDATE league_table SET points = 1000, gf = 50, ga = 10 "
		+ "WHERE competition_id = 'GSL';")
	PLDatabase.execute("UPDATE league_table SET points = 0, gf = 0, ga = 999 "
		+ "WHERE club_id = ? AND competition_id = 'GSL';", [senior])
	PLDatabase.execute("UPDATE league_table SET points = 0, gf = 0, ga = 998 "
		+ "WHERE club_id = ? AND competition_id = 'GSL';", [other])
	PLDatabase.execute("UPDATE league_table SET points = 1000, gf = 50, ga = 10 "
		+ "WHERE competition_id = 'GSL2';")
	PLDatabase.execute("UPDATE league_table SET points = 9999, gf = 99, ga = 0 "
		+ "WHERE club_id = ? AND competition_id = 'GSL2';", [filial])
	var payload := SeasonSettle.apply(current)
	assert_false(payload.is_empty(), "the Greek pair did not settle")
	assert_true(payload.has("gre_b_drop"), "the settle did not record the Greek drop")
	assert_eq(str(PLRepository.competition_of(senior)), "GSL2",
		"the senior did not drop into Super League 2")
	assert_eq(int(PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [filial])
		.get("stub", 0)), 1, "the filial is still a playable club")
	assert_false(TeamData.team_ids("GSL2").has(filial),
		"the filial is still playable in Super League 2")
	assert_eq(GreeceBTeams.reason(current.save, filial), "SENIOR ENTERED THE TIER",
		"the dropped filial carries no reason")
	assert_eq(TeamData.team_ids("GSL2").size(), 16,
		"Super League 2 did not refill to sixteen clubs")
	assert_eq(TeamData.team_ids("GSL").size(), 14,
		"Super League 1 is not fourteen clubs")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'GSL2';").get("n", 0)), 16,
		"Super League 2 holds extra club rows after the settle")
	assert_false(TeamData.team_ids("GSL2").has(filial),
		"a reserve side was pulled back into Super League 2")
	assert_eq(GeometryPyramidScopes.filial_breaches(current.save.actives).size(), 0,
		"the settled Greek pair breaches the filial oracle")
	assert_eq(LeagueGeometryScopes.membership_breaches().size(), 0,
		"the settled Greek pair breaches the membership oracle")
	assert_eq(GeometryPyramidScopes.balance_breaches(current.save.actives).size(), 0,
		"the settled Greek pair breaches the balance oracle")
	var section := LeagueSeasonSummary._section(current, "GSL2")
	var stamped := false
	for row in (section.get("relegated", []) as Array):
		if str((row as Dictionary).get("club_id", "")) == filial:
			assert_eq(str((row as Dictionary).get("reason", "")), "SENIOR ENTERED THE TIER",
				"the summary did not stamp the filial reason")
			stamped = true
	assert_true(stamped, "the dropped filial is not stamped RELEGATED")
	_assert_cup_field_after_settle(current)
	current.close()


func _first_filial_for(senior: String) -> String:
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE reserve_of = ? AND stub = 0;", [senior]):
		return str(row["id"])
	return ""


func _greek_link(movers: Dictionary) -> Dictionary:
	for entry in (movers.get("links", []) as Array):
		if str((entry as Dictionary).get("bottom", "")) == "GSL2":
			return entry
	return {}


func _assert_cup_field_after_settle(current: LeagueSeason) -> void:
	var pos := 0
	var gsl_ids: Array = []
	for club_id in TeamData.team_ids("GSL"):
		gsl_ids.append(str(club_id))
		pos += 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[781, "GSL", str(club_id), TeamData.get_team(str(club_id)).get("name", ""), pos,
			100 - pos])
	pos = 0
	for club_id in TeamData.team_ids("GSL2"):
		pos += 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[781, "GSL2", str(club_id), TeamData.get_team(str(club_id)).get("name", ""), pos,
			100 - pos])
	var counts := {}
	var winners := {"GFC": str(gsl_ids[1])}
	var runners := {"GFC": str(gsl_ids[2])}
	for row in LeagueCupPoolGreece.rows(781, winners, runners):
		var club_id := str(row["club"])
		assert_false(ReserveBTeams.is_filial(club_id),
			"a reserve B side entered the Greek Cup after the settle")
		var key := "%s:%s" % [str(row["comp"]), str(row["role"])]
		counts[key] = int(counts.get(key, 0)) + 1
	assert_eq(int(counts.get("GFC:R1", 0)), 36, "the Greek Cup round one is not 36 clubs")
	assert_eq(int(counts.get("GFC:R32", 0)), 14, "the Greek Cup round of 32 is not 14 clubs")
	assert_eq(int(counts.get("GSC:F", 0)), 2, "the Greek Super Cup field is not two clubs")
