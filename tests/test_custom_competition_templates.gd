extends GdToolsTest


var ctx: Dictionary = {}


func before_all() -> void:
	ctx = CustomCompetitionSchema.context({"custom_clubs": {}})


func _ok(comp: Dictionary, label: String) -> Dictionary:
	var checked := CustomCompetitionSchema.validate(comp, "", ctx)
	assert_true(checked["ok"], "%s: %s" % [label, str(checked["errors"])])
	return checked


func test_every_playable_competition_templates_to_a_valid_draft() -> void:
	var rows := CustomCompetitionTemplates.templates(ctx)
	assert_gt(rows.size(), 80)
	for row in rows:
		var comp := CustomCompetitionTemplates.from_competition(str(row["id"]),
			CustomCompetitionTemplates.STANDALONE, 7, ctx)
		assert_eq(str(comp["kind"]), str(row["kind"]))
		_ok(comp, str(row["id"]))


func test_a_replace_tier_template_keeps_boundaries_and_continental_places() -> void:
	var comp := CustomCompetitionTemplates.from_competition("CH",
		{"mode": "replace_tier", "replaces": "CH"}, 0, ctx)
	_ok(comp, "CH replace")
	assert_gt(int(comp["rules"]["promotion_places"]), 0)
	assert_gt(int(comp["rules"]["relegation_places"]), 0)
	var alone := CustomCompetitionTemplates.from_competition("CH",
		CustomCompetitionTemplates.STANDALONE, 0, ctx)
	assert_eq(int(alone["rules"]["promotion_places"]), 0)
	assert_eq(int(alone["rules"]["relegation_places"]), 0)


func test_unknown_or_continental_competitions_give_no_template() -> void:
	assert_true(CustomCompetitionTemplates.from_competition("NOPE").is_empty())
	assert_true(CustomCompetitionTemplates.from_competition("UCL", {}, 0, ctx).is_empty())


func test_templates_are_deterministic_apart_from_the_new_id() -> void:
	var a := CustomCompetitionTemplates.from_competition("FAC", {"mode": "standalone"}, 3, ctx)
	var b := CustomCompetitionTemplates.from_competition("FAC", {"mode": "standalone"}, 3, ctx)
	assert_ne(str(a["id"]), str(b["id"]))
	b["id"] = a["id"]
	assert_eq(CustomCompetitionSchema.fingerprint(a), CustomCompetitionSchema.fingerprint(b))


func test_blank_drafts_of_every_kind_validate() -> void:
	for kind in CustomCompetitionSchema.KINDS:
		var comp := CustomCompetitionDefaults.blank(str(kind), 11)
		_ok(comp, str(kind))
		for slot in comp["participants"]:
			assert_eq(str(slot["kind"]), "inline_club")


func test_inline_clubs_are_deterministic_and_valid() -> void:
	var a := CustomCompetitionDefaults.inline_club("giant", 42, "ESP", "Costa Azul")
	var b := CustomCompetitionDefaults.inline_club("giant", 42, "ESP", "Costa Azul")
	var c := CustomCompetitionDefaults.inline_club("giant", 43, "ESP", "Costa Azul")
	assert_eq(CustomClubSchema.fingerprint(a), CustomClubSchema.fingerprint(b))
	assert_ne(str(a["id"]), str(c["id"]))
	assert_true(CustomClubSchema.is_uuid(str(a["id"])))
	assert_true(CustomClubSchema.validate(a)["ok"])
	assert_eq(str(a["stature"]), "giant")
	assert_eq(str(CustomCompetitionDefaults.inline_club("modest", 5)["identity"]["name"]),
		"Club 5")


func test_codes_and_nations_fall_back_cleanly() -> void:
	assert_eq(CustomCompetitionDefaults.code_of("a"), "AXX".substr(0, 2))
	assert_eq(CustomCompetitionDefaults.code_of("Premier League 2"), "PREMI")
	assert_eq(CustomCompetitionDefaults.nation_of("Spain"), "ESP")
	assert_eq(CustomCompetitionDefaults.nation_of("Atlantis"), CustomClubDefaults.NATION)


func test_short_pools_are_topped_up_with_generated_clubs() -> void:
	var thin := ctx.duplicate()
	var catalogue: Dictionary = (ctx["catalogue"] as Dictionary).duplicate()
	catalogue["stubs"] = {}
	thin["catalogue"] = catalogue
	var cup := CustomCompetitionTemplates.from_competition("FAC",
		CustomCompetitionTemplates.STANDALONE, 2, thin)
	var checked := CustomCompetitionSchema.validate(cup, "", thin)
	assert_true(checked["ok"], str(checked["errors"]))
	assert_eq((cup["participants"] as Array).size(), 8)
	var lonely: Dictionary = catalogue.duplicate()
	lonely["chains"] = {}
	thin["catalogue"] = lonely
	var final_cup := CustomCompetitionTemplates.from_competition("CS",
		CustomCompetitionTemplates.STANDALONE, 2, thin)
	checked = CustomCompetitionSchema.validate(final_cup, "", thin)
	assert_true(checked["ok"], str(checked["errors"]))
	assert_eq(str(final_cup["entrant_sources"][0]["kind"]), "explicit_clubs")
