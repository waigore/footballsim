extends GdToolsTest


const EPS := 0.002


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


func _rect_color(parent: Control, node_name: String) -> Color:
	var child := parent.get_node_or_null(node_name)
	if child is ColorRect:
		return (child as ColorRect).color
	return Color(0, 0, 0, 0)


func test_all_seeded_clubs_meet_palette_bounds_and_envelope_counts() -> void:
	var repo := WikiModel.repo()
	var rows := PLDatabase.rows("SELECT id FROM club ORDER BY id;")
	assert_eq(rows.size(), 2387, "expected 2,387 seeded clubs")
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
		assert_true(bar.get_luminance() >= UiTokens.WIKI_BAR_LOW - EPS
			and bar.get_luminance() <= UiTokens.WIKI_BAR_HIGH + EPS, "bar lum %s" % str(cid))
		assert_true(ink.get_luminance() >= UiTokens.WIKI_INK_LOW - EPS
			and ink.get_luminance() <= UiTokens.WIKI_INK_HIGH + EPS, "ink lum %s" % str(cid))
		assert_true(sec.get_luminance() >= UiTokens.WIKI_SECONDARY_LOW - EPS
			and sec.get_luminance() <= UiTokens.WIKI_SECONDARY_HIGH + EPS, "sec lum %s" % str(cid))
		assert_true(act.get_luminance() >= UiTokens.WIKI_ACTIVE_LOW - EPS
			and act.get_luminance() <= UiTokens.WIKI_ACTIVE_HIGH + EPS, "act lum %s" % str(cid))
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


func test_neutral_fallback_for_empty_and_transparent() -> void:
	var n := WikiClubPalette.neutral()
	assert_false(bool(n["themed"]))
	assert_eq(n["bar"], UiTokens.C_GOLD)
	assert_eq(n["ink"], UiTokens.C_GOLD)
	assert_eq(n["wash"], UiTokens.C_BG)
	assert_eq(n["surface"], UiTokens.C_PANEL)
	assert_eq(n["secondary"], UiTokens.C_PANEL_LIGHT)
	assert_eq(n["active"], UiTokens.C_GOLD)
	assert_eq(WikiClubPalette.from_club({}), n)
	assert_eq(WikiClubPalette.from_club({"color": Color(1, 0, 0, 0)}), n)
	assert_eq(WikiClubPalette.from_club({"color": ""}), n)


func test_page_payloads_carry_expected_palette_and_card_flags() -> void:
	var team_page := WikiTeam.page("ENG-ARS1")
	var team_pal: Dictionary = team_page.get("palette", {})
	assert_true(bool(team_pal.get("themed", false)), "WikiTeam should be themed")
	var card_blocks := 0
	for block in team_page["blocks"]:
		if str((block as Dictionary).get("k", "")) == "kv" and bool((block as Dictionary).get("card", false)):
			card_blocks += 1
	assert_eq(card_blocks, 1, "WikiTeam should mark exactly one summary kv block as card")
	var league_page := WikiLeague.page()
	assert_false(bool((league_page.get("palette", {}) as Dictionary).get("themed", true)),
		"WikiLeague should be neutral")
	var cup_page := WikiCup.page("ENG-FAC")
	assert_false(bool((cup_page.get("palette", {}) as Dictionary).get("themed", true)),
		"WikiCup should be neutral")
	var mgr_page := WikiManager.page("ENG-ARS1")
	assert_true(bool((mgr_page.get("palette", {}) as Dictionary).get("themed", false)),
		"WikiManager fallback should be themed")


func test_themed_wiki_row_paints_card_section_bar_and_door() -> void:
	var pal := WikiClubPalette.from_club(WikiModel.repo().club("ENG-ARS1"))
	var kv := WikiRow.new()
	add_child(kv)
	kv.size = Vector2(640.0, 34.0)
	kv.show_row({"k": "kv", "items": [["POSITION", "1", true], ["WON", "8", false]],
		"cols": 2, "card": true, "card_first": true, "card_last": true}, false, pal)
	assert_eq(_rect_color(kv, "CardBg"), pal["surface"], "card surface")
	assert_eq(_rect_color(kv, "CardTop"), pal["bar"], "card top bar")
	kv.queue_free()
	var sec := WikiRow.new()
	add_child(sec)
	sec.size = Vector2(640.0, 30.0)
	sec.show_row({"k": "section", "text": "TACTICAL PROFILE"}, false, pal)
	assert_eq(_rect_color(sec, "Accent"), pal["ink"], "section tick ink")
	sec.queue_free()
	var bar := WikiRow.new()
	add_child(bar)
	bar.size = Vector2(640.0, 24.0)
	bar.show_row({"k": "bar", "label": "PRESS", "value": 0.7}, false, pal)
	assert_eq(_rect_color(bar, "Fill"), pal["bar"], "bar fill")
	bar.queue_free()
	var neutral_sec := WikiRow.new()
	add_child(neutral_sec)
	neutral_sec.size = Vector2(640.0, 30.0)
	neutral_sec.show_row({"k": "section", "text": "LEAGUE TABLE"}, false)
	assert_eq(_rect_color(neutral_sec, "Accent"), UiTheme.color(&"gold"),
		"2-arg show_row keeps neutral gold")
	neutral_sec.queue_free()
