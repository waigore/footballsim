extends GdToolsTest

const EXAMPLE := "res://data/custom_club_example.json"
const FUZZ_SEED := 2532
const FUZZ_ROUNDS := 96

var folder := ""
var example: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	folder = TestScratch.new_dir("custom_club_kits")
	CustomClubStore.dir = folder


func after_all() -> void:
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)


func before_each() -> void:
	TestScratch.clear(folder)


func _colours() -> Dictionary:
	return {"primary": "#c8102e", "shorts": "#ffffff", "gk": "#1f7a4c",
		"pattern": "solid"}


func _club() -> Dictionary:
	return example.duplicate(true)


func test_away_kit_helpers_add_unique_non_clashing_defaults_and_cap_at_three() -> void:
	var colours := _colours()
	assert_eq(CustomClubAwayKits.add(colours), 0)
	assert_eq(CustomClubAwayKits.add(colours), 1)
	assert_eq(CustomClubAwayKits.add(colours), 2)
	assert_eq(CustomClubAwayKits.add(colours), -1, "a fourth away kit was added")
	var kits := CustomClubAwayKits.list(colours)
	assert_eq(kits.size(), 3)
	var home := Color.from_string("#c8102e", Color("#c8102e"))
	var used := {}
	for raw in kits:
		var kit: Dictionary = raw
		var shirt := Color.from_string(str(kit["shirt"]), Color.WHITE)
		assert_false(Kits.clash(shirt, home), "%s clashes with home" % str(kit["shirt"]))
		assert_false(used.has(str(kit["shirt"])), "default away kit repeated %s" % str(kit["shirt"]))
		used[str(kit["shirt"])] = true
		assert_eq(str(kit["pattern"]), "solid")
	assert_eq(CustomClubAwayKits.review_label(colours), "3 configured")
	assert_eq(CustomClubAwayKits.review_label({}), "None (automatic change kit)")
	assert_true(CustomClubAwayKits.clashes_with_home(colours, {"shirt": "#c8102e"}))
	assert_false(CustomClubAwayKits.clashes_with_home(colours, {"shirt": "#f4f4f2"}))
	assert_true(CustomClubAwayKits.update(colours, 0, "pattern", "hoops"))
	assert_false(CustomClubAwayKits.update(colours, 0, "pattern", "plaid"))
	assert_false(CustomClubAwayKits.update(colours, 0, "shirt", "red"))
	var first := str(CustomClubAwayKits.list(colours)[0]["pattern"])
	assert_eq(first, "hoops")
	var second_before: Dictionary = CustomClubAwayKits.list(colours)[1]
	assert_true(CustomClubAwayKits.move_up(colours, 1))
	assert_eq(CustomClubAwayKits.list(colours)[0], second_before, "MOVE UP did not swap")
	assert_false(CustomClubAwayKits.move_up(colours, 0))
	assert_true(CustomClubAwayKits.remove(colours, 1))
	assert_eq(CustomClubAwayKits.list(colours).size(), 2)
	assert_false(CustomClubAwayKits.remove(colours, 5))


func test_away_kits_validate_write_and_round_trip_on_current_and_legacy_files() -> void:
	var legacy := _club()
	var written := CustomClubStore.write(legacy)
	assert_true(written["ok"], str(written["errors"]))
	var read := CustomClubStore.read(str(legacy["id"]))
	assert_true(read["ok"])
	assert_false((read["club"]["colours"] as Dictionary).has("away_kits"),
		"a club without away kits gained the key")
	var expected := legacy.duplicate(true)
	for raw_player in expected["players"]:
		var player: Dictionary = raw_player
		player["full_name"] = str(player.get("full_name", str(player["name"])))
	assert_eq(str(read["fingerprint"]), CustomClubSchema.fingerprint(expected),
		"a club without away kits changed fingerprint")
	var club := _club()
	(club["colours"] as Dictionary)["away_kits"] = [
		{"shirt": "#F4F4F2", "shorts": "#141A1F"},
		{"shirt": "#fdb913", "shorts": "#003399", "pattern": "hoops"},
		{"shirt": "#6cabdd", "shorts": "#ffffff", "pattern": "sash"},
	]
	var checked := CustomClubSchema.validate(club)
	assert_true(checked["ok"], str(checked["errors"]))
	assert_eq(str(checked["club"]["colours"]["away_kits"][0]["pattern"]), "solid",
		"an omitted pattern did not default to solid")
	var saved := CustomClubStore.write(club)
	assert_true(saved["ok"], str(saved["errors"]))
	var back := CustomClubStore.read(str(club["id"]))
	assert_true(back["ok"], str(back["errors"]))
	assert_eq((back["club"]["colours"]["away_kits"] as Array).size(), 3)
	assert_eq(str(back["club"]["colours"]["away_kits"][1]["pattern"]), "hoops")
	var legacy_shape := club.duplicate(true)
	legacy_shape["version"] = 1
	var old := CustomClubSchema.validate(legacy_shape)
	assert_true(old["ok"], str(old["errors"]))
	assert_eq((old["club"]["colours"]["away_kits"] as Array).size(), 3,
		"legacy schema rejected optional away kits")
	var json: Variant = JSON.parse_string(CustomClubRewrite.away_kits_json(club["colours"]))
	assert_true(json is Array and (json as Array).size() == 3)
	assert_eq(str((json as Array)[0]["pattern"]), "solid")


func test_bad_away_kits_names_the_broken_field() -> void:
	var kit := {"shirt": "#ffffff", "shorts": "#000000"}
	var cases := [
		["red", "colours.away_kits: must be a list"],
		[[kit, kit, kit, kit], "colours.away_kits: must have 0 to 3 kits"],
		[["nope"], "colours.away_kits[0]: must be an object"],
		[[{"shirt": "red", "shorts": "#ffffff"}], "colours.away_kits[0].shirt: must be a hex colour"],
		[[{"shirt": "#ffffff", "shorts": "#12"}], "colours.away_kits[0].shorts: must be a hex colour"],
		[[{"shirt": "#ffffff", "shorts": "#000000", "pattern": "plaid"}],
			"colours.away_kits[0].pattern: must be one of"],
	]
	for raw in cases:
		var pair: Array = raw
		var club := _club()
		(club["colours"] as Dictionary)["away_kits"] = pair[0]
		var checked := CustomClubSchema.validate(club)
		assert_false(checked["ok"], "a bad away-kits file passed validation")
		assert_true(str(checked["errors"]).contains(str(pair[1])), str(checked["errors"]))
	var fitted := _club()
	(fitted["colours"] as Dictionary)["away_kits"] = "red"
	var report := LeagueSetupConstraints.scan("custom_club", {"custom_clubs": [
		{"file": str(fitted["id"]) + ".json", "doc": fitted}]})
	assert_false(_id_list(report).is_empty(), "the oracle missed a bad away-kits file")


func _id_list(report: Dictionary) -> Array:
	var out: Array = []
	for raw in report.get("breaches", []):
		var id := str((raw as Dictionary).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out


func _sides(home: Dictionary, away: Dictionary) -> Array:
	return [{"id": "H", "data": home}, {"id": "A", "data": away}]


func test_kits_assign_wears_away_kits_in_priority_order_and_falls_back_safely() -> void:
	var home := {"color": Color("#c8102e"), "shorts": Color.WHITE,
		"away_kits": [{"shirt": Color("#6cabdd"), "shorts": Color("#ffffff"),
			"pattern": "sash"}]}
	var away := {"color": Color("#1f7a4c"), "shorts": Color.WHITE,
		"away_kits": [
			{"shirt": Color("#c8102e"), "shorts": Color("#141a1f"), "pattern": "solid"},
			{"shirt": Color("#6cabdd"), "shorts": Color("#ffffff"), "pattern": "hoops"},
			{"shirt": Color("#f2d24b"), "shorts": Color("#141a1f"), "pattern": "sash"},
		]}
	var teams := _sides(home, away)
	Kits.assign(teams)
	assert_eq(Kits.shirt(teams[0]), Color("#c8102e"), "home side changed kit")
	assert_eq(Kits.shirt(teams[1]), Color("#6cabdd"), "away did not take Away 2")
	assert_eq(teams[1]["kit"]["pattern"], "hoops")
	var kept := _sides({"color": Color("#c8102e"), "shorts": Color.WHITE},
		{"color": Color("#6cabdd"), "shorts": Color.WHITE,
			"away_kits": [{"shirt": Color("#c8102e"), "shorts": Color.BLACK, "pattern": "solid"}]})
	Kits.assign(kept)
	assert_eq(Kits.shirt(kept[1]), Color("#6cabdd"), "non-clashing Home was not the fallback")
	var ladder := _sides({"color": Color("#c8102e"), "shorts": Color.WHITE},
		{"color": Color("#c8102e"), "shorts": Color.WHITE, "color_dark": Color("#5a0000"),
			"color_light": Color("#ff8080")})
	var configured := ladder.duplicate(true)
	configured[1]["data"]["away_kits"] = [
		{"shirt": Color("#c8102e"), "shorts": Color("#000000"), "pattern": "solid"},
		{"shirt": Color("#c8102e"), "shorts": Color("#ffffff"), "pattern": "stripes"},
		{"shirt": Color("#c8102e"), "shorts": Color("#000000"), "pattern": "halves"},
	]
	Kits.assign(ladder)
	Kits.assign(configured)
	assert_false(Kits.clash(Kits.shirt(ladder[1]), Kits.shirt(ladder[0])))
	assert_eq(configured[1]["kit"], ladder[1]["kit"],
		"all-clashing away kits did not use the automatic ladder")


func test_seeded_kit_clash_fuzz_respects_priority_and_never_clashes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var picks := [Color("#c8102e"), Color("#f4f4f2"), Color("#141a1f"), Color("#f2d24b"),
		Color("#6cabdd"), Color("#1f7a4c"), Color("#5a2d82"), Color("#f47a20")]
	for round_index in range(FUZZ_ROUNDS):
		var home_color: Color = picks[rng.randi_range(0, picks.size() - 1)] \
			if round_index % 3 != 0 else Color(rng.randf(), rng.randf(), rng.randf())
		var away_color: Color = picks[rng.randi_range(0, picks.size() - 1)] \
			if round_index % 4 != 0 else Color(rng.randf(), rng.randf(), rng.randf())
		var home := {"color": home_color, "shorts": Color("#ffffff"),
			"color_dark": Color("#141a1f"), "color_light": Color("#f4f4f2")}
		var away := {"color": away_color, "shorts": Color("#141a1f"),
			"color_dark": Color("#141a1f"), "color_light": Color("#f4f4f2")}
		var kits: Array = []
		for i in range(rng.randi_range(0, 3)):
			var shirt: Color = picks[rng.randi_range(0, picks.size() - 1)] \
				if rng.randf() < 0.7 else Color(rng.randf(), rng.randf(), rng.randf())
			var shorts: Color = Color(rng.randf(), rng.randf(), rng.randf())
			var pattern := str(CustomClubSchema.PATTERNS[i % CustomClubSchema.PATTERNS.size()])
			kits.append({"shirt": shirt, "shorts": shorts, "pattern": pattern})
		away["away_kits"] = kits
		var teams := _sides(home, away)
		Kits.assign(teams)
		assert_eq(Kits.shirt(teams[0]), home_color,
			"round %d changed the home shirt" % round_index)
		assert_false(Kits.clash(Kits.shirt(teams[0]), Kits.shirt(teams[1])),
			"round %d left clashing shirts" % round_index)
		var chosen := {}
		for raw in kits:
			var kit: Dictionary = raw
			var shirt: Color = kit["shirt"]
			if not Kits.clash(shirt, home_color):
				chosen = kit
				break
		if not chosen.is_empty():
			assert_eq(Kits.shirt(teams[1]), chosen["shirt"],
				"round %d skipped a non-clashing away kit" % round_index)
			assert_eq(teams[1]["kit"]["shorts"], chosen["shorts"])
			assert_eq(str(teams[1]["kit"]["pattern"]), str(chosen["pattern"]))
		elif not Kits.clash(away_color, home_color):
			assert_eq(Kits.shirt(teams[1]), away_color,
				"round %d did not fall back to Home" % round_index)
		else:
			var baseline := _sides(home.duplicate(true), away.duplicate(true))
			baseline[1]["data"].erase("away_kits")
			Kits.assign(baseline)
			assert_eq(teams[1]["kit"], baseline[1]["kit"],
				"round %d fallback drifted from the automatic ladder" % round_index)
