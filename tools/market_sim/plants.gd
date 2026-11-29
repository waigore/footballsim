class_name MarketPlants
extends RefCounted


const PATH := "res://data/market_plants.json"

static var _loaded := false
static var _plants: Array = []
static var _by_name: Dictionary = {}


static func all() -> Array:
	_ensure()
	return _plants


static func names() -> Array:
	var out: Array = []
	for spec in all():
		out.append(str(spec.get("name", "")))
	return out


static func has(name: String) -> bool:
	_ensure()
	return _by_name.has(name)


static func plant(name: String) -> Dictionary:
	_ensure()
	var spec = _by_name.get(name, {})
	return spec if typeof(spec) == TYPE_DICTIONARY else {}


static func expected(spec: Dictionary) -> Array:
	var out: Array = []
	for raw_id in spec.get("expected", []):
		out.append(str(raw_id))
	return out


static func scope(spec: Dictionary, fallback: String = "world") -> String:
	return str(spec.get("scope", fallback))


static func sql(spec: Dictionary) -> Array:
	var out: Array = []
	for statement in spec.get("sql", []):
		out.append(str(statement))
	return out


static func apply_sql(spec: Dictionary, deal_id: String) -> void:
	for statement in sql(spec):
		var args: Array = []
		for _i in range(statement.count("?")):
			args.append(deal_id)
		PLDatabase.execute(statement, args)


static func overrides(spec: Dictionary, deal_id: String) -> Dictionary:
	var raw = spec.get("overrides", {})
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in raw:
		out[str(key)] = _value(raw[key], deal_id)
	return out


static func _value(raw, deal_id: String) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY or not raw.has("resolve"):
		return raw
	match str(raw.get("resolve", "")):
		"cash_bump":
			return _cash_bump(int(raw.get("delta", 1)))
		"club_delta":
			var deltas := {}
			deltas[_club(str(raw.get("club", "buyer")), deal_id)] = int(raw.get("delta", 0))
			return deltas
		"headroom_delta":
			var headrooms := {}
			var club_id := _club(str(raw.get("club", "buyer")), deal_id)
			headrooms[club_id] = MarketFinance.ffp_headroom(club_id) + int(raw.get("delta", 0))
			return headrooms
		"kinds_plus":
			var kinds: Array = MarketFinance.KINDS.duplicate()
			for name in raw.get("names", []):
				kinds.append(str(name))
			return kinds
	return raw


static func _club(reference: String, deal_id: String) -> String:
	if reference in ["buyer", "to"]:
		return str(PLDatabase.row("SELECT to_club_id FROM deal WHERE id = ?;",
			[deal_id]).get("to_club_id", ""))
	if reference in ["seller", "from"]:
		return str(PLDatabase.row("SELECT from_club_id FROM deal WHERE id = ?;",
			[deal_id]).get("from_club_id", ""))
	return reference


static func _cash_bump(delta: int) -> Callable:
	return func(_pounds: int, _code: String) -> void:
		PLDatabase.execute("UPDATE club_finance SET cash = cash + ? WHERE club_id = "
			+ "(SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1);", [delta])


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var text := FileAccess.get_file_as_string(PATH)
	if text == "":
		return
	var doc = JSON.parse_string(text)
	if typeof(doc) != TYPE_DICTIONARY:
		return
	for spec in doc.get("plants", []):
		if typeof(spec) != TYPE_DICTIONARY:
			continue
		var name := str(spec.get("name", ""))
		if name == "":
			continue
		_plants.append(spec)
		_by_name[name] = spec
