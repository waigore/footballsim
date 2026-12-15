extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_projection_parts")
var CACHE_DIR := TestScratch.dir("cache_projection_parts")
const SEED := 9143
const COMPS := ["PL", "CH", "LL", "LL2", "LL3"]

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	UefaAccessConstraints.assert_on_breach = false
	season = LeagueSeason.create("_projection_parts", "generated", "fixture_days", SEED,
		COMPS, true, [], true)
	assert_not_null(season, "no projection season")


func after_all() -> void:
	UefaAccessConstraints.assert_on_breach = true
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _plain_rows(count: int, group: String = "") -> Array:
	var rows: Array = []
	for index in range(count):
		rows.append({"club_id": "C%d" % index, "position": index + 1, "group": group})
	return rows


func _club_at(competition_id: String, place: int) -> String:
	var rows := CompetitionProjectionTables.table(season, competition_id)
	if place < 1 or place > rows.size():
		return ""
	return str((rows[place - 1] as Dictionary).get("club_id", ""))


func test_the_association_doors_name_their_league() -> void:
	assert_eq(CompetitionProjectionTables.iso_of("PL"), "ENG", "England lost its league")
	assert_eq(CompetitionProjectionTables.iso_of("LP1"), "POR", "Portugal lost its league")
	assert_eq(CompetitionProjectionTables.iso_of("UCL"), "", "a continental league took an ISO")
	assert_true(CompetitionProjectionTables.association_league("LL"),
		"La Liga is not an association league")
	assert_true(CompetitionProjectionTables.association_league("LP1"),
		"the Primeira Liga is not an association league")
	assert_false(CompetitionProjectionTables.association_league("UCL"),
		"the Champions League claims an association")


func test_a_what_if_move_renumbers_the_band() -> void:
	var rows := _plain_rows(6)
	var moved := CompetitionProjectionTables.move(rows, "C4", 1)
	var order: Array = []
	for row in moved:
		order.append(str((row as Dictionary)["club_id"]))
	assert_eq(order, ["C4", "C0", "C1", "C2", "C3", "C5"], "the move broke the order")
	var positions: Array = []
	for row in moved:
		positions.append(int((row as Dictionary)["position"]))
	assert_eq(positions, [1, 2, 3, 4, 5, 6], "the moved band was not renumbered")


func test_a_grouped_move_keeps_the_other_groups_whole() -> void:
	var rows := _plain_rows(3, "A")
	for row in _plain_rows(3, "B"):
		rows.append(row)
	var moved := CompetitionProjectionTables.move(rows, "C2", 1)
	var order: Array = []
	for row in moved:
		order.append(str((row as Dictionary)["club_id"]))
	assert_eq(order, ["C2", "C0", "C1", "C0", "C1", "C2"], "a grouped move leaked")
	var groups: Array = []
	for row in moved:
		groups.append(str((row as Dictionary)["group"]))
	assert_eq(groups, ["A", "A", "A", "B", "B", "B"], "the groups interleaved")


func test_an_unknown_club_leaves_the_rows_alone() -> void:
	var rows := _plain_rows(4)
	assert_eq(CompetitionProjectionTables.move(rows, "NOPE", 1), rows,
		"an unknown club reshuffled the table")


func test_the_cup_off_notes_name_each_association_cup() -> void:
	var notes := CompetitionProjectionCups.off_notes("PL")
	assert_eq(notes.size(), 2, "England lost an association cup")
	var text := " ".join(PackedStringArray(notes))
	assert_true(text.find("FA CUP OFF") >= 0, "the FA Cup note is missing: %s" % text)
	assert_true(text.find("LEAGUE CUP OFF") >= 0, "the League Cup note is missing: %s" % text)
	assert_true(CompetitionProjectionCups.off_notes("UCL").is_empty(),
		"a continental competition claims association cups")


func test_the_cup_overrides_read_their_modes() -> void:
	var focus := _club_at("PL", 20)
	assert_true(focus != "", "no bottom club")
	var pins := {"FAC": "focus", "EFLC": "cascade"}
	var cups := CompetitionProjectionCups.winners(season,
		{"club_id": focus, "cups": pins, "europe_playoff": "focus"})
	assert_eq(str(cups.get("FAC", "")), focus, "the focused club did not win the FA Cup")
	assert_eq(str(cups.get("EFLC", "")), "", "a cascaded cup kept a winner")
	assert_eq(str(cups.get("_europe_playoff_winner", "")), focus,
		"the playoff override was dropped")
	var pinned := {}
	for cup in LeagueCupActive.ids(season.save):
		pinned[str(cup)] = "focus"
	assert_true(CompetitionProjectionCups.provisional(season, {"cups": {}}, cups),
		"an unwon active cup did not read as provisional")
	assert_false(CompetitionProjectionCups.provisional(season, {"cups": pinned}, cups),
		"a pinned cup read as provisional")


func test_the_entry_flattening_keeps_one_pick_per_club() -> void:
	var by_comp := {
		"UCL": {"A": {"comp": "UCL", "round": "R16", "round_label": "R16",
			"kind": "champion", "reason": "CHAMPIONS", "provisional": false}},
		"UEL": {"B": {"comp": "UEL", "round": "QF", "round_label": "QF",
			"kind": "cup", "reason": "FA CUP WINNER", "provisional": false}},
	}
	var flat := CompetitionProjectionEntries.flat(by_comp)
	assert_eq(flat.size(), 2, "flat entries lost a club")
	assert_eq(str((flat["A"] as Dictionary)["comp"]), "UCL", "a club lost its competition")
	var merged := CompetitionProjectionEntries.merge_conmebol(flat, {"LIB": {"C": {
		"round": "GS", "round_label": "GS", "reason": "BRAZIL"}}})
	assert_eq(merged.size(), 3, "the CONMEBOL merge lost a club")
	assert_eq(str((merged["C"] as Dictionary)["kind"]), "conmebol", "the merge lost its kind")
	assert_eq(str((flat["A"] as Dictionary)["comp"]), "UCL", "the merge mutated its input")


func test_the_dedupe_drops_blanks_and_repeats() -> void:
	assert_eq(CompetitionProjectionEntries.dedupe(["A", "", "A", "B", null, "B"]),
		["A", "B"], "the dedupe kept a blank or a repeat")


func test_the_split_reads_the_same_table_as_the_projection() -> void:
	var rows := CompetitionProjectionTables.table(season, "PL")
	assert_eq(rows.size(), 20, "the Premier League table lost a club")
	assert_eq(CompetitionProjectionTables.ordered(season, "PL", {}), rows,
		"an as-it-stands read reordered the table")
	var projected: Array = CompetitionProjection.project(season, "PL").get("rows", [])
	assert_eq(projected.size(), 20, "the projection lost a club")
	assert_eq(str((projected[0] as Dictionary).get("club_id")),
		str((rows[0] as Dictionary).get("club_id")), "the projection and table disagree")
