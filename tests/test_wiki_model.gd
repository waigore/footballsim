extends GdToolsTest


const PALETTE_EPS := 0.002


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_wiki")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_the_league_page_has_every_agreed_section() -> void:
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	assert_eq(page["page"], "league", "wrong page kind")
	assert_eq(str(page["title"]), "PREMIER LEAGUE", "the league page lost its title")
	var kinds := _kinds(page)
	assert_has(kinds, "table", "no table on the league page")
	assert_has(kinds, "chips", "no club index on the league page")
	assert_gte(_rows_in(page, "LEAGUE TABLE"), 20, "the league table is short")
	assert_gte(_rows_in(page, "TOP SCORERS  ·  SNAPSHOT"), 5, "no player leaders")
	assert_gte(_rows_in(page, "LATEST RESULTS  ·  SNAPSHOT"), 5, "no recent results")
	assert_eq(PLRepositoryCatalogue.shared().table("PL").size(), 20, "the table behind the page changed size")

func test_the_league_table_names_every_club_in_full() -> void:
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var names := _club_names("PL")
	var rows := _rows_of(page, "LEAGUE TABLE")
	assert_gte(rows.size(), 20, "the league table is short")
	for row in rows:
		var cell := str((row["cells"] as Array)[1])
		assert_true(names.has(cell), "the league table printed %s, not a club name" % cell)


func test_every_club_column_on_the_league_page_reads_a_full_name() -> void:
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var names := _club_names("PL")
	var checked := 0
	for block in page["blocks"]:
		if str(block["k"]) != "table":
			continue
		var cols: Array = block["cols"]
		var column := cols.find("CLUB")
		if column < 0:
			continue
		for row in block["rows"]:
			var cell := str((row["cells"] as Array)[column])
			assert_true(cell == "" or names.has(cell),
				"a club column printed %s, not a full club name" % cell)
			checked += 1
	assert_gt(checked, 20, "no club column was checked")


func _club_names(competition_id: String) -> Dictionary:
	var out := {}
	for club in PLRepositoryCatalogue.shared().club_ids(competition_id):
		out[str(PLRepositoryCatalogue.shared().club(str(club))["name"])] = true
	return out


func _rows_of(page: Dictionary, section: String) -> Array:
	var seen := false
	for block in page["blocks"]:
		var kind := str(block["k"])
		if kind == "section":
			if seen:
				return []
			seen = str(block["text"]) == section
			continue
		if seen and kind == "table":
			return block["rows"]
		if seen:
			return []
	return []


func test_every_link_on_the_league_page_resolves() -> void:
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	for target in _targets(page):
		assert_true(WikiModel.has_page(str(target["page"]), str(target["id"])), "dead link %s" % str(target))

func test_the_club_page_shows_the_agreed_sections() -> void:
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	assert_eq(str(page["title"]), "MANCHESTER UNITED", "the club page lost its title")
	var kinds := _kinds(page)
	assert_has(kinds, "kv", "no season figures on the club page")
	assert_has(kinds, "bars", "no tactical profile on the club page")
	assert_gte(_rows_in(page, "SQUAD"), 18, "the squad list is short")
	assert_gte(_rows_in(page, "RESULTS  ·  SNAPSHOT"), 5, "no club results")
	assert_true(_kv_has(page, "PREFERRED"), "the club page hides the preferred shape")
	assert_false(_kv_has(page, "FORMATION"), "the club page still labels the shape FORMATION")
	for target in _targets(page):
		assert_true(WikiModel.has_page(str(target["page"]), str(target["id"])), "dead link %s" % str(target))


func _kv_has(page: Dictionary, label: String) -> bool:
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in block.get("items", []):
			if str((item as Array)[0]) == label:
				return true
	return false

func test_the_player_page_shows_ability_real_and_sim_numbers() -> void:
	var page := WikiModel.page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	assert_eq(str(page["title"]), "B. FERNANDES", "the player page lost its name")
	var kinds := _kinds(page)
	assert_has(kinds, "bars", "no attributes on the player page")
	var text := _flatten(page)
	assert_true(text.contains("SEASON"), "no real-world season section")
	assert_true(text.contains("CAREER"), "no career section")
	assert_true(text.contains("IN FOOTBALLSIM"), "no in-sim section")
	var bars: Array = []
	for block in page["blocks"]:
		if str(block["k"]) == "bars":
			bars = block["items"]
	assert_eq(bars.size(), 6, "an outfielder should show six attributes")


func test_the_player_page_notes_read_as_player_copy() -> void:
	for p in PLRepositoryCatalogue.shared().squad("ENG-MUN1"):
		var text := _flatten(WikiModel.page(WikiModel.PLAYER, str(p["id"])))
		for word in ["SNAPSHOT", "DATASET", "SEASON LINE", "BEST EFFORT", "LEDGER"]:
			assert_false(text.contains(word), "%s still says %s" % [str(p["id"]), word])
	var empty := WikiModel.page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "Casemiro"))
	var notes: Array = []
	for block in empty["blocks"]:
		if str(block["k"]) == "note":
			notes.append(str(block["text"]))
	assert_has(notes, "NO SEASON STATISTICS YET", "the empty season block is not player copy")
	assert_has(notes, "NO CAREER TOTALS YET", "the empty career block is not player copy")

func test_a_goalkeeper_page_shows_keeper_attributes() -> void:
	var page := WikiModel.page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "S. Lammens"))
	var bars: Array = []
	for block in page["blocks"]:
		if str(block["k"]) == "bars":
			bars = block["items"]
	assert_eq(bars.size(), 5, "a keeper should show five keeper attributes")
	assert_eq(str(bars[0][0]), "DIVING", "keeper attributes are in the wrong order")

func test_unknown_targets_are_rejected() -> void:
	assert_false(WikiModel.has_page(WikiModel.PLAYER, TestSquad.none()), "a missing player resolved")
	assert_false(WikiModel.has_page(WikiModel.TEAM, "NOPE"), "a missing club resolved")
	assert_false(WikiModel.has_page(WikiModel.MANAGER, "NOPE"), "a missing manager resolved")
	assert_false(WikiModel.has_page("banana", ""), "a made-up page kind resolved")
	assert_eq(WikiModel.label(WikiModel.LEAGUE, ""), "PREMIER LEAGUE",
		"the league crumb should name the competition")
	assert_eq(WikiModel.label(WikiModel.TEAM, "ENG-MUN1"), "MUN", "the club crumb should be the abbreviation")
	assert_eq(WikiModel.label(WikiModel.MANAGER, "ENG-MUN1"), "R. Amorim", "the manager crumb should name him")


func test_the_manager_page_reads_the_dugout_temperament() -> void:
	var prof := ManagerData.profile("ENG-MUN1")
	var page := WikiModel.page(WikiModel.MANAGER, "ENG-MUN1")
	assert_eq(str(page["title"]), str(prof["name"]).to_upper(), "the manager page lost his name")
	var kinds := _kinds(page)
	assert_has(kinds, "kv", "no club figures on the manager page")
	assert_has(kinds, "bars", "no temperament bars on the manager page")
	var bars: Array = []
	for block in page["blocks"]:
		if str(block["k"]) == "bars":
			bars = block["items"]
	assert_eq(bars.size(), 5, "a persona should read five temperament bars")
	var text := _flatten(page)
	assert_true(text.contains(str(prof["trait"]).to_upper()), "the one-line trait is not on the page")
	assert_true(text.contains("PREFERRED LEVERS"), "the levers have no section")
	for target in _targets(page):
		assert_true(WikiModel.has_page(str(target["page"]), str(target["id"])), "dead link %s" % str(target))


func test_a_snapshot_manager_reads_a_name_and_no_invented_temperament() -> void:
	var page := WikiModel.page(WikiModel.MANAGER, "ESP-BAR1")
	assert_eq(str(page["title"]), "H. FLICK", "the snapshot club lost its manager's name")
	assert_false(_kinds(page).has("bars"), "a club with no authored temperament drew bars")
	var text := _flatten(page)
	assert_true(text.contains("NO TEMPERAMENT RECORDED"), "the missing temperament is not said out loud")
	assert_true(text.contains("BARCELONA"), "the manager page does not name his club")


func test_the_manager_page_shows_the_preferred_shape_and_today_when_it_differs() -> void:
	var the_club := "ENG-CHE1"
	var club := WikiModel.repo().club(the_club)
	assert_true(Formations.is_catalogue(str(club.get("preferred_formation", ""))),
		"the probe club has no preferred shape")
	var preferred := str(club["preferred_formation"])
	var page := WikiModel.page(WikiModel.MANAGER, the_club)
	assert_true(_kv_has(page, "PREFERRED"), "the manager page hides the preferred shape")
	assert_false(_kv_has(page, "FORMATION"), "the manager page still labels the shape FORMATION")
	assert_eq(_kv_value(page, "PREFERRED"), preferred,
		"the manager page printed a shape that is not the preferred one")
	var chosen := LineupSelection.choose(PLRepositoryCatalogue.shared().team(the_club), "", "")
	var expected_today := str(chosen["chosen"])
	if expected_today == preferred:
		assert_false(_kv_has(page, "TODAY"), "a side in its preferred shape still grew a TODAY row")
	else:
		assert_eq(_kv_value(page, "TODAY"), expected_today,
			"the manager page TODAY row is not the chosen shape")


func _kv_value(page: Dictionary, label: String) -> String:
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in block.get("items", []):
			if str((item as Array)[0]) == label:
				return str((item as Array)[1])
	return ""


func test_the_club_page_offers_the_manager() -> void:
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var found := false
	for target in _targets(page):
		if str(target.get("page", "")) == WikiModel.MANAGER and str(target.get("id", "")) == "ENG-MUN1":
			found = true
	assert_true(found, "the club page has no door to its manager")

func test_the_club_page_draws_its_season_race() -> void:
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var spark := {}
	for block in page["blocks"]:
		if str(block["k"]) == "spark":
			spark = block
	assert_false(spark.is_empty(), "the club page drew no position race")
	var points: Array = spark["points"]
	assert_gte(points.size(), 11, "the race lost a gameweek into the snapshot")
	assert_eq(int(spark["clubs"]), 20, "the race counts the wrong clubs")
	assert_eq(int(spark["place"]), int((points[points.size() - 1] as Dictionary)["position"]),
		"the gold place is not the last day")
	var spark_row := {}
	for row in WikiBody.layout(page["blocks"], 1112.0, false)["rows"]:
		if str(row["k"]) == "spark":
			spark_row = row
	assert_false(spark_row.is_empty(), "the body laid the race out as nothing")
	assert_eq((spark_row["rect"] as Rect2).size.y, WikiBody.SPARK_H, "the chart is not its own height")
	for row in WikiBody.layout(page["blocks"], 800.0, true)["rows"]:
		if str(row["k"]) == "spark":
			assert_eq((row["rect"] as Rect2).size.y, WikiBody.SPARK_COMPACT_H,
				"a compact body kept the desktop chart height")


func test_layout_fits_a_page_into_rows() -> void:
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var desktop := WikiBody.layout(page["blocks"], 1112.0, false)
	assert_gte(int(desktop["height"]), 400.0, "a club page is suspiciously short")
	assert_gte(desktop["rows"].size(), 20, "a club page lays out too few rows")
	for row in desktop["rows"]:
		assert_gte((row["rect"] as Rect2).size.x, 0.0, "a row has no width")
	var compact := WikiBody.layout(page["blocks"], 800.0, true)
	assert_gte(float(compact["height"]), float(desktop["height"]) * 0.7, "the phone layout collapsed")

func test_snapshot_pages_carry_no_availability_status() -> void:
	assert_eq(WikiAbsence.statuses("ENG-MUN1").size(), 0, "the snapshot claims an open season")
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var cols: Array = []
	for block in page["blocks"]:
		if str(block["k"]) == "table" and (block["cols"] as Array).has("OVR"):
			cols = block["cols"]
	assert_false(cols.has("STATUS"), "the snapshot squad carries a status column")
	assert_false(_flatten(WikiModel.page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "S. Lammens"))).contains("STATUS"),
		"a snapshot player page shows availability")


func _kinds(page: Dictionary) -> Array:
	var out: Array = []
	for block in page["blocks"]:
		out.append(str(block["k"]))
	return out

func _rows_in(page: Dictionary, section: String) -> int:
	var seen := false
	for block in page["blocks"]:
		if str(block["k"]) == "section" and str(block["text"]) == section:
			seen = true
			continue
		if seen and str(block["k"]) == "table":
			return block["rows"].size()
		if seen and str(block["k"]) == "door":
			continue
		if seen and str(block["k"]) == "section":
			return 0
		if seen and str(block["k"]) != "table":
			return 0
	return 0

func _targets(page: Dictionary) -> Array:
	var out: Array = []
	for block in page["blocks"]:
		for row in block.get("rows", []):
			if row.has("target"):
				out.append(row["target"])
		for item in block.get("items", []):
			if item is Dictionary and item.has("target"):
				out.append(item["target"])
	return out

func _flatten(page: Dictionary) -> String:
	var text := "%s %s" % [page.get("title", ""), page.get("subtitle", "")]
	for block in page.get("blocks", []):
		text += " " + str(block.get("text", ""))
		for row in block.get("rows", []):
			text += " " + " ".join(PackedStringArray(row.get("cells", [])))
		for item in block.get("items", []):
			text += " " + str(item)
	return text


func _wcag_linear(v: float) -> float:
	if v <= 0.04045:
		return v / 12.92
	return pow((v + 0.055) / 1.055, 2.4)


func _wcag_lum(c: Color) -> float:
	return 0.2126 * _wcag_linear(c.r) + 0.7152 * _wcag_linear(c.g) + 0.0722 * _wcag_linear(c.b)


func _contrast(a: Color, b: Color) -> float:
	var la := _wcag_lum(a)
	var lb := _wcag_lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_all_seeded_clubs_meet_palette_bounds_and_envelope_counts() -> void:
	var repo := WikiModel.repo()
	var rows := PLDatabase.rows("SELECT id FROM club ORDER BY id;")
	assert_eq(rows.size(), 2729, "expected 2,729 seeded clubs")
	var dark_count := 0
	var bright_count := 0
	for row in rows:
		var cid := str((row as Dictionary)["id"])
		var club := repo.club(cid)
		var primary: Color = club["color"]
		var lum := primary.get_luminance()
		if lum < UiTokens.WIKI_ENVELOPE_DARK:
			dark_count += 1
		if lum > UiTokens.WIKI_ENVELOPE_BRIGHT:
			bright_count += 1
		var pal := WikiClubPalette.from_club(club)
		assert_true(bool(pal["themed"]), "club %s should be themed" % str(cid))
		var bar: Color = pal["bar"]
		var ink: Color = pal["ink"]
		var sec: Color = pal["secondary"]
		var act: Color = pal["active"]
		var wash: Color = pal["wash"]
		var surf: Color = pal["surface"]
		assert_true(bar.get_luminance() >= UiTokens.WIKI_BAR_LOW - PALETTE_EPS
			and bar.get_luminance() <= UiTokens.WIKI_BAR_HIGH + PALETTE_EPS, "bar lum %s" % str(cid))
		assert_true(ink.get_luminance() >= UiTokens.WIKI_INK_LOW - PALETTE_EPS
			and ink.get_luminance() <= UiTokens.WIKI_INK_HIGH + PALETTE_EPS, "ink lum %s" % str(cid))
		assert_true(sec.get_luminance() >= UiTokens.WIKI_SECONDARY_LOW - PALETTE_EPS
			and sec.get_luminance() <= UiTokens.WIKI_SECONDARY_HIGH + PALETTE_EPS, "sec lum %s" % str(cid))
		assert_true(act.get_luminance() >= UiTokens.WIKI_ACTIVE_LOW - PALETTE_EPS
			and act.get_luminance() <= UiTokens.WIKI_ACTIVE_HIGH + PALETTE_EPS, "act lum %s" % str(cid))
		var expected_tint := UiTokens.WIKI_WASH_TINT_BRIGHT if lum > UiTokens.WIKI_ENVELOPE_BRIGHT \
			else UiTokens.WIKI_WASH_TINT
		var expected_wash := UiTokens.C_BG.lerp(bar, expected_tint)
		assert_true(wash.is_equal_approx(Color(expected_wash.r, expected_wash.g, expected_wash.b, 1.0)),
			"wash blend %s" % str(cid))
		var expected_surf := UiTokens.C_PANEL.lerp(bar, UiTokens.WIKI_SURFACE_TINT)
		assert_true(surf.is_equal_approx(Color(expected_surf.r, expected_surf.g, expected_surf.b,
			UiTokens.C_PANEL.a)), "surface blend %s" % str(cid))
		assert_eq(WikiClubPalette.from_club(club), pal, "deterministic %s" % str(cid))
	assert_eq(dark_count, 139, "dark clubs L < 0.12")
	assert_eq(bright_count, 68, "bright clubs L > 0.80")


func test_edge_clubs_and_custom_club_and_wcag_contrast() -> void:
	var repo := WikiModel.repo()
	for cid in ["ARG-ACA1", "GER-BOC1", "ESP-RMA1", "ESP-VIL1", "ENG-FUL1", "ENG-ARS1"]:
		var club := repo.club(cid)
		var pal := WikiClubPalette.from_club(club)
		assert_true(bool(pal["themed"]), "%s themed" % cid)
		var ratio := _contrast(pal["ink"] as Color, UiTokens.C_PANEL)
		assert_gte(ratio, 4.5, "%s ink contrast %.2f < 4.5" % [cid, ratio])
	var custom := {"color": "#c8102e", "shorts": "#ffffff"}
	var custom_pal := WikiClubPalette.from_club(custom)
	assert_true(bool(custom_pal["themed"]), "custom club themed")
	assert_gte(_contrast(custom_pal["ink"] as Color, UiTokens.C_PANEL), 4.5,
		"custom club ink contrast")


func test_page_payloads_carry_expected_palette_and_card_flags() -> void:
	var team_page := WikiModel.page(WikiModel.TEAM, "ENG-ARS1")
	var team_pal: Dictionary = team_page.get("palette", {})
	assert_true(bool(team_pal.get("themed", false)), "WikiTeam should be themed")
	var card_blocks := 0
	for block in team_page["blocks"]:
		if str((block as Dictionary).get("k", "")) == "kv" and bool((block as Dictionary).get("card", false)):
			card_blocks += 1
	assert_eq(card_blocks, 1, "WikiTeam should mark exactly one summary kv block as card")
	var league_page := WikiModel.page(WikiModel.LEAGUE, "")
	assert_false(bool((league_page.get("palette", {}) as Dictionary).get("themed", true)),
		"WikiLeague should be neutral")
	var cup_page := WikiModel.page(WikiModel.CUP, "ENG-FAC")
	assert_false(bool((cup_page.get("palette", {}) as Dictionary).get("themed", true)),
		"WikiCup should be neutral")
	var mgr_page := WikiModel.page(WikiModel.MANAGER, "ENG-ARS1")
	assert_true(bool((mgr_page.get("palette", {}) as Dictionary).get("themed", false)),
		"WikiManager fallback should be themed")
	assert_eq(mgr_page.get("palette", {}), WikiClubPalette.from_club(WikiModel.repo().club("ENG-ARS1")),
		"WikiManager seed fallback palette should match its club")


func _set_player_club(player_id: String, club_id: String) -> void:
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club_id, player_id])
	PLDatabase.invalidate_caches()


func test_player_palette_follows_attached_loaned_recalled_transferred_and_free_agent() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var parent := str(PLDatabase.row(
		"SELECT club_id FROM player WHERE id = ?;", [player_id]).get("club_id", ""))
	var attached := WikiModel.page(WikiModel.PLAYER, player_id).get("palette", {})
	var attached_identity := _flatten(WikiModel.page(WikiModel.PLAYER, player_id))
	_set_player_club(player_id, "ENG-CHE1")
	var loaned := WikiModel.page(WikiModel.PLAYER, player_id).get("palette", {})
	_set_player_club(player_id, parent)
	var recalled := WikiModel.page(WikiModel.PLAYER, player_id).get("palette", {})
	_set_player_club(player_id, "ENG-ARS1")
	var transferred := WikiModel.page(WikiModel.PLAYER, player_id).get("palette", {})
	_set_player_club(player_id, "")
	var free := WikiModel.page(WikiModel.PLAYER, player_id)
	_set_player_club(player_id, parent)
	var parent_pal := WikiClubPalette.from_club(WikiModel.repo().club(parent))
	var loanee_pal := WikiClubPalette.from_club(WikiModel.repo().club("ENG-CHE1"))
	var target_pal := WikiClubPalette.from_club(WikiModel.repo().club("ENG-ARS1"))
	assert_eq(attached, parent_pal, "attached player should follow his current club")
	assert_true(bool((attached as Dictionary).get("themed", false)), "attached player should be themed")
	assert_eq(loaned, loanee_pal, "loaned player should follow the loanee club")
	assert_ne((loaned as Dictionary).get("bar"), (attached as Dictionary).get("bar"),
		"loan did not change the accent")
	assert_eq(recalled, parent_pal, "recalled player should return to the parent club")
	assert_eq(transferred, target_pal, "transferred player should follow his new club")
	assert_ne((transferred as Dictionary).get("bar"), (loaned as Dictionary).get("bar"),
		"transfer did not change the accent")
	assert_eq(free.get("palette", {}), WikiClubPalette.neutral(),
		"a free agent should use the neutral palette")
	assert_false(bool((free.get("palette", {}) as Dictionary).get("themed", true)),
		"a free agent should not be themed")
	assert_true(_flatten(free).contains("FREE AGENT"), "the free agent page lost its subtitle")
	assert_true(attached_identity.contains("MANCHESTER UNITED"), "the attached page lost its club")


func test_every_unbound_encyclopedia_table_carries_sort_metadata() -> void:
	var league := WikiTableChecks.tables(self, "league", WikiModel.page(WikiModel.LEAGUE, ""))
	for table_id in ["league.table", "league.scorers", "league.results"]:
		assert_true(league.has(table_id), "the league page lost %s" % table_id)
	var team := WikiTableChecks.tables(self, "team", WikiModel.page(WikiModel.TEAM, "ENG-MUN1"))
	for table_id in ["team.squad", "team.results", "team.fixtures"]:
		assert_true(team.has(table_id), "the club page lost %s" % table_id)
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	WikiTableChecks.tables(self, "player", WikiModel.page(WikiModel.PLAYER, player_id))
	var manager := WikiTableChecks.tables(self, "manager",
		WikiModel.page(WikiModel.MANAGER, "ENG-MUN1"))
	assert_true(manager.is_empty() or manager.has("manager.spells"),
		"an unexpected manager table appeared")
	var cup := WikiTableChecks.tables(self, "cup", WikiModel.page(WikiModel.CUP, "ENG-FAC"))
	assert_true(cup.is_empty() or cup.has("cup.bracket"),
		"an unexpected cup table appeared")


func test_table_sort_uses_raw_keys_and_keeps_display_cells() -> void:
	var league := WikiTableChecks.tables(self, "league", WikiModel.page(WikiModel.LEAGUE, ""))
	var table: Dictionary = league.get("league.table", {})
	assert_false(table.is_empty(), "the league page has no table")
	var places := {}
	for raw in table.get("rows", []):
		places[str(((raw as Dictionary)["cells"] as Array)[0])] = true
	WikiTableChecks.sorted_keys(self, table, "pts", "desc")
	WikiTableChecks.sorted_keys(self, table, "pos", "asc")
	WikiTableChecks.sorted_keys(self, table, "club", "asc")
	var pos_idx := (table.get("col_ids", []) as Array).find("pos")
	for raw in table.get("rows", []):
		var row: Dictionary = raw
		assert_eq(str((row["cells"] as Array)[0]), str((row["sort_keys"] as Array)[pos_idx]),
			"sorting renumbered the official league place")
		assert_true(places.has(str((row["cells"] as Array)[0])),
			"sorting invented a league place number")
	var results: Dictionary = league.get("league.results", {})
	assert_false(results.is_empty(), "the league page has no results table")
	var date_idx := (results.get("col_ids", []) as Array).find("date")
	for raw in results.get("rows", []):
		assert_true(WikiTableSort.is_iso_date(str((raw["sort_keys"] as Array)[date_idx])),
			"a result row used a formatted date as its sort key")
	WikiTableChecks.sorted_keys(self, results, "date", "desc")
	WikiTableChecks.sorted_keys(self, results, "home", "asc")
	WikiTableChecks.sorted_keys(self, results, "away", "asc")
	var scorers: Dictionary = league.get("league.scorers", {})
	WikiTableChecks.sorted_keys(self, scorers, "player", "asc")
	WikiTableChecks.sorted_keys(self, scorers, "club", "asc")
	WikiTableChecks.sorted_keys(self, scorers, "apps", "desc")
	WikiTableChecks.sorted_keys(self, scorers, "goals", "desc")
	var insim: Dictionary = league.get("league.insim_scorers", {})
	if not insim.is_empty():
		WikiTableChecks.sorted_keys(self, insim, "player", "asc")
		WikiTableChecks.sorted_keys(self, insim, "club", "asc")
		WikiTableChecks.sorted_keys(self, insim, "apps", "desc")
		WikiTableChecks.sorted_keys(self, insim, "goals", "desc")
	var team := WikiTableChecks.tables(self, "team", WikiModel.page(WikiModel.TEAM, "ENG-MUN1"))
	var team_results: Dictionary = team.get("team.results", {})
	if not team_results.is_empty():
		var team_dates := WikiTableChecks.sorted_keys(self, team_results, "date", "desc")
		for key in team_dates:
			if not WikiTableSort.is_empty(key):
				assert_true(WikiTableSort.is_iso_date(str(key)),
					"a club result key is not an ISO date")
		WikiTableChecks.sorted_keys(self, team_results, "fixture", "asc")
	var fixtures: Dictionary = team.get("team.fixtures", {})
	if not fixtures.is_empty():
		WikiTableChecks.sorted_keys(self, fixtures, "date", "asc")
		WikiTableChecks.sorted_keys(self, fixtures, "fixture", "asc")
	var finance: Dictionary = team.get("team.finance", {})
	if not finance.is_empty():
		WikiTableChecks.sorted_keys(self, finance, "date", "desc")
		WikiTableChecks.sorted_keys(self, finance, "kind", "asc")
		WikiTableChecks.sorted_keys(self, finance, "amount", "desc")
	var team_transfers: Dictionary = team.get("team.transfers", {})
	if not team_transfers.is_empty():
		WikiTableChecks.sorted_keys(self, team_transfers, "player", "asc")
		WikiTableChecks.sorted_keys(self, team_transfers, "from", "desc")
		WikiTableChecks.sorted_keys(self, team_transfers, "to", "desc")


func test_cup_bracket_keys_use_goal_totals_and_keep_the_separator_non_sortable() -> void:
	var round_row := {"ties": [
		{"home_name": "Arsenal", "away_name": "Chelsea", "home": "A", "away": "C",
			"played": true, "home_goals": 2, "away_goals": 1},
		{"home_name": "Liverpool", "away_name": "Everton", "home": "L", "away": "E",
			"played": false, "home_goals": 0, "away_goals": 0},
	]}
	var rows := WikiCup.tie_rows("FAC", round_row)
	assert_eq((rows[0]["sort_keys"] as Array).size(), 4, "a bracket row lost aligned keys")
	assert_eq(int((rows[0]["sort_keys"] as Array)[3]), 3,
		"the played tie did not total its goals")
	assert_null((rows[1]["sort_keys"] as Array)[3], "an unplayed tie did not use an empty key")
	var block := {
		"k": "table", "table_id": "cup.bracket", "cols": ["HOME", "", "AWAY", "SCORE"],
		"col_ids": ["home", "", "away", "score"], "sortable": [true, false, true, true],
		"rows": rows,
	}
	WikiTableSort.apply_blocks([block], {"cup.bracket": {"col": "score", "dir": "desc"}})
	assert_eq(str((block["rows"][0] as Dictionary)["cells"][3]), "2 – 1",
		"the played tie did not sort first")
	assert_eq(str((block["rows"][1] as Dictionary)["cells"][3]), "TO PLAY",
		"TO PLAY did not stay last")
	assert_true(WikiTableSort.next({}, [block], "cup.bracket", "").is_empty(),
		"the bracket separator column is sortable")


func test_blank_columns_refuse_sorting_and_keep_builder_order() -> void:
	var league := WikiTableChecks.tables(self, "league", WikiModel.page(WikiModel.LEAGUE, ""))
	var results: Dictionary = league.get("league.results", {})
	assert_false(results.is_empty(), "the league page has no results table")
	assert_eq((results.get("col_ids", []) as Array)[2], "",
		"the result score column lost its blank id")
	assert_false(bool((results.get("sortable", []) as Array)[2]),
		"the result score column became sortable")
	var before: Array = []
	for raw in results.get("rows", []):
		before.append(str((raw["cells"] as Array)[1]))
	assert_true(WikiTableSort.next({}, [results], "league.results", "").is_empty(),
		"a blank column produced a sort choice")
	WikiTableSort.apply_blocks([results], {"league.results": {"col": "", "dir": "asc"}})
	assert_eq(str(results.get("sort_col", "x")), "", "a blank column drew an active header")
	var after: Array = []
	for raw in results.get("rows", []):
		after.append(str((raw["cells"] as Array)[1]))
	assert_eq(after, before, "a blank column reordered the results")


func test_a_snapshot_fixture_table_falls_back_when_gw_is_unavailable() -> void:
	var team := WikiTableChecks.tables(self, "team", WikiModel.page(WikiModel.TEAM, "ENG-MUN1"))
	var fixtures: Dictionary = team.get("team.fixtures", {})
	assert_false(fixtures.is_empty(), "the snapshot club page lost its next fixtures")
	assert_false((fixtures.get("col_ids", []) as Array).has("gw"),
		"the snapshot fixture shape kept a gameweek column")
	var before: Array = []
	for raw in fixtures.get("rows", []):
		before.append(str(((raw as Dictionary)["cells"] as Array)[0]))
	WikiTableSort.apply_blocks([fixtures], {"team.fixtures": {"col": "gw", "dir": "desc"}})
	assert_eq(str(fixtures.get("sort_col", "x")), "",
		"a saved gw sort stayed active on the snapshot shape")
	var after: Array = []
	for raw in fixtures.get("rows", []):
		after.append(str(((raw as Dictionary)["cells"] as Array)[0]))
	assert_eq(after, before, "a saved gw sort reordered the snapshot shape")


func test_assist_leaders_and_in_sim_scorers_carry_typed_keys() -> void:
	var assists := WikiLeague.leader_rows(3, "assists", "")
	assert_false(assists.is_empty(), "assist leaders returned no rows")
	for raw in assists:
		var keys: Array = (raw as Dictionary).get("sort_keys", [])
		assert_eq(keys.size(), 4, "an assist leader row lost aligned keys")
		assert_eq(typeof(keys[3]), TYPE_INT, "an assist leader count was not numeric")
	PLSimStats.clear()
	var scorer := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var mate := TestSquad.id_of("ENG-MUN1", "B. Mbeumo")
	var summary := {
		"home": "ENG-MUN1", "away": "ENG-MCI1", "score": [2, 0],
		"players": [
			{"player_id": scorer, "minutes": 90, "goals": 2, "assists": 0, "rating": 8.0},
			{"player_id": mate, "minutes": 90, "goals": 0, "assists": 1, "rating": 7.0},
		],
	}
	assert_true(PLSimStats.record(summary), "the in-sim ledger did not record")
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var league := WikiTableChecks.tables(self, "league", page)
	var insim: Dictionary = league.get("league.insim_scorers", {})
	assert_false(insim.is_empty(), "the in-sim scorers table is missing")
	WikiTableChecks.sorted_keys(self, insim, "goals", "desc")
	WikiTableChecks.sorted_keys(self, insim, "apps", "desc")
	WikiTableChecks.sorted_keys(self, insim, "club", "asc")
	WikiTableChecks.sorted_keys(self, insim, "player", "asc")
	PLSimStats.clear()
