extends GdToolsTest


const CACHE_DIR := "cache_vector_logo"


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	LogoRenderer.clear_cache()


func after_all() -> void:
	LogoRenderer.clear_cache()
	PLDatabase.reset()


func test_geometry_primitives() -> void:
	assert_eq(LogoGeometry.circle(0.5, 0.5, 0.4, 24).size(), 24)
	assert_eq(LogoGeometry.ellipse(0.5, 0.5, 0.4, 0.25, 15.0, 20).size(), 20)
	assert_eq(LogoGeometry.arc(0.5, 0.5, 0.3, 0.0, 180.0, 12).size(), 13)
	assert_eq(LogoGeometry.star(0.5, 0.5, 0.4, 0.2, 5).size(), 10)
	assert_eq(LogoGeometry.cubic_bezier(Vector2.ZERO, Vector2(0.2, 0.8), Vector2(0.8, 0.8), Vector2.ONE, 8).size(), 9)
	for kind in ["classic", "modern", "rounded", "diamond"]:
		var outer := LogoGeometry.shield(kind, 0.0)
		var inner := LogoGeometry.shield(kind, 0.08)
		assert_gt(outer.size(), 3)
		assert_eq(inner.size(), outer.size())
	for pat in ["halves", "stripes", "hoops", "sash", "chevron"]:
		assert_gt(LogoGeometry.band_polys(pat).size(), 0)
	assert_eq(LogoGeometry.band_polys("solid").size(), 0)
	var scaled := LogoGeometry.scale_points([Vector2(0.0, 0.0), [1.0, 1.0]], Vector2(120.0, 80.0))
	assert_eq(scaled.size(), 2)
	assert_eq(scaled[0], Vector2(20.0, 0.0))
	assert_eq(scaled[1], Vector2(100.0, 80.0))
	assert_eq(LogoGeometry.arc_text_layers("A B", 0.5, 0.5, 0.3, -120.0, -60.0, 0.07, "#ffffff").size(), 2)
	assert_eq(LogoGeometry.arc_text_layers("", 0.5, 0.5, 0.3, -120.0, -60.0, 0.07, "#ffffff").size(), 0)


func test_arsenal_and_man_utd_bespoke_samples() -> void:
	assert_true(LogoRegistry.has_bespoke_club("ENG-ARS1"))
	assert_true(LogoRegistry.has_bespoke_club("ENG-MUN1"))
	assert_false(LogoRegistry.has_bespoke_club("ENG-UNKNOWN"))
	assert_false(LogoRegistry.has_bespoke_competition("PL"))
	assert_true(ClubLogosEngSamples.club_spec("ENG-UNKNOWN").is_empty())

	var ars := LogoRegistry.club_spec("ENG-ARS1")
	assert_true(bool(ars.get("bespoke", false)))
	assert_eq(str(ars.get("id", "")), "ENG-ARS1")
	assert_gt((ars.get("layers", []) as Array).size(), 15)

	var mun := LogoRegistry.club_spec("ENG-MUN1")
	assert_true(bool(mun.get("bespoke", false)))
	assert_eq(str(mun.get("id", "")), "ENG-MUN1")
	assert_gt((mun.get("layers", []) as Array).size(), 20)


func test_fallback_determinism_and_clash_handling() -> void:
	var club_data := {"abbr": "TST", "color": "#ffffff", "shorts": "#ffffff"}
	var a := LogoFallback.club_spec("TEST-CLUB-1", club_data)
	var b := LogoFallback.club_spec("TEST-CLUB-1", club_data)
	assert_false(bool(a.get("bespoke", true)))
	assert_eq((a.get("layers", []) as Array).size(), (b.get("layers", []) as Array).size())
	var league_a := LogoFallback.competition_spec("TEST-LG", {"name": "Test League", "short_name": "TEST LEAGUE"})
	var cup_a := LogoFallback.competition_spec("TEST-CUP", {"name": "Test Cup", "short_name": "TEST CUP"})
	assert_gt((league_a.get("layers", []) as Array).size(), 4)
	assert_gt((cup_a.get("layers", []) as Array).size(), 5)


func test_vector_logo_component_modes_and_caching() -> void:
	LogoRenderer.clear_cache()
	var host := Control.new()
	add_child(host)
	var logo := VectorLogo.new()
	assert_eq(logo.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	logo.size = Vector2(96.0, 96.0)
	host.add_child(logo)

	logo.show_club("ENG-ARS1")
	assert_true(bool(logo.current_spec().get("bespoke", false)))
	assert_gt(logo.stage().get_child_count(), 15)
	assert_eq(LogoRenderer.cache_size(), 1)
	var ss := logo.supersample_size(Vector2(96.0, 96.0))
	assert_true(ss.x >= 384 and ss.x <= 512)

	logo.show_club("ENG-MUN1")
	assert_true(bool(logo.current_spec().get("bespoke", false)))
	assert_gt(logo.stage().get_child_count(), 20)
	assert_eq(LogoRenderer.cache_size(), 2)

	logo.show_club("ENG-ARS1")
	assert_eq(LogoRenderer.cache_size(), 2)

	logo.size = Vector2(200.0, 200.0)
	logo.notification(Control.NOTIFICATION_RESIZED)
	assert_eq(LogoRenderer.cache_size(), 3)

	logo.show_competition("PL")
	assert_gt(logo.stage().get_child_count(), 4)

	logo.show_custom_competition({"id": "CUST-CUP", "name": "Super Cup", "short_name": "SUPER CUP"})
	assert_gt(logo.stage().get_child_count(), 5)

	logo.show_custom_club({
		"identity": {"abbr": "MYC"},
		"colours": {"primary": "#1d4ed8", "shorts": "#ffffff", "pattern": "stripes"},
	})
	assert_eq(logo.stage().get_child_count(), 1)
	assert_true(logo.stage().get_child(0) is CustomClubCrest)

	logo.show_spec({"id": "DIRECT", "kind": "club", "layers": [
		{"t": "poly", "pts": LogoGeometry.circle(0.5, 0.5, 0.4, 12), "fill": "#22c55e"},
	]})
	assert_eq(logo.stage().get_child_count(), 1)

	logo.clear()
	assert_eq(logo.stage().get_child_count(), 0)
	assert_true(logo.current_spec().is_empty())

	host.queue_free()


func test_all_seed_clubs_and_competitions_resolve() -> void:
	var club_rows := PLDatabase.rows(
		"SELECT id, abbr, short, color, color_dark, shorts FROM club;")
	assert_gt(club_rows.size(), 2000)
	for row_v in club_rows:
		var row: Dictionary = row_v
		var cid := str(row["id"])
		var spec := LogoRegistry.club_spec(cid, row)
		assert_eq(str(spec.get("id", "")), cid)
		assert_gt((spec.get("layers", []) as Array).size(), 2)

	var comp_rows := PLDatabase.rows(
		"SELECT id, name, short_name FROM competition;")
	assert_gt(comp_rows.size(), 100)
	for row_v in comp_rows:
		var row: Dictionary = row_v
		var comp_id := str(row["id"])
		var spec := LogoRegistry.competition_spec(comp_id, row)
		assert_eq(str(spec.get("id", "")), comp_id)
		assert_gt((spec.get("layers", []) as Array).size(), 2)
