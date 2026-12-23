extends GdToolsTest


const SEED := 2288
const KOREA := ["KL1", "KL2"]
const PLANT := "elig_kleague_cross_cap"
const NATIONS := ["South Korea", "South Korea", "Brazil", "Japan", "Australia", "Serbia"]
const SPOTS := ["GK", "CB", "CM", "ST"]

var SAVE_DIR := TestScratch.dir("saves_test_korea_market")
var CACHE_DIR := TestScratch.dir("cache_test_korea_market")
var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for item in opened:
		item.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func test_the_caps_follow_the_k_league_law() -> void:
	assert_eq(MarketKorea.league_cap("KL1"), 5, "K League 1 does not cap five foreigners")
	assert_eq(MarketKorea.league_cap("KL2"), 4, "K League 2 does not cap four foreigners")
	assert_eq(MarketKorea.league_cap("KORC"), -1, "the Korea Cup carries a cap")
	assert_eq(MarketKorea.cross_cap(), 4, "the promotion-relegation ties lost their cap of four")
	assert_eq(MarketKorea.sheet_cap("KL1", MarketKorea.CROSS_STAGE), 4,
		"a K League 1 club kept five foreigners in a promotion-relegation tie")
	assert_false(MarketKorea.counts_foreign("South Korea"), "a Korean counts as foreign")
	assert_true(MarketKorea.counts_foreign("Japan"), "a Japanese player is not foreign in Korea")
	assert_eq(MarketKorea.rule_breaches(), [], "the K League law drifted from the data")
	assert_in(MarketKorea.ID, ConstraintListing.ids(), "C-ELIG-22 is not in the listing oracle")
	var five := _sheet("KL1", "", 5, true)
	assert_eq(MarketKorea.squad_breaches(five), [], "five foreigners with a foreign keeper broke K1")
	five["stage"] = MarketKorea.CROSS_STAGE
	assert_eq(MarketKorea.squad_breaches(five).size(), 1, "five foreigners passed the tie cap")
	assert_eq(MarketKorea.squad_breaches(_sheet("KL2", "", 5, false)).size(), 1,
		"five foreigners passed the K League 2 cap")
	assert_eq(MarketKorea.squad_breaches(_sheet("KORC", "", 11, true)), [],
		"a Korea Cup sheet was capped")
	var short := {"club_id": "club", "competition_id": "KL2", "home": 0,
		"named": ["Brazil", "Brazil", "Brazil", "Brazil", "Brazil", "Brazil", "Brazil"]}
	assert_eq(MarketKorea.squad_breaches(short), [], "the seven-player floor was not honoured")
	assert_eq(MarketKorea.breaches({MarketKorea.CTX_KEY: [five, "junk"]}).size(), 1,
		"the context sheets were not read")


func test_seeded_matchday_sheets_never_pass_the_cap() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for trial in range(240):
		var competition_id := str(KOREA[trial % 2])
		var stage := MarketKorea.CROSS_STAGE if trial % 3 == 0 else ""
		var tier := MarketKorea.TIE_TIER if stage != "" else competition_id
		var pool := _pool(rng)
		var kept := LineupSheetCap.limited(pool, tier, MarketKorea.ASSOCIATION)
		var home := pool.size() - MarketKorea.foreigners(pool)
		var sheet := {"club_id": "club%d" % trial, "competition_id": tier, "stage": stage,
			"home": home, "named": kept}
		assert_eq(MarketKorea.squad_breaches(sheet), [],
			"trial %d named past the %s %s cap" % [trial, tier, stage])
		assert_eq(kept.size() - MarketKorea.foreigners(kept), home,
			"trial %d dropped a Korean player" % trial)
		var ranked := pool.filter(func(row: Dictionary) -> bool:
			return MarketKorea.counts_foreign(str(row["nationality"])))
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["ovr"]) != int(b["ovr"]):
				return int(a["ovr"]) > int(b["ovr"])
			return str(a["id"]) < str(b["id"]))
		var ceiling := maxi(MarketKorea.sheet_cap(competition_id, stage), 7 - home)
		for row in ranked.slice(0, ceiling):
			assert_true(kept.has(row), "trial %d barred a top-rated foreign %s" % [trial,
				str((row as Dictionary)["position"])])
		assert_eq(LineupSheetCap.limited(pool, "KORC", MarketKorea.ASSOCIATION).size(),
			pool.size(), "trial %d capped a Korea Cup sheet" % trial)


func test_a_korean_season_plays_clean_and_a_plant_is_caught() -> void:
	var season = LeagueSeasonBoot.create("_kor_market", "generated", "", SEED, KOREA)
	assert_not_null(season, "the Korean save was not created")
	opened.append(season)
	var guard := 0
	while _played() < 20 and guard < 60:
		season.advance()
		guard += 1
	assert_true(_played() >= 20, "the Korean leagues did not play")
	for breach in ConstraintBreaches.breaches_for("lineup"):
		assert_ne(str((breach as Dictionary).get("id", "")), "C-LINEUP-13",
			"a played K League XI passed its cap: %s" % str(breach))
	assert_false(_ids(MarketKorea.breaches()).has(MarketKorea.ID),
		"the clean Korean world reports C-ELIG-22")
	var rows: Array = CompetitionProjection.project(season, "KL1").get("rows", [])
	assert_eq(str((rows[0] as Dictionary).get("continental_comp", "")), "ACLE",
		"the K League 1 leader is not headed for the ACL Elite")
	assert_eq(str((rows[2] as Dictionary).get("continental_round", "")), "PS",
		"K League 1 3rd is not in the ACL Elite preliminary stage")
	var spec := MarketPlants.plant(PLANT)
	MarketPlants.apply_sql(spec, "")
	assert_true(_ids(MarketKorea.breaches(MarketPlants.overrides(spec, ""))).has(
		MarketKorea.ID), "the planted over-cap promotion-relegation sheet was not caught")


func test_the_asian_bands_read_the_k_league_1_table() -> void:
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "k%d" % (i + 1)})
	var entries := CompetitionProjectionKorea.entries(null, rows)
	for club in ["k1", "k2"]:
		assert_eq(str(entries[club]["round"]), "LS", "%s is not in the league stage" % club)
	assert_eq(str(entries["k3"]["comp"]), "ACLE", "K1 3rd is not in the ACL Elite")
	assert_eq(str(entries["k3"]["round"]), "PS", "K1 3rd is not in the preliminary stage")
	assert_eq(str(entries["k3"]["reason"]), "K LEAGUE 1 3RD · A DEFEAT DROPS TO ACL TWO",
		"K1 3rd does not read the ACL Two fall-back")
	assert_eq(str(entries["k4"]["comp"]), "ACL2", "cups off did not pass ACL Two to K1 4th")
	assert_false(entries.has("k5"), "K1 5th reads an Asian place")
	var order: Array = rows.map(func(row: Dictionary) -> String: return str(row["club_id"]))
	assert_eq(CompetitionProjectionKorea.acl_two_club(order, 3, true, "k9"), "k9",
		"the Korea Cup winner lost ACL Two")
	assert_eq(CompetitionProjectionKorea.acl_two_club(order, 3, true, "k2"), "k4",
		"a top-three winner did not pass ACL Two to K1 4th")
	assert_eq(CompetitionProjectionKorea.acl_two_club(order, 3, true, "stub"), "stub",
		"a stub winner lost ACL Two")
	assert_eq(CompetitionProjectionKorea.acl_two_club(order, 3, true, ""), "",
		"an undecided cup handed out ACL Two")
	assert_eq(CompetitionProjectionKorea.acl_two_club(order.slice(0, 3), 3, false, ""), "",
		"a short table invented an ACL Two club")
	var notes := CompetitionProjectionKorea.notes(null, rows)
	assert_in(CompetitionProjectionKorea.BANNER, notes, "the display-only note is missing")
	assert_in("KOREA CUP OFF · ACL TWO PASSES TO K LEAGUE 1 4TH", notes,
		"the cup-off note is missing")
	assert_true(CompetitionProjectionKorea.applies("KL1"), "K1 does not read Asian bands")
	assert_false(CompetitionProjectionKorea.applies("KL2"), "K2 reads Asian bands")
	assert_eq(CompetitionProjectionKorea.ordinal(12), "12TH", "12th reads a wrong suffix")
	assert_eq(CompetitionProjectionKorea.ordinal(22), "22ND", "22nd reads a wrong suffix")


func _pool(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for i in range(20):
		out.append({"id": "p%d" % i, "ovr": rng.randi_range(50, 90),
			"position": str(SPOTS[i % SPOTS.size()]),
			"nationality": str(NATIONS[rng.randi_range(0, NATIONS.size() - 1)])})
	return out


func _sheet(competition_id: String, stage: String, foreign: int, keeper: bool) -> Dictionary:
	var named: Array = []
	for i in range(18 - foreign):
		named.append({"nationality": "South Korea", "position": "CM"})
	for i in range(foreign):
		named.append({"nationality": "Brazil", "position": "GK" if keeper and i == 0 else "ST"})
	return {"club_id": "club", "competition_id": competition_id, "stage": stage,
		"home": 18 - foreign, "named": named}


func _played() -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played' "
		+ "AND competition_id IN ('KL1', 'KL2');").get("n", 0))


func _ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("id", "")))
	return out
