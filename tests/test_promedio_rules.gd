extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_promedio_rules")
var CACHE_DIR := TestScratch.dir("cache_test_promedio_rules")
const SEED := 2416
const CID := "CPR"
const FIXTURE_COLS := [
	"id", "competition_id", "matchday", "kickoff", "kickoff_time",
	"home_club_id", "away_club_id", "home_goals", "away_goals", "status",
	"watched", "suggested", "stage", "leg", "season_index",
]
const CUSTOM := {"kind": "league", "clubs": 12, "matchdays": 22, "promedio_years": 2,
	"zones": 2, "zone_size": 6, "relegation_places": 3, "season_start": "2026-02-07"}

var season = null
var clubs: Array = []


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	season = TestAfcMint.create("Promedio Rules", SEED, ["ABL"], false)
	assert_not_null(season, "the promedio save was not created")
	_relabel()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _relabel() -> void:
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, 'Custom Promedio', 'CPR', '2026', 'Atlantis', ?);",
		[CID, JSON.stringify(CUSTOM)])
	for table in ["club", "league_fixture", "league_rules", "save_competition"]:
		PLDatabase.execute("UPDATE %s SET competition_id = ? WHERE competition_id = 'ABL';" % table,
			[CID])
	PLDatabase.execute("UPDATE league_rules SET relegation_places = 3 WHERE competition_id = ?;",
		[CID])
	PLDatabase.invalidate_caches()
	season.save.reload()
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [CID]):
		clubs.append(str(row["id"]))
	assert_eq(clubs.size(), 12, "the custom league is not 12 clubs")


func _zone() -> void:
	PLDatabase.execute("DELETE FROM club_zone WHERE competition_id = ?;", [CID])
	for i in range(clubs.size()):
		PLDatabase.execute("INSERT OR REPLACE INTO club_zone (competition_id, club_id, zone) VALUES (?, ?, ?);",
			[CID, clubs[i], "Zona A" if i % 2 == 0 else "Zona B"])


func _play() -> void:
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = ?;", [CID])
	var rows: Array = []
	var rounds: Array = SplitLock.double(FixtureCalendar.pairings(clubs))
	for r in range(rounds.size()):
		for pair in (rounds[r] as Array):
			var home := str((pair as Array)[0])
			var away := str((pair as Array)[1])
			var home_wins := clubs.find(home) < clubs.find(away)
			rows.append(["cpr-%02d-%s-%s" % [r + 1, home, away], CID, r + 1,
				FixtureCalendar.add_days("2026-02-07", r * 7), "15:00", home, away,
				1 if home_wins else 0, 0 if home_wins else 1, "played", 0, 0, "", 0,
				season.save.season_index()])
	assert_true(PLDatabase.insert_many("league_fixture", FIXTURE_COLS, rows, "REPLACE"),
		"the custom season did not insert")
	PLDatabase.execute("DELETE FROM promedio_prior WHERE club_id IN (%s);"
		% ", ".join(clubs.map(func(_c): return "?")), clubs)
	PLDatabase.execute("INSERT INTO promedio_prior (club_id, points, played) "
		+ "VALUES (?, 0, 400), (?, 100, 60);", [clubs[5], clubs[11]])
	season.record.standings.recompute()


func test_shipped_promedio_and_zones_read_from_rules() -> void:
	var apd := LeagueRulesStore.declared("APD")
	assert_eq(int(apd.get("promedio_years", 0)), 3, "APD lost its promedio window")
	assert_true(int(apd.get("annual_matchdays", 0)) > 0, "APD lost its Apertura/Clausura halves")
	assert_false(ArgentinaSchedule.is_zoned("BSA", LeagueRulesStore.declared("BSA")),
		"an unzoned league read as zoned")
	assert_false(ArgentinaSchedule.is_zoned(CID, {}), "a league without zones rules read as zoned")
	for cid in ["APD", "APN", "BSA", "PL", "SA"]:
		assert_eq(int(LeagueRulesStore.declared(cid).get("promedio_years", 0)) > 0, cid == "APD",
			"%s promedio flag drifted" % cid)


func test_relegation_without_promedio_takes_the_annual_floor() -> void:
	var annual: Array = []
	for i in range(6):
		annual.append({"club_id": "c%d" % i})
	assert_eq(ArgentinaRelegation.relegated(null, annual, CID), ["c5", "c4"],
		"the annual floor drifted")
	assert_eq(ArgentinaRelegation.relegated(null, annual.slice(0, 1), CID), [],
		"a one-club table relegated someone")


func test_a_custom_promedio_relegates_the_worst_average() -> void:
	PLDatabase.execute("DELETE FROM club_zone WHERE competition_id = ?;", [CID])
	_play()
	var annual := ArgentinaTables.annual(season, CID)
	assert_eq(annual.size(), 12, "the annual table is not twelve clubs")
	var promedio := ArgentinaTables.promedio(season, CID)
	var worst := str((promedio[promedio.size() - 1] as Dictionary)["club_id"])
	assert_eq(worst, str(clubs[5]), "the prior seasons did not sink a mid-table average")
	var doomed := ArgentinaRelegation.relegated(season, annual, CID)
	assert_eq(doomed.size(), 3, "the rules relegate three")
	assert_eq(str(doomed[0]), str((annual[11] as Dictionary)["club_id"]),
		"the annual bottom was spared")
	assert_eq(str(doomed[1]), worst, "the promedio bottom was spared")
	assert_eq(str(doomed[2]), str((annual[10] as Dictionary)["club_id"]),
		"the third place did not come from the annual floor")
	var ordered := ArgentinaRelegation.rows(season, CID)
	for i in range(3):
		assert_eq(str((ordered[9 + i] as Dictionary)["club_id"]), str(doomed[i]),
			"relegated club %d is not at the foot" % i)


func test_a_custom_zoned_league_builds_zone_round_robins() -> void:
	_zone()
	var rules: Dictionary = CUSTOM
	assert_true(ArgentinaSchedule.is_zoned(CID, rules), "the custom zones were not read")
	var rows := ArgentinaSchedule.build(CID, rules, SEED)
	assert_eq(rows.size(), 2 * 15 * 2, "two double round-robins of six are not 60 fixtures")
	var zone_of := {}
	for i in range(clubs.size()):
		zone_of[str(clubs[i])] = i % 2
	for fx in rows:
		assert_true(str((fx as Dictionary)["id"]).begins_with(CID + "-"),
			"a fixture id lost its competition prefix")
		assert_eq(zone_of[str(fx["home"])], zone_of[str(fx["away"])],
			"a zoned fixture crossed its zones")
	var halves := ArgentinaSchedule.build(CID, rules.merged({"annual_matchdays": 12}), SEED)
	assert_eq(halves.size(), 2 * (2 * 15 + 6), "the Apertura/Clausura build drifted")
	assert_eq(ArgentinaTables.annual(season, CID).size(), 12, "the zoned annual table drifted")
