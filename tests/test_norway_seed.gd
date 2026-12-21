extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_norway_seed")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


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