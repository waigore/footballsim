class_name MarketClauses
extends RefCounted


const SALT_PRESENCE := 53
const SALT_MULTIPLIER := 54
const MARKER_KEY := "clause_rule_from_rowid"


static func price(player: Dictionary, club: Dictionary, start_date: String,
		end_date: String, save_seed: int, potential: int = 0) -> int:
	var association := MarketEligibility.association_of_club(club)
	var player_id := str(player.get("id", ""))
	if not holds(save_seed, player_id, start_date, association):
		return 0
	var key := "clause|%s|%s" % [player_id, start_date]
	var ovr := int(player.get("ovr", 0))
	var age := int(player.get("age", 0))
	var pot := potential if potential > 0 else ovr
	var valuation := MarketValuation.value(player, {"end_date": end_date}, start_date)
	var ask := MarketRules.number("clause", "ask_multiple", 1.5)
	var ceiling := MarketRules.number("clause", "max_multiple", 2.0)
	var multiplier := ask + MarketSeed.unit(save_seed, key, SALT_MULTIPLIER) * (ceiling - ask)
	if age > 0 and age <= MarketRules.count("clause", "prospect_max_age", 21) \
			and pot >= ovr + MarketRules.count("clause", "prospect_pot_gap", 4):
		multiplier = minf(multiplier + MarketRules.number("clause", "prospect_bonus", 0.25),
			MarketRules.number("clause", "prospect_cap", 2.25))
	var raw := float(valuation) * multiplier
	var step := step_for(raw)
	var rounded := int(round(raw / float(step))) * step
	var base := maxi(rounded, MarketRules.count("clause", "floor", 100000))
	if valuation > 0:
		var minimum := int(ceil(float(valuation) * ask / float(step))) * step
		base = maxi(base, minimum)
	return base


static func mandatory_associations() -> Array:
	return _associations("mandatory_associations")


static func prohibited_associations() -> Array:
	return _associations("prohibited_associations")


static func override_associations(mandatory: Array, prohibited: Array) -> void:
	var clause: Dictionary = MarketRules.section("clause")
	clause["mandatory_associations"] = mandatory.duplicate()
	clause["prohibited_associations"] = prohibited.duplicate()


static func floor_value() -> int:
	return int(MarketRules.count("clause", "floor", 100000))


static func ask_multiple() -> float:
	return MarketRules.number("clause", "ask_multiple", 1.5)


static func max_multiple() -> float:
	return MarketRules.number("clause", "max_multiple", 2.0)


static func prospect_max_age() -> int:
	return int(MarketRules.count("clause", "prospect_max_age", 21))


static func prospect_pot_gap() -> int:
	return int(MarketRules.count("clause", "prospect_pot_gap", 4))


static func round_major_threshold() -> int:
	return int(MarketRules.count("clause", "round_major_threshold", 1000000))


static func round_major() -> int:
	return maxi(int(MarketRules.count("clause", "round_major", 100000)), 1)


static func round_minor() -> int:
	return maxi(int(MarketRules.count("clause", "round_minor", 10000)), 1)


static func contract_knobs() -> Dictionary:
	return MarketRules.section("contract")


static func prospect_cap() -> float:
	return MarketRules.number("clause", "prospect_cap", 2.25)


static func holds(save_seed: int, player_id: String, start_date: String,
		association: String) -> bool:
	if _associations("prohibited_associations").has(association):
		return false
	if _associations("mandatory_associations").has(association):
		return true
	var share := MarketRules.number("clause", "optional_share", 0.2)
	return MarketSeed.unit(save_seed, "clause|%s|%s" % [player_id, start_date],
		SALT_PRESENCE) < share


static func resolve_potential(ovr: int, development: int, extras: Variant = null) -> int:
	if development > 0:
		return development
	var parsed: Variant = extras
	if typeof(parsed) == TYPE_STRING:
		var text := str(parsed).strip_edges()
		if text.begins_with("{"):
			var json := JSON.new()
			parsed = json.data if json.parse(text) == OK else null
		else:
			parsed = null
	if parsed is Dictionary:
		var stored := int((parsed as Dictionary).get("potential", 0))
		if stored > 0:
			return stored
	return ovr


static func step_for(amount) -> int:
	var threshold := float(MarketRules.count("clause", "round_major_threshold", 1000000))
	if float(amount) >= threshold:
		return maxi(MarketRules.count("clause", "round_major", 100000), 1)
	return maxi(MarketRules.count("clause", "round_minor", 10000), 1)


static func rounded(amount: int) -> bool:
	if amount <= 0:
		return true
	return amount % step_for(amount) == 0


static func associations(key: String) -> Array:
	return _associations(key)


static func _associations(key: String) -> Array:
	var out: Array = []
	var raw: Variant = MarketRules.section("clause").get(key, [])
	if raw is Array:
		for item in raw:
			out.append(str(item))
	return out


static func marker() -> int:
	if not PLDatabase.table_exists("save_meta"):
		return -1
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;", [MARKER_KEY])
	if row.is_empty():
		return -1
	return int(str(row.get("value", "")))


static func top_rowid() -> int:
	if not PLDatabase.table_exists("player_contract"):
		return 0
	var row := PLDatabase.row("SELECT COALESCE(MAX(rowid), 0) AS n FROM player_contract;")
	return int(row.get("n", 0))


static func set_marker(save: LeagueSave, value: int) -> bool:
	if save == null or not save.ensure_open():
		return false
	return save.put_meta(MARKER_KEY, str(value))


static func arm_marker(save: LeagueSave = null) -> bool:
	if marker() >= 0:
		return true
	if not PLDatabase.table_exists("player_contract"):
		return true
	var mark := int(PLDatabase.row(
		"SELECT COALESCE(MAX(rowid), 0) AS n FROM player_contract;").get("n", 0))
	return _put_marker(MARKER_KEY, mark, save)


static func _put_marker(key: String, value: int, save: LeagueSave) -> bool:
	if save == null:
		save = LeagueSave.current
	if save != null and save.ensure_open():
		return save.put_meta(key, str(value))
	return PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES (?, ?) "
		+ "ON CONFLICT(key) DO UPDATE SET value = excluded.value;", [key, str(value)])


static func seed_value() -> int:
	if LeagueSave.current != null:
		return int(str(LeagueSave.current.meta.get("seed", "0")))
	return db_seed()


static func db_seed() -> int:
	if not PLDatabase.table_exists("save_meta"):
		return 0
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'seed';")
	return int(str(row.get("value", "0")))
