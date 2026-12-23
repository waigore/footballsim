class_name MarketResidency
extends RefCounted


const TABLE := "player_residency"

static var _key := ""
static var _passports: Dictionary = {}


static func available() -> bool:
	return PLDatabase.table_exists(TABLE)


static func rules() -> Dictionary:
	var found: Variant = MarketRules.section("pipeline").get("residency", {})
	return found if found is Dictionary else {}


static func threshold_days(nationality: String, association: String) -> int:
	var rule: Variant = rules().get(association, {})
	if not rule is Dictionary or nationality.strip_edges() == "":
		return 0
	if MarketNationalities.exempt(nationality, association):
		return 0
	var only: Variant = (rule as Dictionary).get("nationalities", [])
	if only is Array and not (only as Array).is_empty() \
			and not (only as Array).has(MarketNationalities.code_of(nationality)):
		return 0
	return int(round(float((rule as Dictionary).get("years", 0)) * 365.0))


static func month(date: String) -> int:
	if date == "" or not available() or rules().is_empty():
		return 0
	var world := world()
	var done := rows()
	var writes: Array = []
	var granted := 0
	for raw in world["players"]:
		var player: Dictionary = raw
		var player_id := str(player.get("id", ""))
		var association := str(player.get("country", ""))
		var known: Dictionary = done.get(player_id + "|" + association, {})
		if str(known.get("granted_on", "")) != "":
			continue
		var threshold := threshold_days(str(player.get("nationality", "")), association)
		if threshold <= 0:
			continue
		var days := count(world, player_id, association, date)
		var grant := ""
		var passport := ""
		if days >= threshold:
			grant = date
			passport = MarketNationalities.display(association)
			granted += 1
		writes.append([player_id, association, days, threshold, date, grant, passport])
	if not writes.is_empty():
		PLDatabase.update_many(
			"INSERT OR REPLACE INTO player_residency (player_id, association, days, "
			+ "threshold_days, checked_on, granted_on, nationality) VALUES (?, ?, ?, ?, ?, ?, ?);",
			writes)
	if granted > 0:
		invalidate()
	return granted


static func rows() -> Dictionary:
	var out := {}
	if not available():
		return out
	for row in PLDatabase.rows("SELECT * FROM player_residency ORDER BY player_id, association;"):
		out[str(row.get("player_id", "")) + "|" + str(row.get("association", ""))] = row
	return out


static func progress(player_id: String, today: String) -> Array:
	var out: Array = []
	if player_id == "" or not available():
		return out
	for row in PLDatabase.rows(
			"SELECT * FROM player_residency WHERE player_id = ? ORDER BY association;", [player_id]):
		var item: Dictionary = row
		var left := int(item.get("threshold_days", 0)) - int(item.get("days", 0))
		item["eta"] = ""
		if str(item.get("granted_on", "")) == "" and today != "" and left > 0:
			item["eta"] = FixtureCalendar.add_days(today, left).substr(0, 7)
		out.append(item)
	return out


static func world() -> Dictionary:
	var codes: Array = rules().keys()
	codes.sort()
	var out := {"players": [], "spans": {}, "stints": {}}
	if codes.is_empty():
		return out
	var marks := ", ".join(PackedStringArray(codes.map(func(_code) -> String: return "?")))
	out["players"] = PLDatabase.rows(
		"SELECT p.id, p.nationality, p.club_id, c.country FROM player p "
		+ "JOIN club c ON c.id = p.club_id WHERE c.stub = 0 AND c.country IN (" + marks + ") "
		+ "ORDER BY p.id;", codes)
	var spans := {}
	for row in PLDatabase.rows(
			"SELECT h.player_id, c.country, h.from_date, h.to_date FROM player_history h "
			+ "JOIN club c ON c.id = h.club_id WHERE h.kind IN ('spell', 'loan') "
			+ "AND c.country IN (" + marks + ");", codes):
		var list: Array = spans.get(str(row.get("player_id", "")), [])
		list.append([str(row.get("country", "")), str(row.get("from_date", "")),
			str(row.get("to_date", ""))])
		spans[str(row.get("player_id", ""))] = list
	out["spans"] = spans
	out["stints"] = _stints(out["players"])
	return out


static func count(world: Dictionary, player_id: String, association: String, date: String) -> int:
	var cut := FixtureCalendar.days_from(date)
	var spans: Array = []
	for raw in (world.get("spans", {}) as Dictionary).get(player_id, []):
		var span: Array = raw
		if str(span[0]) == association:
			spans.append([FixtureCalendar.days_from(str(span[1])),
				FixtureCalendar.days_from(str(span[2]))])
	var stint: Dictionary = (world.get("stints", {}) as Dictionary).get(player_id, {})
	if str(stint.get("country", "")) == association and str(stint.get("start", "")) != "":
		spans.append([FixtureCalendar.days_from(str(stint["start"])), cut])
	return _union(spans, cut)


static func exempt(player_id: String, association: String) -> bool:
	if player_id == "" or association == "":
		return false
	var passport := str(passports().get(player_id, ""))
	return passport != "" and MarketNationalities.exempt(passport, association)


static func passports() -> Dictionary:
	var key := PLDatabase.current_path()
	if key == _key:
		return _passports
	_key = key
	_passports = {}
	if not available():
		return _passports
	for row in PLDatabase.rows(
			"SELECT player_id, nationality FROM player_residency WHERE granted_on <> '' "
			+ "ORDER BY granted_on, association;"):
		if not _passports.has(str(row.get("player_id", ""))):
			_passports[str(row.get("player_id", ""))] = str(row.get("nationality", ""))
	return _passports


static func invalidate() -> void:
	_key = ""
	_passports = {}


static func _stints(players: Array) -> Dictionary:
	var at := {}
	for raw in players:
		at[str((raw as Dictionary).get("id", ""))] = raw
	var arrived := {}
	for row in PLDatabase.rows(
			"SELECT player_id, MAX(to_date) AS arrived FROM player_history GROUP BY player_id;"):
		arrived[str(row.get("player_id", ""))] = str(row.get("arrived", ""))
	var out := {}
	for row in PLDatabase.rows(
			"SELECT player_id, club_id, start_date FROM player_contract "
			+ "WHERE status IN ('active', 'renewed') ORDER BY start_date;"):
		_stint(out, at, arrived, row, str(row.get("club_id", "")))
	for row in PLDatabase.rows(
			"SELECT player_id, loanee_club_id, start_date FROM player_loan WHERE status = 'active';"):
		var player: Dictionary = at.get(str(row.get("player_id", "")), {})
		if str(player.get("club_id", "")) == str(row.get("loanee_club_id", "")):
			out[str(row.get("player_id", ""))] = {"country": str(player.get("country", "")),
				"start": str(row.get("start_date", ""))}
	return out


static func _stint(out: Dictionary, at: Dictionary, arrived: Dictionary, row: Dictionary,
		club_id: String) -> void:
	var player_id := str(row.get("player_id", ""))
	var player: Dictionary = at.get(player_id, {})
	if player.is_empty() or str(player.get("club_id", "")) != club_id or out.has(player_id):
		return
	var start := str(row.get("start_date", ""))
	if start == "" or start < str(arrived.get(player_id, "")):
		return
	out[player_id] = {"country": str(player.get("country", "")), "start": start}


static func _union(spans: Array, cut: int) -> int:
	var clipped: Array = []
	for raw in spans:
		var span: Array = raw
		var low := int(span[0])
		var high := mini(int(span[1]), cut)
		if low > 0 and high > low:
			clipped.append([low, high])
	clipped.sort_custom(func(a, b) -> bool: return int(a[0]) < int(b[0]))
	var total := 0
	var open_low := -1
	var open_high := -1
	for span in clipped:
		if open_low < 0 or int(span[0]) > open_high:
			if open_low >= 0:
				total += open_high - open_low
			open_low = int(span[0])
			open_high = int(span[1])
		else:
			open_high = maxi(open_high, int(span[1]))
	if open_low >= 0:
		total += open_high - open_low
	return total
