extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_seed")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_seed_asset_is_versioned() -> void:
	assert_true(FileAccess.file_exists(PLDatabase.SEED_PATH), "the seed database is not in the repo")
	var version := PLDatabase.seed_version()
	assert_gte(version, 85, "the seed carries no db_version 85 full-name backfill")
	var meta := PLDatabase.row("SELECT value FROM metadata WHERE key = 'season_label';")
	assert_eq(str(meta.get("value", "")), "2026-27", "the snapshot season drifted")
	var source := PLDatabase.row("SELECT value FROM metadata WHERE key = 'source';")
	assert_eq(str(source.get("value", "")), "ESPN", "the snapshot does not name its source")

func test_missing_cache_is_copied_from_the_seed() -> void:
	_clean_cache()
	var path := PLDatabase.ensure_cache()
	assert_true(FileAccess.file_exists(path), "the cache was not created")
	assert_true(path.begins_with(CACHE_DIR), "the cache escaped the user directory")
	var db := PLDatabase.get_db()
	assert_not_null(db, "the cached seed did not open")
	assert_eq(PLDatabase.current_path(), path, "the live connection is not on the cache")

func test_a_seed_version_bump_flushes_the_cache() -> void:
	_clean_cache()
	var stale := CACHE_DIR.path_join("pl_seed_v0.sqlite")
	var out := FileAccess.open(stale, FileAccess.WRITE)
	out.store_string("old cache")
	out.close()
	var path := PLDatabase.ensure_cache()
	assert_false(FileAccess.file_exists(stale), "an older cache copy survived")
	assert_true(FileAccess.file_exists(path), "the current cache copy is missing")

func test_competition_of_reads_the_seed() -> void:
	var ids := PLRepository.shared().club_ids("PL")
	assert_false(ids.is_empty(), "the Premier League ships no clubs")
	for id in ids:
		assert_eq(PLRepository.competition_of(str(id)), "PL",
			"%s did not resolve to its league" % id)
	assert_eq(PLRepository.competition_of(""), "", "an empty club id has no competition")
	assert_eq(PLRepository.competition_of("NO_SUCH_CLUB"), "",
		"an unknown club id has no competition")


func test_repository_serves_the_engine_shape() -> void:
	var ids := PLRepository.shared().club_ids("PL")
	assert_eq(ids.size(), 20, "the Premier League should ship twenty clubs")
	for id in ids:
		var team: Dictionary = PLRepository.shared().team(id)
		assert_eq(team["starters"].size(), 11, "%s does not ship an XI" % id)
		assert_gte(team["bench"].size(), 5, "%s does not ship a bench" % id)
		assert_true(team["color"] is Color, "%s has no kit colour" % id)
		assert_has(team["style"], "possession", "%s has no style profile" % id)
		assert_true(Formations.FORMATIONS.has(str(team["formation"])), "%s prefers an unknown formation" % id)
		assert_true(Formations.is_catalogue(str(team["preferred_formation"])),
			"%s carries an off-catalogue preferred shape" % id)
		assert_ne(str(team["formation_source"]), "", "%s carries no shape source" % id)


func test_the_seed_ships_the_multi_competition_set() -> void:
	var comps := ActiveCompetitions.active_ids()
	assert_true(comps.has("PL"), "the seed has no Premier League")
	assert_true(comps.has("LL"), "the seed has no La Liga")
	assert_true(comps.has("BL"), "the seed has no Bundesliga")
	assert_true(comps.has("BL2"), "the seed has no 2. Bundesliga")
	var ll := PLRepository.shared().club_ids("LL")
	assert_eq(ll.size(), 20, "La Liga should ship twenty clubs")
	for cid in ["BL", "BL2"]:
		var german := PLRepository.shared().club_ids(cid)
		assert_eq(german.size(), 18, "%s should ship eighteen clubs" % cid)
		for id in german:
			assert_eq(str(PLRepository.shared().club(str(id))["competition_id"]), cid,
				"%s is not a %s club" % [id, cid])


	for cid in ["CH", "L1", "L2", "NL"]:
		assert_true(comps.has(cid), "the seed has no %s" % cid)
		var tier := PLRepository.shared().club_ids(cid)
		assert_eq(tier.size(), 24, "%s should ship twenty-four clubs" % cid)
		for id in tier:
			assert_eq(str(PLRepository.shared().club(str(id))["competition_id"]), cid,
				"%s is not a %s club" % [id, cid])
	assert_true(comps.has("ER"), "the seed has no Eredivisie")
	assert_true(comps.has("ED"), "the seed has no Eerste Divisie")
	assert_eq(PLRepository.shared().club_ids("ER").size(), 18, "the Eredivisie should ship eighteen clubs")
	assert_eq(PLRepository.shared().club_ids("ED").size(), 20, "the Eerste Divisie should ship twenty clubs")
	var all_ids := PLRepository.shared().club_ids()
	assert_eq(all_ids.size(), 1384, "the seed should ship the whole pyramid")
	var unique := {}
	for id in all_ids:
		unique[str(id)] = true
	assert_eq(unique.size(), all_ids.size(), "club ids collide across competitions")


func test_club_ids_are_country_stable() -> void:
	var shape := RegEx.create_from_string("^[A-Z]{3}-[A-Z0-9]{2,5}[1-9][0-9]*$")
	for id in PLRepository.shared().club_ids():
		var club := PLRepository.shared().club(str(id))
		assert_true(shape.search(str(id)) != null, "%s is not {FIFA country}-{abbr}{N}" % id)
		assert_true(str(id).begins_with(str(club["country"]) + "-"),
			"%s does not carry its FIFA country" % id)
		assert_ne(str(club["abbr"]), str(id), "%s is a bare abbreviation, not an id" % id)
	assert_eq(str(PLRepository.shared().club("ENG-MUN1")["abbr"]), "MUN",
		"the abbreviation is no longer display-only")
	assert_eq(str(PLRepository.shared().club("WAL-CAR1")["name"]), "Cardiff City",
		"a Welsh club lost its own country")
	assert_eq(str(PLRepository.shared().club("ENG-MUN1")["name"]), "Manchester United",
		"a club id no longer names the club")


func test_player_ids_are_uuids_detached_from_the_club() -> void:
	var shape := RegEx.create_from_string(
		"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
	var seen := {}
	for club_id in PLRepository.shared().club_ids():
		var club := str(club_id)
		for p in PLRepository.shared().squad(club):
			var pid := str(p["id"])
			assert_true(shape.search(pid) != null, "%s is not a UUID" % pid)
			assert_false(pid.contains(club), "%s embeds its club" % pid)
			assert_false(seen.has(pid), "%s is not unique" % pid)
			seen[pid] = true


func test_league_table_is_the_snapshot_reading() -> void:
	var rows := PLRepository.shared().table("PL")
	assert_eq(rows.size(), 20, "the table is short")
	var played := -1
	var points: Array = []
	for i in range(rows.size()):
		assert_eq(int(rows[i]["position"]), i + 1, "the table is not ordered by position")
		if played < 0:
			played = int(rows[i]["played"])
		assert_eq(int(rows[i]["played"]), played, "%s played a different number of games" % rows[i]["club_id"])
		points.append(int(rows[i]["points"]))
	assert_gte(played, 0, "the snapshot table carries no played games")
	var sorted_points := points.duplicate()
	sorted_points.sort()
	sorted_points.reverse()
	assert_eq(points, sorted_points, "the table is not sorted by points")


func test_fixtures_cover_the_season() -> void:
	var all := PLDatabase.rows("SELECT * FROM fixture WHERE competition_id = 'PL';")
	assert_eq(all.size(), 380, "a twenty-club double round robin is 380 fixtures")
	var per_club := {}
	var played_per_club := {}
	var first := ""
	var last := ""
	for fx in all:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		per_club[home] = int(per_club.get(home, 0)) + 1
		per_club[away] = int(per_club.get(away, 0)) + 1
		if int(fx["played"]) == 1:
			played_per_club[home] = int(played_per_club.get(home, 0)) + 1
			played_per_club[away] = int(played_per_club.get(away, 0)) + 1
		var kickoff := str(fx["kickoff"])
		if first.is_empty() or kickoff < first:
			first = kickoff
		if kickoff > last:
			last = kickoff
	for id in per_club:
		assert_eq(int(per_club[id]), 38, "%s does not have 38 fixtures" % id)
	assert_true(first.begins_with("2026-08"), "the calendar does not open in August 2026 (%s)" % first)
	assert_true(last.begins_with("2027-05"), "the calendar does not close in May 2027 (%s)" % last)
	var played := 0
	for id in played_per_club:
		assert_eq(int(played_per_club[id]), int(played_per_club.values()[0]),
			"%s has a different number of results than the rest of the league" % id)
		played += int(played_per_club[id])
	played = played / 2
	assert_eq(played, PLRepository.shared().fixtures("", 500, "PL").size(),
		"the results list does not match the played fixtures")
	assert_lt(played, 380, "the snapshot claims a finished season")
	assert_eq(played % 10, 0, "results do not come in whole gameweeks")

func test_player_dossier_carries_snapshot_and_career() -> void:
	var p := PLRepository.shared().player(TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	assert_eq(str(p["club_id"]), "ENG-MUN1", "the dossier lost its club")
	assert_between(int(p["ovr"]), 80, 96, "an elite playmaker fell outside a believable card")
	assert_gte(int(p["season"].get("matches", 0)), 1, "no real-world season line")
	assert_gte(int(p["career"].get("matches", 0)), 1, "no career line")
	assert_gte(int(p["age"]), 18, "no identity line from the snapshot")


func test_every_seed_player_ships_the_full_sub_stat_sheet() -> void:
	var keys := FCRatings.sub_stat_keys()
	assert_eq(keys.size(), 34, "the derive model lost its sub-stat list")
	var rows := PLDatabase.rows("SELECT id, subs, extras FROM player;")
	assert_gt(rows.size(), 4000, "the seed lost its squads")
	for row in rows:
		var subs: Variant = JSON.parse_string(str(row["subs"]))
		assert_true(subs is Dictionary, "%s carries no sub-stat sheet" % row["id"])
		for key in keys:
			assert_true((subs as Dictionary).has(key), "%s is missing %s" % [row["id"], key])


func test_every_seed_card_is_derived_from_its_own_sheet() -> void:
	var rows := PLDatabase.rows(
		"SELECT id, role, ovr, pac, sho, pas, dri, def, phy, subs, extras FROM player;")
	var checked := 0
	for row in rows:
		var subs: Variant = JSON.parse_string(str(row["subs"]))
		if not (subs is Dictionary):
			continue
		var extras: Variant = JSON.parse_string(str(row["extras"]))
		var rep := int((extras as Dictionary).get("international_reputation", 1)) if extras is Dictionary else 1
		var face := FCRatings.face_stats(subs)
		assert_eq(int(row["pac"]), int(face["pace"]), "%s pace is not derived" % row["id"])
		assert_eq(int(row["sho"]), int(face["shooting"]), "%s shooting is not derived" % row["id"])
		assert_eq(int(row["def"]), int(face["defending"]), "%s defending is not derived" % row["id"])
		assert_eq(int(row["ovr"]), FCRatings.overall(subs, str(row["role"]), rep),
			"%s overall is not derived" % row["id"])
		checked += 1
	assert_gt(checked, 4000, "the derivation check skipped most of the seed")


func test_the_sim_player_shape_reads_subs_and_the_match_flag() -> void:
	var p := PLRepository.shared().player(TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	assert_true(p.get("subs") is Dictionary, "the repository does not feed the sub-stat sheet")
	assert_eq((p.get("subs", {}) as Dictionary).size(), 34, "the sheet is short of the 34 fields")
	assert_true(p.get("extras") is Dictionary, "the repository dropped the card extras")
	assert_true(typeof(p.get("ratings_matched")) == TYPE_BOOL, "the match flag is not a bool")


func test_top_league_first_choice_players_are_sofifa_matched() -> void:
	for competition_id in ["PL", "LL", "BL"]:
		var rows := PLDatabase.rows(
			"SELECT p.ratings_matched, p.squad FROM player p JOIN club c ON c.id = p.club_id" +
			" WHERE c.competition_id = '%s' AND p.squad != 'bench';" % competition_id)
		assert_gt(rows.size(), 100, "%s has no shipped XI" % competition_id)
		var hit := 0
		for row in rows:
			hit += int(row["ratings_matched"])
		var cover := float(hit) / float(rows.size())
		assert_gte(cover, 0.9, "%s XI is only %.1f%% Sofifa-matched" % [competition_id, cover * 100.0])

func test_leaders_are_ordered() -> void:
	var leaders := PLRepository.shared().leaders(6, "goals", "PL")
	assert_eq(leaders.size(), 6, "the scorer chart is short")
	for i in range(1, leaders.size()):
		assert_gte(int(leaders[i - 1]["goals"]), int(leaders[i]["goals"]), "scorers are out of order")


func test_season_reads_cover_filter_branches() -> void:
	var assists := PLRepository.shared().leaders(3, "assists", "PL")
	assert_gte(assists.size(), 1, "assist leaders are empty")
	var ahead := PLRepository.shared().upcoming("", 5, "PL")
	assert_gte(ahead.size(), 1, "the competition ahead list is empty")
	assert_gte(PLRepository.shared().upcoming("ENG-MUN1", 3, "PL").size(), 1,
		"a club ahead list is empty")
	var by_team := PLRepository.shared().sim_leaders(3, "PL", "assists", ["ENG-MUN1", "ENG-MCI1"])
	assert_true(by_team is Array, "team-filtered assist leaders failed")
	assert_true(PLRepository.shared().sim_leaders(3, "PL", "goals", ["ENG-MUN1"]) is Array,
		"team-filtered goal leaders failed")

func test_the_seed_ships_the_domestic_cups() -> void:
	var cups := PLRepository.shared().cups()
	assert_eq(cups.size(), 46, "the seed should ship forty-six cups and supercups")
	var ids: Array = []
	for row in cups:
		ids.append(str(row["id"]))
	for cid in ["FAC", "EFLC", "CS", "CDR", "SCE", "DFBP", "DFLS", "CI", "SCI", "KNVB", "JCS",
			"CDF", "TDC", "CDB", "SCB", "CAR", "SCA", "CC", "BSC", "SCUP", "SLC", "TK", "TSK",
			"GFC", "GSC", "CZC", "NMC", "OFC", "PP", "SPP", "CCO", "CAU", "CEC", "CCH", "AUC", "EMPC", "LEVC",
			"KORC", "DBP", "SVC", "SC", "ISC", "ISSC"]:
		assert_true(ids.has(cid), "the seed has no %s" % cid)
	assert_eq(PLRepository.shared().leagues().size(), 64, "a cup leaked into the league list")
	assert_eq(PLRepository.shared().club_ids().size(), 1384, "the friendly picker should still read the leagues")
	assert_eq(PLRepository.shared().competition_kind("FAC"), "cup", "the FA Cup is not a cup")
	assert_eq(PLRepository.shared().competition_kind("CS"), "supercup", "the Shield is not a supercup")


func test_cup_entry_pools_match_the_regulations() -> void:
	var expected := {
		"FAC": {"R1": 80, "R3": 44},
		"EFLC": {"PR": 4, "R1": 68, "R2": 11, "R3": 9},
		"CS": {"F": 2},
		"CDR": {"PR": 20, "R1": 102, "R32": 4},
		"SCE": {"SF": 4},
		"DFBP": {"R1": 64},
		"DFLS": {"F": 2},
		"CI": {"PR": 8, "R1": 28, "R16": 8},
		"SCI": {"F": 2},
		"KNVB": {"R1": 64},
		"JCS": {"F": 2},
		"CDF": {"R8": 92, "R64": 18},
		"TDC": {"F": 2},
		"CC": {"R1": 32, "R2": 16},
		"BSC": {"F": 2},
		"TK": {"R1": 16, "R2": 20, "R32": 18},
		"TSK": {"SF": 4},
		"SVC": {"R1": 64},
		"SC": {"R1": 64},
		"ISC": {"R1": 64},
		"ISSC": {"F": 2},
	}
	for cid in expected:
		var total := 0
		for role in expected[cid]:
			var row := PLDatabase.row(
				"SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = ? AND role = ?;",
				[cid, role])
			assert_eq(int(row["n"]), int(expected[cid][role]), "%s %s entry pool drifted" % [cid, role])
			total += int(row["n"])
		assert_gte(total, 2, "%s has no entrants" % cid)
	var stubs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE stub = 1 "
		+ "AND competition_id IN ('FAC','CDR','DFBP','CI','KNVB','CDF');")
	assert_eq(int(stubs["n"]), 8 + 20 + 28 + 0 + 26 + 74, "the cup entry pools are short")
	var spanish := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE stub = 1 AND competition_id = 'CDR';")
	assert_eq(int(spanish["n"]), 20, "the Copa del Rey entry pool is short")
	var italian := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE stub = 1 AND competition_id = 'CI';")
	assert_eq(int(italian["n"]), 0, "a Coppa Italia Serie C stub remains")


func test_supercup_priors_are_the_2025_26_results() -> void:
	assert_eq(_member_names("CS"), ["Arsenal", "Manchester City"], "the Shield pairing drifted")
	assert_eq(_member_names("DFLS"), ["Bayern Munich", "Borussia Dortmund"], "the DFL-Supercup drifted")
	assert_eq(_member_names("SCE"),
		["Atlético Madrid", "Barcelona", "Real Madrid", "Real Sociedad"], "the Supercopa field drifted")
	assert_eq(_member_names("SCI"), ["Internazionale", "Napoli"],
		"the double winner is not paired with the Serie A runner-up")
	var row := PLDatabase.row("SELECT rules FROM competition WHERE id = 'SCE';")
	var rules: Variant = JSON.parse_string(str(row.get("rules", "{}")))
	assert_true(rules is Dictionary, "the Supercopa rules are not JSON")
	var pairs: Array = (rules as Dictionary).get("semi_finals", [])
	assert_eq(pairs.size(), 2, "the Supercopa semi-finals are not pinned")
	for pair in pairs:
		assert_eq((pair as Array).size(), 2, "a Supercopa semi-final is not a pair")
		for club_id in pair:
			assert_true(str(club_id).begins_with("ESP-"), "a Supercopa tie names a non-Spanish club")


func test_cup_winners_name_a_european_slot() -> void:
	var slots := {"FAC": "UEL", "EFLC": "UECL", "CDR": "UEL", "DFBP": "UEL", "CI": "UEL", "CDF": "UEL", "TK": "UEL"}
	for cid in slots:
		var rules: Dictionary = PLRepository.shared().competition(cid)["rules"]
		var europe: Dictionary = rules.get("europe", {})
		assert_eq(str(europe.get("competition", "")), str(slots[cid]), "%s has no Europe slot" % cid)
	for cid in ["CS", "SCE", "DFLS", "SCI", "TDC", "TSK"]:
		var rules: Dictionary = PLRepository.shared().competition(cid)["rules"]
		assert_true((rules.get("europe", {}) as Dictionary).is_empty(), "%s should not earn Europe" % cid)


func _member_names(cup_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
		"SELECT c.name FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = ? ORDER BY c.name;", [cup_id]):
		out.append(str(row["name"]))
	return out


func _clean_cache() -> void:
	PLDatabase.reset()
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	for name in DirAccess.get_files_at(CACHE_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE_DIR.path_join(name)))

const UEFA := ["UCL", "UEL", "UECL"]


func _count(sql: String, bindings: Array = []) -> int:
	var row := PLDatabase.row(sql, bindings)
	return int(row.get("n", 0))


func test_the_seed_ships_the_three_continental_competitions() -> void:
	var comps := PLRepository.shared().continentals()
	assert_eq(comps.size(), 8, "the seed should ship UCL, UEL, UECL, LIB, SUD, REC, ACLE and ACL2")
	var ids: Array = []
	for row in comps:
		ids.append(str(row["id"]))
	for cid in UEFA:
		assert_true(ids.has(cid), "the seed has no %s" % cid)
		assert_eq(PLRepository.shared().competition_kind(cid), "continental",
			"%s is not continental" % cid)
	assert_eq(PLRepository.shared().leagues().size(), 64, "a continental leaked into the leagues")
	var cups: int = PLRepository.shared().cups().size()
	assert_eq(cups, 46, "a continental leaked into the cups")


func test_every_entrant_resolves_to_a_playable_club() -> void:
	for cid in UEFA:
		var members := PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club';", [cid])
		assert_gte(members.size(), 40, "%s has no entrants" % cid)
		for row in members:
			var club := PLRepository.shared().club(str(row["member_id"]))
			assert_false(club.is_empty(), "%s names an unknown club %s" % [cid, row["member_id"]])
			var starters := _count(
				"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND squad = 'starter';",
				[str(row["member_id"])])
			assert_eq(starters, 11, "%s: %s cannot field eleven" % [cid, row["member_id"]])


func test_the_access_list_counts_match_the_regulations() -> void:
	var expected := {
		"UCL": {"Q1": 28, "Q2CH": 10, "Q2LP": 4, "Q3LP": 6, "POCH": 4, "LP": 29},
		"UEL": {"Q1": 12, "Q2": 12, "Q3MP": 3, "PO": 5, "LP": 13},
		"UECL": {"Q1": 52, "Q2MP": 54, "POMP": 5},
	}
	for cid in expected:
		var seen := {}
		for row in PLDatabase.rows(
				"SELECT role, COUNT(*) AS n FROM competition_member WHERE competition_id = ? "
				+ "GROUP BY role;", [cid]):
			seen[str(row["role"])] = int(row["n"])
		for role in expected[cid]:
			assert_eq(int(seen.get(role, 0)), int(expected[cid][role]),
				"%s %s entry list drifted" % [cid, role])


func test_the_shipped_associations_enter_real_clubs() -> void:
	var real := _count(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id IN ('UCL','UEL','UECL') AND c.stub = 0;")
	assert_eq(real, 106, "the shipped associations should enter 106 real clubs")
	var stubs := _count(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id IN ('UCL','UEL','UECL') AND c.stub = 1;")
	assert_eq(stubs, 131, "every other association should enter one stub per place")


func test_a_stub_carries_its_own_association() -> void:
	var row := PLDatabase.row("SELECT id, country FROM club WHERE name = 'Paris Saint-Germain';")
	assert_false(row.is_empty(), "the seed has no Paris Saint-Germain stub")
	assert_true(str(row["id"]).begins_with("FRA-"), "a French stub is not a FRA id")
	assert_eq(str(row["country"]), "FRA", "a French stub does not carry FRA")
	var eng := PLDatabase.row(
		"SELECT c.id FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = 'UCL' AND c.name = 'Arsenal';")
	assert_eq(str(eng.get("id", "")), "ENG-ARS1", "Arsenal should be the seeded PL club")


func test_the_league_phase_shape_is_frozen() -> void:
	for cid in UEFA:
		var row := PLDatabase.row("SELECT rules FROM competition WHERE id = ?;", [cid])
		var rules: Variant = JSON.parse_string(str(row.get("rules", "{}")))
		assert_true(rules is Dictionary, "%s rules are not JSON" % cid)
		var phase: Dictionary = (rules as Dictionary).get("league_phase", {})
		assert_eq(int(phase.get("clubs", 0)), 36, "%s league phase is not 36 clubs" % cid)
		var matches := 6 if cid == "UECL" else 8
		assert_eq(int(phase.get("matches", 0)), matches, "%s match count drifted" % cid)
		var rounds: Array = (rules as Dictionary).get("rounds", [])
		assert_gte(rounds.size(), 10, "%s has no stage list" % cid)


func _comp_rules(cid: String) -> Dictionary:
	var row := PLRepository.shared().competition(cid)
	var rules: Variant = row.get("rules", {})
	return rules if rules is Dictionary else {}


func _cup_members(cid: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? AND role = ?;",
			[cid, role]):
		out.append(str(row["member_id"]))
	return out


func test_the_seed_ships_the_turkish_pair() -> void:
	assert_eq(PLRepository.shared().club_ids("TSL").size(), 18, "the Super Lig is not eighteen clubs")
	assert_eq(PLRepository.shared().club_ids("TL1").size(), 20, "1. Lig is not twenty clubs")
	var tsl := LeagueRulesTemplates.template("TSL")
	assert_eq(int(tsl["clubs"]), 18, "the Super Lig rules changed size")
	assert_eq(int(tsl["matchdays"]), 34, "the Super Lig rules changed matchdays")
	assert_eq(int(tsl["relegation_places"]), 3, "the Super Lig drops three directly")
	assert_eq(int(tsl["promotion_places"]), 0, "the Super Lig promotes nobody")
	assert_true(bool(tsl.get("h2h_tiebreak", false)), "the Super Lig lost the head-to-head tiebreak")
	var tl1 := LeagueRulesTemplates.template("TL1")
	assert_eq(int(tl1["clubs"]), 20, "1. Lig rules changed size")
	assert_eq(int(tl1["matchdays"]), 38, "1. Lig rules changed matchdays")
	assert_eq(int(tl1["promotion_places"]), 2, "1. Lig promotes two directly")
	assert_eq(int(tl1["promotion_playoff_places"]), 5, "1. Lig's play-off band is not five")
	assert_eq(int(tl1["floor_places"]), 4, "1. Lig's closed floor is not four")
	assert_eq(str(tl1["playoff_format"]), "turkey_playoff", "1. Lig's bracket changed")
	assert_true(bool(tl1.get("h2h_tiebreak", false)), "1. Lig lost the head-to-head tiebreak")


func test_the_seed_ships_the_turkish_cups() -> void:
	assert_eq(PLRepository.shared().competition_kind("TK"), "cup", "the Turkiye Kupasi is not a cup")
	assert_eq(PLRepository.shared().competition_kind("TSK"), "supercup", "the Super Kupa is not a supercup")
	var rounds: Array = _comp_rules("TK").get("rounds", [])
	assert_eq(rounds.size(), 7, "the Turkiye Kupasi is not seven rounds")
	var want := ["R1", "R2", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Turkiye Kupasi round order moved")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the Turkiye Kupasi final is not neutral")
	assert_eq(str(final.get("venue", "")), "Atatürk Olympic Stadium",
		"the Turkiye Kupasi final moved venue")
	var europe: Dictionary = _comp_rules("TK").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the cup winner does not enter the play-off")


func test_the_super_cup_is_a_january_four_team_tournament() -> void:
	var rounds: Array = _comp_rules("TSK").get("rounds", [])
	assert_eq(rounds.size(), 2, "the Super Kupa is not semi-finals and a final")
	assert_eq(str((rounds[0] as Dictionary)["id"]), "SF", "the Super Kupa has no semi-finals")
	assert_eq(int((rounds[0] as Dictionary)["ties"]), 2, "the Super Kupa is not two semi-finals")
	assert_eq(str((rounds[0] as Dictionary)["host"]), "neutral", "the Super Kupa semi-finals are not neutral")
	assert_eq(str((rounds[0] as Dictionary)["venue"]), "Konya Büyükşehir Stadium",
		"the Super Kupa semi-final venue moved")
	assert_eq(str((rounds[1] as Dictionary)["id"]), "F", "the Super Kupa has no final")
	assert_eq(str((rounds[1] as Dictionary)["venue"]), "Atatürk Olympic Stadium",
		"the Super Kupa final is not at the Ataturk Olympic Stadium")
	assert_true(str((rounds[0] as Dictionary)["date"]).begins_with("2027-01"),
		"the Super Kupa semi-finals are not in January")
	var entrants: Dictionary = _comp_rules("TSK").get("entrants", {})
	assert_eq(int(entrants.get("SF", 0)), 4, "the Super Kupa is not a four-team field")
	var members := _cup_members("TSK", "SF")
	assert_eq(members.size(), 4, "the Super Kupa field is not four clubs")
	for club_id in members:
		assert_eq(PLRepository.competition_of(str(club_id)), "TSL",
			"a Super Kupa prior is not a Super Lig club")


func test_the_turkish_cup_stagger_matches_the_agreed_field() -> void:
	assert_eq(_cup_members("TK", "R1").size(), 16, "round one is not sixteen clubs")
	assert_eq(_cup_members("TK", "R2").size(), 20, "round two is not twenty clubs")
	assert_eq(_cup_members("TK", "R32").size(), 18, "the round of 32 is not eighteen clubs")
	var slots: Dictionary = _comp_rules("TK").get("entrants", {})
	assert_eq(int(slots.get("R1", 0)), 16, "the cup seed does not stagger sixteen in round one")
	assert_eq(int(slots.get("R2", 0)), 20, "the cup seed does not stagger twenty in round two")
	assert_eq(int(slots.get("R32", 0)), 18, "the cup seed does not stagger eighteen in round 32")
	var seen := {}
	for role in ["R1", "R2", "R32"]:
		for club_id in _cup_members("TK", str(role)):
			assert_false(seen.has(str(club_id)), "%s enters the cup twice" % club_id)
			seen[str(club_id)] = true


func test_turkey_ships_live_real_uefa_entrants() -> void:
	var expected := {"GAL": "UCL", "FEN": "UCL", "TRA": "UEL", "BJK": "UEL", "SBA": "UECL"}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, m.competition_id FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE c.country = 'TUR' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		assert_eq(int(row["stub"]), 0, "a Turkish UEFA entrant is still a stub")
		var abbr := str(row["id"]).split("-")[1]
		var key := str(abbr).substr(0, 3)
		assert_true(expected.has(key), "unexpected Turkish UEFA entrant %s" % str(row["id"]))
		assert_eq(str(row["competition_id"]), str(expected[key]),
			"%s enters the wrong competition" % str(row["name"]))
	assert_eq(seen, 5, "Turkey does not enter five UEFA clubs")
	var stubs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE c.country = 'TUR' AND c.stub = 1 "
		+ "AND m.competition_id IN ('UCL','UEL','UECL');")
	assert_eq(int(stubs["n"]), 0, "a Turkish UEFA stub entrant survived supersession")


func test_every_turkish_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("TSL"),
		"TSL has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("TSL"),
		"TSL has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("TSL"),
		"TSL has no prize pool")
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("TL1"),
		"TL1 has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("TL1"),
		"TL1 has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("TL1"),
		"TL1 has no prize pool")
	assert_true((rules.get("prize", {}) as Dictionary).get("cup", {}).has("TK"),
		"TK has no cup prize")
	assert_true((rules.get("prize", {}) as Dictionary).get("supercup", {}).has("TSK"),
		"TSK has no supercup prize")
	var registration: Dictionary = rules.get("registration", {})
	assert_eq(int((registration.get("slots_by_competition", {}) as Dictionary).get("TSL", -1)),
		28, "TSL lost its 28-slot A-list")
	assert_eq(int((registration.get("slots_by_competition", {}) as Dictionary).get("TL1", -1)),
		28, "TL1 lost its 28-slot A-list")
	assert_eq(int((registration.get("foreign_cap_by_competition", {}) as Dictionary).get("TSL", -1)),
		14, "TSL lost its 14-foreign cap")
	assert_eq(int((registration.get("foreign_cap_by_competition", {}) as Dictionary).get("TL1", -1)),
		8, "TL1 lost its eight-foreign cap")
	assert_eq(int((registration.get("senior_foreign_cap_by_competition", {}) as Dictionary).get(
		"TSL", -1)), 10, "TSL lost its ten-senior-foreign cap")
	assert_eq(int((registration.get("senior_foreign_cap_by_competition", {}) as Dictionary).get(
		"TL1", -1)), 6, "TL1 lost its six-senior-foreign cap")
	assert_eq(int((registration.get("domestic_min_by_competition", {}) as Dictionary).get(
		"TSL", -1)), 14, "TSL lost its 14 Turkish players")
	assert_eq(int((registration.get("domestic_min_by_competition", {}) as Dictionary).get(
		"TL1", -1)), 18, "TL1 lost its 18 Turkish players")


func test_the_seed_ships_the_greek_pair() -> void:
	assert_eq(PLRepository.shared().club_ids("GSL").size(), 14, "Super League 1 is not fourteen clubs")
	assert_eq(PLRepository.shared().club_ids("GSL2").size(), 16, "Super League 2 is not sixteen clubs")
	var gsl := _comp_rules("GSL")
	assert_eq(int(gsl["clubs"]), 14, "Super League 1 rules changed size")
	assert_eq(int(gsl["matchdays"]), 36, "Super League 1 rules changed matchdays")
	assert_eq(int(gsl["relegation_places"]), 2, "Super League 1 drops two directly")
	assert_eq(int(gsl["split_after"]), 26, "Super League 1 lost its MD 26 split")
	assert_true(bool(gsl.get("h2h_tiebreak", false)), "Super League 1 lost the head-to-head tiebreak")
	var bands: Array = gsl.get("split_bands", [])
	assert_eq(bands.size(), 3, "Super League 1 lost its 3-way split bands")
	assert_eq(int(bands[0]), 4, "the championship band is not four")
	assert_eq(int(bands[1]), 4, "the Europe band is not four")
	assert_eq(int(bands[2]), 6, "the relegation band is not six")
	var gsl_tmpl := LeagueRulesTemplates.template("GSL")
	assert_eq(int(gsl_tmpl["clubs"]), 14, "the Super League 1 template changed size")
	assert_eq(int(gsl_tmpl["matchdays"]), 36, "the Super League 1 template changed matchdays")
	assert_eq(int(gsl_tmpl["split_after"]), 26, "the Super League 1 template lost its MD 26 split")
	assert_true(bool(gsl_tmpl.get("h2h_tiebreak", false)), "the Super League 1 template lost head-to-head")
	var tmpl_bands: Array = gsl_tmpl.get("split_bands", [])
	assert_eq(tmpl_bands.size(), 3, "the Super League 1 template lost its 3-way bands")
	var gsl2 := _comp_rules("GSL2")
	assert_eq(int(gsl2["clubs"]), 16, "Super League 2 rules changed size")
	assert_eq(int(gsl2["matchdays"]), 30, "Super League 2 rules changed matchdays")
	assert_eq(int(gsl2["promotion_places"]), 2, "Super League 2 promotes two directly")
	assert_eq(int(gsl2["floor_places"]), 4, "Super League 2's closed floor is not four")
	assert_true(bool(gsl2.get("h2h_tiebreak", false)), "Super League 2 lost the head-to-head tiebreak")
	var gsl2_tmpl := LeagueRulesTemplates.template("GSL2")
	assert_eq(int(gsl2_tmpl["clubs"]), 16, "the Super League 2 template changed size")
	assert_eq(int(gsl2_tmpl["matchdays"]), 30, "the Super League 2 template changed matchdays")
	assert_eq(int(gsl2_tmpl["promotion_places"]), 2, "the Super League 2 template promotes wrong")
	assert_eq(int(gsl2_tmpl["floor_places"]), 4, "the Super League 2 template floor changed")
	assert_true(bool(gsl2_tmpl.get("h2h_tiebreak", false)), "the Super League 2 template lost head-to-head")
	var filials := 0
	for club_id in PLRepository.shared().club_ids("GSL2"):
		var club := PLRepository.shared().club(str(club_id))
		if str(club.get("reserve_of", "")) != "":
			filials += 1
	assert_eq(filials, 3, "Super League 2 does not ship three reserve B-teams")


func test_the_seed_ships_the_greek_cups() -> void:
	assert_eq(PLRepository.shared().competition_kind("GFC"), "cup", "the Greek Football Cup is not a cup")
	assert_eq(PLRepository.shared().competition_kind("GSC"), "supercup",
		"the Greek Super Cup is not a supercup")
	var rounds: Array = _comp_rules("GFC").get("rounds", [])
	assert_eq(rounds.size(), 6, "the Greek Football Cup is not six rounds")
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Greek Football Cup round order moved")
	var sf: Dictionary = rounds[4]
	assert_eq(int(sf.get("legs", 0)), 2, "the Greek Football Cup semi-finals are not two-legged")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the Greek Football Cup final is not neutral")
	assert_eq(str(final.get("venue", "")), "Olympic Stadium (OAKA)",
		"the Greek Football Cup final moved venue")
	var europe: Dictionary = _comp_rules("GFC").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the cup winner does not enter the play-off")


func test_the_greek_super_cup_is_an_august_single_leg() -> void:
	var rounds: Array = _comp_rules("GSC").get("rounds", [])
	assert_eq(rounds.size(), 1, "the Greek Super Cup is not a single final")
	assert_eq(str((rounds[0] as Dictionary)["id"]), "F", "the Greek Super Cup has no final")
	assert_eq(str((rounds[0] as Dictionary)["venue"]), "Olympic Stadium (OAKA)",
		"the Greek Super Cup final is not at OAKA")
	assert_true(str((rounds[0] as Dictionary)["date"]).begins_with("2026-08"),
		"the Greek Super Cup is not in August")
	var members := _cup_members("GSC", "F")
	assert_eq(members.size(), 2, "the Greek Super Cup field is not two clubs")
	for club_id in members:
		assert_eq(PLRepository.competition_of(str(club_id)), "GSL",
			"a Greek Super Cup prior is not a Super League 1 club")


func test_the_greek_cup_stagger_matches_the_agreed_field() -> void:
	assert_eq(_cup_members("GFC", "R1").size(), 36, "round one is not thirty-six clubs")
	assert_eq(_cup_members("GFC", "R32").size(), 14, "the round of 32 is not fourteen clubs")
	var slots: Dictionary = _comp_rules("GFC").get("entrants", {})
	assert_eq(int(slots.get("R1", 0)), 36, "the cup seed does not stagger thirty-six in round one")
	assert_eq(int(slots.get("R32", 0)), 14, "the cup seed does not stagger fourteen in round 32")
	var seen := {}
	for role in ["R1", "R32"]:
		for club_id in _cup_members("GFC", str(role)):
			assert_false(seen.has(str(club_id)), "%s enters the cup twice" % club_id)
			seen[str(club_id)] = true
			var club := PLRepository.shared().club(str(club_id))
			assert_eq(str(club.get("reserve_of", "")), "",
				"a reserve B-team entered the Greek Football Cup")


func test_greece_ships_live_real_uefa_entrants() -> void:
	var expected := {
		"Olympiacos": "UCL", "AEK Athens": "UCL", "PAOK": "UEL",
		"OFI Crete": "UEL", "Panathinaikos": "UECL",
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, m.competition_id FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE c.country = 'GRE' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		assert_eq(int(row["stub"]), 0, "a Greek UEFA entrant is still a stub")
		var name := str(row["name"])
		assert_true(expected.has(name), "unexpected Greek UEFA entrant %s" % name)
		assert_eq(str(row["competition_id"]), str(expected[name]),
			"%s enters the wrong competition" % name)
	assert_eq(seen, 5, "Greece does not enter five UEFA clubs")
	var stubs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE c.country = 'GRE' AND c.stub = 1 "
		+ "AND m.competition_id IN ('UCL','UEL','UECL');")
	assert_eq(int(stubs["n"]), 0, "a Greek UEFA stub entrant survived supersession")


func test_every_greek_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("GSL"),
		"GSL has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("GSL"),
		"GSL has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("GSL"),
		"GSL has no prize pool")
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("GSL2"),
		"GSL2 has no revenue multiplier")
	assert_true((rules.get("prize", {}) as Dictionary).get("cup", {}).has("GFC"),
		"GFC has no cup prize")
	assert_true((rules.get("prize", {}) as Dictionary).get("supercup", {}).has("GSC"),
		"GSC has no supercup prize")
	var registration: Dictionary = rules.get("registration", {})
	assert_eq(int((registration.get("non_eu_cap_by_competition", {}) as Dictionary).get("GSL", -1)),
		8, "GSL lost its eight non-EU registration cap")
	assert_eq(int((registration.get("senior_non_eu_cap_by_competition", {}) as Dictionary).get("GSL", -1)),
		5, "GSL lost its five senior non-EU cap")
	assert_eq(int((registration.get("matchday_non_eu_cap_by_competition", {}) as Dictionary).get("GSL", -1)),
		5, "GSL lost its five non-EU matchday cap")

func test_the_seed_ships_the_czech_pair() -> void:
	assert_eq(PLRepository.shared().club_ids("CZ1").size(), 16, "Chance Liga is not sixteen clubs")
	assert_eq(PLRepository.shared().club_ids("CZ2").size(), 16, "Chance Národní Liga is not sixteen clubs")
	var cz1 := _comp_rules("CZ1")
	assert_eq(int(cz1["clubs"]), 16, "Chance Liga rules changed size")
	assert_eq(int(cz1["matchdays"]), 35, "Chance Liga rules changed matchdays")
	assert_eq(int(cz1["relegation_places"]), 1, "Chance Liga drops one directly")
	assert_eq(int(cz1["relegation_playoff_places"]), 2, "Chance Liga's barrage band is not two")
	assert_eq(int(cz1["split_after"]), 30, "Chance Liga lost its MD 30 split")
	assert_true(bool(cz1.get("h2h_tiebreak", false)), "Chance Liga lost the head-to-head tiebreak")
	var bands: Array = cz1.get("split_bands", [])
	assert_eq(bands.size(), 3, "Chance Liga lost its 3-band split")
	assert_eq(int(bands[0]), 6, "the championship band is not six")
	assert_eq(int(bands[1]), 4, "the middle band is not four")
	assert_eq(int(bands[2]), 6, "the relegation band is not six")
	var cz2 := LeagueRulesTemplates.template("CZ2")
	assert_eq(int(cz2["clubs"]), 16, "Chance Národní Liga rules changed size")
	assert_eq(int(cz2["matchdays"]), 30, "Chance Národní Liga rules changed matchdays")
	assert_eq(int(cz2["promotion_places"]), 1, "Chance Národní Liga promotes one directly")
	assert_eq(int(cz2["promotion_playoff_places"]), 2, "Chance Národní Liga's barrage band is not two")
	assert_eq(int(cz2["floor_places"]), 2, "Chance Národní Liga's closed floor is not two")
	assert_eq(str(cz2["playoff_format"]), "czech_barrage", "Chance Národní Liga's bracket changed")
	assert_true(bool(cz2.get("h2h_tiebreak", false)), "Chance Národní Liga lost the head-to-head tiebreak")
	var filials := 0
	for club_id in PLRepository.shared().club_ids("CZ2"):
		var club := PLRepository.shared().club(str(club_id))
		if str(club.get("reserve_of", "")) != "":
			filials += 1
	assert_eq(filials, 2, "Chance Národní Liga does not ship two reserve B-teams")
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = 'CZ1';")
	assert_eq(int(fixtures["n"]), 240, "Chance Liga did not seed its 30-matchday regular season")


func test_the_seed_ships_the_mol_cup() -> void:
	assert_eq(PLRepository.shared().competition_kind("CZC"), "cup", "the MOL Cup is not a cup")
	var rounds: Array = _comp_rules("CZC").get("rounds", [])
	assert_eq(rounds.size(), 6, "the MOL Cup is not six rounds")
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the MOL Cup round order moved")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the MOL Cup final is not neutral")
	assert_eq(str(final.get("venue", "")), "Fortuna Arena", "the MOL Cup final moved venue")
	var europe: Dictionary = _comp_rules("CZC").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the cup winner does not enter the play-off")
	assert_true(PLRepository.shared().competition("CSC").is_empty(),
		"Czechia must not ship a Super Cup")


func test_the_mol_cup_stagger_matches_the_agreed_field() -> void:
	assert_eq(_cup_members("CZC", "R1").size(), 32, "round one is not thirty-two clubs")
	assert_eq(_cup_members("CZC", "R32").size(), 16, "the round of 32 is not sixteen clubs")
	var slots: Dictionary = _comp_rules("CZC").get("entrants", {})
	assert_eq(int(slots.get("R1", 0)), 32, "the cup seed does not stagger thirty-two in round one")
	assert_eq(int(slots.get("R32", 0)), 16, "the cup seed does not stagger sixteen in round 32")
	var seen := {}
	for role in ["R1", "R32"]:
		for club_id in _cup_members("CZC", str(role)):
			assert_false(seen.has(str(club_id)), "%s enters the cup twice" % club_id)
			seen[str(club_id)] = true
			var club := PLRepository.shared().club(str(club_id))
			assert_eq(str(club.get("reserve_of", "")), "",
				"a reserve B-team entered the MOL Cup")


func test_czechia_ships_live_real_uefa_entrants() -> void:
	var expected := {
		"Slavia Prague": "UCL", "Sparta Prague": "UCL", "Viktoria Plzeň": "UEL",
		"Hradec Králové": "UEL", "Jablonec": "UECL",
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, m.competition_id FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE c.country = 'CZE' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		assert_eq(int(row["stub"]), 0, "a Czech UEFA entrant is still a stub")
		var name := str(row["name"])
		assert_true(expected.has(name), "unexpected Czech UEFA entrant %s" % name)
		assert_eq(str(row["competition_id"]), str(expected[name]),
			"%s enters the wrong competition" % name)
	assert_eq(seen, 5, "Czechia does not enter five UEFA clubs")
	var stubs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE c.country = 'CZE' AND c.stub = 1 "
		+ "AND m.competition_id IN ('UCL','UEL','UECL');")
	assert_eq(int(stubs["n"]), 0, "a Czech UEFA stub entrant survived supersession")


func test_every_czech_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("CZ1"),
		"CZ1 has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("CZ1"),
		"CZ1 has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("CZ1"),
		"CZ1 has no prize pool")
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("CZ2"),
		"CZ2 has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("CZ2"),
		"CZ2 has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("CZ2"),
		"CZ2 has no prize pool")
	assert_true((rules.get("prize", {}) as Dictionary).get("cup", {}).has("CZC"),
		"CZC has no cup prize")


func test_greek_generated_regular_season_ends_in_march() -> void:
	var rules := LeagueRulesTemplates.template("GSL")
	var clubs: Array = []
	for i in range(14):
		clubs.append("GSL-T%02d" % i)
	var rows := FixtureCalendar.generate(clubs, rules, 1886, "GSL")
	assert_eq(rows.size(), 182, "the generated Greek regular season is not 182 fixtures")
	var low := 999
	var high := 0
	var last := ""
	for raw in rows:
		var fx: Dictionary = raw
		var matchday := int(fx.get("matchday", 0))
		low = mini(low, matchday)
		high = maxi(high, matchday)
		if str(fx.get("kickoff", "")) > last:
			last = str(fx.get("kickoff", ""))
	assert_eq(low, 1, "the generated Greek regular season does not start at matchday 1")
	assert_eq(high, 26, "the generated Greek regular season is not 26 matchdays")
	assert_true(last <= "2027-03-31", "the generated Greek regular season runs past March")


func test_the_seed_ships_the_norwegian_pair() -> void:
	assert_eq(PLRepository.shared().club_ids("ELS").size(), 16, "Eliteserien is not sixteen clubs")
	assert_eq(PLRepository.shared().club_ids("OBO").size(), 16, "OBOS-ligaen is not sixteen clubs")
	var els := _comp_rules("ELS")
	assert_eq(int(els["matchdays"]), 30, "Eliteserien is not a 30-round double round robin")
	assert_eq(int(els["relegation_places"]), 2, "Eliteserien drops two directly")
	assert_eq(int(els["relegation_playoff_places"]), 1, "Eliteserien's 14th does not face the play-off")
	assert_eq(int(els["ucl_places"]), 2, "Eliteserien lost a Champions League place")
	assert_true(bool(els.get("h2h_tiebreak", false)), "Eliteserien lost the head-to-head tiebreak")
	assert_true(bool(els.get("gd_gf_before_h2h", false)),
		"Eliteserien does not rank overall goals before head-to-head")
	assert_true(els.get("split_after", 0) == 0, "Eliteserien must not split")
	var obo := _comp_rules("OBO")
	assert_eq(int(obo["matchdays"]), 30, "OBOS-ligaen is not a 30-round double round robin")
	assert_eq(int(obo["promotion_places"]), 2, "OBOS-ligaen promotes two directly")
	assert_eq(int(obo["promotion_playoff_places"]), 4, "OBOS-ligaen's ladder band is not four")
	assert_eq(int(obo["floor_places"]), 2, "OBOS-ligaen's closed floor is not two")
	assert_eq(str(obo["playoff_format"]), "norway_step_ladder", "OBOS-ligaen's play-off changed")
	assert_true(bool(obo.get("gd_gf_before_h2h", false)),
		"OBOS-ligaen does not rank overall goals before head-to-head")
	for cid in ["ELS", "OBO"]:
		for club_id in PLRepository.shared().club_ids(cid):
			var club := PLRepository.shared().club(str(club_id))
			assert_eq(str(club.get("reserve_of", "")), "", "%s ships a reserve side" % cid)
		var fixtures := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid])
		assert_eq(int(fixtures["n"]), 240, "%s did not seed its 240-fixture season" % cid)


func test_the_seed_ships_the_nm_cupen() -> void:
	assert_eq(PLRepository.shared().competition_kind("NMC"), "cup", "the NM Cupen is not a cup")
	var rounds: Array = _comp_rules("NMC").get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "the NM Cupen is not six rounds")
	for i in range(want.size()):
		var round: Dictionary = rounds[i]
		assert_eq(str(round["id"]), str(want[i]), "the NM Cupen round order moved")
		assert_eq(int(round.get("legs", 0)), 1, "an NM Cupen round is not a single leg")
		assert_true(bool(round.get("extra_time", false)), "an NM Cupen round lost extra time")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the NM Cupen final is not neutral")
	assert_eq(str(final.get("venue", "")), "Ullevaal Stadion", "the NM Cupen final moved venue")
	var europe: Dictionary = _comp_rules("NMC").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the cup winner does not enter the play-off")
	var norwegian := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition WHERE country = 'Norway';")
	assert_eq(int(norwegian["n"]), 3, "Norway must ship only ELS, OBO and the NM Cupen, no Super Cup")


func test_the_nm_cupen_enters_sixty_four_in_round_one() -> void:
	var entrants := _cup_members("NMC", "R1")
	assert_eq(entrants.size(), 64, "round one is not sixty-four clubs")
	var seen := {}
	for club_id in entrants:
		assert_false(seen.has(club_id), "%s enters the cup twice" % club_id)
		seen[club_id] = true
	for cid in ["ELS", "OBO"]:
		for club_id in PLRepository.shared().club_ids(cid):
			assert_true(seen.has(str(club_id)), "%s club %s skips the NM Cupen" % [cid, club_id])
	var stubs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE stub = 1 AND competition_id = 'NMC';")
	assert_eq(int(stubs["n"]), 32, "the lower-tier NM Cupen pool is short")


func test_norway_ships_live_real_uefa_entrants() -> void:
	var expected := {
		"Viking": "UCL:POCH", "Bodø/Glimt": "UCL:Q3LP", "Lillestrøm": "UEL:PO",
		"Tromsø": "UEL:Q2", "Brann": "UECL:Q2MP",
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.name, c.stub, m.competition_id, m.role FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE c.country = 'NOR' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		assert_eq(int(row["stub"]), 0, "a Norwegian UEFA entrant is still a stub")
		var name := str(row["name"])
		assert_true(expected.has(name), "unexpected Norwegian UEFA entrant %s" % name)
		assert_eq("%s:%s" % [row["competition_id"], row["role"]], str(expected.get(name, "")),
			"%s enters the wrong round" % name)
	assert_eq(seen, 5, "Norway does not enter five UEFA clubs")


func test_every_norwegian_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	for cid in ["ELS", "OBO"]:
		assert_true((revenue.get("multiplier", {}) as Dictionary).has(cid), "%s has no revenue multiplier" % cid)
		assert_true((revenue.get("ticket_price", {}) as Dictionary).has(cid), "%s has no ticket price" % cid)
		assert_true((prize.get("pool", {}) as Dictionary).has(cid), "%s has no prize pool" % cid)
	assert_true((prize.get("cup", {}) as Dictionary).has("NMC"), "NMC has no cup prize")
	var caps: Dictionary = (rules.get("registration", {}) as Dictionary).get(
		"non_local_cap_by_competition", {})
	assert_eq(int(caps.get("ELS", -1)), 9, "Eliteserien lost its nine non-local cap")
	assert_eq(int(caps.get("OBO", -1)), 9, "OBOS-ligaen lost its nine non-local cap")

func test_the_swiss_market_rows_windows_and_region_ship() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("SSL", 0.0)),
		2.1, 0.0001, "the Super League revenue multiplier moved")
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("SCL", 0.0)),
		1.05, 0.0001, "the Challenge League revenue multiplier moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("SSL", 0)), 22,
		"the Super League ticket price moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("SCL", 0)), 10,
		"the Challenge League ticket price moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("SSL", 0)), 20000000,
		"the Super League prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("SCL", 0)), 3000000,
		"the Challenge League prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("SC", 0)), 2500000,
		"the Swiss Cup prize moved")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("SUI", {}) as Dictionary).get("code", "")), "SFV",
		"the SFV has the wrong code")
	var real_by_iso: Dictionary = (windows as Dictionary).get("real", {})
	var real: Array = (real_by_iso.get("SUI", {}) as Dictionary).get("2026-27", [])
	assert_eq(real.size(), 2, "Switzerland has no two real windows")
	assert_eq(str(real[0].get("open", "")), "2026-07-01", "the Swiss summer opens elsewhere")
	assert_eq(str(real[0].get("close", "")), "2026-09-08", "the Swiss summer closes elsewhere")
	assert_eq(str(real[1].get("open", "")), "2027-01-15", "the Swiss winter opens elsewhere")
	assert_eq(str(real[1].get("close", "")), "2027-02-15", "the Swiss winter closes elsewhere")
	assert_eq(LeagueRegions.region_id("Switzerland"), "europe", "Switzerland is not in Europe")
	assert_eq(LeagueRegions.countries_in("europe").has("Switzerland"), true,
		"Switzerland is not in the authored Europe order")

func test_the_israeli_market_rows_windows_and_region_ship() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("IPL", 0.0)),
		1.8, 0.0001, "the Ligat Ha'Al revenue multiplier moved")
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("IL2", 0.0)),
		0.9, 0.0001, "the Liga Leumit revenue multiplier moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("IPL", 0)), 16,
		"the Ligat Ha'Al ticket price moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("IL2", 0)), 8,
		"the Liga Leumit ticket price moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("IPL", 0)), 14000000,
		"the Ligat Ha'Al prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("IL2", 0)), 2000000,
		"the Liga Leumit prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("ISC", 0)), 1500000,
		"the Israel State Cup prize moved")
	assert_eq(int((prize.get("supercup", {}) as Dictionary).get("ISSC", 0)), 800000,
		"the Israel Super Cup prize moved")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("ISR", {}) as Dictionary).get("code", "")), "IFA",
		"the IFA has the wrong code")
	var real_by_iso: Dictionary = (windows as Dictionary).get("real", {})
	var real: Array = (real_by_iso.get("ISR", {}) as Dictionary).get("2026-27", [])
	assert_eq(real.size(), 2, "Israel has no two real windows")
	assert_eq(str(real[0].get("open", "")), "2026-07-01", "the Israeli summer opens elsewhere")
	assert_eq(str(real[0].get("close", "")), "2026-09-01", "the Israeli summer closes elsewhere")
	assert_eq(str(real[1].get("open", "")), "2027-01-01", "the Israeli winter opens elsewhere")
	assert_eq(str(real[1].get("close", "")), "2027-02-02", "the Israeli winter closes elsewhere")
	assert_eq(LeagueRegions.region_id("Israel"), "europe", "Israel is not in Europe")
	assert_eq(LeagueRegions.countries_in("europe").has("Israel"), true,
		"Israel is not in the authored Europe order")


const SEED_BANDS := {
	"PL": [84, 71], "LL": [84, 71], "LL2": [74, 64], "LL3": [68, 58],
	"LL4": [62, 52], "BL": [84, 71], "BL2": [76, 62], "CH": [78, 68],
	"L1": [72, 63], "L2": [68, 59], "NL": [64, 55], "SA": [84, 73],
	"SB": [74, 64], "SC3": [67, 57], "SD": [61, 51], "ER": [78, 68],
	"ED": [70, 60], "FL": [82, 68], "FL2": [72, 62], "LP1": [80, 66],
	"LP2": [70, 58], "JP": [78, 64], "CPL": [70, 58], "SPL": [80, 64],
	"SCH": [72, 58], "SL1": [63, 54], "SL2": [55, 46], "TSL": [78, 64],
	"TL1": [70, 58], "GSL": [76, 62], "GSL2": [68, 56], "CZ1": [76, 62],
	"CZ2": [68, 56], "ELS": [74, 61], "OBO": [66, 55], "ASV": [73, 61],
	"SUP": [65, 54], "ABL": [76, 63], "AL2": [67, 56], "DSL": [74, 62],
	"DSL2": [67, 55], "SSL": [74, 62], "SCL": [67, 55], "IPL": [72, 58],
	"IL2": [66, 54], "EKS": [74, 62], "PL1": [66, 56], "ALM": [68, 60],
	"J1L": [73, 65], "J2L": [65, 58], "KL1": [70, 63], "KL2": [64, 57],
	"BSA": [80, 68], "BSB": [72, 62], "APD": [80, 66], "APN": [72, 62],
	"CPA": [76, 64], "CPB": [66, 58], "URU1": [74, 62], "URU2": [64, 56],
	"ECU1": [75, 63], "ECU2": [64, 56], "CHI1": [74, 62], "CHI2": [65, 57]
}


func _seed_median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var count := sorted.size()
	if count == 0:
		return 0.0
	var mid := int(count * 0.5)
	if count % 2 == 1:
		return float(sorted[mid])
	return (float(sorted[mid - 1]) + float(sorted[mid])) * 0.5


func _seed_round(value: float) -> int:
	var low := int(floor(value))
	var high := int(ceil(value))
	if is_equal_approx(value, float(low)):
		return low
	if absf(value - (float(low) + 0.5)) < 0.0000001:
		return low if low % 2 == 0 else high
	return int(round(value))


func test_unmatched_players_follow_the_competition_band_and_club_anchor() -> void:
	var matched := {}
	var unmatched := {}
	var club_comp := {}
	for row in PLDatabase.rows(
			"SELECT c.id AS club_id, c.competition_id, p.name, p.ovr, p.ratings_matched "
			+ "FROM player p JOIN club c ON c.id = p.club_id WHERE c.stub = 0;"):
		var club_id := str(row["club_id"])
		var cid := str(row["competition_id"])
		club_comp[club_id] = cid
		if int(row["ratings_matched"]) == 1:
			if not matched.has(club_id):
				matched[club_id] = []
			(matched[club_id] as Array).append(int(row["ovr"]))
		else:
			if not unmatched.has(club_id):
				unmatched[club_id] = []
			(unmatched[club_id] as Array).append([str(row["name"]), int(row["ovr"])])
	var positions := {}
	var sizes := {}
	for row in PLDatabase.rows("SELECT club_id, competition_id, position FROM table_row;"):
		var pos := int(row["position"])
		positions[str(row["club_id"])] = pos
		var cid := str(row["competition_id"])
		sizes[cid] = maxi(int(sizes.get(cid, 0)), pos)
	var checked := 0
	var oxford_seen := 0
	for club_id in unmatched:
		var cid := str(club_comp[club_id])
		assert_true(SEED_BANDS.has(cid), "%s has no band in the seed band table" % cid)
		var band: Array = SEED_BANDS[cid]
		var high := int(band[0])
		var low := int(band[1])
		var m: Array = matched.get(club_id, [])
		var anchor := 0
		if m.size() >= 5:
			anchor = clampi(_seed_round(_seed_median(m)), low, high)
		elif positions.has(club_id):
			var pos := int(positions[club_id])
			var size := maxi(int(sizes.get(cid, 0)), 2)
			var fallback := float(high) - float(pos - 1) * (
				(float(high) - float(low)) / float(size - 1))
			anchor = clampi(_seed_round(fallback), low, high)
		else:
			anchor = clampi(_seed_round((float(high) + float(low)) * 0.5), low, high)
		if club_id == "ENG-OXF1":
			assert_eq(anchor, 67, "Oxford United's League One anchor is not 67")
		var vals: Array = []
		var total := 0
		for item in unmatched[club_id]:
			var pname := str(item[0])
			var ovr := int(item[1])
			vals.append(ovr)
			total += ovr
			assert_gte(ovr, low, "%s %s is below the %s band %d" % [club_id, pname, cid, low])
			assert_lte(ovr, high, "%s %s is above the %s band %d" % [club_id, pname, cid, high])
			assert_lte(absi(ovr - anchor), 3,
				"%s %s is %d away from the %d anchor" % [club_id, pname, ovr, anchor])
			if club_id == "ENG-OXF1":
				assert_gte(ovr, 64, "Oxford United %s is below 64" % pname)
				assert_lte(ovr, 69, "Oxford United %s is above 69" % pname)
				oxford_seen += 1
			checked += 1
		if m.size() >= 5:
			var mean := float(total) / float(vals.size())
			var med := _seed_median(vals)
			assert_lte(absf(mean - float(anchor)), 3.0001,
				"%s unmatched mean %f misses anchor %d" % [club_id, mean, anchor])
			assert_lte(absf(med - float(anchor)), 3.0001,
				"%s unmatched median %f misses anchor %d" % [club_id, med, anchor])
			var matched_mid := _seed_median(m)
			if float(low) <= matched_mid and matched_mid <= float(high):
				assert_lte(absf(mean - matched_mid), 3.0001,
					"%s unmatched mean %f misses matched median %f" % [club_id, mean, matched_mid])
				assert_lte(absf(med - matched_mid), 3.0001,
					"%s unmatched median %f misses matched median %f" % [club_id, med, matched_mid])
	assert_gt(checked, 10000, "the seed lost its unmatched players")
	assert_eq(oxford_seen, 9, "Oxford United should have nine unmatched players")


func test_no_unmatched_non_stub_player_keeps_the_premier_league_default() -> void:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.stub = 0 AND p.ratings_matched = 0 AND p.ovr >= 75 "
		+ "AND c.competition_id IN ('L1','L2','NL','SC3','SD');")
	assert_eq(int(row["n"]), 0, "a lower-tier unmatched player is still rated 75+")
	var oxford := PLDatabase.rows(
		"SELECT p.ovr FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.name = 'Oxford United' AND p.ratings_matched = 0;")
	assert_eq(oxford.size(), 9, "Oxford United should have nine unmatched players")
	var total := 0
	for line in oxford:
		total += int(line["ovr"])
	assert_almost_eq(float(total) / 9.0, 66.0, 0.0001,
		"Oxford United's unmatched players should average 66.0")


func test_seed_players_carry_clean_full_names() -> void:
	var rows := PLDatabase.rows("SELECT id, name, full_name FROM player;")
	assert_gt(rows.size(), 50000, "the seed lost its players")
	var checked := 0
	for row in rows:
		var short := str(row["name"])
		var full := str(row["full_name"])
		assert_true(_seed_name_clean(short, 32),
			"%s carries an unclean short name: %s" % [row["id"], short])
		assert_true(_seed_name_clean(full, 1024),
			"%s carries an unclean full name: %s" % [row["id"], full])
		checked += 1
	assert_eq(checked, rows.size(), "not every seed player was checked")


func test_seed_real_players_carry_their_clean_full_name() -> void:
	var cases := {
		"ENG-MUN1|B. Fernandes": "Bruno Miguel Borges Fernandes",
		"ENG-ARS1|B. Saka": "Bukayo Saka",
		"FRA-PSG2|A. Hakimi": "Achraf Hakimi Mouh",
		"ENG-LIV1|M. Salah": "Mohamed Salah Hamed Ghaly",
		"FRA-PSG2|K. Kvaratskhelia": "Khvicha Kvaratskhelia",
		"ENG-BHA1|K. Mitoma": "Kaoru Mitoma",
		"GER-FCB1|K. Min-Jae": "Min-jae Kim",
		"KSA-AHL1|É. Mendy": "Édouard Osoque Mendy",
		"KSA-AHL1|R. Mahrez": "Riyad Mahrez",
		"KSA-AHL1|I. Toney": "Ivan Benjamin Elijah Toney",
		"KSA-NAS1|Bento": "Bento Matheus Krepski",
	}
	for key in cases:
		var parts := str(key).split("|")
		var row := PLDatabase.row(
			"SELECT full_name FROM player WHERE club_id = ? AND name = ?;",
			[parts[0], parts[1]])
		assert_eq(str(row.get("full_name", "")), str(cases[key]),
			"%s lost its clean full name" % key)


func test_synthesized_seed_squads_carry_distinct_full_names() -> void:
	var clubs := _seed_synthesized_clubs()
	assert_gt(clubs.size(), 2000, "the seed lost its synthesized clubs")
	var comps := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club;"):
		if clubs.has(str(row["id"])):
			var cid := str(row["competition_id"])
			comps[cid] = int(comps.get(cid, 0)) + 1
	for cid in ["LL3", "SD", "CZ1", "TSL", "CDB", "UCL", "UEL", "UECL"]:
		assert_gt(int(comps.get(cid, 0)), 0, "%s ships no synthesized club" % cid)
	var names := {}
	var full_names := {}
	var checked := 0
	for row in PLDatabase.rows("SELECT club_id, name, full_name FROM player;"):
		var club_id := str(row["club_id"])
		if not clubs.has(club_id):
			continue
		var short := str(row["name"])
		var full := str(row["full_name"])
		assert_false(_seed_initial_only(full),
			"%s %s carries an initial-only full name" % [club_id, short])
		assert_true(_seed_name_clean(full, 64),
			"%s %s carries an over-long full name" % [club_id, short])
		var nkey := club_id + "|" + short
		var fkey := club_id + "|" + full
		names[nkey] = int(names.get(nkey, 0)) + 1
		full_names[fkey] = int(full_names.get(fkey, 0)) + 1
		checked += 1
	assert_gt(checked, 30000, "the synthesized squads lost their players")
	for key in names:
		assert_eq(int(names[key]), 1, "%s collides on its club name" % key)
	for key in full_names:
		assert_eq(int(full_names[key]), 1, "%s collides on its club full name" % key)


func _seed_synthesized_clubs() -> Dictionary:
	var clubs := {}
	for row in PLDatabase.rows(
			"SELECT c.id AS club_id, " +
			"SUM(CASE WHEN p.ratings_matched = 1 THEN 1 ELSE 0 END) AS matched, " +
			"SUM(CASE WHEN TRIM(COALESCE(p.espn_id, '')) != '' THEN 1 ELSE 0 END) AS ids, " +
			"SUM(CASE WHEN TRIM(COALESCE(p.date_of_birth, '')) != '' THEN 1 ELSE 0 END) AS dobs " +
			"FROM club c LEFT JOIN player p ON p.club_id = c.id GROUP BY c.id;"):
		if int(row["matched"]) == 0 and int(row["ids"]) == 0 and int(row["dobs"]) == 0:
			clubs[str(row["club_id"])] = true
	return clubs


func _seed_name_clean(text: String, cap: int) -> bool:
	if text.is_empty() or text != text.strip_edges() or text.find("  ") >= 0:
		return false
	if text.length() > cap:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		var allowed := code >= 0x20 and code <= 0x7e
		if code >= 0xa1 and code <= 0x024f and code != 0xad:
			allowed = true
		if code >= 0x0250 and code <= 0x02af:
			allowed = true
		if (code >= 0x0300 and code <= 0x036f) or code == 0x2019:
			allowed = true
		if not allowed:
			return false
	return true


func _seed_initial_only(full_name: String) -> bool:
	var head := full_name.split(" ", true, 1)[0]
	if not head.ends_with("."):
		return false
	return head.replace(".", "").length() <= 3

