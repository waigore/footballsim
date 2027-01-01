class_name MarketShortlist
extends RefCounted


static var _key := ""
static var _pool: Array = []
static var _by_group: Dictionary = {}
static var _position: Dictionary = {}
static var _potential: Dictionary = {}


static func reset() -> void:
	_key = ""
	_pool = []
	_by_group = {}
	_position = {}
	_potential = {}


static func index(save: LeagueSave) -> Array:
	var key := _pool_key(save)
	if key == _key and not _pool.is_empty():
		return _pool
	_key = key
	_pool = []
	_by_group = {}
	_position = {}
	_potential = {}
	var join := ""
	var pot_column := "0"
	if DevelopmentView.available():
		join = " LEFT JOIN player_development d ON d.player_id = p.id"
		pot_column = "COALESCE(d.potential, 0)"
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.pos, p.ovr, p.age, " + pot_column + " AS potential "
			+ "FROM player p JOIN club c ON c.id = p.club_id" + join
			+ " WHERE c.stub = 0 AND p.club_id <> ''"
			+ PlayerRoster.senior() + " ORDER BY p.ovr, p.id;"):
		var entry := {
			"id": str(row.get("id", "")), "club_id": str(row.get("club_id", "")),
			"pos": str(row.get("pos", "")),
			"group": MarketNeeds.group_of(str(row.get("pos", ""))),
			"ovr": int(row.get("ovr", 0)), "age": int(row.get("age", 0)),
			"potential": int(row.get("potential", 0)),
		}
		_position[str(entry["id"])] = _pool.size()
		_potential[str(entry["id"])] = int(entry["potential"])
		_pool.append(entry)
	for i in range(_pool.size()):
		var entry: Dictionary = _pool[i]
		var group := str(entry["group"])
		if not _by_group.has(group):
			_by_group[group] = []
		(_by_group[group] as Array).append(i)
	return _pool


static func potential_of(player_id: String) -> int:
	return int(_potential.get(player_id, 0))


static func move(player_id: String, club_id: String) -> void:
	if player_id == "" or not _position.has(player_id):
		return
	(_pool[int(_position[player_id])] as Dictionary)["club_id"] = club_id


static func rebuild_for(player_id: String, new_club: String) -> void:
	move(player_id, new_club)


static func _pool_key(save: LeagueSave) -> String:
	if save == null:
		return ""
	return "%s#%d#%s" % [PLDatabase.current_path(), save.season_index(),
		str(save.meta.get("seed", "0"))]


static func candidates(save: LeagueSave, date: String, club_id: String, group: String,
		ceiling: int) -> Array:
	if club_id == "" or group == "":
		return []
	index(save)
	if not _by_group.has(group):
		return []
	var profile := MarketNeeds.profile(club_id)
	var median := int(profile.get("median", 0))
	var severity_value := 0.0
	for want in MarketNeeds.wants(profile):
		if str(want.get("group", "")) == group:
			severity_value = float(want.get("severity", 0.0))
	var low := median - 6
	if severity_value >= 0.5:
		low = median - 1
	var highest := maxi(ceiling, low + 1)
	var seed_value := _seed(save)
	var scored: Array = []
	for index_in_pool in _by_group[group]:
		var entry: Dictionary = _pool[int(index_in_pool)]
		if str(entry["club_id"]) == club_id:
			continue
		var ovr := int(entry["ovr"])
		if ovr < low or ovr > highest:
			continue
		var score := absf(float(ovr) - float(median))
		score += MarketSeed.unit(seed_value, "%s|%s|%s" % [date, club_id, str(entry["id"])], 11)
		scored.append({"id": str(entry["id"]), "score": score})
	scored.sort_custom(func(a, b): return float(a["score"]) < float(b["score"]))
	var cap := maxi(MarketRules.count("ai", "shortlist_cap", 50), 1)
	if scored.size() > cap:
		scored.resize(cap)
	var out: Array = []
	for entry in scored:
		out.append(str(entry["id"]))
	return out


static func _seed(save: LeagueSave) -> int:
	if save == null:
		return 0
	return absi(int(str(save.meta.get("seed", "0"))))
