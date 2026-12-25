extends GdToolsTest

const COMP := "TMB1"
const DEST := "TMB2"

var opened: Array = []
var club_id := ""
var club_comp := ""
var cup_id := ""
var original_members: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("league_membership")
	var season = TestClubLinksFixture.fresh("membership")
	assert_not_null(season, "the membership fixture did not restore")
	opened.append(season)
	var row := PLDatabase.row(
		"SELECT id, competition_id FROM club WHERE stub = 0 ORDER BY id LIMIT 1;")
	club_id = str(row.get("id", ""))
	club_comp = str(row.get("competition_id", ""))
	cup_id = str(PLDatabase.row(
		"SELECT id FROM competition WHERE json_extract(rules, '$.kind') = 'cup' "
		+ "ORDER BY id LIMIT 1;").get("id", ""))
	for held in PLDatabase.rows(
			"SELECT competition_id, member_kind, member_id, role FROM competition_member "
			+ "WHERE member_id = ?;", [club_id]):
		original_members.append(held.duplicate())


func after_all() -> void:
	_restore()
	TestClubLinksFixture.close_all(opened)


func before_each() -> void:
	_restore()


func _restore() -> void:
	if PLDatabase.get_db() == null or club_id == "":
		return
	PLDatabase.execute("DELETE FROM competition_member WHERE member_id = ?;", [club_id])
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id IN (?, ?);",
		[COMP, DEST])
	for row in original_members:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO competition_member (competition_id, member_kind, member_id, "
			+ "role) VALUES (?, ?, ?, ?);",
			[str(row["competition_id"]), str(row["member_kind"]), str(row["member_id"]),
				str(row["role"])])
	PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;",
		[club_comp, club_id])


func test_members_reads_one_role_in_order() -> void:
	LeagueMembership.add_roles([[COMP, "B1", "R1"], [COMP, "A1", "R1"], [COMP, "C1", "R2"]])
	assert_eq(LeagueMembership.members(COMP, "R1"), ["A1", "B1"],
		"members did not return one ordered role")
	assert_eq(LeagueMembership.members(COMP, "R2"), ["C1"], "members lost the second role")
	assert_eq(LeagueMembership.members(DEST, "R1"), [], "members invented a competition row")


func test_add_roles_honours_overwrite_and_ignore() -> void:
	LeagueMembership.add_roles([[COMP, club_id, "R1"]])
	assert_true(LeagueMembership.add_roles([[COMP, club_id, "R2"]], false),
		"an ignored role insert failed")
	assert_eq(LeagueMembership.members(COMP, "R1"), [club_id], "ignore overwrote the role")
	assert_true(LeagueMembership.add_roles([[COMP, club_id, "R2"]]),
		"an overwriting role insert failed")
	assert_eq(LeagueMembership.members(COMP, "R2"), [club_id], "overwrite kept the old role")
	assert_eq(LeagueMembership.members(COMP, "R1"), [], "overwrite left the old role behind")


func test_replace_role_clears_old_members_then_sets_new() -> void:
	LeagueMembership.add_roles([[COMP, "A1", "R1"], [COMP, "B1", "R1"]])
	assert_true(LeagueMembership.replace_role(COMP, "R1", ["B2"]),
		"replace_role did not write the new members")
	assert_eq(LeagueMembership.members(COMP, "R1"), ["B2"],
		"replace_role left a stale member behind")
	assert_true(LeagueMembership.replace_role(COMP, "R1", []),
		"replace_role refused an empty field")
	assert_eq(LeagueMembership.members(COMP, "R1"), [], "replace_role kept members on empty")


func test_clear_club_keeps_cups_only_when_asked() -> void:
	LeagueMembership.add_roles([[COMP, club_id, "R1"], [cup_id, club_id, "R1"]])
	LeagueMembership.clear_club(club_id, true)
	assert_eq(LeagueMembership.members(COMP, "R1"), [], "keep_cups did not clear the league")
	assert_eq(LeagueMembership.members(cup_id, "R1"), [club_id], "keep_cups dropped the cup")
	LeagueMembership.clear_club(club_id)
	assert_eq(LeagueMembership.members(cup_id, "R1"), [], "clear_club kept a cup membership")


func test_move_club_sets_member_role_and_the_club_tier() -> void:
	LeagueMembership.add_roles([[DEST, club_id, "member"]])
	LeagueMembership.move_club(club_id, COMP)
	assert_eq(LeagueMembership.members(COMP, "member"), [club_id],
		"move_club did not write the new league membership")
	assert_eq(str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", "")), COMP, "move_club did not move the club tier")
	assert_eq(LeagueMembership.members(DEST, "member"), [],
		"move_club left an old league membership behind")


func test_move_club_can_keep_cup_memberships() -> void:
	LeagueMembership.add_roles([[COMP, club_id, "member"], [cup_id, club_id, "R1"]])
	LeagueMembership.move_club(club_id, DEST, true)
	assert_eq(LeagueMembership.members(COMP, "member"), [],
		"move_club keep_cups kept the league membership")
	assert_eq(LeagueMembership.members(cup_id, "R1"), [club_id],
		"move_club keep_cups dropped the cup membership")
	assert_eq(LeagueMembership.members(DEST, "member"), [club_id],
		"move_club keep_cups missed the new tier")


func test_move_club_keeps_a_standalone_custom_league_membership() -> void:
	var standalone := CustomCompetitionSchema.CUSTOM_PREFIX + "tmb-standalone"
	LeagueMembership.move_club(club_id, COMP)
	LeagueMembership.add_roles([[standalone, club_id, "member"]])
	LeagueMembership.move_club(club_id, DEST)
	assert_eq(LeagueMembership.members(standalone, "member"), [club_id],
		"a pyramid move dropped the standalone custom league membership")
	assert_eq(LeagueMembership.members(COMP, "member"), [],
		"the pyramid move kept the old home league")
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id = ?;",
		[standalone])


func test_move_club_out_of_a_custom_home_league_clears_it() -> void:
	var attached := CustomCompetitionSchema.CUSTOM_PREFIX + "tmb-attached"
	LeagueMembership.move_club(club_id, attached)
	LeagueMembership.move_club(club_id, DEST)
	assert_eq(LeagueMembership.members(attached, "member"), [],
		"promotion out of a custom home league kept the old membership")
	assert_eq(LeagueMembership.members(DEST, "member"), [club_id],
		"promotion out of a custom home league missed the new tier")


func test_clear_members_and_empty_inputs_stay_scoped() -> void:
	assert_true(LeagueMembership.add_roles([]), "empty add_roles failed")
	LeagueMembership.clear_competitions([])
	LeagueMembership.clear_members([])
	LeagueMembership.add_roles([[COMP, "A1", "R1"], [DEST, "A1", "R1"]])
	LeagueMembership.clear_members([[COMP, "A1"]])
	assert_eq(LeagueMembership.members(COMP, "R1"), [], "clear_members kept the pair")
	assert_eq(LeagueMembership.members(DEST, "R1"), ["A1"],
		"clear_members cleared a sibling competition")


func test_clear_competitions_and_drops_use_the_scoped_filters() -> void:
	LeagueMembership.add_roles([[COMP, "A2", "drop:R1"], [COMP, "A1", "R1"],
		[DEST, "B1", "member"]])
	LeagueMembership.clear_drops()
	assert_eq(LeagueMembership.members(COMP, "drop:R1"), [], "clear_drops kept a drop")
	assert_eq(LeagueMembership.members(COMP, "R1"), ["A1"],
		"clear_drops touched a non-drop role")
	LeagueMembership.clear_competitions([COMP])
	assert_eq(LeagueMembership.members(COMP, "R1"), [], "clear_competitions kept the field")
	assert_eq(LeagueMembership.members(DEST, "member"), ["B1"],
		"clear_competitions cleared a sibling competition")
	LeagueMembership.clear_competitions([DEST], false)
	assert_eq(LeagueMembership.members(DEST, "member"), [],
		"clear_competitions missed the all-kinds mode")


func test_clear_drops_keeps_the_named_competitions() -> void:
	LeagueMembership.add_roles([[COMP, "A2", "drop:R1"], [DEST, "B2", "drop:R1"]])
	LeagueMembership.clear_drops([DEST])
	assert_eq(LeagueMembership.members(DEST, "drop:R1"), ["B2"],
		"clear_drops cleared a kept competition's drop")
	assert_eq(LeagueMembership.members(COMP, "drop:R1"), [],
		"clear_drops kept a drop outside the keep list")
