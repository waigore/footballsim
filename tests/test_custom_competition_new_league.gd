extends GdToolsTest


const EXAMPLE := "res://data/custom_competition_example.json"
const CLUB := "res://data/custom_club_example.json"


const NL_SEED := 2420

var nl_docs := {}
var nl_first_id := ""
var nl_child_id := ""
var nl_replacement_id := ""
var nl_replacement_two_id := ""
var nl_standalone_id := ""
var nl_cup_id := ""


func _nl_write(doc: Dictionary) -> String:
	var written := CustomCompetitionStore.write(doc)
	assert_true(written["ok"], "%s did not write: %s" % [
		str((doc.get("identity", {}) as Dictionary).get("name", "")), str(written.get("errors", []))])
	return str(doc["id"])


func before_all() -> void:
	TestCustomCompetitionFixture.setup()
	_nl_seed()


func after_all() -> void:
	TestCustomCompetitionFixture.teardown()


func _nl_wizard() -> Dictionary:
	return {"floors": LeagueFloors.default_floors(), "replacements": [], "customs": []}


func _nl_seed() -> void:
	CustomClubStore.write(JSON.parse_string(FileAccess.get_file_as_string(CLUB)))
	_nl_write(JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE)))
	var first := CustomCompetitionDefaults.blank("league", NL_SEED, "England")
	first["identity"]["name"] = "Sunday Premier"
	first["identity"]["short"] = "Sunday Premier"
	first["identity"]["code"] = "SUN"
	first["link"] = {"mode": "attach_below", "parent": "NL"}
	first["rules"]["promotion_places"] = 4
	nl_first_id = _nl_write(first)
	var child := CustomCompetitionDefaults.blank("league", NL_SEED + 1, "England")
	child["identity"]["name"] = "Sunday Division One"
	child["identity"]["short"] = "Sunday One"
	child["identity"]["code"] = "SD1"
	child["link"] = {"mode": "attach_below", "parent": CustomCompetitionSetup.ref_for(nl_first_id)}
	nl_child_id = _nl_write(child)
	var replacement := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, NL_SEED + 2)
	replacement["id"] = CustomClubSchema.new_uuid()
	replacement["identity"]["name"] = "Serie B Custom"
	replacement["identity"]["short"] = "Serie B Custom"
	replacement["identity"]["code"] = "SBC"
	nl_replacement_id = _nl_write(replacement)
	var replacement_two := replacement.duplicate(true)
	replacement_two["id"] = CustomClubSchema.new_uuid()
	replacement_two["identity"]["name"] = "Serie B Rival"
	replacement_two["identity"]["short"] = "Serie B Rival"
	replacement_two["identity"]["code"] = "SBR"
	nl_replacement_two_id = _nl_write(replacement_two)
	var standalone := CustomCompetitionTemplates.from_competition("PL",
		{"mode": "standalone"}, NL_SEED + 3)
	standalone["id"] = CustomClubSchema.new_uuid()
	standalone["identity"]["name"] = "Premier Select"
	standalone["identity"]["short"] = "Premier Select"
	standalone["identity"]["code"] = "PLS"
	nl_standalone_id = _nl_write(standalone)
	var league := CustomCompetitionDefaults.blank("league", NL_SEED + 4, "England")
	var league_id := _nl_write(league)
	var cup := CustomCompetitionDefaults.blank("cup", NL_SEED + 5, "England")
	cup["id"] = CustomClubSchema.new_uuid()
	cup["identity"]["name"] = "Sunday Cup"
	cup["identity"]["short"] = "Sunday Cup"
	cup["identity"]["code"] = "SCP"
	cup["participants"] = []
	cup["entrant_sources"] = [{"round": str((((cup["rules"] as Dictionary)["rounds"] as Array)[0] as Dictionary)["id"]),
		"kind": "all_of_league", "competitions": [CustomCompetitionSetup.ref_for(league_id)]}]
	nl_cup_id = _nl_write(cup)
	nl_docs = CustomCompetitionSetup.library()


func _nl_item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func test_new_league_clean_state_keeps_the_legacy_floor_payload() -> void:
	var wizard := _nl_wizard()
	var floors := {"England": "PL", "Spain": "LL2", "Italy": "SA"}
	var expected := LeagueFloors.floor_set(floors)
	assert_eq(CustomCompetitionSetup.build_competitions(floors, [], []), expected)
	assert_true(CustomCompetitionState.set_floor(wizard, "England", "PL"))
	assert_eq(CustomCompetitionSetup.build_competitions(
		wizard["floors"], wizard["replacements"], wizard["customs"], nl_docs),
		LeagueFloors.floor_set(wizard["floors"]))


func test_new_league_attached_leagues_extend_the_floor_selector_and_chain() -> void:
	var wizard := _nl_wizard()
	var options := CustomCompetitionSetup.floor_options("England", nl_docs)
	var ref := CustomCompetitionSetup.ref_for(nl_first_id)
	assert_eq(str(_nl_item(options, ref).get("label", "")), "SUNDAY PREMIER · 6 LEAGUES",
		str(options))
	var child_ref := CustomCompetitionSetup.ref_for(nl_child_id)
	assert_eq(str(_nl_item(options, child_ref).get("label", "")), "SUNDAY ONE · 7 LEAGUES",
		str(options))
	wizard["floors"] = {"England": child_ref}
	CustomCompetitionState.reconcile(wizard, nl_docs)
	assert_eq(CustomCompetitionSetup.build_competitions(
		wizard["floors"], wizard["replacements"], wizard["customs"], nl_docs),
		["PL", "CH", "L1", "L2", "NL", ref, child_ref],
		"custom-to-custom floor did not cascade the full pyramid")


func test_new_league_replacement_toggle_keeps_one_replacement() -> void:
	var wizard := _nl_wizard()
	wizard["floors"] = {"Italy": "SA"}
	var ref := CustomCompetitionSetup.ref_for(nl_replacement_id)
	var other := CustomCompetitionSetup.ref_for(nl_replacement_two_id)
	assert_true(CustomCompetitionState.toggle_replacement(wizard, nl_replacement_id, nl_docs))
	assert_eq(str((wizard["floors"] as Dictionary)["Italy"]), "SB",
		"replacement did not raise the floor to its target tier")
	assert_eq(CustomCompetitionSetup.build_competitions(
		wizard["floors"], wizard["replacements"], wizard["customs"], nl_docs),
		["SA", ref], "replacement did not take Serie B's slot")
	assert_true(CustomCompetitionState.toggle_replacement(wizard, nl_replacement_two_id, nl_docs))
	assert_eq(wizard["replacements"], [other], "two replacements shared one target tier")
	var comps := CustomCompetitionSetup.build_competitions(
		wizard["floors"], wizard["replacements"], wizard["customs"], nl_docs)
	assert_eq(comps, ["SA", other],
		"the second replacement did not replace the first cleanly")
	assert_true(CustomCompetitionState.toggle_replacement(wizard, nl_replacement_two_id, nl_docs))
	assert_eq(CustomCompetitionSetup.build_competitions(
		wizard["floors"], wizard["replacements"], wizard["customs"], nl_docs),
		["SA", "SB"], "turning a replacement off did not restore the shipped tier")


func test_new_league_custom_section_cascades_missing_leagues() -> void:
	var wizard := _nl_wizard()
	wizard["floors"] = {"England": "PL"}
	assert_true(CustomCompetitionState.toggle_custom(wizard, nl_cup_id, nl_docs))
	assert_true((wizard["customs"] as Array).has(CustomCompetitionSetup.ref_for(nl_cup_id)),
		"the cup was not selected: %s" % str(wizard["customs"]))
	var source: Dictionary = (nl_docs[nl_cup_id]["entrant_sources"] as Array)[0]
	var league_ref := CustomCompetitionSetup.ref_for(
		str((source["competitions"] as Array)[0]).trim_prefix("custom:"))
	assert_true((wizard["customs"] as Array).has(league_ref),
		"the required league was not cascaded: %s" % str(wizard["customs"]))
	var checked := CustomCompetitionSetup.review(wizard["floors"], wizard["replacements"],
		wizard["customs"], nl_docs)
	assert_true(bool(checked.get("ok", false)), str(checked.get("errors", [])))
	var section := LeagueWizardCustoms.entries(nl_docs, CustomCompetitionSetup.offers(nl_docs),
		CustomCompetitionSetup.refs(wizard["replacements"]),
		CustomCompetitionSetup.refs(wizard["customs"]))
	assert_true(not _nl_item(section, "wcustom:" + nl_cup_id).is_empty(),
		"cup missing from section")
	assert_true(not _nl_item(section, "wcustom:" + CustomCompetitionSetup.raw_id(league_ref)).is_empty(),
		"cascaded league missing from section")


func test_new_league_review_warnings_follow_the_link_kind() -> void:
	var wizard := _nl_wizard()
	var example_id := str(JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))["id"])
	var attached_ref := CustomCompetitionSetup.ref_for(example_id)
	wizard["floors"] = {"England": attached_ref, "Scotland": "SL2"}
	CustomCompetitionState.reconcile(wizard, nl_docs)
	var clash := CustomCompetitionSetup.review(wizard["floors"], wizard["replacements"],
		wizard["customs"], nl_docs)
	assert_false(bool(clash.get("ok", false)), "an active claim passed review")
	assert_true(str(clash.get("error", "")).contains("still active"), str(clash.get("error", "")))
	var clean := _nl_wizard()
	clean["floors"] = {"England": "PL"}
	clean["customs"] = [CustomCompetitionSetup.ref_for(nl_standalone_id)]
	CustomCompetitionState.reconcile(clean, nl_docs)
	var mild := CustomCompetitionSetup.review(clean["floors"], clean["replacements"],
		clean["customs"], nl_docs)
	assert_true(bool(mild.get("ok", false)), str(mild.get("errors", [])))
	var joined := " ".join(PackedStringArray((mild.get("warnings", []) as Array).map(
		func(row): return str(row))))
	assert_true(joined.contains("pile up") or joined.contains("fixtures"), joined)
	var laid_view := {"floors": clean["floors"], "replacements": clean["replacements"],
		"customs": clean["customs"]}
	LeagueWizardCustoms.decorate(null, laid_view)
	var laid := LeagueWizardCustoms.layout(laid_view, 24.0, 24.0, 352.0, true)
	var inline: Array = []
	for raw in (laid["items"] as Array):
		if str((raw as Dictionary).get("kind", "")) == "inline":
			inline.append(str((raw as Dictionary).get("label", "")))
	assert_false(inline.is_empty(), "standalone warnings were not laid out inline")


func test_new_league_placement_hides_installed_participants_and_exposes_slots() -> void:
	var example_id := str(JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))["id"])
	var ref := CustomCompetitionSetup.ref_for(example_id)
	var hidden := CustomCompetitionSlotList.participant_custom_clubs([ref], nl_docs)
	var club := str(JSON.parse_string(FileAccess.get_file_as_string(CLUB))["id"])
	assert_true(hidden.has(club), "the installed custom club was not listed")
	var slots := CustomCompetitionSlotList.placement_slots([ref], ["NL"])
	assert_false(slots.is_empty(), "the custom league exposed no active slots")
	var inline: Dictionary = nl_docs[example_id]["participants"][1]
	var bound_id := str((inline as Dictionary).get("club_id", ""))
	var found := {}
	for raw in slots:
		if str((raw as Dictionary).get("id", "")) == bound_id:
			found = raw
	assert_eq(str(found.get("competition_id", "")), ref,
		"a claimed custom club did not show its custom league slot")


func test_new_league_standalone_can_create_without_builtins() -> void:
	var league := CustomCompetitionDefaults.blank("league", NL_SEED + 6, "England")
	var id := _nl_write(league)
	nl_docs = CustomCompetitionSetup.library()
	var wizard := {"floors": {"England": ""}, "replacements": [], "customs": [id]}
	CustomCompetitionState.reconcile(wizard, nl_docs)
	var comps := CustomCompetitionSetup.build_competitions(
		wizard["floors"], wizard["replacements"], wizard["customs"], nl_docs)
	assert_eq(comps, [CustomCompetitionSetup.ref_for(id)])
	var season = TestCustomCompetitionFixture._create("Custom Only", [], false, [], [], comps)
	assert_not_null(season, "the custom-only save was not created")
	if season != null:
		assert_eq(season.save.actives, [CustomCompetitionSetup.ref_for(id)])
		season.close()
