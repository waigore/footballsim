class_name CustomCompetitionCatalogue
extends RefCounted


const PLAYABLE := ["league", "cup", "supercup"]

static var _shipped: Dictionary = {}


static func shipped() -> Dictionary:
	if _shipped.is_empty():
		_shipped = build()
	return _shipped


static func install(catalogue: Dictionary) -> void:
	_shipped = catalogue.duplicate(true)


static func forget() -> void:
	_shipped = {}


static func build() -> Dictionary:
	var competitions := {}
	for row in PLDatabase.rows("SELECT id, name, short_name, country, rules FROM competition "
			+ "ORDER BY rowid;"):
		var parsed: Variant = JSON.parse_string(str(row.get("rules", "{}")))
		var rules: Dictionary = parsed if parsed is Dictionary else {}
		competitions[str(row["id"])] = {"name": str(row.get("name", "")),
			"short": str(row.get("short_name", "")), "country": str(row.get("country", "")),
			"kind": str(rules.get("kind", "league")), "rules": rules, "clubs": []}
	var clubs := {}
	var names := {}
	var stubs := {}
	for row in PLDatabase.rows("SELECT id, name, competition_id, country, stub FROM club "
			+ "ORDER BY rowid;"):
		var cid := str(row.get("competition_id", ""))
		if int(row.get("stub", 0)) != 0:
			var tag := str(row.get("country", ""))
			stubs[tag] = int(stubs.get(tag, 0)) + 1
			continue
		clubs[str(row["id"])] = cid
		names[str(row["id"])] = str(row.get("name", ""))
		if competitions.has(cid):
			((competitions[cid] as Dictionary)["clubs"] as Array).append(str(row["id"]))
	var chains := {}
	for country in LeagueTiers.countries():
		chains[str(country)] = LeagueTiers.chain(str(country))
	return {"competitions": competitions, "clubs": clubs, "names": names, "stubs": stubs,
		"chains": chains}


static func playable(catalogue: Dictionary = {}) -> Array:
	var cat := catalogue if not catalogue.is_empty() else shipped()
	var out: Array = []
	for cid in cat.get("competitions", {}):
		if PLAYABLE.has(str((cat["competitions"][cid] as Dictionary).get("kind", ""))):
			out.append(str(cid))
	return out


static func country_of_tier(catalogue: Dictionary, competition_id: String) -> String:
	var chains: Dictionary = catalogue.get("chains", {})
	for country in chains:
		if (chains[country] as Array).has(competition_id):
			return str(country)
	return ""


static func tier_index(catalogue: Dictionary, competition_id: String) -> int:
	var country := country_of_tier(catalogue, competition_id)
	if country == "":
		return -1
	return ((catalogue["chains"] as Dictionary)[country] as Array).find(competition_id)


static func is_bottom(catalogue: Dictionary, competition_id: String) -> bool:
	var country := country_of_tier(catalogue, competition_id)
	if country == "":
		return false
	var chain: Array = (catalogue["chains"] as Dictionary)[country]
	return chain.back() == competition_id


static func values_of(catalogue: Dictionary, key: String) -> Array:
	var out: Array = [""]
	for cid in catalogue.get("competitions", {}):
		var value := str(((catalogue["competitions"][cid] as Dictionary).get("rules", {}) \
			as Dictionary).get(key, ""))
		if not out.has(value):
			out.append(value)
	return out


static func saved_clubs() -> Dictionary:
	var out := {}
	for entry in CustomClubStore.list().get("clubs", []):
		out[str((entry as Dictionary).get("id", ""))] = true
	return out
