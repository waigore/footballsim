extends GdToolsTest


var attached_id := ""
var attached_ref := ""
var standalone_id := ""
var replace_id := ""
var rival_id := ""
var cup_id := ""
var club_id := ""
var screens: Array = []


class FakeState:
	extends RefCounted
	var wizard := {}


class FakeScreen:
	extends RefCounted
	var state := FakeState.new()
	var refreshed := 0

	func refresh() -> void:
		refreshed += 1


func before_all() -> void:
	TestCustomCompetitionFixture.setup()
	attached_id = str(TestCustomCompetitionFixture.example["id"])
	attached_ref = CustomCompetitionSchema.ref_for(attached_id)
	club_id = str((JSON.parse_string(FileAccess.get_file_as_string(
		TestCustomCompetitionFixture.CLUB)) as Dictionary)["id"])
	standalone_id = _write_standalone()
	replace_id = _write_replacement("Serie B Custom", "SBC", 900)
	rival_id = _write_replacement("Serie B Rival", "SBR", 950)
	cup_id = _write_cup()


func after_all() -> void:
	for raw in screens:
		if not is_instance_valid(raw):
			continue
		var screen: Control = raw
		if screen.season != null:
			screen.season.close()
		screen.queue_free()
	screens.clear()
	LeagueSaveBoot.close()
	TestCustomCompetitionFixture.teardown()


func _write_standalone() -> String:
	var doc: Dictionary = TestCustomCompetitionFixture.example.duplicate(true)
	doc["id"] = CustomClubSchema.new_uuid()
	doc["identity"]["name"] = "City League"
	doc["identity"]["short"] = "City League"
	doc["identity"]["code"] = "CTY"
	doc["link"] = {"mode": "standalone"}
	doc["rules"]["promotion_places"] = 0
	doc["rules"]["relegation_places"] = 0
	var slots: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 6;"):
		slots.append({"kind": "existing_club", "club_id": str(row["id"]), "claim": false})
	doc["participants"] = slots
	var written := CustomCompetitionStore.write(doc)
	assert_true(bool(written.get("ok", false)), "the standalone file did not write: %s"
		% str(written.get("errors", [])))
	return str(doc["id"])


func _write_replacement(name: String, code: String, seed: int) -> String:
	var rep := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, seed)
	rep["id"] = CustomClubSchema.new_uuid()
	rep["identity"]["name"] = name
	rep["identity"]["short"] = name
	rep["identity"]["code"] = code
	var written := CustomCompetitionStore.write(rep)
	assert_true(bool(written.get("ok", false)), "the replacement file did not write: %s"
		% str(written.get("errors", [])))
	return str(rep["id"])


func _write_cup() -> String:
	var cup := CustomCompetitionDefaults.blank("cup", 700, "England")
	cup["id"] = CustomClubSchema.new_uuid()
	cup["identity"]["name"] = "Border Shield"
	cup["identity"]["code"] = "BSH"
	var round := str(((cup["rules"]["rounds"] as Array)[0] as Dictionary)["id"])
	cup["participants"] = []
	cup["entrant_sources"] = [{"round": round, "kind": "all_of_league",
		"competitions": [attached_ref]},
		{"round": round, "kind": "top_n_of_league", "competition": "NL", "n": 2}]
	var written := CustomCompetitionStore.write(cup)
	assert_true(bool(written.get("ok", false)), "the cup file did not write: %s"
		% str(written.get("errors", [])))
	return str(cup["id"])


func _fake(floors: Dictionary = {}, selected: Array = []) -> FakeScreen:
	var screen := FakeScreen.new()
	screen.state.wizard = {"floors": floors, "custom_selected": selected}
	return screen


func _row(rows: Array, uuid: String) -> Dictionary:
	for raw in rows:
		if str((raw as Dictionary).get("uuid", "")) == uuid:
			return raw
	return {}


func test_docs_list_every_saved_competition_by_id() -> void:
	var docs := LeagueWizardCustom.docs()
	for id in [attached_id, standalone_id, replace_id, rival_id, cup_id]:
		assert_true(docs.has(id), "the library lost %s" % id)
	assert_false(LeagueWizardCustom.context(docs).is_empty(), "the link context was empty")


func test_attached_league_extends_its_country_floor() -> void:
	var choices := LeagueWizardCustom.floor_choices("England")
	var found := {}
	for raw in choices:
		if str((raw as Dictionary).get("id", "")) == attached_ref:
			found = raw
	assert_false(found.is_empty(), "the attached league did not extend England's floors")
	assert_eq(str(found["label"]),
		"6 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE, BORDER LEAGUE",
		"the floor label did not list the shipped pyramid then the custom chain")
	for raw in LeagueWizardCustom.floor_choices("Italy"):
		assert_ne(str((raw as Dictionary).get("id", "")), attached_ref,
			"the attached league leaked into another country")
	assert_eq(LeagueWizardCustom.floor_label("England", attached_ref),
		"6 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE, BORDER LEAGUE",
		"the chosen floor label did not read the custom league")
	assert_eq(LeagueWizardCustom.floor_label("England", "NL"),
		LeagueFloors.floor_label("England", "NL"), "a shipped floor label changed")
	assert_eq(LeagueWizardCustom.floor_label("England", "custom:gone"),
		"1 LEAGUE · CUSTOM:GONE", "a missing custom floor did not fall back to its id")


func test_floor_at_reads_the_open_country_options() -> void:
	var screen := _fake()
	screen.state.wizard["floor_open"] = "England"
	var choices := LeagueWizardCustom.floor_choices("England")
	var last := choices.size() - 1
	assert_eq(LeagueWizardCustom.floor_at(screen, last),
		str((choices[last] as Dictionary)["id"]), "floor_at missed the last option")
	assert_eq(LeagueWizardCustom.floor_at(screen, -1), "", "a negative index picked a floor")
	assert_eq(LeagueWizardCustom.floor_at(screen, choices.size()), "",
		"an index past the end picked a floor")


func test_a_custom_floor_selects_its_chain_and_anchor() -> void:
	var wizard := {"floors": {"England": attached_ref}}
	assert_eq(LeagueWizardCustom.selected_ids(wizard), [attached_id],
		"the custom floor did not select its league")
	assert_eq(LeagueWizardCustom.selected_refs(wizard), [attached_ref],
		"the selected refs lost the custom prefix")
	var comps := LeagueWizardCustom.competitions_for(wizard, wizard["floors"])
	for cid in ["PL", "CH", "L1", "L2", "NL", attached_ref]:
		assert_true(comps.has(cid), "the custom floor lost %s: %s" % [cid, str(comps)])


func test_standalone_toggle_adds_and_removes_the_league() -> void:
	var screen := _fake({"England": "PL"})
	LeagueWizardCustom.toggle_custom(screen, standalone_id)
	assert_eq(screen.state.wizard["custom_selected"], [standalone_id],
		"the standalone league was not selected")
	assert_true((screen.state.wizard["competitions"] as Array).has(
		CustomCompetitionSchema.ref_for(standalone_id)), "the standalone league was not active")
	assert_eq(screen.refreshed, 1, "the toggle did not refresh the screen")
	LeagueWizardCustom.toggle_custom(screen, standalone_id)
	assert_eq(screen.state.wizard["custom_selected"], [],
		"the second tap did not clear the standalone league")
	LeagueWizardCustom.toggle_custom(screen, "custom:unknown")
	assert_eq(screen.refreshed, 2, "an unknown competition refreshed the screen")


func test_a_replacement_claims_its_tier_once() -> void:
	var screen := _fake({"England": "PL"})
	LeagueWizardCustom.toggle_custom(screen, replace_id)
	var wizard: Dictionary = screen.state.wizard
	assert_eq(wizard["custom_selected"], [replace_id], "the replacement was not selected")
	assert_eq(str((wizard["floors"] as Dictionary).get("Italy", "")), "SB",
		"the replacement did not open its target tier")
	var comps: Array = wizard["competitions"]
	assert_false(comps.has("SB"), "the replaced tier stayed active")
	assert_true(comps.has("SA") and comps.has(CustomCompetitionSchema.ref_for(replace_id)),
		"the replacement lost its pyramid: %s" % str(comps))
	var rows := LeagueWizardCustom.rows(wizard)
	var rival := _row(rows, rival_id)
	assert_true(bool(rival.get("disabled", false)), "a second replacement stayed selectable")
	assert_eq(str(rival.get("reason", "")), "TIER ALREADY REPLACED")
	assert_true(str(rival.get("id", "")).begins_with("wcustom_replace:"),
		"a replacement row used the plain toggle id")
	assert_true(str(rival.get("label", "")).begins_with("REPLACE "),
		"a replacement row did not name its target")
	LeagueWizardCustom.toggle_custom(screen, rival_id)
	assert_eq(wizard["custom_selected"], [replace_id], "a second replacement claimed the tier")
	assert_eq(str(wizard["custom_notice"]), "SB IS ALREADY REPLACED")
	LeagueWizardCustom.toggle_custom(screen, replace_id)
	assert_eq(wizard["custom_selected"], [], "the replacement did not clear on a second tap")


func test_a_cup_cascades_its_league_dependency() -> void:
	var screen := _fake({"England": "PL"})
	LeagueWizardCustom.toggle_custom(screen, cup_id)
	var wizard: Dictionary = screen.state.wizard
	assert_eq(str((wizard["floors"] as Dictionary).get("England", "")), attached_ref,
		"the cup did not cascade its attached league onto the floor")
	var ids := LeagueWizardCustom.selected_ids(wizard)
	assert_true(ids.has(cup_id) and ids.has(attached_id),
		"the cup cascade lost a competition: %s" % str(ids))
	var comps: Array = wizard["competitions"]
	assert_true(comps.has(CustomCompetitionSchema.ref_for(cup_id)) and comps.has(attached_ref),
		"the cup cascade did not activate both: %s" % str(comps))
	assert_eq(LeagueWizardCustom.participant_custom_clubs(wizard), [club_id],
		"the attached league's custom club was not reported")


func test_required_refs_read_every_entrant_source_kind() -> void:
	var doc := {"entrant_sources": [
		{"kind": "all_of_league", "competitions": ["PL", "CH"]},
		{"kind": "top_n_of_league", "competition": "L1"},
		{"kind": "tier_range", "country": "England", "from": 1, "to": 2},
		{"kind": "cup_winner", "competition": "FAC", "fallback": {"competition": "L2"}},
		"junk",
	]}
	assert_eq(LeagueWizardCustomUi.required_refs(doc), ["PL", "CH", "L1", "FAC", "L2"],
		"the entrant sources were not flattened once each")
	assert_eq(LeagueWizardCustomUi.required_refs({}), [], "an empty doc required something")


func test_rows_skip_attached_leagues_and_flag_dual_membership() -> void:
	var wizard := {"floors": {"England": "PL"}, "custom_selected": [standalone_id]}
	var rows := LeagueWizardCustom.rows(wizard)
	assert_true(_row(rows, attached_id).is_empty(), "an attached league became a section row")
	var standalone := _row(rows, standalone_id)
	assert_true(bool(standalone.get("selected", false)), "the standalone row was not selected")
	assert_eq(str(standalone.get("label", "")), "CITY LEAGUE · LEAGUE")
	assert_eq(str(standalone.get("warning", "")), "DUAL MEMBERSHIP — FIXTURES MAY PILE UP",
		"a standalone league of active clubs did not warn")
	assert_eq(str(_row(rows, cup_id).get("warning", "")), "", "a cup raised a league warning")
	var warnings := LeagueWizardCustom.warnings(wizard)
	assert_eq(warnings.size(), 1, "the warnings list did not match the selection")
	assert_eq(str((warnings[0] as Dictionary)["id"]), standalone_id)


func test_claiming_an_active_club_warns() -> void:
	var quiet := {"floors": {"England": attached_ref}}
	assert_eq(LeagueWizardCustom.warnings(quiet), [],
		"a claim of clubs outside the save warned")
	var options := LeagueFloors.floor_choices("Scotland")
	var deepest := str((options[options.size() - 1] as Dictionary)["id"])
	var wizard := {"floors": {"England": attached_ref, "Scotland": deepest}}
	var warnings := LeagueWizardCustom.warnings(wizard)
	assert_eq(warnings.size(), 1, "the claim did not warn once: %s" % str(warnings))
	assert_true(str((warnings[0] as Dictionary)["text"]).begins_with("CLAIMS AN ACTIVE CLUB"),
		"the claim warning was not scoped to claims: %s" % str(warnings))


func test_docs_cache_sees_store_changes() -> void:
	var doc := CustomCompetitionDefaults.blank("league", 999, "England")
	doc["id"] = CustomClubSchema.new_uuid()
	doc["identity"]["name"] = "Cache Probe"
	doc["identity"]["short"] = "Cache Probe"
	doc["identity"]["code"] = "CCH"
	CustomCompetitionStore.write(doc)
	assert_true(LeagueWizardCustom.docs().has(str(doc["id"])),
		"the docs cache missed a newly written competition")
	CustomCompetitionStore.delete(str(doc["id"]))
	assert_false(LeagueWizardCustom.docs().has(str(doc["id"])),
		"the docs cache kept a deleted competition")


func test_competition_labels_read_custom_codes() -> void:
	assert_eq(LeagueWizardCustom.competition_label(attached_ref), "BDL",
		"the custom label did not use its code")
	assert_eq(LeagueWizardCustom.competition_label("custom:gone"), "CUSTOM:GONE",
		"a missing custom label did not fall back")
	assert_eq(LeagueWizardCustom.competition_label("PL"), LeagueFloors.competition_label("PL"),
		"a shipped label changed")


func test_place_slots_list_existing_and_inline_participants() -> void:
	var docs := LeagueWizardCustom.docs()
	var slots := LeagueWizardCustomUi.place_slots(docs, [standalone_id, attached_id, cup_id])
	var ids: Array = []
	for raw in slots:
		var row: Dictionary = raw
		ids.append(str(row["id"]))
		assert_true(str(row["competition_id"]).begins_with(CustomCompetitionSchema.CUSTOM_PREFIX),
			"a slot lost its custom competition")
	assert_eq(ids.size(), 11, "the slots did not list each participant once: %s" % str(ids))
	assert_true(ids.has("SCO-STE1"), "a claimed existing club was not a slot")
	var inline := CustomCompetitionDefaults.inline_club("modest", 1, "ENG", "Inline Rovers")
	var doc := {"kind": "league", "participants": [{"kind": "inline_club", "club": inline},
		{"kind": "inline_club", "club": {}}, "junk"]}
	var made := LeagueWizardCustomUi.place_slots({"x": doc}, ["x"])
	assert_eq(made.size(), 1, "the inline slot was not listed once")
	assert_eq(str((made[0] as Dictionary)["name"]), "Inline Rovers")


func test_hidden_note_counts_clubs() -> void:
	assert_eq(LeagueWizardCustomUi.hidden_note(0), "", "no hidden clubs wrote a note")
	assert_eq(LeagueWizardCustomUi.hidden_note(1),
		"1 CLUB HIDDEN — ALREADY IN A CUSTOM COMPETITION")
	assert_eq(LeagueWizardCustomUi.hidden_note(3),
		"3 CLUBS HIDDEN — ALREADY IN A CUSTOM COMPETITION")


func test_layout_draws_the_section_rows_warnings_and_notice() -> void:
	var empty := LeagueWizardCustomUi.layout({}, 0.0, 10.0, 300.0, false, 30.0, 40.0)
	assert_eq((empty["items"] as Array).size(), 0, "an empty library drew a section")
	assert_eq(float(empty["y"]), 10.0, "an empty library moved the cursor")
	var view := {"custom_rows": [
		{"id": "wcustom:a", "label": "A · LEAGUE", "selected": true, "warning": "CAREFUL"},
		{"id": "wcustom:b", "label": "B · CUP", "disabled": true, "reason": "NO"},
	], "custom_notice": "SB IS ALREADY REPLACED"}
	var out := LeagueWizardCustomUi.layout(view, 0.0, 0.0, 300.0, true, 30.0, 40.0)
	var items: Array = out["items"]
	assert_eq(str((items[0] as Dictionary)["label"]), LeagueWizardCustomUi.SECTION)
	assert_eq(items.size(), 5, "the section did not draw rows, warning and notice")
	assert_true(bool((items[1] as Dictionary)["selected"]), "the selected row lost its tick")
	assert_eq(str((items[2] as Dictionary)["label"]), "! CAREFUL")
	assert_eq(str((items[1] as Dictionary)["kind"]), "tick", "a custom row did not use a tick")
	assert_true(bool((items[3] as Dictionary)["disabled"]), "the disabled row became live")
	assert_eq(str((items[3] as Dictionary)["reason"]), "NO", "the disabled row lost its reason")
	assert_eq(str((items[4] as Dictionary)["label"]), "SB IS ALREADY REPLACED")
	assert_gt(float(out["y"]), 0.0, "the section did not advance the cursor")


func test_layout_shows_attached_warnings_and_dedupes_row_warnings() -> void:
	var view := {"custom_rows": [
		{"id": "wcustom:" + standalone_id, "label": "CITY LEAGUE · LEAGUE",
			"selected": true, "warning": "DUAL MEMBERSHIP — FIXTURES MAY PILE UP"},
	], "custom_warnings": [
		{"id": standalone_id, "text": "DUAL MEMBERSHIP — FIXTURES MAY PILE UP"},
		{"id": attached_id, "text": "CLAIMS AN ACTIVE CLUB — ARSENAL"},
	]}
	var out := LeagueWizardCustomUi.layout(view, 0.0, 0.0, 300.0, false, 30.0, 40.0)
	var labels: Array = []
	for raw in (out["items"] as Array):
		labels.append(str((raw as Dictionary).get("label", "")))
	assert_eq(labels.count("! DUAL MEMBERSHIP — FIXTURES MAY PILE UP"), 1,
		"a row warning was drawn twice: %s" % str(labels))
	assert_eq(labels.count("! CLAIMS AN ACTIVE CLUB — ARSENAL"), 1,
		"the attached league warning was not drawn: %s" % str(labels))
	var only := LeagueWizardCustomUi.layout({"custom_warnings": [
		{"id": attached_id, "text": "CLAIMS AN ACTIVE CLUB — ARSENAL"},
	]}, 0.0, 10.0, 300.0, true, 30.0, 40.0)
	var items: Array = only["items"]
	assert_eq(items.size(), 2, "a warning without rows did not draw the section and warning")
	assert_eq(str((items[0] as Dictionary)["label"]), "CUSTOM COMPETITIONS")
	assert_eq(str((items[1] as Dictionary)["label"]), "! CLAIMS AN ACTIVE CLUB — ARSENAL")
	assert_gt(float(only["y"]), 10.0, "the warning did not advance the cursor")


func test_floor_label_counts_nested_custom_tiers() -> void:
	var child := {"id": "child", "identity": {"name": "Sunday Two"},
		"link": {"mode": "attach_below", "parent": attached_ref}}
	var docs := LeagueWizardCustom.docs()
	docs["child"] = child
	assert_eq(LeagueWizardCustomUi.floor_label_for(child, "England", docs),
		"7 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE, BORDER LEAGUE, SUNDAY TWO",
		"a nested custom tier was not listed below the shipped pyramid and its parent")
	assert_eq(LeagueWizardCustomUi.floor_label_for({"id": "bare"}, "England", {}),
		"1 LEAGUE · BARE", "a nameless league did not fall back to its id")
	var code_only := {"id": "coded", "identity": {"code": "COD"},
		"link": {"mode": "attach_below", "parent": attached_ref}}
	var stated := docs.duplicate()
	stated["coded"] = code_only
	assert_eq(LeagueWizardCustomUi.floor_label_for(code_only, "England", stated),
		"7 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE, BORDER LEAGUE, COD",
		"a custom name did not fall back to its code")
	var unnamed := {"id": "blank", "link": {"mode": "attach_below", "parent": attached_ref}}
	stated["blank"] = unnamed
	assert_eq(LeagueWizardCustomUi.floor_label_for(unnamed, "England", stated),
		"7 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE, BORDER LEAGUE, BLANK",
		"a custom name did not fall back to its document id")


func test_placement_hides_participants_and_lists_custom_slots() -> void:
	var screen := TestCustomClubFixture.league_screen(self)
	screens.append(screen)
	screen.pages.open_wizard()
	var floors := LeagueFloors.floors_from(["PL"])
	floors["England"] = attached_ref
	screen.state.wizard["floors"] = floors
	screen.state.wizard["custom_selected"] = [standalone_id]
	screen.state.wizard["competitions"] = LeagueWizardCustom.competitions_for(
		screen.state.wizard, floors)
	screen.state.wizard["uefa"] = false
	screen.state.wizard["conmebol"] = false
	assert_true(LeaguePlaceDoors.divert(screen), "placement did not open")
	var view: Dictionary = screen.current_view()
	assert_eq(int(view["hidden"]), 1, "the participant custom club was not hidden")
	assert_true(str(view["hidden_note"]).contains("1 CLUB HIDDEN"), "the hidden note is missing")
	var leagues: Array = []
	for raw in view["leagues"]:
		leagues.append(str((raw as Dictionary)["label"]))
	assert_true(leagues.has("Border League") and leagues.has("City League"),
		"the custom league slots are missing: %s" % str(leagues))
	var wiz := LeagueViewBuilders.wizard(screen)
	assert_true((wiz["custom_selected"] as Array).has(standalone_id),
		"the wizard view lost the custom selection")
	assert_false((wiz["custom_rows"] as Array).is_empty(), "the wizard view lost its rows")


func test_selection_scope_owns_resolution_and_taken_tiers() -> void:
	var docs_map := LeagueWizardCustom.docs()
	assert_eq(LeagueWizardCustomSelection.own_id(attached_ref, docs_map), attached_id,
		"a custom ref did not resolve to its own id")
	assert_eq(LeagueWizardCustomSelection.own_id("PL", docs_map), "",
		"a shipped id resolved as a custom id")
	assert_eq(LeagueWizardCustomSelection.selected_ids(
		{"floors": {"England": attached_ref}}, docs_map), [attached_id],
		"the selection scope lost the attached floor")
	assert_eq(LeagueWizardCustomSelection.selected_refs(
		{"floors": {"England": attached_ref}}, docs_map), [attached_ref],
		"the selection scope lost the custom ref")
	assert_eq(LeagueWizardCustomSelection.custom_chain(attached_id, docs_map), [attached_id],
		"the selection scope did not follow the custom chain")
	assert_true(LeagueWizardCustomSelection.tier_taken([replace_id], docs_map, "SB"),
		"the selection scope missed a taken replacement tier")
	assert_false(LeagueWizardCustomSelection.tier_taken([replace_id], docs_map, "SA"),
		"the selection scope flagged an open replacement tier")


func test_warnings_scope_owns_shipped_sets_and_membership() -> void:
	var docs_map := LeagueWizardCustom.docs()
	var ctx := LeagueWizardCustom.context(docs_map)
	var active := LeagueWizardCustomWarnings.active_shipped([], {"England": "PL"}, docs_map, ctx)
	assert_true(active.has("PL"), "the warning scope lost the shipped floor")
	assert_false(active.has("CH"), "the warning scope opened tiers below the floor")
	var view := {"floors": {"England": "PL"}, "custom_selected": [standalone_id]}
	var warnings := LeagueWizardCustomWarnings.warnings(view, docs_map)
	assert_eq(warnings.size(), 1, "the warning scope missed the standalone dual membership")
	assert_eq(str((warnings[0] as Dictionary)["id"]), standalone_id,
		"the warning scope named the wrong competition")
