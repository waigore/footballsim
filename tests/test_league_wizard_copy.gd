extends GdToolsTest


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func test_wizard_banner_caption_and_full_only_guidance_copy() -> void:
	assert_eq(LeagueStartSheet.banner_text(Vector2(1600, 900)),
		"Selected leagues run in Full detail. All other leagues, cups and " \
			+ "continental comps run in Fast Sim.", "the wide banner copy drifted")
	assert_eq(LeagueStartSheet.banner_text(Vector2(400, 820)),
		"Unselected leagues, cups and continental comps run in Fast Sim.",
		"the narrow banner copy drifted")
	assert_eq(LeaguePicker.label(
		{"nation": "England", "label": "Premier League", "full_only": true}),
		"England · Premier League (FULL)", "the Full-only picker label drifted")
	assert_eq(LeaguePicker.label(
		{"nation": "Spain", "label": "La Liga", "detail": "fast"}),
		"Spain · La Liga · FAST", "the Fast picker label drifted")
	assert_true(LeaguePlaceSheet.GUIDANCE.begins_with("Custom clubs can only be placed"),
		"the placement guidance lost its Full-only rule")
	assert_true(LeagueSetupSheet.AGENCY.contains("Full detail"),
		"the teams of interest note lost its agency line")


func test_region_and_continental_rows_read_full_and_fast_states() -> void:
	var floors := {"England": "PL"}
	assert_eq(LeagueWizardRegions.summary(floors, ["England", "Spain"],
		{"id": "UEFA"}, "europe", true), "1/2 FULL · UEFA FULL",
		"the region summary lost its detail states")
	assert_eq(LeagueWizardRegions.summary(floors, ["England", "Spain"],
		{"id": "UEFA"}, "europe", false), "1/2 FULL · UEFA FAST",
		"an unchecked continental summary did not read FAST")
	assert_eq(LeagueWizardRegions.summary({}, ["Brazil"],
		{"id": "CONMEBOL"}, "south_america", false), "0/1 FULL · CONMEBOL FAST",
		"a Fast region summary lost its continental state")
	var wide: Array = LeagueWizardNations.layout(
		{"floors": floors, "uefa": true}, 24.0, 80.0, 1232.0, false)["items"]
	var uefa := _item(wide, "wuefa")
	assert_eq(str(uefa.get("sub", "")), "FULL · UCL · UEL · UECL · untick for Fast Sim",
		"the checked continental row lost its state copy")
	assert_eq(str(_item(wide, "wafc").get("reason", "")),
		"FAST SIM · PICK A FULL NATION FOR FULL",
		"the disabled continental row lost its Fast Sim reason")
	var phone: Array = LeagueWizardNations.layout(
		{"floors": floors, "uefa": true}, 24.0, 80.0, 342.0, true)["items"]
	assert_eq(str(_item(phone, "wuefa").get("sub", "")), "FULL · UCL · UEL · UECL",
		"the compact continental row lost its codes")
	assert_eq(str(_item(phone, "wafc").get("reason", "")), "FAST SIM",
		"the compact disabled continental row lost its Fast Sim reason")
	var cups_items: Array = LeagueWizardNations.layout(
		{"floors": floors, "cups_off": ["Spain"]}, 24.0, 80.0, 1232.0, false)["items"]
	assert_eq(str(_item(cups_items, "wcups:Spain").get("reason", "")), "FAST SIM",
		"an unticked cups row did not explain Fast Sim")
	assert_eq(str(_item(cups_items, "wcups:Germany").get("reason", "")), "FAST SIM",
		"a Fast-sim nation's cups row did not say FAST SIM")
	assert_eq(str(_item(cups_items, "wcups:England").get("reason", "")), "",
		"a Full nation's ticked cups row kept a Fast Sim reason")
