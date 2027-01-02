extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const FUZZ_SEED := 2268
const FUZZ_ROUNDS := 48

var folder := ""
var example: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	folder = TestScratch.new_dir("custom_clubs_store")
	CustomClubStore.dir = folder


func after_all() -> void:
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)


func before_each() -> void:
	TestScratch.clear(folder)


func _club() -> Dictionary:
	return example.duplicate(true)


func _write_raw(name: String, text: String) -> void:
	var out := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	out.store_string(text)
	out.close()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for row in report.get("breaches", []):
		var id := str((row as Dictionary).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out


func test_the_shipped_example_is_valid() -> void:
	var checked := CustomClubSchema.validate(_club(), str(example["id"]))
	assert_true(checked["ok"], "the example club failed: %s" % str(checked["errors"]))
	assert_eq(CustomClubPlayers.keeper_count(checked["club"]), 3)
	assert_between(CustomClubPlayers.average_ovr(checked["club"]), 60, 80)


func test_write_then_read_round_trips_and_keeps_unknown_keys() -> void:
	var club := _club()
	club["mod_notes"] = "hand made"
	(club["identity"] as Dictionary)["motto"] = "Stand tall"
	(club["players"][0] as Dictionary)["boots"] = "black"
	var written := CustomClubStore.write(club)
	assert_true(written["ok"], str(written["errors"]))
	assert_true(FileAccess.file_exists(CustomClubStore.path_for(str(club["id"]))))
	var back := CustomClubStore.read(str(club["id"]))
	assert_true(back["ok"], str(back["errors"]))
	assert_eq(str(back["club"]["mod_notes"]), "hand made")
	assert_eq(str(back["club"]["identity"]["motto"]), "Stand tall")
	assert_eq(str(back["club"]["players"][0]["boots"]), "black")
	assert_eq(str(back["fingerprint"]), str(written["fingerprint"]),
		"a write then read changed the fingerprint")
	assert_false(DirAccess.get_files_at(folder).has(".%s.json.tmp" % str(club["id"])),
		"the atomic write left its temp file behind")


func test_fingerprint_ignores_layout_but_tracks_content() -> void:
	var club := _club()
	var compact := JSON.stringify(club, "", false)
	var pretty := JSON.stringify(club, "\t", true)
	var a: Dictionary = JSON.parse_string(compact)
	var b: Dictionary = JSON.parse_string(pretty)
	assert_eq(CustomClubSchema.fingerprint(a), CustomClubSchema.fingerprint(b))
	assert_eq(CustomClubSchema.fingerprint(a).length(), 64)
	(b["identity"] as Dictionary)["name"] = "Redwood Town"
	assert_ne(CustomClubSchema.fingerprint(a), CustomClubSchema.fingerprint(b))


func test_duplicate_assigns_new_club_and_player_ids() -> void:
	var club := _club()
	assert_true(CustomClubStore.write(club)["ok"])
	var copy := CustomClubStore.duplicate_club(str(club["id"]))
	assert_true(copy["ok"], str(copy["errors"]))
	assert_ne(str(copy["id"]), str(club["id"]))
	assert_true(CustomClubSchema.is_uuid(str(copy["id"])))
	var old_ids := (club["players"] as Array).map(func(p): return str(p["id"]))
	for player in copy["club"]["players"]:
		assert_false(old_ids.has(str(player["id"])), "a duplicated player kept its id")
	assert_eq(str(copy["club"]["identity"]["name"]), "Redwood Athletic (copy)")
	assert_eq(CustomClubStore.list()["clubs"].size(), 2)


func test_a_corrupt_file_never_hides_valid_clubs() -> void:
	assert_true(CustomClubStore.write(_club())["ok"])
	_write_raw("broken_club.json", "{ not json")
	var keeperless := _club()
	keeperless["id"] = "11111111-2222-4333-8444-555555555555"
	for player in keeperless["players"]:
		if str(player["role"]) == "GK":
			player["role"] = "ST"
	_write_raw("%s.json" % keeperless["id"], JSON.stringify(keeperless))
	_write_raw("empty.json", "")
	_write_raw("notes.txt", "ignored")
	var listed := CustomClubStore.list()
	assert_eq(listed["clubs"].size(), 1)
	assert_eq(listed["invalid"].size(), 3)
	var errors := {}
	for row in listed["invalid"]:
		errors[str(row["file"])] = " ".join(row["errors"])
	assert_true(str(errors["broken_club.json"]).contains("not readable JSON"), "not readable JSON")
	assert_true(str(errors["empty.json"]).contains("empty file"), "empty file")
	assert_true(str(errors["%s.json" % keeperless["id"]]).contains("at least 2 goalkeepers"), "at least 2 goalkeepers")


func test_newer_version_and_wrong_format_are_refused() -> void:
	var club := _club()
	club["version"] = 3
	var newer := CustomClubSchema.validate(club)
	assert_false(newer["ok"])
	assert_true(str(newer["errors"][0]).contains("newer than this game supports"), "newer than this game supports")
	club["version"] = 1
	club["format"] = "something.else"
	assert_true(str(CustomClubSchema.validate(club)["errors"][0]).contains("format"), "format")
	assert_false(CustomClubSchema.validate([1, 2])["ok"])
	assert_eq(int(CustomClubSchema.VERSION), 2)


func test_version_2_rejects_finance_overrides_and_version_1_strips_them() -> void:
	var club := _club()
	club["finance_overrides"] = {"cash": 12345}
	var refused := CustomClubSchema.validate(club)
	assert_false(refused["ok"])
	assert_true(str(refused["errors"]).contains(
		"finance_overrides: finance overrides belong on league or competition placement"),
		str(refused["errors"]))
	club["version"] = 1
	club["finance_overrides"] = {"cash": 12345, "revenue_base": null, "wage_budget": null,
		"reputation": null}
	var legacy := CustomClubSchema.validate(club)
	assert_true(legacy["ok"], str(legacy["errors"]))
	assert_false((legacy["club"] as Dictionary).has("finance_overrides"),
		"v1 validation left finance_overrides in memory")
	var id := str(club["id"])
	_write_raw(id + ".json", JSON.stringify(club))
	var read := CustomClubStore.read(id)
	assert_true(read["ok"], str(read["errors"]))
	assert_false((read["club"] as Dictionary).has("finance_overrides"))
	assert_eq(str(read["fingerprint"]), CustomClubSchema.fingerprint(club),
		"the raw v1 fingerprint changed")
	assert_true(bool(read["legacy_finance_overrides"]), "the legacy override notice was lost")
	var written := CustomClubStore.write(read["club"])
	assert_true(written["ok"], str(written["errors"]))
	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		CustomClubStore.path_for(id)))
	assert_eq(int(on_disk["version"]), 2)
	assert_false(on_disk.has("finance_overrides"), "saving kept finance_overrides")
	var dup := CustomClubStore.duplicate_club(id)
	assert_true(dup["ok"], str(dup["errors"]))
	assert_eq(int(dup["club"]["version"]), 2)
	assert_false((dup["club"] as Dictionary).has("finance_overrides"))


func test_write_refuses_an_invalid_club() -> void:
	var club := _club()
	(club["stadium"] as Dictionary)["capacity"] = 50
	var written := CustomClubStore.write(club)
	assert_false(written["ok"])
	assert_true(str(" ".join(written["errors"])).contains("stadium.capacity"), "stadium.capacity")
	assert_false(FileAccess.file_exists(CustomClubStore.path_for(str(club["id"]))))


func test_missing_subs_are_synthesised_from_role_and_ovr() -> void:
	var club := _club()
	var player: Dictionary = club["players"][4]
	player.erase("subs")
	player["ovr"] = 71
	player["pac"] = 1
	var checked := CustomClubSchema.validate(club)
	assert_true(checked["ok"], str(checked["errors"]))
	var fixed: Dictionary = checked["club"]["players"][4]
	assert_eq((fixed["subs"] as Dictionary).size(), FCRatings.sub_stat_keys().size())
	assert_between(int(fixed["ovr"]), 70, 72)
	assert_ne(int(fixed["pac"]), 1, "face stats were not derived from the sub-stats")


func test_sub_stats_drive_the_derived_card() -> void:
	var club := _club()
	var player: Dictionary = club["players"][10]
	player["ovr"] = 99
	var checked := CustomClubSchema.validate(club)
	var card := FCRatings.card(player["subs"], str(player["role"]), 1)
	assert_eq(int(checked["club"]["players"][10]["ovr"]), int(card["ovr"]))


func test_each_section_names_its_bad_field() -> void:
	var club := _club()
	club["identity"]["abbr"] = "toolong"
	club["identity"]["nation"] = "XXX"
	club["colours"]["pattern"] = "plaid"
	club["colours"]["dark"] = "not-a-colour"
	club["stature"] = "huge"
	club["finance_overrides"] = {"reputation": 120}
	club["tactics"]["formation"] = "2-2-6"
	club["tactics"]["style_press"] = 1.5
	club["manager"]["date_of_birth"] = "1975-02-30"
	club["manager"]["levers"] = ["teleport"]
	club["manager"]["marking"] = "both"
	club["academy"]["coaching"] = 6
	club["squad_seed"] = "abc"
	club["players"][2]["height"] = 230
	club["players"][3]["number"] = 0
	var text := " ".join(CustomClubSchema.validate(club)["errors"])
	for field in ["identity.abbr", "identity.nation", "colours.pattern", "colours.dark",
			"stature", "finance_overrides", "tactics.formation",
			"tactics.style_press", "manager.date_of_birth", "manager.levers",
			"manager.marking", "academy.coaching", "squad_seed", "players[2].height",
			"players[3].number"]:
		assert_true(str(text).contains(field), field)


func test_delete_removes_only_a_named_club_file() -> void:
	var club := _club()
	assert_true(CustomClubStore.write(club)["ok"])
	assert_false(CustomClubStore.delete_file("../prefs.cfg"))
	assert_false(CustomClubStore.delete_file("nested/x.json"))
	assert_true(CustomClubStore.delete(str(club["id"])))
	assert_false(CustomClubStore.delete(str(club["id"])))
	assert_eq(CustomClubStore.list()["clubs"].size(), 0)
	assert_false(CustomClubStore.read(str(club["id"]))["ok"])


func test_new_uuids_are_v4_and_distinct() -> void:
	var seen := {}
	for _i in range(32):
		var id := CustomClubSchema.new_uuid()
		assert_true(CustomClubSchema.is_uuid(id), id)
		seen[id] = true
	assert_eq(seen.size(), 32)


func test_oracle_flags_a_bad_file_and_a_shared_id() -> void:
	var stem := str(example["id"])
	var clean := LeagueSetupConstraints.scan("custom_club",
		{"custom_clubs": [{"file": stem + ".json", "doc": _club()}]})
	assert_false(_ids(clean).has("C-SETUP-06"), str(clean))
	var twice := LeagueSetupConstraints.scan("custom_club", {"custom_clubs": [
		{"file": stem + ".json", "doc": _club()}, {"file": stem + ".json", "doc": _club()}]})
	assert_true(_ids(twice).has("C-SETUP-06"))
	var other := LeagueSetupConstraints.scan("custom_club",
		{"custom_clubs": [{"file": "renamed.json", "doc": _club()}]})
	assert_true(_ids(other).has("C-SETUP-06"))


func _one_keeper(club: Dictionary) -> void:
	club["players"][0]["role"] = "ST"
	club["players"][11]["role"] = "ST"


func _breakers() -> Array:
	return [
		_one_keeper,
		func(c): c["players"][6]["number"] = c["players"][7]["number"],
		func(c): c["players"][2]["age"] = 43,
		func(c): c["players"][2]["height"] = 159,
		func(c): c["players"][9]["subs"]["vision"] = 100,
		func(c): c["players"][9]["role"] = "SW",
		func(c): c["players"].resize(17),
		func(c): c["version"] = 3,
		func(c): c["id"] = "not-a-uuid",
		func(c): c["identity"]["name"] = "  ",
		func(c): c["stadium"]["capacity"] = 120001,
		func(c): c["academy"]["facilities"] = 0,
		func(c): c["finance_overrides"] = {"cash": 25000000},
		func(c): c["colours"]["away_kits"] = "red",
		func(c): c["colours"]["away_kits"] = [{"shirt": "#fff", "shorts": "#000"},
			{"shirt": "#fff", "shorts": "#000"}, {"shirt": "#fff", "shorts": "#000"},
			{"shirt": "#fff", "shorts": "#000"}],
		func(c): c["colours"]["away_kits"] = [{"shirt": "#fff", "shorts": "#000"}, "bad"],
		func(c): c["colours"]["away_kits"] = [{"shirt": "#fff", "shorts": "red"}],
		func(c): c["colours"]["away_kits"] = [{"shirt": "#fff", "shorts": "#000",
			"pattern": "plaid"}],
		func(c): c["players"][0]["full_name"] = 42,
		func(c): c["players"][0]["full_name"] = "   ",
		func(c): c["players"][0]["full_name"] = "A".repeat(65),
		func(c): c["players"][0]["name"] = 7,
		func(c): c["players"][0]["name"] = "A".repeat(33),
	]


func _benign() -> Array:
	return [
		func(c): c["fan_chant"] = "Up the Pines",
		func(c): c["identity"]["nickname"] = "",
		func(c): c["players"][5]["extras"]["foot"] = "left",
		func(c): c["players"][5]["extras"]["kit_name"] = "ACE",
		func(c): c["tactics"]["style_tempo"] = 1,
		func(c): c["colours"]["away_kits"] = [],
		func(c): c["colours"]["away_kits"] = [{"shirt": "#f4f4f2", "shorts": "#141a1f"}],
		func(c): c["colours"]["away_kits"] = [{"shirt": "#f4f4f2", "shorts": "#141a1f"},
			{"shirt": "#6cabdd", "shorts": "#ffffff", "pattern": "hoops"}],
		func(c): c["colours"]["away_kits"] = [{"shirt": "#f4f4f2", "shorts": "#141a1f"},
			{"shirt": "#6cabdd", "shorts": "#ffffff", "pattern": "hoops"},
			{"shirt": "#f2d24b", "shorts": "#141a1f", "pattern": "sash"}],
		func(c): c["players"][5]["full_name"] = "José María de la Cruz",
	]


func test_seeded_file_mutations_break_or_keep_c_setup_06() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var breakers := _breakers()
	var benign := _benign()
	var stem := str(example["id"])
	for round_index in range(FUZZ_ROUNDS):
		var club := _club()
		var bad := rng.randi_range(0, 1) == 0
		var pool: Array = breakers if bad else benign
		var pick := rng.randi_range(0, pool.size() - 1)
		(pool[pick] as Callable).call(club)
		var reformatted: Variant = JSON.parse_string(JSON.stringify(club, " ", rng.randi() % 2 == 0))
		var report := LeagueSetupConstraints.scan("custom_club",
			{"custom_clubs": [{"file": stem + ".json", "doc": reformatted}]})
		assert_eq(_ids(report).has("C-SETUP-06"), bad,
			"round %d (%s mutation %d) was misjudged: %s" % [round_index,
				"breaking" if bad else "benign", pick, str(report.get("breaches", []))])


func test_full_name_validation_names_each_bad_field() -> void:
	var club := _club()
	club["players"][0]["name"] = 7
	assert_true(" ".join(CustomClubSchema.validate(club)["errors"]).contains(
		"players[0].name: must be text"), "non-text name")
	club = _club()
	club["players"][0]["name"] = "   "
	assert_true(" ".join(CustomClubSchema.validate(club)["errors"]).contains(
		"players[0].name: must not be empty"), "blank name")
	club = _club()
	club["players"][0]["name"] = "A".repeat(33)
	assert_true(" ".join(CustomClubSchema.validate(club)["errors"]).contains(
		"players[0].name: must be at most 32 characters"), "overlong name")
	club = _club()
	club["players"][0]["full_name"] = 42
	assert_true(" ".join(CustomClubSchema.validate(club)["errors"]).contains(
		"players[0].full_name: must be text"), "non-text full_name")
	club = _club()
	club["players"][0]["full_name"] = "   "
	assert_true(" ".join(CustomClubSchema.validate(club)["errors"]).contains(
		"players[0].full_name: must not be empty"), "blank full_name")
	club = _club()
	club["players"][0]["full_name"] = "A".repeat(65)
	assert_true(" ".join(CustomClubSchema.validate(club)["errors"]).contains(
		"players[0].full_name: must be at most 64 characters"), "overlong full_name")


func test_a_legacy_file_without_full_name_keeps_its_fingerprint_and_saves_full_names() -> void:
	var club := _club()
	assert_false((club["players"][0] as Dictionary).has("full_name"),
		"the example unexpectedly carries full_name")
	var raw := JSON.stringify(club)
	var id := str(club["id"])
	_write_raw(id + ".json", raw)
	var raw_doc: Dictionary = JSON.parse_string(raw)
	var read := CustomClubStore.read(id)
	assert_true(read["ok"], str(read["errors"]))
	assert_eq(str(read["fingerprint"]), CustomClubSchema.fingerprint(raw_doc),
		"the raw legacy fingerprint changed")
	var read_players: Array = read["club"]["players"]
	assert_eq(str((read_players[0] as Dictionary)["full_name"]),
		str((read_players[0] as Dictionary)["name"]),
		"a legacy file did not resolve full_name to name in memory")
	var written := CustomClubStore.write(read["club"])
	assert_true(written["ok"], str(written["errors"]))
	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		CustomClubStore.path_for(id)))
	for player in on_disk["players"]:
		assert_eq(str((player as Dictionary)["full_name"]),
			str((player as Dictionary)["name"]),
			"saving a legacy club did not persist full_name")


func test_a_provided_full_name_is_trimmed_and_saved() -> void:
	var club := _club()
	club["players"][0]["full_name"] = "  Dominique André Brooks  "
	var checked := CustomClubSchema.validate(club)
	assert_true(checked["ok"], str(checked["errors"]))
	assert_eq(str(checked["club"]["players"][0]["full_name"]), "Dominique André Brooks",
		"a provided full name was not trimmed")
	assert_eq(str(club["players"][0]["full_name"]), "  Dominique André Brooks  ",
		"validation mutated the raw player")
	assert_true(CustomClubStore.write(club)["ok"])
	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		CustomClubStore.path_for(str(club["id"]))))
	assert_eq(str(on_disk["players"][0]["full_name"]), "Dominique André Brooks",
		"saving did not persist the trimmed full name")


func test_synthesize_for_lands_near_the_target() -> void:
	for role in Formations.CANONICAL_ROLES:
		for target in [45, 62, 74, 88]:
			var subs := FCRatings.synthesize_for(target, str(role))
			assert_lte(absi(FCRatings.overall(subs, str(role)) - target), 2,
				"%s at %d missed" % [role, target])
