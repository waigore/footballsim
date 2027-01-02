extends GdToolsTest

const DESKTOP := Vector2(1600, 900)

const EXPECTED_ROLES := [&"hero", &"display", &"headline", &"title", &"section",
	&"subhead", &"lead", &"body", &"meta", &"label", &"caption"]

const EXPECTED_BASE := {
	&"hero": 38, &"display": 34, &"headline": 30, &"title": 22, &"section": 20,
	&"subhead": 17, &"lead": 15, &"body": 13, &"meta": 12, &"label": 11,
	&"caption": 10,
}


func test_the_closed_role_set_is_exactly_the_eleven_roles() -> void:
	assert_eq(UiTypography.ROLES.size(), 11, "the role set changed size")
	for i in range(EXPECTED_ROLES.size()):
		assert_eq(UiTypography.ROLES[i], EXPECTED_ROLES[i],
			"role %d is not %s" % [i, EXPECTED_ROLES[i]])
	for role in EXPECTED_ROLES:
		assert_true(UiTypography.has_role(role), "%s is not a known role" % role)
	assert_false(UiTypography.has_role(&"bogus"), "an unknown role was accepted")


func test_the_theme_defines_all_eleven_role_types() -> void:
	var theme := UiTheme.theme()
	assert_not_null(theme, "the Theme resource is null")
	assert_eq(UiTheme.roles().size(), 11, "the Theme role list changed")
	for role in EXPECTED_ROLES:
		var type_name: StringName = UiTypography.TYPE_OF[role]
		assert_true(theme.has_font_size(&"font_size", type_name),
			"the Theme is missing %s" % type_name)
		assert_true(theme.has_font(&"font", type_name),
			"the Theme is missing the font for %s" % type_name)
		assert_eq(UiTypography.base_size(role), int(EXPECTED_BASE[role]),
			"role %s base size drifted" % role)


func test_the_fallback_mirror_matches_the_theme() -> void:
	for role in EXPECTED_ROLES:
		assert_eq(int(UiTypography.FALLBACK_BASE[role]), UiTypography.base_size(role),
			"the fallback mirror disagrees with the Theme for %s" % role)
		assert_eq(UiTypography.font(role), UiTheme.font(UiTypography.TYPE_OF[role]),
			"the role font disagrees with the Theme for %s" % role)
	assert_eq(UiTypography.font(&"hero"), UiTheme.bold(), "bold roles lost the bold font")
	assert_eq(UiTypography.font(&"body"), UiTheme.medium(), "medium roles lost the medium font")


func test_chrome_resolution_follows_the_density_floor() -> void:
	var cases := [
		[1.0, 10, Vector2i(13, 10)],
		[2.0, 16, Vector2i(19, 16)],
		[2.5, 20, Vector2i(23, 20)],
	]
	for raw in cases:
		var row: Array = raw
		var density := float(row[0])
		TestTypographyProbe.sync(density)
		assert_eq(UiTypography.size(&"caption"), int(row[1]),
			"the floor moved at density %s" % str(density))
		for role in EXPECTED_ROLES:
			assert_eq(UiTypography.size(role),
				maxi(int(EXPECTED_BASE[role]), int(row[1])),
				"role %s resolved wrong at density %s" % [role, str(density)])
		assert_eq(UiTypography.pair(&"body", &"caption"), row[2],
			"the body/caption pair is wrong at density %s" % str(density))
	TestTypographyProbe.sync(1.0)


func test_hud_resolution_uses_the_hud_layer_scale() -> void:
	TestTypographyProbe.sync_layers(2.0, 1.0)
	assert_eq(UiTypography.size(&"caption"), 16, "the chrome floor moved with the HUD scale")
	assert_eq(UiTypography.hud_size(&"caption"), 20, "the HUD floor ignored the layer scale")
	assert_eq(UiTypography.size(&"caption"), 16, "chrome caption used the HUD floor")
	assert_eq(UiTypography.hud_size(&"caption"), 20, "HUD caption used the chrome floor")
	assert_eq(UiTypography.hud_pair(&"body", &"caption"), Vector2i(23, 20),
		"the HUD body/caption pair is wrong")
	assert_eq(UiTypography.MIN_STEP, 3, "the pair step moved")
	TestTypographyProbe.sync(1.0)


func test_the_pair_keeps_the_minimum_step() -> void:
	TestTypographyProbe.sync(2.0)
	var stepped := UiTypography.pair(&"body", &"caption")
	assert_gte(stepped.x, stepped.y + UiTypography.MIN_STEP,
		"the pair lost its step")
	assert_gte(stepped.y, UiTypography.size(&"caption"), "the secondary fell under the floor")
	TestTypographyProbe.sync(1.0)


func test_unknown_roles_resolve_to_the_caption_without_crashing() -> void:
	TestTypographyProbe.sync(1.0)
	expect_push_error("UiTypography: unknown role 'bogus'")
	expect_push_error("UiTypography: unknown role 'bogus'")
	assert_eq(UiTypography.size(&"bogus"), UiTypography.size(&"caption"),
		"an unknown role did not resolve to caption")
	assert_eq(UiTypography.font(&"bogus"), UiTypography.font(&"caption"),
		"an unknown role lost the caption font")


func test_apply_stamps_the_role_and_resolved_size() -> void:
	TestTypographyProbe.sync(2.0)
	var leaf := Label.new()
	var px: int = UiTypography.apply(leaf, &"body")
	assert_eq(px, UiTypography.size(&"body"), "apply returned the wrong size")
	assert_eq(leaf.get_theme_font_size(&"font_size"), px, "apply did not set the size")
	assert_eq(leaf.get_meta(&"typography_role"), &"body", "apply did not stamp the role")
	assert_eq(leaf.theme_type_variation, UiTypography.TYPE_OF[&"body"],
		"apply did not set the role variation")
	leaf.free()
	TestTypographyProbe.sync(1.0)


func test_apply_pair_stamps_both_sides_with_the_step() -> void:
	TestTypographyProbe.sync(2.0)
	var primary := Label.new()
	var secondary := Label.new()
	var sizes: Vector2i = UiTypography.apply_pair(primary, secondary, &"body", &"caption")
	assert_eq(sizes, UiTypography.pair(&"body", &"caption"), "apply_pair returned the wrong sizes")
	assert_eq(primary.get_theme_font_size(&"font_size"), sizes.x, "primary lost its size")
	assert_eq(secondary.get_theme_font_size(&"font_size"), sizes.y, "secondary lost its size")
	assert_eq(primary.get_meta(&"typography_pair_id"), secondary.get_meta(&"typography_pair_id"),
		"the pair halves point at different ids")
	assert_eq(primary.get_meta(&"typography_pair_side"), &"primary", "primary side stamp wrong")
	assert_eq(secondary.get_meta(&"typography_pair_side"), &"secondary", "secondary side stamp wrong")
	primary.free()
	secondary.free()
	TestTypographyProbe.sync(1.0)


func test_the_audit_is_silent_when_switched_off_and_dedupes_when_on() -> void:
	UiTypography.set_audit(false)
	UiTypography.clear_records()
	UiTypography.record(&"chrome", &"body", 13, Rect2(0, 0, 10, 10))
	assert_eq(UiTypography.records().size(), 0, "audit off still recorded a sample")
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	var r := Rect2(0, 0, 10, 10)
	UiTypography.record(&"chrome", &"body", 13, r)
	UiTypography.record(&"chrome", &"body", 13, r)
	UiTypography.record(&"hud", &"body", 13, r)
	assert_eq(UiTypography.records().size(), 2, "audit did not dedupe identical records")
	UiTypography.set_audit(false)
	UiTypography.clear_records()


func _root_with_pair() -> Control:
	var root := Control.new()
	root.theme = UiTheme.theme()
	root.size = Vector2(400, 120)
	add_child(root)
	var primary := Label.new()
	primary.text = "Primary line"
	primary.position = Vector2(12, 12)
	primary.size = Vector2(300, 24)
	root.add_child(primary)
	var secondary := Label.new()
	secondary.text = "Secondary line"
	secondary.position = Vector2(12, 52)
	secondary.size = Vector2(300, 24)
	root.add_child(secondary)
	UiTypography.apply_pair(primary, secondary, &"body", &"caption")
	return root


func test_the_control_audit_passes_a_role_based_pair() -> void:
	UiRobotAudit.reset_typography_exempt_for_tests()
	TestTypographyProbe.sync(1.0)
	var root := _root_with_pair()
	var findings: Array = UiRobotAudit.check_typography("synthetic-typography", root)
	assert_eq(findings.size(), 0, "a valid pair was flagged: %s" % str(findings))
	root.free()


func test_the_control_and_record_audits_pass_a_paired_row_at_2x_retina() -> void:
	UiRobotAudit.reset_typography_exempt_for_tests()
	TestTypographyProbe.sync(2.0)
	var root := _root_with_pair()
	var findings: Array = UiRobotAudit.check_typography("synthetic-typography-2x", root)
	assert_eq(findings.size(), 0, "a valid 2x pair was flagged: %s" % str(findings))
	var sizes: Vector2i = UiTypography.pair(&"body", &"caption")
	assert_true(UiTypography.allowed_sizes().has(sizes.x),
		"the 2x pair size %d is missing from the allowed set" % sizes.x)
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	UiTypography.record(&"chrome", &"body", sizes.x, Rect2(10, 10, 120, 30))
	UiTypography.record(&"chrome", &"caption", sizes.y, Rect2(10, 50, 120, 30))
	var records: Array = UiRobotAudit.check_typography_records("synthetic-2x-records",
		Rect2(0, 0, 400, 200), &"chrome")
	assert_eq(records.size(), 0, "a valid 2x pair record was flagged: %s" % str(records))
	UiTypography.clear_records()
	UiTypography.set_audit(false)
	root.free()
	TestTypographyProbe.sync(1.0)


func test_the_control_audit_catches_a_raw_size_and_missing_role() -> void:
	UiRobotAudit.reset_typography_exempt_for_tests()
	TestTypographyProbe.sync(1.0)
	var root := Control.new()
	root.theme = UiTheme.theme()
	root.size = Vector2(300, 80)
	add_child(root)
	var leaf := Label.new()
	leaf.text = "micro"
	leaf.position = Vector2(8, 8)
	leaf.size = Vector2(200, 20)
	leaf.add_theme_font_size_override(&"font_size", 5)
	root.add_child(leaf)
	var findings: Array = UiRobotAudit.check_typography("synthetic-bad", root)
	var rules: Array = []
	for f in findings:
		rules.append(str((f as Dictionary).get("rule", "")))
	assert_true(rules.has("typography_size"), "a raw size was not caught")
	assert_true(rules.has("typography_role"), "a missing role was not caught")
	root.free()


func test_the_control_audit_exempts_logo_art_text() -> void:
	UiRobotAudit.reset_typography_exempt_for_tests()
	TestTypographyProbe.sync(2.0)
	var root := Control.new()
	root.theme = UiTheme.theme()
	root.size = Vector2(300, 120)
	add_child(root)
	var logo := VectorLogo.new()
	logo.size = Vector2(64, 64)
	root.add_child(logo)
	var art := Label.new()
	art.name = "Text6"
	art.text = "AFC"
	art.position = Vector2(8, 8)
	art.size = Vector2(48, 16)
	art.add_theme_font_size_override(&"font_size", 11)
	logo.add_child(art)
	var findings: Array = UiRobotAudit.check_typography("synthetic-logo-art", root)
	assert_eq(findings.size(), 0, "logo art text was flagged: %s" % str(findings))
	var metrics: Array = UiRobotAudit.check_font_metrics("synthetic-logo-art", root)
	assert_eq(metrics.size(), 0,
		"logo art text was flagged by font metrics: %s" % str(metrics))
	root.free()
	TestTypographyProbe.sync(1.0)


func test_the_record_audit_checks_sizes_roles_and_bounds() -> void:
	UiRobotAudit.reset_typography_exempt_for_tests()
	TestTypographyProbe.sync_layers(1.0, 1.0)
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	UiTypography.record(&"hud", &"hero", 38, Rect2(10, 10, 80, 30))
	var ok: Array = UiRobotAudit.check_typography_records("synthetic-hud", Rect2(0, 0, 400, 200), &"hud")
	assert_eq(ok.size(), 0, "a valid HUD record was flagged: %s" % str(ok))
	UiTypography.clear_records()
	var missing: Array = UiRobotAudit.check_typography_records("match-hud-synthetic",
		Rect2(0, 0, 400, 200), &"hud")
	assert_eq(str((missing[0] as Dictionary).get("rule", "")), "typography_hud_missing",
		"empty HUD records were not reported")
	UiTypography.clear_records()
	UiTypography.record(&"hud", &"bogus", 10, Rect2(-40, -40, 10, 10))
	var bad: Array = UiRobotAudit.check_typography_records("synthetic-hud2",
		Rect2(0, 0, 400, 200), &"hud")
	var rules: Array = []
	for f in bad:
		rules.append(str((f as Dictionary).get("rule", "")))
	assert_true(rules.has("typography_unknown_role"), "an unknown role record was not caught")
	assert_true(rules.has("typography_hud_clipped"), "an off-screen HUD record was not caught")
	UiTypography.set_audit(false)
	UiTypography.clear_records()
	TestTypographyProbe.sync(1.0)


func test_a_missing_theme_falls_back_to_the_mirrored_sizes() -> void:
	UiTheme.use_path_for_tests("res://ui/themes/absent.tres")
	var sizes: Dictionary = {}
	for role in EXPECTED_ROLES:
		sizes[role] = UiTypography.base_size(role)
	var bold_font: Font = UiTypography.font(&"hero")
	var medium_font: Font = UiTypography.font(&"body")
	UiTheme.reset_for_tests()
	assert_eq(sizes, EXPECTED_BASE, "a missing Theme lost the mirrored role sizes")
	assert_null(bold_font, "a bold role invented a font without a Theme")
	assert_null(medium_font, "a medium role invented a font without a Theme")


func test_resolve_picks_the_layer_for_roles_and_floors_legacy_sizes() -> void:
	TestTypographyProbe.sync_layers(2.0, 1.0)
	assert_eq(UiTypography.resolve(&"caption"), 16, "a chrome role ignored the chrome floor")
	assert_eq(UiTypography.resolve("caption", &"hud"), 20, "a HUD role ignored the HUD floor")
	assert_eq(UiTypography.resolve(8), 16, "a legacy size fell under the chrome floor")
	assert_eq(UiTypography.role_at(16), &"lead", "the chrome lookup missed the shared floor role")
	assert_eq(UiTypography.role_at(20, true), &"section", "the HUD lookup missed the floor role")
	assert_eq(UiTypography.role_at(38), &"hero", "the hero size lost its role")
	assert_eq(UiTypography.role_at(99), &"", "an off-scale size claimed a role")
	TestTypographyProbe.sync(1.0)


func test_apply_tolerates_missing_controls() -> void:
	TestTypographyProbe.sync(1.0)
	assert_eq(UiTypography.apply(null, &"body"), 0, "apply sized a missing control")
	var secondary := Label.new()
	var sizes: Vector2i = UiTypography.apply_pair(null, secondary, &"body", &"caption")
	assert_eq(sizes, Vector2i(13, 10), "a half pair lost its sizes")
	assert_eq(secondary.get_meta(&"typography_pair_id"), 0, "a half pair invented a pair id")
	assert_eq(secondary.get_theme_font_size(&"font_size"), 10, "the lone secondary lost its size")
	secondary.free()


func test_unknown_roles_emit_audit_telemetry_and_apply_pair_falls_back() -> void:
	TestTypographyProbe.sync(1.0)
	UiRobotAudit.reset_typography_exempt_for_tests()
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	expect_push_error("UiTypography: unknown role 'bogus'")
	UiTypography.size(&"bogus")
	var recs: Array = UiTypography.records()
	assert_eq(recs.size(), 1, "unknown role did not record audit telemetry")
	assert_eq(StringName((recs[0] as Dictionary).get("role", &"")), &"bogus",
		"unknown role telemetry lost the role")
	var findings: Array = UiRobotAudit.check_typography_records("synthetic-unknown",
		Rect2(0, 0, 400, 200), &"chrome")
	var rules: Array = []
	for f in findings:
		rules.append(str((f as Dictionary).get("rule", "")))
	assert_true(rules.has("typography_unknown_role"), "unknown telemetry was not reported")
	UiTypography.clear_records()
	UiTypography.set_audit(false)
	var primary := Label.new()
	var secondary := Label.new()
	expect_push_error("UiTypography: unknown role 'bogus'")
	expect_push_error("UiTypography: unknown role 'nope'")
	var sizes: Vector2i = UiTypography.apply_pair(primary, secondary, &"bogus", &"nope")
	assert_eq(sizes, UiTypography.pair(&"caption", &"caption"),
		"apply_pair did not fall back to caption for unknown roles")
	assert_eq(primary.get_meta(&"typography_role"), &"caption",
		"apply_pair did not stamp the fallback role")
	assert_eq(secondary.get_meta(&"typography_role"), &"caption",
		"apply_pair did not stamp the secondary fallback role")
	primary.free()
	secondary.free()
	UiTypography.clear_records()
