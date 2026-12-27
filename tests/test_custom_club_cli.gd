extends GdToolsTest

const Core = preload("res://tools/custom_club/core.gd")
const SAVE_DIR := "user://custom_club_cli_saves"
const CACHE_DIR := "user://custom_club_cli_cache"

var store_dir := ""
var draft_dir := ""


func before_all() -> void:
	TestCustomClubFixture.use_dir(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	store_dir = TestScratch.new_dir("custom_club_cli_store")
	draft_dir = TestScratch.new_dir("custom_club_cli_drafts")
	CustomClubStore.dir = store_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	if PLDatabase.get_db() != null:
		PLDatabase.reset()


func after_all() -> void:
	TestCustomClubFixture.close_current()
	PLDatabase.reset()
	TestCustomClubFixture.reset_dir()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	PLDatabase.invalidate_caches()
	TestCustomClubFixture.invalidate_repository()
	EntitySearch.invalidate()
	TestScratch.release(store_dir)
	TestScratch.release(draft_dir)


func before_each() -> void:
	TestCustomClubFixture.close_current()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestCustomClubFixture.invalidate_repository()
	EntitySearch.invalidate()
	TestScratch.clear(store_dir)
	TestScratch.clear(draft_dir)
	for name in DirAccess.get_files_at(SAVE_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_DIR.path_join(name)))
	TestCustomClubFixture.use_dir(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	CustomClubStore.dir = store_dir


func _run(verb: String, options: Dictionary) -> Dictionary:
	return Core.run(verb, options)


func _draft(name: String) -> String:
	return draft_dir.path_join(name)


func _read_club(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "draft JSON did not parse")
	return parsed as Dictionary


func _create_draft(name: String, extra: Dictionary = {}) -> Dictionary:
	var options := {"draft": _draft(name + ".json"), "name": name, "stature": "modest",
		"nation": "ENG", "seed": "17"}
	for key in extra:
		options[key] = str(extra[key])
	return _run("init", options)


func _save_valid(name: String) -> Dictionary:
	var created := _create_draft(name)
	assert_true(bool(created.get("ok", false)), str(created))
	var saved := _run("save", {"draft": _draft(name + ".json")})
	assert_true(bool(saved.get("ok", false)), str(saved))
	return saved


func _breach_ids(report: Dictionary) -> Array:
	var out: Array = []
	for raw in report.get("breaches", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _constraint_report(club: Dictionary) -> Dictionary:
	var case := {"club": club, "competition_id": "PL", "clubs": 20,
		"result": CustomClubStature.finances(club, "PL", 20),
		"academy": CustomClubStature.academy(club)}
	return LeagueSetupConstraints.scan("custom_club", {
		"custom_clubs": [{"file": "%s.json" % str(club["id"]), "doc": club}],
		"stature_cases": [case],
	})


func _assert_c_setup_06_07(club: Dictionary, label: String) -> void:
	var ids := _breach_ids(_constraint_report(club))
	assert_false(ids.has("C-SETUP-06"), "%s breached C-SETUP-06: %s" % [label, str(ids)])
	assert_false(ids.has("C-SETUP-07"), "%s breached C-SETUP-07: %s" % [label, str(ids)])


func _assert_verify_ok(out: Dictionary, label: String) -> void:
	assert_true(bool(out.get("ok", false)), "%s verify failed: %s" % [label,
		str(out.get("errors", []))])
	for predicate in ["C-SETUP-06", "C-SETUP-07", "C-SETUP-09", "C-SETUP-10"]:
		assert_true(bool((out.get("predicates", {}) as Dictionary).get(predicate, false)),
			"%s did not prove %s: %s" % [label, predicate, str(out.get("errors", []))])
	assert_eq((out.get("errors", []) as Array).size(), 0, "%s verify errors" % label)
	assert_true(bool(out.get("scratch_cleaned", false)),
		"%s left scratch files: %s" % [label, str(out.get("scratch_leftover", []))])
	assert_eq((out.get("scratch_leftover", []) as Array).size(), 0)
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(
		str(out.get("scratch_root", "")))), "%s scratch dir still exists" % label)


func test_catalog_returns_valid_game_data() -> void:
	var out := _run("catalog", {})
	assert_true(bool(out.get("ok", false)), str(out))
	var stature_ids: Array = []
	for row in out["statures"]:
		stature_ids.append(str((row as Dictionary)["id"]))
	assert_true(stature_ids.has("minnow") and stature_ids.has("giant"), str(stature_ids))
	var found_433 := false
	var roles_433: Array = []
	for row in out["formations"]:
		if str((row as Dictionary)["id"]) == "4-3-3":
			found_433 = true
			roles_433 = (row as Dictionary)["roles"]
	assert_true(found_433, "4-3-3 missing from formations")
	assert_eq(roles_433.size(), 11)
	assert_true(roles_433.has("GK") and roles_433.has("ST"), str(roles_433))
	var preset_ids: Array = []
	for row in out["presets"]:
		preset_ids.append(str((row as Dictionary)["id"]))
	assert_true(preset_ids.has("steady_hand") and preset_ids.has("high_press"), str(preset_ids))
	assert_eq(str(out["badge_patterns"]), str(CustomClubSchema.PATTERNS))
	assert_eq(str(out["mentalities"]), str(CustomClubSchema.MENTALITIES))
	assert_eq(str(out["press_triggers"]), str(CustomClubSchema.PRESS_TRIGGERS))
	assert_eq(str(out["markings"]), str(CustomClubSchema.MARKINGS))
	var lever_ids: Array = []
	for row in out["levers"]:
		lever_ids.append(str((row as Dictionary)["id"]))
	assert_true(lever_ids.has("press") and lever_ids.has("set_piece"), str(lever_ids))
	var nation_codes: Array = []
	for row in out["nation_codes"]:
		nation_codes.append(str((row as Dictionary)["code"]))
	assert_true(nation_codes.has("ENG") and nation_codes.has("BRA"), str(nation_codes.size()))
	var competition_ids: Array = []
	for row in out["competitions"]:
		competition_ids.append(str((row as Dictionary)["id"]))
	assert_true(competition_ids.has("PL") and competition_ids.has("LL"), str(competition_ids.size()))
	assert_true((out["palette_swatches"] as Array).has("#c8102e"))
	assert_true((out["palette_swatches"] as Array).size() >= 16)
	assert_eq(str(out["defaults"]["formation"]), Formations.DEFAULT_FORMATION)
	assert_eq(str(out["defaults"]["stature"]), CustomClubStature.DEFAULT_STATURE)


func test_init_save_list_edit_and_clone_flows() -> void:
	var created := _create_draft("Flow FC")
	assert_true(bool(created.get("ok", false)), str(created))
	assert_eq(str(created["mode"]), "create")
	assert_eq(str(created["summary"]["name"]), "Flow FC")
	assert_eq(str(created["summary"]["stature"]), "modest")
	assert_eq(str(created["summary"]["nation"]), "ENG")
	assert_eq(str(created["players"][0]["sub_stat_count"]), "34")
	var path := _draft("Flow FC.json")
	assert_true(FileAccess.file_exists(path))
	var club := _read_club(path)
	var checked := CustomClubSchema.validate(club, str(club["id"]))
	assert_true(bool(checked["ok"]), str(checked["errors"]))
	assert_eq((club["players"] as Array).size(), 24)
	var export_path := draft_dir.path_join("flow_export.json")
	var exported := _run("save", {"draft": path, "out": export_path})
	assert_true(bool(exported.get("ok", false)), str(exported))
	assert_false(bool(exported["saved_to_store"]))
	assert_true(bool(exported["exported"]))
	assert_true(FileAccess.file_exists(export_path))
	assert_eq((_run("list", {})["clubs"] as Array).size(), 0)
	var saved := _run("save", {"draft": path})
	assert_true(bool(saved.get("ok", false)), str(saved))
	assert_true(bool(saved["saved_to_store"]))
	assert_false(bool(saved["overwrote"]))
	assert_eq((saved["warnings"] as Array).size(), 0)
	var id := str(saved["id"])
	assert_true(CustomClubSchema.is_uuid(id))
	assert_true(FileAccess.file_exists(CustomClubStore.path_for(id)))
	var listed := _run("list", {})
	assert_eq((listed["clubs"] as Array).size(), 1)
	var row: Dictionary = listed["clubs"][0]
	assert_eq(str(row["id"]), id)
	assert_eq(str(row["name"]), "Flow FC")
	assert_eq(str(row["abbr"]), "FF")
	assert_eq(str(row["nation"]), "ENG")
	assert_eq(str(row["stature"]), "modest")
	assert_eq(int(row["squad_size"]), 24)
	assert_true(int(row["avg_ovr"]) > 0)
	var edit_draft := draft_dir.path_join("flow_edit.json")
	var edit_init := _run("init", {"draft": edit_draft, "from": id})
	assert_true(bool(edit_init.get("ok", false)), str(edit_init))
	assert_eq(str(edit_init["mode"]), "edit")
	assert_eq(str(edit_init["id"]), id)
	var edited := _run("update", {"draft": edit_draft,
		"set": ["identity/nickname=Edited", "colours/primary=#1d428a", "stadium/capacity=19000"],
		"style": "high_press", "manager": "low_block", "auto-colours": "false"})
	assert_true(bool(edited.get("ok", false)), str(edited))
	assert_true((edited["changed"] as Array).has("identity/nickname"), str(edited["changed"]))
	assert_eq(str(edited["summary"]["nickname"]), "Edited")
	assert_eq(str(edited["summary"]["formation"]), "4-3-3")
	var edited_club := _read_club(edit_draft)
	assert_true(edited_club["colours"].has("dark") and edited_club["colours"].has("light")
		and edited_club["colours"].has("text"), str(edited_club["colours"]))
	assert_eq(str(edited_club["manager"]["trait"]), "stubborn low block")
	assert_true(bool(edited["validation"]["ok"]), str(edited["validation"]))
	var saved_edit := _run("save", {"draft": edit_draft})
	assert_true(bool(saved_edit.get("ok", false)), str(saved_edit))
	assert_true(bool(saved_edit["overwrote"]))
	var clone_draft := draft_dir.path_join("flow_clone.json")
	var clone_init := _run("init", {"draft": clone_draft, "clone": id, "name": "Flow Clone"})
	assert_true(bool(clone_init.get("ok", false)), str(clone_init))
	assert_eq(str(clone_init["mode"]), "clone")
	var clone_id := str(clone_init["id"])
	assert_true(CustomClubSchema.is_uuid(clone_id))
	assert_ne(clone_id, id)
	assert_eq(str(clone_init["summary"]["name"]), "Flow Clone")
	var clone_club := _read_club(clone_draft)
	var old_ids := {}
	for player in edit_init["players"]:
		old_ids[str((player as Dictionary)["id"])] = true
	for player in clone_club["players"]:
		assert_false(old_ids.has(str((player as Dictionary)["id"])),
			"a cloned player kept its id")
	var plain_copy_draft := draft_dir.path_join("flow_clone_plain.json")
	var plain_copy := _run("init", {"draft": plain_copy_draft, "clone": id})
	assert_true(bool(plain_copy.get("ok", false)), str(plain_copy))
	assert_true(str(plain_copy["summary"]["name"]).ends_with(" (copy)"),
		str(plain_copy["summary"]["name"]))
	var saved_clone := _run("save", {"draft": clone_draft})
	assert_true(bool(saved_clone.get("ok", false)), str(saved_clone))
	assert_eq((_run("list", {})["clubs"] as Array).size(), 2)


func test_squad_add_edit_remove_errors_and_regenerate() -> void:
	var created := _create_draft("Squad FC")
	assert_true(bool(created.get("ok", false)), str(created))
	var path := _draft("Squad FC.json")
	var added := _run("squad", {"draft": path, "add": "1", "name": "Test Striker",
		"number": "99", "role": "ST", "age": "24", "nationality": "England", "height": "183",
		"ovr": "78", "potential": "86", "full": "1"})
	assert_true(bool(added.get("ok", false)), str(added))
	assert_eq(str(added["action"]), "add")
	assert_eq(int(added["index"]), 24)
	assert_eq(str(added["player"]["role"]), "ST")
	assert_eq(str(added["player"]["pos"]), "ST")
	assert_eq(int(added["player"]["ovr"]), 78)
	assert_eq(int(added["player"]["potential"]), 86)
	assert_eq(int(added["player"]["sub_stat_count"]), 34)
	var added_row: Dictionary = added["club"]["players"][24]
	assert_eq((added_row["subs"] as Dictionary).size(), 34)
	for key in FCRatings.sub_stat_keys():
		assert_true((added_row["subs"] as Dictionary).has(str(key)), str(key))
	var dup := _run("squad", {"draft": path, "add": "1", "name": "Dup", "number": "1"})
	assert_false(bool(dup.get("ok", false)))
	assert_true(str(dup.get("errors", [])).contains("used twice"), str(dup))
	var unknown_sub := _run("squad", {"draft": path, "add": "1", "name": "Bad Subs",
		"number": "98", "subs": "{\"nope\": 5}"})
	assert_false(bool(unknown_sub.get("ok", false)))
	assert_true(str(unknown_sub.get("error", "")).contains("unknown sub-stat"))
	var still := _run("squad", {"draft": path})
	assert_eq(str(still["action"]), "summary")
	assert_eq((still["players"] as Array).size(), 25)
	var edited := _run("squad", {"draft": path, "edit": "24", "role": "CAM", "age": "23",
		"ovr": "80", "potential": "88", "full": "1"})
	assert_true(bool(edited.get("ok", false)), str(edited))
	assert_eq(str(edited["player"]["role"]), "CAM")
	assert_eq(str(edited["player"]["pos"]), "CAM")
	assert_eq(int(edited["player"]["age"]), 23)
	assert_eq(str(edited["player"]["date_of_birth"]), "2003-01-01")
	assert_eq(int(edited["player"]["ovr"]), 80)
	assert_eq(int(edited["player"]["potential"]), 88)
	assert_eq((edited["club"]["players"][24]["subs"] as Dictionary).size(), 34)
	var bad_age := _run("squad", {"draft": path, "edit": "24", "age": "9"})
	assert_false(bool(bad_age.get("ok", false)))
	assert_true(str(bad_age.get("error", "")).contains("--age must be"))
	var bad_index := _run("squad", {"draft": path, "edit": "99", "name": "Ghost"})
	assert_false(bool(bad_index.get("ok", false)))
	assert_true(str(bad_index.get("error", "")).contains("out of range"))
	var no_fields := _run("squad", {"draft": path, "edit": "24"})
	assert_false(bool(no_fields.get("ok", false)))
	assert_true(str(no_fields.get("error", "")).contains("no player fields"))
	var removed := _run("squad", {"draft": path, "remove": "24"})
	assert_true(bool(removed.get("ok", false)), str(removed))
	assert_eq(str(removed["removed"]["name"]), "Test Striker")
	assert_eq((removed["players"] as Array).size(), 24)
	var regen := _run("squad", {"draft": path, "regenerate": "1", "formation": "4-3-3",
		"seed": "777", "nation": "FRA", "strength": "70", "full": "1"})
	assert_true(bool(regen.get("ok", false)), str(regen))
	assert_eq(str(regen["action"]), "regenerate")
	assert_eq(int(regen["seed"]), 777)
	assert_eq(int(regen["strength"]), 70)
	assert_eq((regen["players"] as Array).size(), 24)
	var regen_club := _read_club(path)
	assert_eq(int(regen_club["squad_seed"]), 777)
	assert_eq(str(regen_club["identity"]["nation"]), "FRA")
	assert_eq(str(regen_club["tactics"]["formation"]), "4-3-3")
	var starter_roles: Array = []
	for i in range(11):
		starter_roles.append(str((regen["players"][i] as Dictionary)["role"]))
	assert_eq(str(starter_roles), str(Formations.jobs("4-3-3")))
	var bad_strength := _run("squad", {"draft": path, "regenerate": "1", "strength": "20"})
	assert_false(bool(bad_strength.get("ok", false)))
	assert_true(str(bad_strength.get("error", "")).contains("--strength must be"))
	var short_club := _read_club(path)
	(short_club["players"] as Array).resize(18)
	var writer := FileAccess.open(path, FileAccess.WRITE)
	writer.store_string(JSON.stringify(short_club, "  ", true))
	writer.close()
	var below := _run("squad", {"draft": path, "remove": "0"})
	assert_false(bool(below.get("ok", false)))
	assert_true(str(below.get("error", "")).contains("minimum 18"))


func test_preview_returns_exact_game_computed_impacts() -> void:
	var created := _create_draft("Preview FC")
	assert_true(bool(created.get("ok", false)), str(created))
	var path := _draft("Preview FC.json")
	var patch := "{\"colours\":{\"away_kits\":[{\"shirt\":\"#f4f4f2\",\"shorts\":\"#141a1f\",\"pattern\":\"solid\"},{\"shirt\":\"#1d428a\",\"shorts\":\"#ffffff\",\"pattern\":\"solid\"}]}}"
	var updated := _run("update", {"draft": path, "patch": patch, "style": "high_press",
		"manager": "low_block", "auto-colours": "false",
		"set": ["identity/nickname=The Preview", "stadium/capacity=20000",
			"colours/primary=#1d428a", "academy/facilities=4", "academy/coaching=5",
			"academy/mentoring=2"]})
	assert_true(bool(updated.get("ok", false)), str(updated))
	var club := _read_club(path)
	var out := _run("preview", {"draft": path, "competition": "PL", "clubs": "20"})
	assert_true(bool(out.get("ok", false)), str(out))
	assert_true(bool(out["valid"]))
	assert_eq(str(out["target"]["competition_id"]), "PL")
	assert_eq(int(out["target"]["clubs"]), 20)
	assert_eq(int(out["target"]["capacity_used"]), 20000)
	assert_eq((out["target"]["capacity_range"] as Array).size(), 2)
	var expected_fin := CustomClubStature.finances(club, "PL", 20)
	for key in CustomClubSchema.FINANCE_KEYS:
		assert_eq(int(out["finances"]["computed"][key]), int(expected_fin[key]), str(key))
	var span: Array = out["target"]["capacity_range"]
	var expected_env := CustomClubStature.envelope("PL", 20, int(span[0]), int(span[1]))
	for key in CustomClubSchema.FINANCE_KEYS:
		assert_eq(str(out["finances"]["envelope"][key]), str(expected_env[key]), str(key))
	var derived := CustomClubRewrite.colours(club["colours"])
	for key in ["color", "color_dark", "color_light", "shorts", "gk_color", "text_color"]:
		assert_eq(str(out["kits"]["derived_colours"][key]), str(derived[key]), key)
	var primary := Color.from_string(str(club["colours"]["primary"]), Color("#c8102e"))
	var shorts := Color.from_string(str(club["colours"]["shorts"]), Color.WHITE)
	assert_eq(bool(out["kits"]["home_shirt_shorts_clash"]), Kits.clash(primary, shorts))
	assert_eq((out["kits"]["away_kits"] as Array).size(), 2)
	assert_false(bool(out["kits"]["away_kits"][0]["clashes_home"]))
	assert_true(bool(out["kits"]["away_kits"][1]["clashes_home"]))
	assert_false(bool(out["kits"]["automatic_change_kit"]))
	assert_eq(int(out["squad"]["count"]), 24)
	assert_eq(int(out["squad"]["keepers"]), 3)
	assert_eq(int(out["squad"]["average_ovr"]), CustomClubPlayers.average_ovr(club))
	assert_eq(str(out["squad"]["formation"]), "4-3-3")
	var formation_counts := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	for job in Formations.jobs("4-3-3"):
		var group := MarketNeeds.group_of(str(job))
		if formation_counts.has(group):
			formation_counts[group] = int(formation_counts[group]) + 1
	for key in ["GK", "DEF", "MID", "ATT"]:
		assert_eq(int(out["squad"]["formation_groups"][key]), int(formation_counts[key]), key)
		assert_true(int(out["squad"]["groups"][key]) > 0, key)
	var budget := int(expected_fin["wage_budget"])
	var wage_rows: Array = []
	for raw_player in club["players"]:
		var player: Dictionary = raw_player
		wage_rows.append({"id": str(player["id"]), "ovr": int(player["ovr"])})
	var expected_alloc := MarketWages.allocate(wage_rows, budget)
	var total_weekly := 0
	for key in expected_alloc:
		total_weekly += int(expected_alloc[key])
	assert_eq(int(out["wages"]["budget"]), budget)
	assert_eq(int(out["wages"]["weekly_total"]), total_weekly)
	assert_eq((out["wages"]["allocation"] as Array).size(), 24)
	for raw_row in out["wages"]["allocation"]:
		var wage_row: Dictionary = raw_row
		assert_eq(int(wage_row["weekly"]), int(expected_alloc[str(wage_row["id"])]))
	assert_true(float(out["wages"]["budget_used_share"]) <= 1.0)
	var grades := CustomClubStature.academy(club)
	assert_eq(int(grades["facilities"]), 4)
	assert_eq(int(grades["coaching"]), 5)
	assert_eq(int(grades["mentoring"]), 2)
	var expected_effects := AcademyGradeEffects.effect_rows(grades, club["players"], true, "",
		str(club["id"]))
	assert_eq(str(out["academy"]["effects"]), str(expected_effects))
	assert_true(absf(float(out["academy"]["multipliers"]["growth_env"])
		- DevelopmentCurve.env_up(4, 5)) < 0.0001)
	assert_true(absf(float(out["academy"]["multipliers"]["decline_env"])
		- DevelopmentCurve.env_down(4, 5)) < 0.0001)
	assert_true(absf(float(out["academy"]["multipliers"]["mentor_boost"])
		- DevelopmentCurve.mentor(2, true)) < 0.0001)
	var profile := CustomClubStaff.persona(club)
	var gap := MatchCadence.tactics_gap(profile)
	assert_true(absf(float(out["manager"]["cadence_gap_seconds"]) - gap) <= 0.06)
	var bar := TestCustomClubFixture.stubbornness_bar(profile)
	assert_true(absf(float(out["manager"]["stubbornness_bar"]) - bar) <= 0.006)
	assert_eq(str(out["manager"]["mentality"]), "cautious")
	assert_eq(str(out["manager"]["press_trigger"]), "high")
	assert_eq(str(out["manager"]["marking"]), "man")
	assert_eq(str(out["manager"]["press_tier"]), "high")


func test_validate_groups_errors_by_step_with_constraints() -> void:
	var created := _create_draft("Validate FC")
	assert_true(bool(created.get("ok", false)), str(created))
	var path := _draft("Validate FC.json")
	var clean := _run("validate", {"draft": path})
	assert_true(bool(clean.get("ok", false)), str(clean))
	assert_eq((clean["errors"] as Array).size(), 0)
	assert_eq((clean["steps"] as Array).size(), 9)
	assert_eq(str(clean["steps"][0]["name"]), "Identity")
	assert_true(bool(clean["constraints"]["ok"]), str(clean["constraints"]))
	assert_eq((clean["constraints"]["breaches"] as Array).size(), 0)
	assert_true(int(clean["constraints"]["checked"]) > 0)
	var broken := _run("update", {"draft": path, "set": ["identity/name=",
		"colours/primary=not-a-colour", "stadium/capacity=100", "academy/facilities=9",
		"tactics/formation=9-9-9"]})
	assert_true(bool(broken.get("ok", false)), str(broken))
	assert_false(bool(broken["validation"]["ok"]))
	var out := _run("validate", {"draft": path})
	assert_false(bool(out.get("ok", false)))
	assert_true((out["errors"] as Array).size() >= 4, str(out["errors"]))
	assert_true(str(out["steps"][0]["errors"]).contains("identity.name"),
		str(out["steps"][0]))
	assert_true(str(out["steps"][1]["errors"]).contains("colours.primary"),
		str(out["steps"][1]))
	assert_true(str(out["steps"][2]["errors"]).contains("stadium.capacity"),
		str(out["steps"][2]))
	assert_true(str(out["steps"][5]["errors"]).contains("tactics.formation"),
		str(out["steps"][5]))
	assert_true(str(out["steps"][7]["errors"]).contains("academy.facilities"),
		str(out["steps"][7]))
	var breach_ids: Array = []
	for raw in out["constraints"]["breaches"]:
		breach_ids.append(str((raw as Dictionary)["id"]))
	assert_true(breach_ids.has("C-SETUP-06"), str(breach_ids))
	assert_false(bool(out["constraints"]["ok"]))
	var bad_json := _run("update", {"draft": path, "patch": "{not json"})
	assert_false(bool(bad_json.get("ok", false)))
	assert_true(str(bad_json.get("error", "")).contains("not valid JSON"))
	var bad_path := _run("update", {"draft": path, "set": "identity/missing/child=1"})
	assert_false(bool(bad_path.get("ok", false)))
	assert_true(str(bad_path.get("error", "")).contains("unknown or unreachable path"))
	var no_changes := _run("update", {"draft": path})
	assert_false(bool(no_changes.get("ok", false)))
	assert_true(str(no_changes.get("error", "")).contains("no updates given"))


func test_c_setup_06_07_created_edited_and_cloned_clubs_pass() -> void:
	var created := _create_draft("Constraint FC")
	assert_true(bool(created.get("ok", false)), str(created))
	_assert_c_setup_06_07(_read_club(_draft("Constraint FC.json")), "created")
	var create_val := _run("validate", {"draft": _draft("Constraint FC.json")})
	assert_true(bool(create_val.get("ok", false)), str(create_val))
	var saved := _run("save", {"draft": _draft("Constraint FC.json")})
	assert_true(bool(saved.get("ok", false)), str(saved))
	var id := str(saved["id"])
	var edit_draft := _draft("constraint_edit.json")
	var edit_init := _run("init", {"draft": edit_draft, "from": id})
	assert_true(bool(edit_init.get("ok", false)), str(edit_init))
	var edited := _run("update", {"draft": edit_draft, "style": "wing_overloads",
		"manager": "high_press", "auto-colours": "false",
		"set": ["identity/name=Constraint Edited", "stature=contender",
			"stadium/capacity=30000"]})
	assert_true(bool(edited.get("ok", false)), str(edited))
	assert_true(bool(edited["validation"]["ok"]), str(edited["validation"]))
	_assert_c_setup_06_07(_read_club(edit_draft), "edited")
	var edit_val := _run("validate", {"draft": edit_draft})
	assert_true(bool(edit_val.get("ok", false)), str(edit_val))
	var edit_saved := _run("save", {"draft": edit_draft})
	assert_true(bool(edit_saved.get("ok", false)), str(edit_saved))
	var clone_draft := _draft("constraint_clone.json")
	var clone_init := _run("init", {"draft": clone_draft, "clone": id})
	assert_true(bool(clone_init.get("ok", false)), str(clone_init))
	_assert_c_setup_06_07(_read_club(clone_draft), "cloned")
	var clone_val := _run("validate", {"draft": clone_draft})
	assert_true(bool(clone_val.get("ok", false)), str(clone_val))
	var clone_saved := _run("save", {"draft": clone_draft})
	assert_true(bool(clone_saved.get("ok", false)), str(clone_saved))


func test_c_setup_09_10_verify_proves_created_edited_and_cloned_clubs() -> void:
	var created := _create_draft("Verify FC")
	assert_true(bool(created.get("ok", false)), str(created))
	var saved := _run("save", {"draft": _draft("Verify FC.json")})
	assert_true(bool(saved.get("ok", false)), str(saved))
	var id := str(saved["id"])
	var v1 := _run("verify", {"id": id, "competition": "PL"})
	_assert_verify_ok(v1, "created")
	var edit_draft := _draft("verify_edit.json")
	var edit_init := _run("init", {"draft": edit_draft, "from": id})
	assert_true(bool(edit_init.get("ok", false)), str(edit_init))
	var edited := _run("update", {"draft": edit_draft,
		"set": ["identity/nickname=Verified", "stadium/capacity=21000",
			"colours/primary=#7a263a"]})
	assert_true(bool(edited.get("ok", false)), str(edited))
	var edit_saved := _run("save", {"draft": edit_draft})
	assert_true(bool(edit_saved.get("ok", false)), str(edit_saved))
	var v2 := _run("verify", {"id": id, "competition": "PL"})
	_assert_verify_ok(v2, "edited")
	var clone_draft := _draft("verify_clone.json")
	var clone_init := _run("init", {"draft": clone_draft, "clone": id, "name": "Verify Clone"})
	assert_true(bool(clone_init.get("ok", false)), str(clone_init))
	var clone_id := str(clone_init["id"])
	var clone_saved := _run("save", {"draft": clone_draft})
	assert_true(bool(clone_saved.get("ok", false)), str(clone_saved))
	var v3 := _run("verify", {"id": clone_id, "competition": "PL"})
	_assert_verify_ok(v3, "cloned")


func test_verify_fails_on_broken_club_and_cleans_scratch() -> void:
	var saved := _save_valid("Broken FC")
	var id := str(saved["id"])
	var bad_slot := _run("verify", {"id": id, "slot": "ENG-NOPE"})
	assert_false(bool(bad_slot.get("ok", false)))
	assert_true(str(bad_slot.get("errors", [])).contains("ENG-NOPE")
		and str(bad_slot.get("errors", [])).contains("not a club"),
		str(bad_slot.get("errors", [])))
	assert_true(bool(bad_slot.get("scratch_cleaned", false)))
	assert_eq((bad_slot.get("scratch_leftover", []) as Array).size(), 0)
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(
		str(bad_slot.get("scratch_root", "")))))
	var path := CustomClubStore.path_for(id)
	var writer := FileAccess.open(path, FileAccess.WRITE)
	writer.store_string("{ not json")
	writer.close()
	var broken := _run("verify", {"id": id})
	assert_false(bool(broken.get("ok", false)))
	assert_true(str(broken.get("errors", [])).contains("is invalid")
		or str(broken.get("errors", [])).contains("not readable JSON"),
		str(broken.get("errors", [])))
	assert_true(bool(broken.get("scratch_cleaned", false)))
	assert_eq((broken.get("scratch_leftover", []) as Array).size(), 0)
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(
		str(broken.get("scratch_root", "")))))
	var no_id := _run("verify", {})
	assert_false(bool(no_id.get("ok", false)))
	assert_true(str(no_id.get("error", "")).contains("--id"))


func test_save_reports_drift_warning_for_saves_referencing_club() -> void:
	var saved := _save_valid("Shared FC")
	var id := str(saved["id"])
	var path := _draft("Shared FC.json")
	var club := _read_club(path)
	var holder := TestCustomClubFixture.create("Referencing League", 3, ["PL"])
	assert_not_null(holder)
	var entry := {"slot_id": "ENG-ARS1", "custom_club_id": id,
		"club_name": str(club["identity"]["name"]), "fingerprint": str(saved["fingerprint"]),
		"version": int(club["version"])}
	assert_true(holder.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([entry])),
		"could not write save meta")
	TestCustomClubFixture.close_current()
	var edited := _run("update", {"draft": path, "set": "identity/nickname=The Shared"})
	assert_true(bool(edited.get("ok", false)), str(edited))
	var again := _run("save", {"draft": path})
	assert_true(bool(again.get("ok", false)), str(again))
	assert_true(bool(again["overwrote"]), "the overwrite was not reported")
	assert_true((again["saves_referencing"] as Array).has("Referencing League"),
		str(again["saves_referencing"]))
	assert_true(str(again["drift_warning"]).contains("Referencing League"),
		str(again["drift_warning"]))
	assert_true(str(again["drift_warning"]).contains("drift notice"),
		str(again["drift_warning"]))
	assert_true((again["warnings"] as Array).size() >= 1)
	var export_path := draft_dir.path_join("shared_export.json")
	var dry := _run("save", {"draft": path, "out": export_path})
	assert_true(bool(dry.get("ok", false)), str(dry))
	assert_true(str(dry["drift_warning"]).contains("Referencing League"),
		str(dry["drift_warning"]))


func test_list_reports_invalid_files_and_verb_errors() -> void:
	var saved := _save_valid("Listed FC")
	var id := str(saved["id"])
	var bad_file := store_dir.path_join("broken_club.json")
	var writer := FileAccess.open(bad_file, FileAccess.WRITE)
	writer.store_string("{ not json")
	writer.close()
	var listed := _run("list", {})
	assert_true(bool(listed.get("ok", false)), str(listed))
	assert_eq((listed["clubs"] as Array).size(), 1)
	assert_eq(str(listed["clubs"][0]["id"]), id)
	assert_eq((listed["invalid"] as Array).size(), 1)
	assert_eq(str(listed["invalid"][0]["file"]), "broken_club.json")
	assert_true(str(listed["invalid"][0]["errors"]).contains("not readable JSON"),
		str(listed["invalid"][0]["errors"]))
	var unknown := _run("bogus", {})
	assert_false(bool(unknown.get("ok", false)))
	assert_true(str(unknown.get("error", "")).contains("unknown verb 'bogus'"))
	var missing := _run("", {})
	assert_false(bool(missing.get("ok", false)))
	assert_true(str(missing.get("error", "")).contains("missing verb"))
	var bad_init := _run("init", {"draft": _draft("bad_init.json"), "stature": "nonsense"})
	assert_false(bool(bad_init.get("ok", false)))
	assert_true(str(bad_init.get("error", "")).contains("unknown stature"))
	var missing_update := _run("update", {"draft": _draft("missing_draft.json"),
		"set": "identity/name=Gone"})
	assert_false(bool(missing_update.get("ok", false)))
	assert_true(str(missing_update.get("error", "")).contains("file is missing"))
	var missing_preview := _run("preview", {"draft": _draft("missing_preview.json")})
	assert_false(bool(missing_preview.get("ok", false)))
	assert_true(str(missing_preview.get("error", "")).contains("file is missing"))
	var missing_validate := _run("validate", {"draft": _draft("missing_validate.json")})
	assert_false(bool(missing_validate.get("ok", false)))
	var bad_clubs := _run("validate", {"draft": _draft("Listed FC.json"), "clubs": "0"})
	assert_false(bool(bad_clubs.get("ok", false)))
	assert_true(str(bad_clubs.get("error", "")).contains("--clubs must be a positive"))
	var bad_style := _run("update", {"draft": _draft("Listed FC.json"), "style": "nope"})
	assert_false(bool(bad_style.get("ok", false)))
	assert_true(str(bad_style.get("error", "")).contains("unknown style preset"))
	var bad_manager := _run("update", {"draft": _draft("Listed FC.json"), "manager": "nope"})
	assert_false(bool(bad_manager.get("ok", false)))
	assert_true(str(bad_manager.get("error", "")).contains("unknown manager preset"))
