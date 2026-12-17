extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_czech_cups")
var CACHE_DIR := TestScratch.dir("cache_test_czech_cups")
const SEED := 1895
const CZECH := ["CZ1", "CZ2"]

var season: LeagueSeason = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Czech Cups", "generated", "fixture_days", SEED, CZECH,
		true, ["Czechia"])
	_seed_archive()


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var played := 0
	for cid in CZECH:
		var pos := 0
		for club_id in PLRepositoryDoors.shared().club_ids(cid):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[played, cid, str(club_id),
				 str(PLRepositoryDoors.shared().club(str(club_id)).get("name", "")), pos,
				 100 - pos])
	PLDatabase.transaction("COMMIT;")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_the_seed_ships_the_mol_cup_and_no_super_cup() -> void:
	assert_true(PLCompetitions.exists("CZC"), "the seed carries no MOL Cup")
	assert_eq(LeagueCup.kind("CZC"), "cup", "the MOL Cup is not a cup")
	var europe: Dictionary = LeagueCup.rules("CZC").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL",
		"the MOL Cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO",
		"the MOL Cup winner does not enter the UEL play-off")
	var czech_cups := 0
	for row in PLRepository.shared().cups():
		if str(row.get("country", "")) == "Czechia":
			czech_cups += 1
			assert_eq(str(row.get("id", "")), "CZC", "Czechia still ships a Super Cup")
	assert_eq(czech_cups, 1, "Czechia does not ship exactly one cup")


func test_the_mol_cup_is_six_single_leg_rounds_with_a_neutral_final() -> void:
	var rounds := LeagueCup.rounds("CZC")
	assert_eq(rounds.size(), 6, "the MOL Cup is not six rounds")
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the MOL Cup round order moved")
		assert_eq(int((rounds[i] as Dictionary).get("legs", 0)), 1,
			"a MOL Cup round is not single-leg")
	assert_true(LeagueCup.is_neutral("CZC", "F"), "the MOL Cup final is not neutral")
	assert_eq(LeagueCup.venue_of("CZC", "F"), "Fortuna Arena",
		"the MOL Cup final is not at Fortuna Arena")


func test_czechia_cup_pools_exclude_b_teams_and_stagger_cz1() -> void:
	var rows := LeagueCupPoolRows.for_country("Czechia", 0, {}, {})
	assert_false(rows.is_empty(), "Czechia wrote no cup pool rows")
	var r1 := 0
	var r32 := 0
	var filials := 0
	for row in rows:
		assert_eq(str((row as Dictionary).get("comp", "")), "CZC",
			"a Czech cup pool row left the MOL Cup")
		var club := str((row as Dictionary).get("club", ""))
		if ReserveBTeams.is_filial(club):
			filials += 1
		var role := str((row as Dictionary).get("role", ""))
		if role == "R1":
			r1 += 1
		elif role == "R32":
			r32 += 1
	assert_eq(filials, 0, "a B-team entered the MOL Cup pool")
	assert_eq(r1, 32, "round one is not thirty-two clubs")
	assert_eq(r32, 16, "the round of 32 is not sixteen Chance Liga clubs")


func test_czechia_reads_its_own_league_and_cup_for_europe() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("CZE", "")), "CZ1",
		"the picks do not read Chance Liga")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("CZE", "")), "CZ1",
		"the entries do not read Chance Liga")
	assert_eq(str((LeagueEuropePicks.CUP_BY_ASSOCIATION.get("CZE", {}) as Dictionary)
		.get("UEL", "")), "CZC", "the UEL cup slot is not the MOL Cup")
	var pick := LeagueEuropePicks.draw("CZE", "PO", "base", "cup", ["A", "B"], {},
		"CZ1", "UEL", {"CZC": "A"})
	assert_eq(str(pick.get("club", "")), "A", "the MOL Cup winner did not fill the slot")


func test_czech_competitions_declare_the_facr_on_pitch_cap() -> void:
	for cid in ["CZ1", "CZ2", "CZC"]:
		assert_eq(OnPitchNonEu.cap_for(cid), 5,
			"%s lost the five non-EU on-pitch cap" % cid)
	assert_eq(int(LeagueRules.template("CZ1").get("on_pitch_non_eu_cap", -1)), 5,
		"Chance Liga template lost the on-pitch cap")

