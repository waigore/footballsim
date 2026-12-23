extends GdToolsTest


const PLANT_PATH := "res://data/season_geometry_plants.json"
const ID := "C-GEOM-21"
const SEED := 2261
const FUZZ_ITERATIONS := 40
const CLUBS := 12
const BANDS := ["ACLE", "ACLE", "ACL2"]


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


func _countries(ladder: Array, rng: RandomNumberGenerator) -> Dictionary:
	var order := ladder.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: String = order[i]
		order[i] = order[j]
		order[j] = held
	var out := {}
	out[str(order[0])] = "AUS"
	out[str(order[1])] = "AUS"
	out[str(order[2])] = "AUS"
	out[str(order[3])] = "NZL"
	for i in range(4, CLUBS):
		out[str(order[i])] = "NZL" if rng.randf() < 0.4 else "AUS"
	return out


func _rows(ladder: Array, countries: Dictionary) -> Array:
	var rows: Array = []
	var seated := 0
	for raw in ladder:
		var club := str(raw)
		var country := str(countries.get(club, ""))
		var row := {"club_id": club, "country": country, "continental_comp": ""}
		if country == "AUS" and seated < BANDS.size():
			row["continental_comp"] = BANDS[seated]
			seated += 1
		rows.append(row)
	return rows


func _ids(found: Array) -> Array:
	var out: Array = []
	for raw in found:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func test_seeded_projection_bands_stay_off_new_zealand_and_drift_is_caught() -> void:
	for iteration in range(FUZZ_ITERATIONS):
		var rng := RandomNumberGenerator.new()
		rng.seed = SEED + iteration
		var ladder := _ladder(rng)
		var countries := _countries(ladder, rng)
		var rows := _rows(ladder, countries)
		assert_eq(GeometryAsiaScopes.band_breaches({"rows": rows}), [],
			"seed %d built a clean projection the oracle rejects" % (SEED + iteration))
		var nz_club := ""
		for club in countries:
			if str(countries[club]) == "NZL":
				nz_club = str(club)
				break
		var drifted := {"rows": rows.duplicate(true)}
		for raw in drifted["rows"]:
			var row: Dictionary = raw
			if str(row["club_id"]) == nz_club:
				row["continental_comp"] = "ACLE"
				break
		assert_true(_ids(GeometryAsiaScopes.band_breaches(drifted)).has(ID),
			"seed %d: a New Zealand club holding a band was missed" % (SEED + iteration))
		var doubled := {"rows": rows.duplicate(true)}
		((doubled["rows"] as Array)[0] as Dictionary)["continental_comp"] = "ACL2"
		((doubled["rows"] as Array)[1] as Dictionary)["continental_comp"] = "ACL2"
		assert_true(_ids(GeometryAsiaScopes.band_breaches(doubled)).has(ID),
			"seed %d: a second ACL Two place was missed" % (SEED + iteration))


func test_the_afc_band_plant_trips_its_predicate() -> void:
	var spec := _plant("new_zealand_asian_band")
	assert_eq(str(spec.get("scope", "")), "asia", "the Asian-band plant left its scope")
	assert_eq(spec.get("expected", []), [ID], "the Asian-band plant names another predicate")
	var found := _ids(GeometryAsiaScopes.band_breaches(spec.get("overrides", {})))
	assert_true(found.has(ID), "the New Zealand Asian-band plant was not caught")
