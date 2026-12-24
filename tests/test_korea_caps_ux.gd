extends GdToolsTest


const HOME := {"id": "KOR-ULS1", "name": "Ulsan HD"}
const AWAY := {"id": "KOR-SEO1", "name": "FC Seoul"}
const SECOND := {"id": "KOR-SFC1", "name": "Suwon FC"}


func test_the_pre_match_card_counts_foreign_starters_against_the_k_league_cap() -> void:
	var xi := [{"nationality": "Brazil"}, {"nationality": "South Korea"},
		{"nationality": "Japan"}]
	var line := PreMatchModel.cap_notice("KL1", HOME, AWAY, xi, [{"nationality": "South Korea"}])
	assert_eq(line, "Foreign cap 5 per matchday squad, foreign goalkeepers count — "
		+ "Ulsan HD start 2, FC Seoul start 0.")
	assert_true(PreMatchModel.cap_notice("KL2", HOME, AWAY, [], []).begins_with("Foreign cap 4 "),
		"K League 2 lost its cap of four")
	assert_eq(PreMatchModel.cap_notice("KL1", HOME, AWAY, xi, [], MarketKorea.CROSS_STAGE),
		"Promotion-relegation foreign cap 4 for both sides — Ulsan HD start 2, FC Seoul start 0.")
	assert_eq(PreMatchModel.cap_notice("KORC", HOME, SECOND, xi, []),
		"Korea Cup foreign cap follows each club's league — Ulsan HD max 5 · 2 start, "
		+ "Suwon FC max 4 · 0 start.")
	assert_eq(PreMatchModel.cap_notice("KORC", {"id": "KOR-GHE1", "name": "Gimhae FC 2008"},
		{"id": "KOR-YON1", "name": "Yongin FC"}, [], []), "",
		"the Korea Cup stubs drew a foreign cap")
	assert_eq(PreMatchModel.cap_notice("PL", HOME, AWAY, xi, []), "")


func test_the_encyclopedia_reads_the_korean_foreign_rules() -> void:
	var lines := WikiRegistration.korea_lines({"competition_id": "KL2", "non_eu": 3})
	assert_eq(lines.size(), 3, "the Korean registration block is incomplete")
	assert_eq(lines[0], ["MATCHDAY", "MAX 4 FOREIGN · FOREIGN GOALKEEPERS ALLOWED · CUP MAX 4",
		false])
	assert_eq(lines[1], ["FOREIGN", "3 · NO REGISTRATION LIMIT", false])
	assert_eq(lines[2], ["PLAY-OFFS", "PROMOTION-RELEGATION · MAX 4 FOREIGN BOTH SIDES", false])
	assert_true(str(WikiRegistration.korea_lines({"competition_id": "KL1"})[0][1])
		.begins_with("MAX 5 FOREIGN"), "K League 1 lost its cap of five")
	assert_eq(WikiRegistration.korea_lines({"competition_id": "PL"}), [])
