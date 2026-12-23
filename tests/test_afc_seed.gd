extends GdToolsTest


const IDS := ["ACLE", "ACL2"]
const FIELD := {
	"ACLE:LS:west": 14, "ACLE:LS:east": 14, "ACLE:PS:west": 4, "ACLE:PS:east": 4,
	"ACL2:GS:west": 12, "ACL2:GS:east": 13, "ACL2:PS:west": 4, "ACL2:PS:east": 2,
}
const SHEET_CLUBS := ["KSA-AHL1", "KSA-HIL1", "KSA-NAS1", "KSA-ITT1", "KSA-QAD1", "KSA-TAA1",
	"UAE-AIN1", "CHN-SHP1", "CHN-SHS1", "CHN-BJG1", "IND-EBG1", "IND-GOA1"]

var CACHE_DIR := TestScratch.dir("cache_test_afc_seed")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _rules(cid: String) -> Dictionary:
	var row := PLDatabase.row("SELECT rules FROM competition WHERE id = ?;", [cid])
	var rules: Variant = JSON.parse_string(str(row.get("rules", "{}")))
	return rules if rules is Dictionary else {}


func _count(sql: String, args: Array = []) -> int:
	return int(PLDatabase.row(sql, args).get("n", 0))


func _round_ids(cid: String) -> Array:
	var out: Array = []
	for entry in (_rules(cid).get("rounds", []) as Array):
		out.append(str((entry as Dictionary).get("id", "")))
	return out


func test_both_competitions_ship_as_afc_continentals() -> void:
	for cid in IDS:
		var row := PLDatabase.row("SELECT country FROM competition WHERE id = ?;", [cid])
		assert_eq(str(row.get("country", "")), "Asia", "%s is not an Asian competition" % cid)
		var rules := _rules(cid)
		assert_eq(str(rules.get("kind", "")), "continental", "%s is not continental" % cid)
		assert_eq(str(rules.get("confederation", "")), "AFC", "%s lost its confederation" % cid)
		assert_true(bool(rules.get("no_foreign_cap", false)), "%s caps foreign players" % cid)
		assert_eq(int(rules.get("squad_list", 0)), 25, "%s squad list is not 25" % cid)
		var zones: Dictionary = rules.get("zones", {})
		assert_eq((zones.get("west", []) as Array).size(), 12, "%s West zone drifted" % cid)
		assert_eq((zones.get("east", []) as Array).size(), 12, "%s East zone drifted" % cid)
		assert_eq(int((rules.get("association_rank", {}) as Dictionary).get("KSA", 0)), 1,
			"%s association rank lost Saudi Arabia" % cid)
	assert_eq(_round_ids("ACLE"), ["PS", "LS", "R16", "QF", "SF", "F"], "ACL Elite path drifted")
	assert_eq(_round_ids("ACL2"), ["PS", "GS", "R16", "QF", "SF", "F"], "ACL Two path drifted")
	var elite := _rules("ACLE")
	assert_eq((elite.get("access", {}) as Dictionary).size(), 24, "the access table lost a nation")
	var stage: Dictionary = elite.get("league_stage", {})
	assert_eq(int(stage.get("zone_clubs", 0)), 16, "a league-stage zone is not 16 clubs")
	assert_eq(((stage.get("matchdays", {}) as Dictionary).get("west", []) as Array).size(), 8,
		"the West league stage is not eight matchdays")
	var groups: Dictionary = _rules("ACL2").get("group_stage", {})
	assert_eq(int(groups.get("groups", 0)), 8, "ACL Two is not eight groups")
	assert_eq((groups.get("matchdays", []) as Array).size(), 6, "ACL Two is not six matchdays")


func test_the_season_one_field_splits_by_role_and_zone() -> void:
	var got := {}
	for row in PLDatabase.rows(
			"SELECT m.competition_id AS cid, m.role, o.zone, COUNT(*) AS n FROM competition_member m "
			+ "JOIN afc_club_order o ON o.club_id = m.member_id WHERE m.member_kind = 'club' "
			+ "AND m.competition_id IN ('ACLE', 'ACL2') GROUP BY 1, 2, 3;"):
		got["%s:%s:%s" % [str(row["cid"]), str(row["role"]), str(row["zone"])]] = int(row["n"])
	assert_eq(got, FIELD, "the frozen 2026/27 field drifted")
	assert_eq(_count("SELECT COUNT(DISTINCT member_id) AS n FROM competition_member "
		+ "WHERE member_kind = 'club' AND competition_id IN ('ACLE', 'ACL2');"), 67,
		"a club holds two AFC places")
	assert_eq(_count("SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id IN ('ACLE', 'ACL2') AND c.country = 'NZL';"), 0,
		"a New Zealand club took an AFC place")


func test_the_authored_order_and_holders_ship() -> void:
	assert_eq(_count("SELECT COUNT(*) AS n FROM afc_club_order;"), 67, "the AFC order is not 67 clubs")
	var saudi: Array = []
	for row in PLDatabase.rows("SELECT club_id FROM afc_club_order WHERE association = 'KSA' "
			+ "ORDER BY slot;"):
		saudi.append(str(row["club_id"]))
	assert_eq(saudi, ["KSA-AHL1", "KSA-NAS1", "KSA-HIL1", "KSA-QAD1", "KSA-ITT1", "KSA-TAA1"],
		"the Saudi fill order drifted")
	var holders: Dictionary = _rules("ACLE").get("holders_2026", {})
	assert_eq(str(holders.get("ACLE", "")), "KSA-AHL1", "Al-Ahli is not the ACL Elite holder")
	assert_eq(str(holders.get("ACL2", "")), "JPN-GAM1", "Gamba Osaka is not the ACL Two holder")


func test_inactive_associations_enter_authored_stubs() -> void:
	assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE competition_id IN ('ACLE', 'ACL2') "
		+ "AND stub = 1;"), 53, "the authored AFC clubs are not 53 stubs")
	for club_id in SHEET_CLUBS:
		assert_gte(_count("SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND ratings_matched = 1;",
			[club_id]), 18, "%s lost its sheet squad" % club_id)
	assert_eq(_count("SELECT COUNT(*) AS n FROM player WHERE club_id = 'KSA-AHL1' AND squad = 'starter';"),
		11, "Al-Ahli ships no eleven")


func test_prize_money_ships_for_both_competitions() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/market_rules.json"))
	assert_true(parsed is Dictionary, "the market rules did not parse")
	var afc: Dictionary = ((parsed as Dictionary).get("prize", {}) as Dictionary).get("afc", {})
	assert_eq(int((afc.get("ACLE", {}) as Dictionary).get("champion", 0)), 7874016,
		"the ACL Elite champion share drifted")
	assert_eq(int((afc.get("ACL2", {}) as Dictionary).get("participation", 0)), 236220,
		"the ACL Two participation fee drifted")
	assert_eq(int(((afc.get("ACLE", {}) as Dictionary).get("knockout", {}) as Dictionary).get("SF", 0)),
		472441, "the ACL Elite semi-final payment drifted")
