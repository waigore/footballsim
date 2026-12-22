extends GdToolsTest


const PLANT_PATH := "res://data/season_geometry_plants.json"
const ID := "C-GEOM-18"
const SEED := 2260
const FUZZ_ITERATIONS := 40
const CLUBS := 12

var template := {}


func before_all() -> void:
	template = _plant("finals_two_champions").get("overrides", {})


func _plant(name: String) -> Dictionary:
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	for spec in (corpus as Dictionary).get("plants", []):
		if str((spec as Dictionary).get("name", "")) == name:
			return spec
	return {}


func _ladder(rng: RandomNumberGenerator) -> Array:
	var ladder: Array = []
	for i in CLUBS:
		ladder.append("AUS%02d" % i)
	for i in range(ladder.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: String = ladder[i]
		ladder[i] = ladder[j]
		ladder[j] = held
	return ladder


func _single(a: String, b: String, ladder: Array, rng: RandomNumberGenerator) -> Dictionary:
	var high := a if ladder.find(a) < ladder.find(b) else b
	var low := b if high == a else a
	return {"home": high, "away": low, "winner": high if rng.randf() < 0.5 else low}


func _two_legs(a: String, b: String, ladder: Array, rng: RandomNumberGenerator) -> Dictionary:
	var tie := _single(a, b, ladder, rng)
	return {"home": tie["away"], "away": tie["home"], "winner": tie["winner"]}


func _season(ladder: Array, rng: RandomNumberGenerator) -> Dictionary:
	var ef := [_single(ladder[2], ladder[5], ladder, rng), _single(ladder[3], ladder[4], ladder, rng)]
	var through := [str(ef[0]["winner"]), str(ef[1]["winner"])]
	through.sort_custom(func(a: String, b: String) -> bool: return ladder.find(a) < ladder.find(b))
	var sf := [_two_legs(ladder[0], through[1], ladder, rng),
		_two_legs(ladder[1], through[0], ladder, rng)]
	var gf := [_single(str(sf[0]["winner"]), str(sf[1]["winner"]), ladder, rng)]
	return {"competition_id": "ALM", "ladder": ladder, "rounds": template["rounds"],
		"bracket": [{"id": "FINALS_EF", "ties": ef}, {"id": "FINALS_SF", "ties": sf},
			{"id": "FINALS_GF", "ties": gf}],
		"honours": [{"premiers": ladder[0], "champions": gf[0]["winner"]}]}


func _caught(ctx: Dictionary) -> bool:
	for item in GeometryFinalsScopes.bracket_breaches(ctx):
		if str((item as Dictionary)["id"]) == ID:
			return true
	return false


func _tie(ctx: Dictionary, round_at: int, tie_at: int) -> Dictionary:
	return ((ctx["bracket"] as Array)[round_at]["ties"] as Array)[tie_at]


func test_seeded_finals_brackets_are_green_and_each_drift_is_caught() -> void:
	for iteration in range(FUZZ_ITERATIONS):
		var rng := RandomNumberGenerator.new()
		rng.seed = SEED + iteration
		var ladder := _ladder(rng)
		var clean := _season(ladder, rng)
		assert_eq(GeometryFinalsScopes.bracket_breaches(clean), [],
			"seed %d built a clean bracket the oracle rejects" % (SEED + iteration))
		var flipped := clean.duplicate(true)
		var round_at := rng.randi_range(0, 2)
		var tie := _tie(flipped, round_at, 0)
		var home: String = tie["home"]
		tie["home"] = tie["away"]
		tie["away"] = home
		assert_true(_caught(flipped), "seed %d: a flipped host was missed" % (SEED + iteration))
		var outsider := clean.duplicate(true)
		_tie(outsider, round_at, 0)["winner"] = ladder[CLUBS - 1]
		assert_true(_caught(outsider), "seed %d: a winner who did not play was missed"
			% (SEED + iteration))
		var crowned := clean.duplicate(true)
		(crowned["honours"] as Array).append({"premiers": ladder[0], "champions": ladder[1]})
		assert_true(_caught(crowned), "seed %d: two Champions were missed" % (SEED + iteration))
		var premiers := clean.duplicate(true)
		(premiers["honours"] as Array)[0]["premiers"] = ladder[1]
		assert_true(_caught(premiers), "seed %d: the wrong Premiers were missed"
			% (SEED + iteration))


func test_an_unfinished_series_records_no_champion_and_keeps_its_order() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var ladder := _ladder(rng)
	var clean := _season(ladder, rng)
	var waiting := clean.duplicate(true)
	(waiting["bracket"] as Array).remove_at(2)
	waiting["honours"] = []
	assert_eq(GeometryFinalsScopes.bracket_breaches(waiting), [],
		"a series waiting on its Grand Final read as a breach")
	var early := clean.duplicate(true)
	(early["bracket"] as Array).remove_at(2)
	assert_true(_caught(early), "a Champion before the Grand Final was missed")
	var skipped := clean.duplicate(true)
	(skipped["bracket"] as Array)[1]["ties"] = []
	skipped["honours"] = []
	assert_true(_caught(skipped), "a Grand Final drawn before the semi-finals was missed")
	var short := clean.duplicate(true)
	((short["bracket"] as Array)[0]["ties"] as Array).remove_at(1)
	assert_true(_caught(short), "an elimination round short of a tie was missed")
	assert_eq(GeometryFinalsScopes.bracket_breaches({}), [], "an empty context read as a breach")


func test_the_finals_plant_trips_its_predicate() -> void:
	var spec := _plant("finals_two_champions")
	assert_eq(str(spec.get("scope", "")), "finals", "the finals plant left its scope")
	assert_eq(spec.get("expected", []), [ID], "the finals plant names another predicate")
	assert_true(_caught(spec.get("overrides", {})), "the two-Champion plant was not caught")
