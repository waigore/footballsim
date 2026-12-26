extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_projection_1491")
var CACHE_DIR := TestScratch.dir("cache_projection_1491")
const SEED := 9101
const COMPS := ["PL", "CH", "LL", "LL2", "LL3"]

var season = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	UefaAccessConstraints.assert_on_breach = false
	season = TestRolloverFixtures.create("_projection_1491", "generated", "fixture_days", SEED,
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
	assert_eq(seen, 60, "the shipped league set changed shape")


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


func test_a_describe_and_project_read_stays_in_memory() -> void:
	CompetitionProjectionRules.describe(season, "PL")
	CompetitionProjection.project(season, "PL")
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


func _plain_rows(count: int, group: String = "") -> Array:
	var rows: Array = []
	for index in range(count):
		rows.append({"club_id": "C%d" % index, "position": index + 1, "group": group})
	return rows


func test_the_association_doors_name_their_league() -> void:
	assert_eq(CompetitionProjectionTables.iso_of("PL"), "ENG", "England lost its league")
	assert_eq(CompetitionProjectionTables.iso_of("LP1"), "POR", "Portugal lost its league")
	assert_eq(CompetitionProjectionTables.iso_of("UCL"), "", "a continental league took an ISO")
	assert_true(LeagueEuropePicks.association_league("LL"),
		"La Liga is not an association league")
	assert_true(LeagueEuropePicks.association_league("LP1"),
		"the Primeira Liga is not an association league")
	assert_false(LeagueEuropePicks.association_league("UCL"),
		"the Champions League claims an association")


func test_the_projection_registries_come_from_shipped_tiers() -> void:
	var shipped := LeaguePyramidLinks.shipped()
	assert_eq(shipped.size(), 60, "the shipped tier registry changed shape")
	assert_true(LeaguePyramidLinks.is_shipped("CZ1"), "Chance Liga is not a shipped tier")
	assert_true(LeaguePyramidLinks.is_shipped("DSL2"), "Betinia Liga is not a shipped tier")
	assert_false(LeaguePyramidLinks.is_shipped("UCL"),
		"a continental competition claimed a domestic tier")
	assert_false(LeaguePyramidLinks.is_shipped("RUS"),
		"an excluded association claimed a domestic tier")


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


func test_the_tiebreaker_sheet_reads_the_default_and_wins_orders() -> void:
	assert_eq(CompetitionProjectionTiebreakers.pick("PL", {}),
		CompetitionProjectionTiebreakers.DEFAULT, "the default order was lost")
	assert_eq(CompetitionProjectionTiebreakers.pick("PL", {"wins_before_gd": true}),
		CompetitionProjectionTiebreakers.WINS, "the wins-first order was lost")
	assert_eq(CompetitionProjectionTiebreakers.pick("UCL", {}),
		CompetitionProjectionTiebreakers.DEFAULT, "a continental read lost the default order")


func test_the_context_sheet_matches_the_describe_reads() -> void:
	var england := CompetitionProjectionRules.describe(season, "PL")
	assert_eq(england.get("continental"), CompetitionProjectionContext.uefa(season, "ENG"),
		"the England context sheet disagrees with describe")
	var germany := CompetitionProjectionRules.describe(season, "GER")
	assert_eq(germany.get("continental"), CompetitionProjectionContext.uefa(season, "GER"),
		"the Germany context sheet disagrees with describe")
	assert_eq(germany.get("entrants"),
		CompetitionProjectionContext.association_entrants(season.save, "GER"),
		"the association entrants sheet disagrees with describe")
	var brazil := CompetitionProjectionRules.describe(season, "BSA")
	assert_eq(brazil.get("conmebol"), CompetitionProjectionContext.conmebol(season, "BSA"),
		"the CONMEBOL context sheet disagrees with describe")


func test_the_shared_acl_two_pass_down_follows_the_cup_state() -> void:
	var order: Array = ["c1", "c2", "c3", "c4", "c5"]
	assert_eq(CompetitionProjectionAsia.pass_down(order, 3, false, "c9"), "c4",
		"cups off did not pass ACL Two down")
	assert_eq(CompetitionProjectionAsia.pass_down(order, 3, true, ""), "",
		"an undecided cup handed out ACL Two")
	assert_eq(CompetitionProjectionAsia.pass_down(order, 3, true, "c9"), "c9",
		"a qualified cup winner lost ACL Two")
	assert_eq(CompetitionProjectionAsia.pass_down(order, 3, true, "c2"), "c4",
		"a top-three winner did not pass ACL Two down")
	assert_eq(CompetitionProjectionAsia.pass_down(order.slice(0, 3), 3, false, ""), "",
		"a short table invented an ACL Two club")


func test_asian_projection_dispatch_reads_one_owner() -> void:
	assert_true(CompetitionProjectionAsia.applies("ALM"), "Australia does not dispatch via Asia")
	assert_true(CompetitionProjectionAsia.applies("J1L"), "Japan does not dispatch via Asia")
	assert_true(CompetitionProjectionAsia.applies("KL1"), "Korea does not dispatch via Asia")
	assert_false(CompetitionProjectionAsia.applies("PL"), "a European league dispatches via Asia")
	var rows: Array = []
	for i in range(8):
		rows.append({"club_id": "c%d" % (i + 1)})
	var japan := CompetitionProjectionAsia.entries(null, "J1L", rows)
	var korea := CompetitionProjectionAsia.entries(null, "KL1", rows)
	assert_eq(japan, CompetitionProjectionJapan.entries(null, rows),
		"the Asia dispatch diverged from Japan's entries")
	assert_eq(korea, CompetitionProjectionKorea.entries(null, rows),
		"the Asia dispatch diverged from Korea's entries")
	assert_eq(CompetitionProjectionAsia.notes(null, "J1L", rows),
		CompetitionProjectionJapan.notes(null, rows),
		"the Asia dispatch diverged from Japan's notes")
	assert_eq(CompetitionProjectionAsia.entries(null, "PL", rows), {},
		"an unowned league returned Asia entries")
	assert_eq(CompetitionProjectionAsia.places(null, "PL", rows), [],
		"an unowned league returned Asia places")
	assert_eq(CompetitionProjectionAsia.places(null, "KL1", rows),
		CompetitionProjectionAsia.listed(korea, rows),
		"the Asia places did not use the shared listing")


func test_the_projection_cup_helpers_guard_a_missing_season() -> void:
	assert_false(CompetitionProjectionAsia.cup_on(null, "EMPC"),
		"a null season reports an active cup")
	assert_eq(CompetitionProjectionAsia.cup_winner(null, "EMPC"), "",
		"a null season reports a cup winner")
	assert_eq(CompetitionProjectionAsia.cup_on(season, "EMPC"),
		LeagueCupActive.ids(season.save).has("EMPC"),
		"the active-cup helper disagrees with the cup list")


func test_the_shared_afc_pick_has_one_shape() -> void:
	var pick := CompetitionProjectionAsia.pick("ACLE", "PS", "PRELIMINARY STAGE / ACL2",
		"J1 4TH")
	assert_eq(pick, {"comp": "ACLE", "round": "PS",
		"round_label": "PRELIMINARY STAGE / ACL2", "reason": "J1 4TH",
		"kind": "afc", "provisional": false}, "the AFC pick shape drifted")


func test_the_shared_ordinal_handles_the_teens_and_the_twenty_tail() -> void:
	assert_eq(LeagueEuropePicks.ordinal(1), "1ST", "1st drifted")
	assert_eq(LeagueEuropePicks.ordinal(12), "12TH", "12th drifted")
	assert_eq(LeagueEuropePicks.ordinal(22), "22ND", "22nd drifted")
	assert_eq(LeagueEuropePicks.ordinal(111), "111TH", "111th drifted")
