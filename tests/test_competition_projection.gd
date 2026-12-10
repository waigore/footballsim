extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_projection_1491")
var CACHE_DIR := TestScratch.dir("cache_projection_1491")
const SEED := 9101
const COMPS := ["PL", "CH", "LL", "LL2", "LL3"]

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	UefaAccessConstraints.assert_on_breach = false
	season = LeagueSeason.create("_projection_1491", "generated", "fixture_days", SEED,
		COMPS, true, [], true)
	assert_not_null(season, "no projection season")


func after_all() -> void:
	UefaAccessConstraints.assert_on_breach = true
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _rows(competition_id: String) -> Array:
	var out: Array = []
	for row in CompetitionProjection.project(season, competition_id).get("rows", []):
		out.append(row)
	return out


func _row_of(rows: Array, club_id: String) -> Dictionary:
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club_id:
			return row
	return {}


func _club_at(competition_id: String, place: int) -> String:
	var rows := _rows(competition_id)
	if place < 1 or place > rows.size():
		return ""
	return str((rows[place - 1] as Dictionary).get("club_id", ""))


func _fingerprint() -> String:
	var parts: Array = []
	for sql in [
		"SELECT COUNT(*) AS n, COALESCE(SUM(points), 0) AS p FROM league_table;",
		"SELECT COUNT(*) AS n, COALESCE(SUM(slots), 0) AS p FROM uefa_access_binding;",
		"SELECT COUNT(*) AS n FROM competition_member;",
		"SELECT COUNT(*) AS n FROM cup_tie;",
	]:
		parts.append(JSON.stringify(PLDatabase.row(sql)))
	parts.append(str(season.save.meta))
	return "|".join(PackedStringArray(parts))


func test_every_shipped_league_describes_its_rules() -> void:
	var seen := 0
	for competition_id in LeagueTiers.order():
		var described := CompetitionProjectionRules.describe(season, str(competition_id))
		assert_true(bool(described.get("ok", false)),
			"%s did not describe" % str(competition_id))
		assert_eq(str(described.get("kind", "")), "domestic",
			"%s is not a domestic reading" % str(competition_id))
		assert_true(str(described.get("title", "")) != "",
			"%s has no title" % str(competition_id))
		assert_gte((described.get("tiebreakers", []) as Array).size(), 4,
			"%s lost its tiebreaker chain" % str(competition_id))
		var points: Dictionary = described.get("points", {})
		assert_eq(int(points.get("win", 0)), 3, "%s does not pay three" % str(competition_id))
		seen += 1
	assert_eq(seen, 25, "the shipped league set changed shape")


func test_the_domestic_table_names_a_destination_for_every_club() -> void:
	var rows := _rows("PL")
	assert_eq(rows.size(), 20, "the Premier League table lost a club")
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		assert_eq(int(row.get("position", 0)), index + 1, "a position skipped")
		assert_true(str(row.get("name", "")) != "", "a club has no name")
	var bottom: Dictionary = rows[rows.size() - 1]
	assert_true(str(bottom.get("destination", "")).begins_with("RELEGATED"),
		"the bottom club is not relegated: %s" % str(bottom.get("destination", "")))


func test_the_top_places_reach_the_champions_league() -> void:
	var rows := _rows("PL")
	for index in range(4):
		var row: Dictionary = rows[index]
		assert_true(str(row.get("destination", "")).begins_with("UCL"),
			"%d does not reach the Champions League: %s"
			% [index + 1, str(row.get("destination", ""))])
	assert_true(str((rows[4] as Dictionary).get("destination", "")).begins_with("UCL")
		or str((rows[4] as Dictionary).get("destination", "")).begins_with("UEL"),
		"fifth place reaches no continental competition")


func test_the_english_cup_slots_come_from_the_live_binding() -> void:
	var described := CompetitionProjectionRules.describe(season, "PL")
	var slots: Array = (described.get("continental", {}) as Dictionary).get("slots", [])
	assert_gte(slots.size(), 2, "the Premier League lost its continental slots")
	var text := " ".join(PackedStringArray(slots))
	assert_true(text.find("FA CUP") >= 0, "the FA Cup slot is missing: %s" % text)


func test_a_what_if_finish_moves_the_focused_club() -> void:
	var sixth := _club_at("PL", 6)
	assert_true(sixth != "", "no sixth club")
	var projected := CompetitionProjection.project(season, "PL",
		{"club_id": sixth, "rank": 1})
	var rows: Array = projected.get("rows", [])
	var moved := _row_of(rows, sixth)
	assert_eq(int(moved.get("position", 0)), 1, "the focused club did not move")
	assert_true(str(moved.get("destination", "")).begins_with("UCL"),
		"the focused club did not reach the Champions League")
	assert_true(bool(projected.get("as_it_stands", true)) == false,
		"the what-if reading claims to be as it stands")


func test_a_what_if_cup_winner_consumes_the_berth() -> void:
	var outside := _club_at("PL", 20)
	assert_true(outside != "", "no bottom club")
	var projected := CompetitionProjection.project(season, "PL",
		{"club_id": _club_at("PL", 6), "rank": 6, "cups": {"FAC": "outside"}})
	var row := _row_of(projected.get("rows", []), outside)
	assert_true(str(row.get("destination", "")).begins_with("UEL"),
		"the outside cup winner did not take the Europa League berth: %s"
		% str(row.get("destination", "")))


func test_a_cascading_cup_winner_hands_the_berth_to_the_table() -> void:
	var seventh := _club_at("PL", 7)
	var projected := CompetitionProjection.project(season, "PL",
		{"club_id": _club_at("PL", 6), "rank": 6, "cups": {"FAC": "cascade"}})
	var row := _row_of(projected.get("rows", []), seventh)
	var destination := str(row.get("destination", ""))
	assert_true(destination.begins_with("UEL") or destination.begins_with("UECL"),
		"the cascade did not reach seventh: %s" % destination)


func test_a_filial_never_takes_a_promotion_place() -> void:
	var described := CompetitionProjectionRules.describe(season, "LL2")
	assert_true(bool(described.get("ok", false)), "La Liga 2 did not describe")
	var rows := _rows("LL2")
	var filials := 0
	for row in rows:
		var entry: Dictionary = row
		if not bool(entry.get("filial", false)):
			continue
		filials += 1
		assert_true(str(entry.get("destination", "")) != "PROMOTED",
			"a filial was promoted")
	assert_gte(filials, 1, "La Liga 2 shipped no filial")


func test_a_grouped_tier_reads_through_its_groups() -> void:
	var rows := _rows("LL3")
	assert_gte(rows.size(), 40, "La Liga 3 lost a group")
	var groups := {}
	for row in rows:
		groups[str((row as Dictionary).get("group", ""))] = true
	assert_eq(groups.size(), 2, "La Liga 3 is not two groups")


func test_the_projection_and_the_rules_write_nothing() -> void:
	var before := _fingerprint()
	for competition_id in ["PL", "CH", "LL2", "LL3", "UCL", "LIB", "GER", "LIE", "RUS"]:
		CompetitionProjectionRules.describe(season, str(competition_id))
		CompetitionProjection.project(season, str(competition_id))
	CompetitionProjection.project(season, "PL", {"club_id": _club_at("PL", 5), "rank": 1,
		"cups": {"FAC": "outside"}})
	var after := _fingerprint()
	assert_eq(after, before, "the projection wrote to the save")


func test_an_inactive_association_carries_its_entrants_over() -> void:
	var described := CompetitionProjectionRules.describe(season, "GER")
	assert_true(bool(described.get("ok", false)), "Germany did not describe")
	assert_eq(str(described.get("status", "")), "carried_over",
		"an inactive Germany is not carried over")
	var slots: Array = (described.get("continental", {}) as Dictionary).get("slots", [])
	assert_gte(slots.size(), 2, "carried-over Germany lost its access bundle")


func test_the_special_associations_read_their_status() -> void:
	assert_eq(str(CompetitionProjectionRules.describe(season, "LIE").get("status", "")),
		"cup_only", "Liechtenstein is not a cup-only association")
	assert_eq(str(CompetitionProjectionRules.describe(season, "RUS").get("status", "")),
		"excluded", "Russia is not excluded")
	assert_eq(str(CompetitionProjectionRules.describe(season, "SMR").get("status", "")),
		"stub", "San Marino is not a stub association")


func test_the_projection_plants_are_caught() -> void:
	UefaAccessConstraints.assert_on_breach = false
	ConmebolAccessConstraints.assert_on_breach = false
	SeasonGeometryConstraints.assert_on_breach = false
	for spec in TestPlants.all("res://data/uefa_access_plants.json"):
		var scope := TestPlants.scope(spec)
		if scope != "projection" and scope != "read_only":
			continue
		var report := UefaAccessConstraints.scan(scope, TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
		assert_true(_ids(report).has(str(TestPlants.expected(spec)[0])),
			"the %s plant named another predicate" % str((spec as Dictionary).get("name", "")))
	for spec in TestPlants.all("res://data/conmebol_access_plants.json"):
		if TestPlants.scope(spec) != "projection":
			continue
		var report := ConmebolAccessConstraints.scan("projection", TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
	for spec in TestPlants.all("res://data/season_geometry_plants.json"):
		if TestPlants.scope(spec) != "projection":
			continue
		var report := SeasonGeometryConstraints.scan("projection", TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
	UefaAccessConstraints.assert_on_breach = true
	ConmebolAccessConstraints.assert_on_breach = true
	SeasonGeometryConstraints.assert_on_breach = true


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		out.append(str((item as Dictionary).get("id", "")))
	return out


func test_a_describe_and_project_read_stays_in_memory() -> void:
	var start := Time.get_ticks_usec()
	for index in range(12):
		CompetitionProjectionRules.describe(season, "PL")
	var described := float(Time.get_ticks_usec() - start) / 12.0
	start = Time.get_ticks_usec()
	for index in range(12):
		CompetitionProjection.project(season, "PL")
	var projected := float(Time.get_ticks_usec() - start) / 12.0
	print("projection read: describe %.0f us, project %.0f us" % [described, projected])
	assert_lt(described, 5000.0, "a describe took %.0f us" % described)
	assert_lt(projected, 5000.0, "a project took %.0f us" % projected)


func test_the_continental_readings_name_their_rounds() -> void:
	for competition_id in ["UCL", "UEL", "UECL"]:
		var described := CompetitionProjectionRules.describe(season, str(competition_id))
		assert_true(bool(described.get("ok", false)), "%s did not describe" % competition_id)
		assert_gte((described.get("rounds", []) as Array).size(), 2,
			"%s lost its rounds" % competition_id)
		var projected := CompetitionProjection.project(season, str(competition_id))
		assert_true(bool(projected.get("ok", false)), "%s did not project" % competition_id)
		assert_gte((projected.get("rows", []) as Array).size(), 8,
			"%s projected no field" % competition_id)
