extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_czech_cups")
var CACHE_DIR := TestScratch.dir("cache_test_czech_cups")
const SEED := 1895
const CZECH := ["CZ1", "CZ2"]
const PLAYED := 0

var season: LeagueSeason = null


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = LeagueSeason.create("Czech Cups", "generated", "fixture_days", SEED, CZECH,
		true, ["Czechia"])
	assert_not_null(season, "the Czech cup save was not created")
	GreeceSplitHarness.bind_save(season.save)
	_seed_archive()


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in CZECH:
		var pos := 0
		for row in PLDatabase.rows("SELECT id, name FROM club WHERE competition_id = ? "
				+ "AND stub = 0 ORDER BY id;", [competition_id]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[PLAYED, competition_id, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func _rules(competition_id: String) -> Dictionary:
	var raw := str(PLDatabase.row("SELECT rules FROM competition WHERE id = ?;",
		[competition_id]).get("rules", "{}"))
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


func _country(competition_id: String) -> String:
	return str(PLDatabase.row("SELECT country FROM competition WHERE id = ?;",
		[competition_id]).get("country", ""))


func test_a_czech_save_activates_the_mol_cup_and_no_super_cup() -> void:
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("CZC"), "a Czech save did not activate the MOL Cup")
	var czech := 0
	for competition_id in active:
		if _country(str(competition_id)) == "Czechia":
			czech += 1
	assert_eq(czech, 1, "Czechia activated a cup other than the MOL Cup")
	var ties := 0
	for fixture in season.record.fixtures.all(-1, "CZC"):
		if str((fixture as Dictionary).get("round_id", (fixture as Dictionary).get("stage", ""))) \
				== "R1":
			ties += 1
	assert_eq(ties, 16, "season one did not schedule sixteen MOL Cup first-round ties")


func test_the_mol_cup_is_six_single_leg_rounds_with_a_neutral_final() -> void:
	var rules := _rules("CZC")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "the MOL Cup is not six rounds")
	for i in range(mini(rounds.size(), want.size())):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]), "the MOL Cup order moved")
		assert_eq(int((rounds[i] as Dictionary).get("legs", 0)), 1,
			"a MOL Cup round is not single-leg")
	var final: Dictionary = rounds[rounds.size() - 1] if not rounds.is_empty() else {}
	assert_eq(str(final.get("host", "")), "neutral", "the MOL Cup final is not neutral")
	assert_eq(str(final.get("venue", "")), "Fortuna Arena", "the final is not at Fortuna Arena")
	var europe: Dictionary = rules.get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the MOL Cup winner skips the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the MOL Cup winner skips the UEL play-off")


func test_the_czech_pool_staggers_without_reserve_sides() -> void:
	var rows := LeagueCupPoolRows.for_country("Czechia", PLAYED, {}, {})
	var counts := {}
	for row in rows:
		assert_eq(str((row as Dictionary)["comp"]), "CZC", "a Czech pool row left the MOL Cup")
		assert_false(ReserveBTeams.is_filial(str((row as Dictionary)["club"])),
			"a reserve B side entered the MOL Cup pool")
		var role := str((row as Dictionary)["role"])
		counts[role] = int(counts.get(role, 0)) + 1
	assert_eq(int(counts.get("R1", 0)), 32, "round one is not thirty-two clubs")
	assert_eq(int(counts.get("R32", 0)), 16, "the round of 32 is not sixteen Chance Liga clubs")
	assert_eq(rows.size(), 48, "the MOL Cup field is not forty-eight")


func test_the_cup_geometry_holds_for_the_mol_cup() -> void:
	for breach in GeometryCupScopes.cup_breaches():
		var detail := str((breach as Dictionary).get("detail", ""))
		assert_false(detail.contains("CZC") or detail.contains("Czechia"),
			"the MOL Cup breaches the cup geometry: %s" % detail)
	assert_eq(int(GeometryCupScopes.FIELDS.get("CZC", 0)), 48, "the MOL Cup field is not 48")
	assert_true(GeometryCupScopes.NO_SUPER_CUP.has("Czechia"), "Czechia may ship a super cup")


func test_czechia_reads_chance_liga_and_the_mol_cup_for_europe() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("CZE", "")), "CZ1",
		"the picks do not read Chance Liga")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("CZE", "")), "CZ1",
		"the entries do not read Chance Liga")
	assert_eq(LeagueEuropePicks.cup_of("CZE", "UEL", "PO"), "CZC",
		"the UEL cup slot is not the MOL Cup")
	var rounds := {
		"po": {"round": "PO", "slots": 1, "slot_kind": "cup", "source": "base"},
		"q2": {"round": "Q2", "slots": 1, "slot_kind": "place", "source": "base"},
	}
	var places := ["A", "B", "C", "D", "E", "F"]
	var uel := LeagueEuropePicks.fill("CZE", "UEL", rounds, places, {"CZC": "F"},
		{"A": true, "B": true})
	assert_eq(str(uel[0].get("club", "")), "F", "the MOL Cup winner lost the UEL play-off")
	assert_eq(str(uel[0].get("source", "")), "MOL CUP WINNER", "the slot does not name the cup")
	assert_eq(str(uel[1].get("club", "")), "C", "third place did not take UEL Q2")


func test_czech_youth_read_czech_names() -> void:
	assert_eq(str(JobMint.COUNTRY_KEYS.get("CZE", "")), "Czechia",
		"the job mint has no Czech name pool")
	assert_eq(YouthIntake._nationality({"competition_id": "CZ1", "country": "CZE"}), "Czechia",
		"a Czech academy intake is not Czech")
