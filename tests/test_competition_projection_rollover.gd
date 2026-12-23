extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_projection_roll_1491")
var CACHE_DIR := TestScratch.dir("cache_projection_roll_1491")
const SEED := 9102
const COMPS := ["PL", "CH", "BSA", "APD"]

var season = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	UefaAccessConstraints.assert_on_breach = false
	ConmebolAccessConstraints.assert_on_breach = false
	SeasonGeometryConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	season = TestRolloverFixtures.create("_projection_roll_1491", "generated",
		"fixture_days", SEED, COMPS, true, [], true, true)
	assert_not_null(season, "no rollover projection season")
	TestSeasonMint.mark_finished(season)


func after_all() -> void:
	UefaAccessConstraints.assert_on_breach = true
	ConmebolAccessConstraints.assert_on_breach = true
	SeasonGeometryConstraints.assert_on_breach = true
	MarketConstraints.assert_on_breach = true
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_the_projection_matches_the_rollover_and_never_writes() -> void:
	var before := _fingerprint()
	var described := CompetitionProjectionRules.describe(season, "PL")
	assert_true(bool(described.get("ok", false)), "the finished season did not describe")
	var projected := _uefa_map()
	var domestic := _projected_moves()
	var conmebol := _conmebol_map()
	var after := _fingerprint()
	assert_eq(after, before, "the projection wrote to the save")
	SeasonSettle.apply(season)
	SeasonArchive.write(season, 0)
	LeagueEuropeEntries.regenerate(season, 0, SeasonRolloverRun.cup_winners())
	LeagueConmebolEntries.regenerate(season, 0)
	var applied := _applied_moves(domestic["relegated"], domestic["promoted"])
	var rolled := _rolled_uefa_map()
	assert_eq(JSON.stringify(rolled), JSON.stringify(projected),
		"the UEFA projection drifted")
	var conmebol_rolled := _rolled_conmebol_map()
	assert_eq(JSON.stringify(conmebol_rolled), JSON.stringify(conmebol),
		"the CONMEBOL projection drifted")
	assert_eq(JSON.stringify(applied), JSON.stringify(domestic["projected"]),
		"the domestic projection drifted")


func _fingerprint() -> String:
	var parts: Array = []
	for sql in [
		"SELECT COUNT(*) AS n, COALESCE(SUM(points), 0) AS p FROM league_table;",
		"SELECT COUNT(*) AS n, COALESCE(SUM(slots), 0) AS p FROM uefa_access_binding;",
		"SELECT COUNT(*) AS n FROM competition_member;",
	]:
		parts.append(JSON.stringify(PLDatabase.row(sql)))
	parts.append(str(season.save.meta))
	return "|".join(PackedStringArray(parts))


func _uefa_map() -> Dictionary:
	var out: Dictionary = {}
	for competition_id in ["UCL", "UEL", "UECL"]:
		var projected := CompetitionProjection.project(season, str(competition_id))
		for row in projected.get("rows", []):
			var entry: Dictionary = row
			var club := str(entry.get("club_id", ""))
			if LeagueUefa.association_of(club) == "":
				continue
			if not LeagueEuropePicks.ASSOCIATION_LEAGUE.has(LeagueUefa.association_of(club)):
				continue
			out[club] = "%s|%s|%s" % [str(competition_id), str(entry.get("round", "")),
				str(entry.get("kind", ""))]
	return out


func _rolled_uefa_map() -> Dictionary:
	var out: Dictionary = {}
	for competition_id in ["UCL", "UEL", "UECL"]:
		var rows := LeagueEuropeEntries.reading(season.save, str(competition_id))
		for club in rows.keys():
			var iso := LeagueUefa.association_of(str(club))
			if not LeagueEuropePicks.ASSOCIATION_LEAGUE.has(iso):
				continue
			var note: Dictionary = rows[club]
			out[str(club)] = "%s|%s|%s" % [str(competition_id), str(note.get("round", "")),
				str(note.get("kind", ""))]
	return out


func _conmebol_map() -> Dictionary:
	var out: Dictionary = {}
	for competition_id in ["LIB", "SUD"]:
		var projected := CompetitionProjection.project(season, str(competition_id))
		for row in projected.get("rows", []):
			var entry: Dictionary = row
			out[str(entry.get("club_id", ""))] = "%s|%s" % [str(competition_id),
				str(entry.get("round", ""))]
	return out


func _rolled_conmebol_map() -> Dictionary:
	var out: Dictionary = {}
	for competition_id in ["LIB", "SUD"]:
		var rounds := LeagueConmebolEntries.LIB_ROUNDS if competition_id == "LIB" \
			else LeagueConmebolEntries.SUD_ROUNDS
		for round_id in rounds:
			for club in LeagueCup.entrants(str(competition_id), str(round_id)):
				out[str(club)] = "%s|%s" % [str(competition_id), str(round_id)]
	return out


func _projected_moves() -> Dictionary:
	var projected: Array = []
	var relegated: Array = []
	var promoted: Array = []
	for row in CompetitionProjection.project(season, "PL").get("rows", []):
		var entry: Dictionary = row
		if str(entry.get("band", "")) != "relegation":
			continue
		relegated.append(str(entry["club_id"]))
		projected.append("%s|CH" % str(entry["club_id"]))
	for row in CompetitionProjection.project(season, "CH").get("rows", []):
		var entry: Dictionary = row
		if str(entry.get("band", "")) != "promotion":
			continue
		promoted.append(str(entry["club_id"]))
		projected.append("%s|PL" % str(entry["club_id"]))
	return {"projected": projected, "relegated": relegated, "promoted": promoted}


func _applied_moves(relegated: Array, promoted: Array) -> Array:
	var expected: Array = []
	for club_id in relegated:
		if LeaguePyramid.competition_of(str(club_id)) == "CH":
			expected.append("%s|CH" % str(club_id))
	for club_id in promoted:
		if LeaguePyramid.competition_of(str(club_id)) == "PL":
			expected.append("%s|PL" % str(club_id))
	return expected
