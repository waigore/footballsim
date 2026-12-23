extends GdToolsTest


const SAVE_DIR := "saves_afc_finals"
const CACHE_DIR := "cache_afc_finals"
const SNAP := "_afc_finals.sqlite"
const WEST_GROUPS := "ABCD"

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestAfcMint.create("_afc_finals_base", 2290)
	assert_not_null(base, "the AFC pristine was not created")
	TestAfcMint.finish(base)
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the AFC pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_each_competition_crowns_one_champion() -> void:
	var season = _fresh("afc_champions")
	for cid in LeagueAfc.IDS:
		assert_eq(TestAfcMint.ties(str(cid), "F").size(), 1, "%s has no single final" % cid)
		assert_ne(TestAfcMint.champion(str(cid)), "", "%s crowned nobody" % cid)
		assert_eq(LeagueAfc.stage_label(str(cid)), "FINAL · COMPLETE", "%s did not finish" % cid)
	var open := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture "
		+ "WHERE competition_id IN ('ACLE', 'ACL2') AND status <> 'played';")
	assert_eq(int(open.get("n", -1)), 0, "an AFC fixture was left unplayed")
	var honours: Array = LeagueContinental.honours(season.save)
	var named := 0
	for row in honours:
		if LeagueAfc.is_afc(str((row as Dictionary).get("id", ""))):
			named += 1
			assert_gt(int((row as Dictionary).get("prize", 0)), 0, "an AFC honour lost its prize")
	assert_eq(named, 2, "the honours reader did not list both AFC finals")


func test_round_of_16_stays_inside_each_zone() -> void:
	_fresh("afc_r16")
	for cid in LeagueAfc.IDS:
		var ties := TestAfcMint.ties(str(cid), "R16")
		assert_eq(ties.size(), 8, "%s R16 is not eight ties" % cid)
		for tie in ties:
			assert_eq(LeagueAfcSeeds.zone_of(str(tie["home_club_id"])),
				LeagueAfcSeeds.zone_of(str(tie["away_club_id"])), "%s R16 crossed zones" % cid)
	for zone in LeagueAfc.ZONES:
		var qualifiers := LeagueAfcLeaguePhase.qualifiers(str(zone))
		assert_eq(qualifiers.size(), 8, "%s did not send eight clubs on" % zone)
		for club in qualifiers:
			assert_true(_in_round("ACLE", "R16", str(club)), "%s skipped the R16" % club)
	for tie in TestAfcMint.ties("ACL2", "R16"):
		var home_group := _group_of(str(tie["home_club_id"]))
		var away_group := _group_of(str(tie["away_club_id"]))
		assert_ne(home_group, away_group, "an ACL2 R16 tie paired one group")
		assert_eq(WEST_GROUPS.contains(home_group), WEST_GROUPS.contains(away_group),
			"an ACL2 R16 tie crossed zones")


func test_elite_quarter_finals_are_east_against_west() -> void:
	_fresh("afc_quarters")
	var ties := TestAfcMint.ties("ACLE", "QF")
	assert_eq(ties.size(), 4, "the ACLE Finals did not open with four quarter-finals")
	for tie in ties:
		assert_ne(LeagueAfcSeeds.zone_of(str(tie["home_club_id"])),
			LeagueAfcSeeds.zone_of(str(tie["away_club_id"])), "an ACLE QF stayed in one zone")
	var final := PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'ACLE' "
		+ "AND stage IN ('QF', 'SF', 'F');")
	assert_eq(final.size(), 7, "the ACLE Finals are not seven single matches")
	for fx in final:
		assert_true(str(fx["id"]).begins_with(LeagueAfcKnockout.PREFIX + "-ACLE-"),
			"%s is not an AFC tie fixture" % fx["id"])


func test_two_final_is_west_against_east() -> void:
	_fresh("afc_two_final")
	var tie: Dictionary = TestAfcMint.ties("ACL2", "F")[0]
	var zones := [LeagueAfcSeeds.zone_of(str(tie["home_club_id"])),
		LeagueAfcSeeds.zone_of(str(tie["away_club_id"]))]
	zones.sort()
	assert_eq(zones, ["east", "west"], "the ACL2 final is not West v East")
	for tie_row in TestAfcMint.ties("ACL2", "SF"):
		assert_eq(LeagueAfcSeeds.zone_of(str(tie_row["home_club_id"])),
			LeagueAfcSeeds.zone_of(str(tie_row["away_club_id"])), "an ACL2 SF crossed zones")


func test_prizes_settle_once() -> void:
	var season = _fresh("afc_prizes")
	var before := _ledger()
	assert_gt(int(before.get("n", 0)), 0, "AFC paid no prize money")
	for cid in LeagueAfc.IDS:
		var champion := TestAfcMint.champion(str(cid))
		assert_gte(LeagueAfcPrize.total(champion, str(cid)),
			LeagueAfcPrize.amount(str(cid), "champion"), "%s champion went unpaid" % cid)
	var date: String = season.save.current_date()
	for _pass in range(2):
		for cid in LeagueAfc.IDS:
			LeagueAfcPrize.settle(str(cid), date)
	assert_eq(_ledger(), before, "settling AFC prizes again paid twice")


func test_table_rows_rank_every_club() -> void:
	_fresh("afc_tables")
	for zone in LeagueAfc.ZONES:
		var rows := LeagueAfcLeaguePhase.table(str(zone))
		assert_eq(rows.size(), 16, "%s table lost a club" % zone)
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			assert_eq(int(row["position"]), i + 1, "%s table is out of order" % zone)
			assert_eq(int(row["played"]), 8, "%s played %d" % [row["club_id"], row["played"]])
	for group_id in LeagueAfcGroups.groups():
		var rows := LeagueAfcGroups.table(str(group_id))
		assert_eq(rows.size(), 4, "group %s table lost a club" % group_id)
		assert_eq(int((rows[0] as Dictionary)["played"]), 6, "group %s did not play six" % group_id)


func _ledger() -> Dictionary:
	return PLDatabase.row("SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total "
		+ "FROM club_ledger WHERE kind = 'prize' AND counterparty LIKE 'ACL%';")


func _in_round(competition_id: String, round_id: String, club_id: String) -> bool:
	for tie in TestAfcMint.ties(competition_id, round_id):
		if str(tie["home_club_id"]) == club_id or str(tie["away_club_id"]) == club_id:
			return true
	return false


func _group_of(club_id: String) -> String:
	for group_id in LeagueAfcGroups.groups():
		if LeagueAfcGroups.members(str(group_id)).has(club_id):
			return str(group_id)
	return ""
