extends GdToolsTest

const COMP := "TTD1"
const DEST := "TTD2"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("continental_drops")
	var season = TestClubLinksFixture.fresh("drops")
	assert_not_null(season, "the continental drops fixture did not restore")
	opened.append(season)
	_clean()


func after_all() -> void:
	_clean()
	TestClubLinksFixture.close_all(opened)


func _clean() -> void:
	if PLDatabase.get_db() == null:
		return
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = ?;", [COMP])
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id IN (?, ?);",
		[COMP, DEST])


func _clubs(count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club ORDER BY id LIMIT ?;", [count]):
		out.append(str(row["id"]))
	return out


func _tie(index: int, home: String, away: String, winner: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id) VALUES (?, 'R1', ?, ?, ?, ?);",
		[COMP, index, home, away, winner])


func _seed_r1() -> Array:
	_clean()
	var clubs := _clubs(4)
	_tie(0, str(clubs[0]), str(clubs[1]), str(clubs[0]))
	_tie(1, str(clubs[2]), str(clubs[3]), str(clubs[3]))
	_tie(2, str(clubs[0]), str(clubs[2]), "")
	return clubs


func test_losers_read_only_settled_ties_by_tie_index() -> void:
	var clubs := _seed_r1()
	var out := LeagueContinentalDrops.losers(COMP, "R1")
	assert_eq(out.size(), 2, "unsettled ties should not drop a loser")
	assert_eq(str(out[0]), str(clubs[1]), "the home winner dropped the away club")
	assert_eq(str(out[1]), str(clubs[2]), "the away winner dropped the home club")
	assert_eq(LeagueContinentalDrops.losers(COMP, "R2"), [],
		"an unplayed round invented a loser")


func test_route_sends_losers_to_their_rule_targets_and_stops_when_spent() -> void:
	var clubs := _seed_r1()
	LeagueContinentalDrops.route(COMP, "R1", [
		{"to": DEST, "round": "R2", "count": 1},
		{"to": DEST, "round": "R3", "count": 1},
		{"to": DEST, "round": "R4", "count": 3},
	])
	assert_eq(LeagueContinentalDrops.dropped_into(DEST, "R2"), [str(clubs[1])],
		"the first rule did not receive the first loser")
	assert_eq(LeagueContinentalDrops.dropped_into(DEST, "R3"), [str(clubs[2])],
		"the second rule did not receive the second loser")
	assert_eq(LeagueContinentalDrops.dropped_into(DEST, "R4"), [],
		"a rule consumed more losers than the round produced")
	LeagueContinentalDrops.route(COMP, "R1", [{"to": DEST, "round": "R2", "count": 1}])
	assert_eq(LeagueContinentalDrops.dropped_into(DEST, "R2").size(), 1,
		"routing the same drop twice duplicated the member")


func test_add_drop_and_pool_keep_feeds_then_entrants_then_drops() -> void:
	var clubs := _seed_r1()
	LeagueContinentalDrops.add_drop(COMP, "R6", str(clubs[2]))
	LeagueContinentalDrops.add_drop(COMP, "R6", str(clubs[2]))
	assert_eq(LeagueContinentalDrops.dropped_into(COMP, "R6"), [str(clubs[2])],
		"add_drop did not stay idempotent")
	var pool := LeagueContinentalDrops.pool(COMP, "R6", {"feeds": ["R1"]}, [str(clubs[3])])
	assert_eq(pool, [str(clubs[0]), str(clubs[3]), str(clubs[3]), str(clubs[2])],
		"the pool lost its feeds, entrant or drop order")


func test_drops_read_through_membership_in_club_order() -> void:
	_clean()
	var clubs := _clubs(3)
	LeagueContinentalDrops.add_drop(DEST, "R5", str(clubs[2]))
	LeagueContinentalDrops.add_drop(DEST, "R5", str(clubs[0]))
	var expected := [str(clubs[0]), str(clubs[2])]
	expected.sort()
	assert_eq(LeagueContinentalDrops.dropped_into(DEST, "R5"), expected,
		"drops were not returned in club id order")
	assert_eq(LeagueMembership.members(DEST, "drop:R5"), expected,
		"drops did not land under the membership drop role")
	assert_eq(LeagueContinentalDrops.dropped_into(DEST, "R6"), [],
		"a drop leaked into another round")
