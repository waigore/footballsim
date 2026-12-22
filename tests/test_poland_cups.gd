extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_poland_cups")
var CACHE_DIR := TestScratch.dir("cache_test_poland_cups")
const SEED := 1905
const POLISH := ["EKS", "PL1"]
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
	season = LeagueSeason.create("Polish Cups", "generated", "fixture_days", SEED, POLISH,
		true, ["Poland"])
	assert_not_null(season, "the Polish cup save was not created")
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
	for competition_id in POLISH:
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


func _champion() -> String:
	return str(LeagueCupPoolRows.places(PLAYED, "EKS")[0])


func test_a_polish_save_activates_puchar_polski_and_the_superpuchar() -> void:
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("PP"), "a Polish save did not activate Puchar Polski")
	assert_true(active.has("SPP"), "a Polish save did not activate the Superpuchar")
	var polish := 0
	for competition_id in active:
		if _country(str(competition_id)) == "Poland":
			polish += 1
	assert_eq(polish, 2, "Poland activated a cup other than PP and SPP")
	var ties := 0
	for fixture in season.record.fixtures.all(-1, "PP"):
		if str((fixture as Dictionary).get("round_id", (fixture as Dictionary).get("stage", ""))) \
				== "R1":
			ties += 1
	assert_eq(ties, 32, "season one did not schedule thirty-two Puchar Polski first-round ties")


func test_the_superpuchar_goes_straight_to_penalties() -> void:
	var rounds: Array = _rules("SPP").get("rounds", [])
	assert_eq(rounds.size(), 1, "the Superpuchar is not one final")
	var final: Dictionary = rounds[0]
	assert_false(bool(final.get("extra_time", true)), "the Superpuchar plays extra time")
	assert_eq(int(final.get("legs", 0)), 1, "the Superpuchar is not one leg")
	assert_eq(str(final.get("host", "")), "champion", "the Superpuchar left the champion's ground")


func test_the_polish_pool_puts_all_sixty_four_in_round_one() -> void:
	var rows := LeagueCupPoolRows.for_country("Poland", PLAYED, {}, {})
	var by_source := {}
	var seen := {}
	var cup_rows := 0
	for row in rows:
		var cell: Dictionary = row
		if str(cell["comp"]) != "PP":
			continue
		cup_rows += 1
		assert_eq(str(cell["role"]), "R1", "a Puchar Polski entrant skipped round one")
		assert_false(seen.has(str(cell["club"])), "%s entered the cup twice" % str(cell["club"]))
		seen[str(cell["club"])] = true
		by_source[str(cell["source"])] = int(by_source.get(str(cell["source"]), 0)) + 1
	assert_eq(cup_rows, 64, "the Puchar Polski field is not sixty-four")
	assert_eq(by_source, {"EKSTRAKLASA": 18, "I LIGA": 18, "STUB SLOT": 28},
		"the field is not 18 EKS + 18 PL1 + 28 stubs")


func test_the_superpuchar_pairs_the_champion_with_the_cup_winner() -> void:
	var table := LeagueCupPoolRows.places(PLAYED, "EKS")
	var winner := str(table[5])
	var rows := LeagueCupPoolRows.for_country("Poland", PLAYED, {"PP": winner}, {})
	var pair: Array = rows.filter(func(r): return str((r as Dictionary)["comp"]) == "SPP")
	assert_eq(pair.size(), 2, "the Superpuchar is not two clubs")
	assert_eq(str((pair[0] as Dictionary)["club"]), _champion(), "the champion is not seated first")
	assert_eq(str((pair[1] as Dictionary)["club"]), winner, "the cup winner is missing")
	assert_eq(str((pair[1] as Dictionary)["source"]), "PP WINNER", "the cup winner is unlabelled")


func test_the_champion_hosts_the_superpuchar_whichever_club_is_drawn_first() -> void:
	var winner := str(LeagueCupPoolRows.places(PLAYED, "EKS")[5])
	assert_true(bool(LeagueCupPools.rebuild(season, PLAYED, {"PP": winner}, {}).get("ok", false)),
		"the Polish pools did not rebuild")
	for probe in [[winner, _champion()], [_champion(), winner]]:
		var order := CupHosting.host_order("SPP", "F", str(probe[0]), str(probe[1]))
		assert_eq(str(order[0]), _champion(), "the cup winner hosted the Superpuchar")
		assert_eq(GeometryCupScopes.host_home("champion", str(probe[0]), str(probe[1]), "SPP"),
			_champion(), "the host oracle disagrees with the champion rule")
	var other := CupHosting.host_order("PP", "R1", winner, _champion())
	assert_eq(str(other[0]), winner, "the champion rule leaked into Puchar Polski")


func test_a_double_hands_the_superpuchar_place_to_the_runner_up() -> void:
	var table := LeagueCupPoolRows.places(PLAYED, "EKS")
	var rows := LeagueCupPoolRows.for_country("Poland", PLAYED, {"PP": _champion()}, {})
	var pair: Array = rows.filter(func(r): return str((r as Dictionary)["comp"]) == "SPP")
	assert_eq(pair.size(), 2, "the double Superpuchar is not two clubs")
	assert_eq(str((pair[1] as Dictionary)["club"]), str(table[1]),
		"the double did not hand the place to the Ekstraklasa runner-up")
	assert_eq(str((pair[1] as Dictionary)["source"]), "DOUBLE · EKS 2ND",
		"the double fallback is unlabelled")


func test_the_cup_geometry_holds_for_puchar_polski() -> void:
	for breach in GeometryCupScopes.cup_breaches():
		var detail := str((breach as Dictionary).get("detail", ""))
		assert_false(detail.contains("PP ") or detail.contains("SPP") or detail.contains("Poland"),
			"Puchar Polski breaches the cup geometry: %s" % detail)
	assert_eq(int(GeometryCupScopes.FIELDS.get("PP", 0)), 64, "the Puchar Polski field is not 64")
	assert_false(GeometryCupScopes.NO_SUPER_CUP.has("Poland"), "Poland lost its super cup")


func test_poland_reads_ekstraklasa_and_puchar_polski_for_europe() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("POL", "")), "EKS",
		"the picks do not read Ekstraklasa")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("POL", "")), "EKS",
		"the entries do not read Ekstraklasa")
	assert_eq(LeagueEuropePicks.cup_of("POL", "UEL", "Q3MP"), "PP",
		"the UEL cup slot is not Puchar Polski")
	var rounds := {
		"q3": {"round": "Q3MP", "slots": 1, "slot_kind": "cup", "source": "base"},
		"q2": {"round": "Q2MP", "slots": 2, "slot_kind": "place", "source": "base"},
	}
	var places := ["A", "B", "C", "D", "E", "F"]
	var picks := LeagueEuropePicks.fill("POL", "UEL", rounds, places, {"PP": "F"},
		{"A": true, "B": true})
	assert_eq(str(picks[0].get("club", "")), "F", "the cup winner lost UEL Q3")
	assert_eq(str(picks[0].get("source", "")), "PUCHAR POLSKI WINNER",
		"the slot does not name the cup")


func test_polish_youth_read_polish_names() -> void:
	assert_eq(str(JobMint.COUNTRY_KEYS.get("POL", "")), "Poland",
		"the job mint has no Polish name pool")
	assert_eq(YouthIntake._nationality({"competition_id": "EKS", "country": "POL"}), "Poland",
		"a Polish academy intake is not Polish")
