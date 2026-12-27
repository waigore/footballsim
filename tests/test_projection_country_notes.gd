extends GdToolsTest


func test_turkey_notes_live_on_the_notes_owner() -> void:
	var tl1 := CompetitionProjectionDomestic.notes("TL1", {
		"playoff_format": "turkey_playoff"})
	assert_eq(tl1, [
		"TFF ART. 9 HEAD-TO-HEAD · NO DECIDER MATCH",
		"1. LIG · 3RD–7TH LADDER · FINAL AT ATATÜRK OLYMPIC STADIUM",
	], "the Turkish rules notes moved")
	assert_false(CompetitionProjectionNotes.notes("TSL", {}).has(
		"1. LIG · 3RD–7TH LADDER · FINAL AT ATATÜRK OLYMPIC STADIUM"),
		"the Super Lig claimed the 1. Lig ladder note")
	assert_true(CompetitionProjectionDomestic.notes("TSL", {}).has(
		"TFF ART. 9 HEAD-TO-HEAD · NO DECIDER MATCH"),
		"the Super Lig lost the TFF head-to-head note")


func test_norway_notes_live_on_the_notes_owner() -> void:
	var els := CompetitionProjectionDomestic.notes("ELS", {})
	assert_eq(els, [
		"NFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD",
		"CALENDAR-YEAR SEASON · MARCH TO NOVEMBER · ROLLS IN DECEMBER",
		"RELEGATION HANDS THE BOTTOM PLACES TO OBO",
	], "the Norwegian rules notes moved")
	var obo := CompetitionProjectionDomestic.notes("OBO", {
		"playoff_format": "norway_step_ladder"})
	assert_eq(obo.size(), 3, "the OBOS-ligaen step ladder note moved")
	assert_true(obo[2].contains("3RD–6TH STEP LADDER"), "the step ladder note lost its wording")
	assert_false(CompetitionProjectionNotes.notes("PL", {}).has(
		"NFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD"),
		"the Norwegian notes leaked into England")


func test_sweden_notes_live_on_the_notes_owner() -> void:
	var sup := CompetitionProjectionNotes.notes("SUP", {})
	assert_eq(sup.size(), 3, "the Superettan rules notes moved")
	assert_eq(sup[2], "SVFF HEMMAFOSTRADE · MATCHDAY SQUAD MIN 50% HOMEGROWN "
		+ "· MAX 9 NON-HOMEGROWN", "the SvFF homegrown note moved")
	var asv := CompetitionProjectionDomestic.notes("ASV", {
		"playoff_format": "sweden_playoff"})
	assert_eq(asv.size(), 6, "the Allsvenskan rules notes moved")
	assert_eq(asv[3], "ALLSVENSKAN 14TH PLAYS THE SUPERETTAN PLAY-OFF WINNER OVER TWO LEGS",
		"the Allsvenskan play-off line moved")
	assert_true(asv[4].begins_with("SUPERETTAN · 3RD V 4TH PRELIMINARY"),
		"the two-stage play-off note moved")
	assert_eq(asv[5], "RELEGATION HANDS THE BOTTOM PLACES TO SUP",
		"the Swedish bottom-tier note moved")
	assert_false(CompetitionProjectionNotes.notes("PL", {}).has(
		"SVFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD"),
		"the Swedish notes leaked into England")


func test_poland_notes_live_on_the_notes_owner() -> void:
	var pl1 := CompetitionProjectionDomestic.notes("PL1", {
		"playoff_format": "poland_pl1"})
	assert_eq(pl1, [
		"PZPN HEAD-TO-HEAD · NO DECIDER MATCH",
		"I LIGA · 3RD–6TH SINGLE-LEG PLAY-OFFS · HIGHER SEED HOSTS",
	], "the Polish rules notes moved")
	var eks := CompetitionProjectionNotes.notes("EKS", {})
	assert_eq(eks.size(), 2, "the Ekstraklasa notes moved")
	assert_eq(eks[0], "PZPN HEAD-TO-HEAD · NO DECIDER MATCH",
		"the Ekstraklasa head-to-head note moved")
	assert_false(eks.has("I LIGA · 3RD–6TH SINGLE-LEG PLAY-OFFS · HIGHER SEED HOSTS"),
		"the Ekstraklasa claimed the I liga ladder note")
	assert_false(CompetitionProjectionNotes.notes("PL", {}).has(
		"PZPN HEAD-TO-HEAD · NO DECIDER MATCH"),
		"the Polish notes leaked into England")


func test_scotland_notes_live_on_the_notes_owner() -> void:
	var sl2 := CompetitionProjectionDomestic.notes("SL2", {
		"playoff_format": "scottish_playoff"})
	assert_eq(sl2.size(), 4, "the League Two rules notes moved")
	var sl1 := CompetitionProjectionDomestic.notes("SL1", {})
	assert_eq(sl1.size(), 3, "the League One lower play-off notes moved")
	assert_false(sl1.has("SPFL PLAY-OFF LADDER · 2ND–4TH · FINAL VS PREMIERSHIP 11TH"),
		"the League One claimed the Premiership ladder note")
	var spl := CompetitionProjectionNotes.notes("SPL", {})
	assert_eq(spl, ["RELEGATION HANDS THE BOTTOM PLACES TO SCH"],
		"the Premiership gained lower-tier notes")
	assert_false(CompetitionProjectionNotes.notes("PL", {}).has(
		"SPFL LEAGUE TWO · CLOSED FLOOR OF 1"),
		"the Scottish notes leaked into England")


func test_denmark_notes_live_on_the_notes_owner() -> void:
	assert_eq(CompetitionProjectionDomestic.notes("DSL", {}), [
		"6/6 FULL-POINTS SPLIT AFTER M22",
		"2 RELEGATED TO DSL2",
	], "the Danish split notes moved")
	assert_false(CompetitionProjectionNotes.notes("PL", {}).has(
		"6/6 FULL-POINTS SPLIT AFTER M22"),
		"the Danish notes leaked into England")


func test_switzerland_notes_live_on_the_swiss_projection() -> void:
	var ssl := SwissProjection.rule_notes("SSL", {
		"split_after": 33, "playoff_format": "swiss_barrage"})
	assert_eq(ssl.size(), 8, "the Super League rules notes moved")
	assert_true(ssl.has("SWISS CUP · 64 CLUBS · NO SUPER CUP"),
		"the Swiss Cup note moved")
	var scl := SwissProjection.rule_notes("SCL", {})
	assert_eq(scl.size(), 3, "the Challenge League rules notes moved")
	assert_true(scl.has("10TH READS RELEGATED · CLOSED FLOOR OF 1 · NO LOWER LEAGUE SWAP"),
		"the Challenge League floor note moved")
	assert_eq(SwissProjection.rule_notes("PL", {}), [],
		"the Swiss notes leaked into England")


func test_israel_notes_live_on_the_israeli_projection() -> void:
	var ipl := IsraeliProjection.rule_notes("IPL", {"split_after": 26})
	assert_eq(ipl.size(), 5, "the Ligat Ha'Al rules notes moved")
	assert_true(ipl.has("6/8 FULL-POINTS SPLIT AFTER M26"),
		"the Ligat Ha'Al split note moved")
	assert_true(ipl.has("ISRAEL STATE CUP · 64 CLUBS · ISRAEL SUPER CUP"),
		"the Israeli cup notes moved")
	var il2 := IsraeliProjection.rule_notes("IL2", {"split_after": 30})
	assert_eq(il2.size(), 5, "the Liga Leumit rules notes moved")
	assert_true(il2.has("8/8 FULL-POINTS SPLIT AFTER M30"),
		"the Liga Leumit split note moved")
	assert_eq(IsraeliProjection.rule_notes("PL", {}), [],
		"the Israeli notes leaked into England")


func test_the_domestic_composition_keeps_its_note_order() -> void:
	var out := CompetitionProjectionDomestic.notes("PL", {
		"promotion_skip_gap": 5, "closed": true,
		"season_start": "2026-08-14",
		"winter_break": {"from": "2026-12-20", "to": "2027-02-12"},
	})
	assert_eq(out.size(), 4, "the Premier League note order changed: %s" % str(out))
	assert_true(str(out[0]).begins_with("SERIE B · A 5-POINT GAP SKIPS THE PLAY-OFFS"),
		"the format note left its slot")
	assert_true(str(out[1]).begins_with("WINTER BREAK · "), "the winter break note moved")
	assert_eq(str(out[2]), "CLOSED LEAGUE · NO PROMOTION OR RELEGATION",
		"the closed note moved")
	assert_eq(str(out[3]), "RELEGATION HANDS THE BOTTOM PLACES TO CH",
		"the bottom-tier note moved")
	assert_eq(CompetitionProjectionDomestic.notes("PL", {}),
		["RELEGATION HANDS THE BOTTOM PLACES TO CH"],
		"an unarmed Premier League gained a country note")


func test_the_format_and_bottom_tier_notes_keep_every_branch() -> void:
	var format_notes := CompetitionProjectionDomestic.notes("PL", {
		"period_rounds": "1-4", "promedio_years": 3, "groups": 2,
		"permanence_places": 1,
	})
	assert_eq(format_notes.slice(0, 4), [
		"EERSTE DIVISIE · FOUR PERIOD TITLES SETTLE THE PLAY-OFF FIELD",
		"PRIMERA DIVISIÓN · ANNUAL TABLE PLUS 3-YEAR PROMEDIO",
		"GROUPED TIER · WHAT-IF MOVES THE CLUB INSIDE ITS OWN GROUP",
		"LL4 · 13TH-PLACED CLUBS INTO A FIVE-GROUP PERMANENCE PLAY-OUT",
	], "the format notes lost a branch or order")
	assert_eq(CompetitionProjectionDomestic.notes("ZZ", {}), [],
		"a non-pyramid target gained a bottom-tier note")
