extends GdToolsTest

const VIEWPORTS := [Vector2(1600, 900), Vector2(390, 844)]


func test_the_transfer_hub_paints_a_pipelines_lane() -> void:
	var sheet := LeagueTransferSheet.new()
	var view := {"windows": [], "news": [], "free_agents": [], "movers": [],
		"pipelines": [{"hub_id": "ENG-MCI1", "label": "CITY FOOTBALL GROUP", "clubs": 5,
			"hub_abbr": "MCI", "partners": "GIR · PAL"}],
		"corridors": [{"from_country": "BRA", "to_country": "POR", "deals": 14, "fee": 68000000}]}
	for vp in VIEWPORTS:
		var ids: Array = []
		var captions: Array = []
		for item in sheet.layout(vp, view):
			ids.append(str(item.get("id", "")))
			if str(item.get("kind", "")) == "caption":
				captions.append(str(item.get("label", "")))
		assert_true(captions.has("PIPELINES  ·  NETWORKS & CORRIDORS"),
			"the pipelines lane is missing at %s" % vp)
		assert_true(ids.has("club:ENG-MCI1"), "the network row does not open its hub at %s" % vp)
	var empty := {"windows": [], "news": [], "free_agents": [], "movers": []}
	for item in sheet.layout(VIEWPORTS[0], empty):
		assert_ne(str(item.get("label", "")), "PIPELINES  ·  NETWORKS & CORRIDORS",
			"an empty pipelines lane kept its heading")


func test_first_option_badges_the_bid_and_the_news() -> void:
	var note := MarketWarView.bid_note({"fee": 10, "first_option": true}, true, "", 0)
	assert_eq(note, "LEAD · FIRST OPTION", "the war view lost the FIRST OPTION badge")
	assert_eq(MarketWarView.bid_note({"fee": 10}, true, "", 0), "LEAD", "a plain bid grew a badge")
	var line: Dictionary = MarketWarView.timeline([{"kind": "first_option", "bidder_id": ""}])[0]
	assert_eq(str(line["label"]), "FIRST OPTION", "the war timeline printed a raw event kind")
	assert_eq(LeagueInterestNewsCopy.stage_line("bid_raised", "first_option", {}, "Benfica", ""),
		"FIRST OPTION — Benfica matched the lead", "the news stage lost FIRST OPTION")
	assert_eq(LeagueInterestNewsCopy.outcome_line("bid_raised", "first_option", {}),
		"FIRST OPTION · matched", "the news outcome lost FIRST OPTION")
	assert_eq(LeagueInterestNewsCopy.outcome_line("bid_raised", "", {}), "Bid raised",
		"a plain raise changed copy")
