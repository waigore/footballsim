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


static func miss(spec: Dictionary) -> bool:
	return bool(spec.get("miss", false))


static func scope(spec: Dictionary, fallback: String = "world") -> String:
	return str(spec.get("scope", fallback))


static func season_index(spec: Dictionary) -> int:
	if spec.has("season"):
		return int(spec.get("season", -1))
	return -1


static func sql(spec: Dictionary) -> Array:
	var out: Array = []
	for statement in spec.get("sql", []):
		if typeof(statement) == TYPE_DICTIONARY:
			out.append(statement)
		else:
			out.append(str(statement))
	return out


static func apply_sql(spec: Dictionary, deal_id: String) -> void:
	for raw in sql(spec):
		if typeof(raw) == TYPE_DICTIONARY:
			_execute(str((raw as Dictionary).get("sql", "")),
				(raw as Dictionary).get("binds", []), deal_id)
		else:
			_execute(str(raw), [], deal_id)


static func _execute(statement: String, binds: Array, deal_id: String) -> void:
	var args: Array = []
	if binds.is_empty():
		for _i in range(statement.count("?")):
			args.append(deal_id)
	else:
		for bind in binds:
			args.append(_bind(str(bind), deal_id))
	PLDatabase.execute(statement, args)


static func _bind(name: String, deal_id: String) -> Variant:
	match name:
		"deal":
			return deal_id
		"prize_season":
			return int(_prize_row().get("season_index", 0))
		"prize_counterparty":
			return str(_prize_row().get("counterparty", ""))
		"tv_counterparty":
			var parts := str(_prize_row().get("counterparty", "")).split(":", true, 1)
			return "tv:" + str(parts[0])
	return name


static func _prize_row() -> Dictionary:
	return PLDatabase.row("SELECT season_index, counterparty FROM club_ledger WHERE kind = ? "
		+ "AND counterparty LIKE 'PL:%' ORDER BY id LIMIT 1;", [MarketFinance.KIND_PRIZE])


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
		"embargo_force":
			var flags := {}
			var forced := _club(str(raw.get("club", "buyer")), deal_id)
			if forced == "":
				forced = _rich_club()
			flags[forced] = bool(raw.get("on", true))
			return flags
		"state_flip":
			_flip_state()
			return {}
	return raw


static func _rich_club() -> String:
	return str(PLDatabase.row(
		"SELECT c.id AS id FROM club c JOIN club_finance f ON f.club_id = c.id "
		+ "WHERE c.stub = 0 ORDER BY f.cash DESC, c.id LIMIT 1;").get("id", ""))


static func _flip_state() -> void:
	var season := int(str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'season_index';").get("value", "0")))
	var club_id := str(PLDatabase.row(
		"SELECT c.id AS id FROM club c JOIN club_finance f ON f.club_id = c.id "
		+ "WHERE c.stub = 0 ORDER BY c.id LIMIT 1;").get("id", ""))
	if club_id == "":
		return
	var derived := MarketFFPSanctions.derived_state(club_id, season)
	var flipped := "breach" if derived != "breach" else "compliant"
	PLDatabase.execute("UPDATE club_finance SET ffp_state = ? WHERE club_id = ?;",
		["%d:%s" % [season, flipped], club_id])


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
