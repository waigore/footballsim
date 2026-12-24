extends GdToolsTest


const SAVE_DIR := "saves_afc_entries"
const CACHE_DIR := "cache_afc_entries"
const SNAP := "_afc_entries.sqlite"
const NO_HOLDERS := {"holders": {}}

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
	var base := TestAfcMint.create("_afc_entries_base", 2293)
	assert_not_null(base, "the AFC pristine was not created")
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


func test_season_one_plan_matches_the_seeded_field() -> void:
	var season = _fresh("afc_plan_seeded")
	var planned := LeagueAfcEntries.plan(season.save)
	var roles: Dictionary = planned["roles"]
	for cid in ["ACLE", "ACL2"]:
		for role in (roles[cid] as Dictionary).keys():
			var want := _members(cid, str(role))
			var got: Array = (roles[cid] as Dictionary)[role]
			got.sort()
			assert_eq(got, want, "%s %s drifted from the seeded field" % [cid, role])
	_check_counts(roles, 25)
	assert_eq(int((planned["order"] as Dictionary).get("JPN-GAM1", 0)), 5,
		"the ACL2 holder lost its fifth Japanese slot")


func test_japan_table_and_cup_fill_the_places() -> void:
	var season = _fresh("afc_plan_japan")
	var table := _clubs("J1L")
	var cup := {"tables": {"JPN": table}, "cups": {"JPN": table[2]}, "holders": {}}
	var placed: Array = LeagueAfcEntries.plan(season.save, cup)["lists"]["JPN"]
	assert_eq(placed, table.slice(0, 6), "a placed cup winner did not pass GS down the table")
	var stub := str(_clubs("J2L")[0])
	cup["cups"] = {"JPN": stub}
	placed = LeagueAfcEntries.plan(season.save, cup)["lists"]["JPN"]
	assert_eq(placed, table.slice(0, 5) + [stub], "the J2 cup winner lost its GS place")
	cup["cups"] = {"JPN": ""}
	placed = LeagueAfcEntries.plan(season.save, cup)["lists"]["JPN"]
	assert_eq(placed, table.slice(0, 6), "a cup-off GS did not go to sixth")
	assert_eq(LeagueAfcEntries.kinds("JPN"), ["LS", "LS", "LS", "LS", "PS", "GS"],
		"the Japanese access drifted")
	assert_eq(LeagueAfcEntries.cup_winner(season.save, "JPN"), "", "an off cup named a winner")


func test_australia_skips_new_zealand_and_keeps_stub_winners() -> void:
	var season = _fresh("afc_plan_australia")
	var ladder := ["NZL-AKL1", "AUS-SYD1", "NZL-WEL1", "AUS-PER1", "AUS-BRI1", "AUS-CCM1"]
	var over := {"tables": {"AUS": ladder}, "cups": {"AUS": "NZL-WEL1"}, "holders": {}}
	var placed: Array = LeagueAfcEntries.plan(season.save, over)["lists"]["AUS"]
	assert_eq(placed, ["AUS-SYD1", "AUS-PER1", "AUS-BRI1"], "a New Zealand club took a place")
	var stub := str(PLDatabase.row("SELECT id FROM club WHERE country = 'AUS' "
		+ "AND competition_id <> 'ALM' ORDER BY id LIMIT 1;").get("id", ""))
	over["cups"] = {"AUS": stub}
	placed = LeagueAfcEntries.plan(season.save, over)["lists"]["AUS"]
	assert_eq(placed, ["AUS-SYD1", "AUS-PER1", stub], "the lower-league cup winner lost GS")


func test_archived_tables_feed_active_nations_only() -> void:
	var season = _fresh("afc_plan_archive")
	var table := _clubs("J1L")
	table.reverse()
	var rows: Array = []
	for i in range(table.size()):
		rows.append([3, "J1L", str(table[i]), str(table[i]), i + 1, 38, 0, 0, 0, 0, 0, 0])
	PLDatabase.insert_many("season_archive", ["season_index", "competition_id", "club_id",
		"club_name", "position", "played", "won", "drawn", "lost", "gf", "ga", "points"],
		rows, "REPLACE")
	assert_eq(LeagueAfcEntries.archived(season.save, "JPN"), table, "the J1 archive was not read")
	var placed: Array = LeagueAfcEntries.plan(season.save, NO_HOLDERS)["lists"]["JPN"]
	assert_eq(placed, table.slice(0, 6), "the archived J1 table did not fill Japan")
	assert_eq(LeagueAfcEntries.archived(season.save, "KOR"), [], "an inactive KL1 was read")
	assert_eq(LeagueAfcEntries.archived(null, "JPN"), [], "a null save read an archive")


func test_title_holders_move_up_insert_and_borrow() -> void:
	var season = _fresh("afc_plan_holders")
	var table := _clubs("J1L")
	var over := {"tables": {"JPN": table}, "cups": {"JPN": ""},
		"holders": {"ACLE": table[9], "ACL2": table[5]}}
	var planned := LeagueAfcEntries.plan(season.save, over)
	var placed: Array = planned["lists"]["JPN"]
	assert_eq(placed, [table[9], table[0], table[1], table[2], table[5], table[3]],
		"the holders were not seated first LS and first PS")
	_check_counts(planned["roles"], 25)
	over["holders"] = {"ACLE": "JOR-FAI1", "ACL2": ""}
	planned = LeagueAfcEntries.plan(season.save, over)
	assert_eq(planned["lists"]["IRQ"], ["JOR-FAI1", "IRQ-QWJ1"], "Iraq did not lend its LS place")
	assert_eq(planned["lists"]["JOR"], ["JOR-HUS1", "IRQ-SHO1"], "Jordan lost its vacated place")
	_check_counts(planned["roles"], 25)
	over["tables"] = {"JPN": table, "JOR": ["JOR-FAI1"]}
	over["holders"] = {"ACLE": "JOR-HUS1"}
	planned = LeagueAfcEntries.plan(season.save, over)
	assert_eq(planned["lists"]["IRQ"], ["JOR-HUS1", "IRQ-QWJ1"], "the borrow did not seat HUS1")
	assert_false(_all(planned["roles"]).has("IRQ-SHO1"), "the lender's GS club did not drop")
	over["holders"] = {"ACL2": "THA-BGP1"}
	planned = LeagueAfcEntries.plan(season.save, over)
	assert_eq(planned["lists"]["VIE"], ["THA-BGP1", "VIE-CAH1"], "Vietnam did not lend its PS")
	assert_eq(LeagueAfcHolders.lender_for("JOR", "LS"), "IRQ", "the West LS lender drifted")
	assert_eq(LeagueAfcHolders.lender_for("PHI", "LS"), "MAS", "the East LS lender drifted")
	assert_eq(LeagueAfcHolders.lender_for("XXX", "LS"), "", "an unzoned club found a lender")


func test_write_replaces_club_roles_and_keeps_player_rows() -> void:
	var season = _fresh("afc_write")
	var players := _count("SELECT COUNT(*) AS n FROM competition_member WHERE member_kind <> 'club';")
	var authored := _count("SELECT COUNT(*) AS n FROM afc_club_order;")
	var over := {"tables": {"JPN": _clubs("J1L")}, "cups": {"JPN": ""}, "holders": {}}
	var written := LeagueAfcEntries.write(season.save, LeagueAfcEntries.plan(season.save, over))
	assert_eq(written, 67, "the written field is not 36 + 31 clubs")
	assert_eq(_count("SELECT COUNT(*) AS n FROM competition_member WHERE member_kind <> 'club';"),
		players, "writing the field touched non-club members")
	assert_eq(_count("SELECT COUNT(*) AS n FROM afc_club_order;"), authored,
		"writing the field touched the authored order")
	assert_eq(LeagueAfcSeeds.slots().get(str(_clubs("J1L")[0]), 0), 1,
		"the seeding order did not read the live slots")
	assert_eq(LeagueAfcEntries.regenerate(null), {"written": 0}, "a null season regenerated")
	var holders := {"ACLE": "JOR-FAI1", "ACL2": "THA-BGP1"}
	over["holders"] = holders
	LeagueAfcEntries.write(season.save, LeagueAfcEntries.plan(season.save, over))
	var report := AfcAccessConstraints.scan("regeneration", {"holders": holders})
	assert_true(bool(report.get("ok", false)), "the borrowed field breached C-AFC-06: %s"
		% JSON.stringify(report.get("breaches")))


func test_finals_close_and_the_august_draw_restart_afc() -> void:
	var season = _fresh("afc_cycle")
	TestAfcMint.finish(season)
	var champion := TestAfcMint.champion("ACLE")
	assert_ne(champion, "", "the ACLE final was not played")
	assert_eq(str(season.save.meta.get("afc_winner:ACLE", "")), champion,
		"the ACLE winner was not recorded")
	assert_false(LeagueAfcDraw.close(season, "korea", "2027", {"KORC": "KOR-SEO1"}),
		"a Korean rollover closed AFC")
	assert_eq(_members("ACLE", "LS").size(), 28, "a Korean rollover removed AFC entries")
	assert_eq(str(season.save.meta.get("afc_cup:KORC", "")), "KOR-SEO1",
		"the KORC winner was not remembered")
	assert_true(LeagueAfcDraw.close(season, "", "2027-28", {}), "the August–May close failed")
	assert_true(LeagueAfcDraw.awaiting(), "the closed AFC season is not awaiting a draw")
	assert_eq(LeagueAfc.holder(season.save, "ACLE"), champion, "the close did not crown the holder")
	assert_eq(str(LeagueAfc.rules("ACLE").get("season_start", "")), "2027-08-11",
		"ACLE did not move to 2027/28")
	assert_eq(str(LeagueAfc.round_rule("ACL2", "PS").get("zone_dates", {}).get("east", "")),
		"2027-08-31", "the ACL2 East PS date did not move")
	var days: Dictionary = LeagueAfc.rules("ACLE")["league_stage"]["matchdays"]
	assert_eq(str((days["west"] as Array)[0]), "2027-09-14", "the LS matchdays did not move")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id "
		+ "IN ('ACLE', 'ACL2');"), 0, "the closed season kept AFC fixtures")
	assert_eq(LeagueAfcState.pump(season), 0, "the closed season redrew before 1 August")
	assert_true(LeagueAfc.stage_label("ACLE").begins_with("DRAW"), "the card hides the draw")
	assert_false(SeasonHemisphere.cups_done(season, SeasonHemisphere.EUROPE),
		"the awaiting AFC season reads as finished")
	season.save.set_date("2027-07-30")
	assert_false(LeagueAfcDraw.tick(season), "AFC drew before 1 August")
	LeagueClock.move(season, "2027-07-31", "2027-08-01")
	assert_false(LeagueAfcDraw.awaiting(), "the 1 August draw did not run")
	assert_eq(_members("ACLE", "LS").size() + _members("ACLE", "PS").size(), 36,
		"the drawn ACLE field is not 36")
	assert_true(_members("ACLE", "LS").has(champion), "the ACLE holder is not in the LS")
	var first := PLDatabase.row("SELECT MIN(kickoff) AS d FROM league_fixture "
		+ "WHERE competition_id = 'ACLE' AND stage = 'PS';")
	assert_eq(str(first.get("d", "")), "2027-08-11", "the new PS is not on 11 Aug 2027")


func test_drops_survive_mid_campaign_rollovers() -> void:
	var season = _fresh("afc_drops")
	LeagueContinentalDrops.add_drop("ACL2", "GS", "KOR-JEO1")
	SeasonRolloverCups.prepare(season, SeasonHemisphere.KOREA, "2027")
	assert_eq(LeagueContinentalDrops.dropped_into("ACL2", "GS"), ["KOR-JEO1"],
		"a Korean rollover removed an AFC drop")
	assert_false(LeagueAfcDraw.close(null, "", "", {}), "a null season closed AFC")
	assert_false(LeagueAfcDraw.tick(null), "a null season drew AFC")
	assert_eq(LeagueAfcDraw.fit("2025-09-01", "2027-08-11", "2028-05-01"), "2027-09-01",
		"an old date was not lifted into the season")


func test_two_leg_zone_dates_move_the_second_leg() -> void:
	var season = _fresh("afc_second_leg")
	var rules := LeagueAfc.rules("ACL2").duplicate(true)
	for row in (rules["rounds"] as Array):
		if str(row["id"]) == "R16":
			row["zone_dates"] = {"east": "2027-02-11"}
	PLDatabase.execute("UPDATE competition SET rules = ? WHERE id = 'ACL2';",
		[JSON.stringify(rules)])
	PLDatabase.invalidate_caches()
	LeagueAfcKnockout.install(season, "ACL2", "R16",
		[{"home": "KOR-JEO1", "away": "THA-BUR1", "zone": "east"}])
	var second := PLDatabase.row("SELECT kickoff FROM league_fixture WHERE id = ?;",
		["afc-ACL2-R16-00-2"])
	assert_eq(str(second.get("kickoff", "")), "2027-02-18", "the East second leg kept the base date")


func test_relaxed_swiss_balances_home_and_away() -> void:
	var clubs: Array = []
	var assoc := {}
	for i in range(16):
		clubs.append("R%02d" % i)
		assoc["R%02d" % i] = "N%d" % (i % 8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var days := LeagueAfcSwiss.relaxed(clubs, assoc, rng, 8, true)
	assert_eq(days.size(), 8, "the relaxed fallback did not fill eight days")
	var homes := {}
	for day in days:
		for fixture in day:
			homes[str(fixture["home"])] = int(homes.get(str(fixture["home"]), 0)) + 1
	for club in clubs:
		assert_eq(int(homes.get(club, 0)), 4, "%s does not host four relaxed matches" % club)


func _check_counts(roles: Dictionary, two_gs: int) -> void:
	assert_eq((roles["ACLE"]["LS"] as Array).size(), 28, "ACLE LS is not 28 clubs")
	assert_eq((roles["ACLE"]["PS"] as Array).size(), 8, "ACLE PS is not 8 clubs")
	assert_eq((roles["ACL2"]["GS"] as Array).size(), two_gs, "ACL2 GS drifted")
	assert_eq((roles["ACL2"]["PS"] as Array).size(), 6, "ACL2 PS is not 6 clubs")
	var all := _all(roles)
	var seen := {}
	for club in all:
		assert_false(seen.has(club), "%s took two places" % club)
		seen[club] = true
	var east := LeagueAfcSeeds.in_zone(roles["ACLE"]["LS"], "east").size()
	assert_eq(east, 14, "the East LS direct field is not 14")


func _all(roles: Dictionary) -> Array:
	var out: Array = []
	for cid in roles.keys():
		for role in (roles[cid] as Dictionary).keys():
			out.append_array((roles[cid] as Dictionary)[role])
	return out


func _members(cid: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT member_id FROM competition_member WHERE "
			+ "competition_id = ? AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[cid, role]):
		out.append(str(row["member_id"]))
	return out


func _clubs(league: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[league]):
		out.append(str(row["id"]))
	return out


func _count(sql: String) -> int:
	return int(PLDatabase.row(sql).get("n", 0))
