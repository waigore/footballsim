class_name SeasonMidseasonCache
extends RefCounted


const CHUNK_CLUBS := 64
const PROCESS_STEP := 32

var clubs := {}
var stubs := {}
var attrs := {}
var loaded := false
var _pending_ids: Array = []
var _pending_info := {}
var _pending_players := {}
var _pending_index := 0
var _sums := {}
var _comps := {}
var _repo_ready := false


static func club_ids(competitions: Array, save: LeagueSave, extra_comps: Array = []) -> Array:
	var out := {}
	if save == null or not save.ensure_open():
		return []
	if not competitions.is_empty():
		for row in PLDatabase.select_in(
				"SELECT id FROM club WHERE", "competition_id", competitions, " ORDER BY id;"):
			out[str(row["id"])] = true
	var extras: Array = []
	for raw in extra_comps:
		var cid := str(raw)
		if cid != "" and not extras.has(cid):
			extras.append(cid)
	if not extras.is_empty():
		var marks := ConstraintCommon.marks(extras.size())
		for row in PLDatabase.rows(
				"SELECT DISTINCT home_club_id AS id FROM league_fixture WHERE competition_id IN ("
				+ marks + ") UNION SELECT DISTINCT away_club_id AS id FROM league_fixture "
				+ "WHERE competition_id IN (" + marks + ");", extras + extras):
			var cid := str(row.get("id", ""))
			if cid != "":
				out[cid] = true
		for row in PLDatabase.select_in(
				"SELECT DISTINCT m.member_id AS id FROM competition_member m "
				+ "JOIN club c ON c.id = m.member_id WHERE m.member_kind = 'club' AND",
				"m.competition_id", extras, ";"):
			var cid := str(row.get("id", ""))
			if cid != "":
				out[cid] = true
	var ids: Array = out.keys()
	ids.sort()
	return ids


func prepare(ids: Array) -> Array:
	var chunks: Array = []
	var i := 0
	while i < ids.size():
		chunks.append(ids.slice(i, mini(i + CHUNK_CLUBS, ids.size())))
		i += CHUNK_CLUBS
	return chunks


func has_pending() -> bool:
	return _pending_index < _pending_ids.size()


func fetch_chunk(ids: Array) -> void:
	_pending_ids = ids.duplicate()
	_pending_info.clear()
	_pending_players.clear()
	_pending_index = 0
	if ids.is_empty():
		return
	var marks := ConstraintCommon.marks(ids.size())
	for row in PLDatabase.rows(
			"SELECT id, name, short, abbr, country, competition_id, formation, stub, region "
			+ "FROM club WHERE id IN (" + marks + ");", ids):
		_pending_info[str(row["id"])] = row
	for row in PLDatabase.rows(
			"SELECT id, club_id, role, pos, sho, pas, dri, def, phy, ovr, gk_div, gk_han, "
			+ "gk_kic, gk_ref, gk_spd, squad, ord FROM player WHERE club_id IN (" + marks + ")"
			+ PlayerRoster.senior() + " AND squad <> 'bench' ORDER BY club_id, ord;", ids):
		var club_id := str(row["club_id"])
		if not _pending_players.has(club_id):
			_pending_players[club_id] = []
		(_pending_players[club_id] as Array).append(row)


func process_pending(limit: int = 0) -> void:
	var stop := _pending_ids.size() if limit <= 0 else mini(_pending_index + limit,
		_pending_ids.size())
	while _pending_index < stop:
		_build_club(str(_pending_ids[_pending_index]))
		_pending_index += 1
	if _pending_index >= _pending_ids.size():
		_pending_ids = []
		_pending_info.clear()
		_pending_players.clear()
		_pending_index = 0


func load_chunk(ids: Array) -> void:
	fetch_chunk(ids)
	process_pending(0)


func _build_club(club_id: String) -> void:
	var info: Dictionary = _pending_info.get(club_id, {})
	var raws: Array = _pending_players.get(club_id, [])
	var ids := PackedStringArray()
	var poses := PackedStringArray()
	var gws := PackedFloat64Array()
	var aws := PackedFloat64Array()
	var outfield := 0
	for raw in raws:
		var row: Dictionary = raw
		var role := str(row.get("role", ""))
		var pos := str(row.get("pos", role))
		if role != "GK" and pos != "GK":
			outfield += 1
	for raw in raws:
		var row: Dictionary = raw
		var role := str(row.get("role", ""))
		var pos := str(row.get("pos", role))
		var gw := 0.0
		var aw := 0.0
		if not (outfield > 0 and (role == "GK" or pos == "GK")):
			gw = float(MatchEvents.GOAL_SHARE.get(role, 0.01)) \
				* (0.55 + float(row.get("sho", 50)) / 100.0)
			aw = float(MatchEvents.ASSIST_SHARE.get(role, 0.01)) \
				* (0.55 + float(row.get("pas", 50)) / 100.0)
		ids.append(str(row.get("id", "")))
		poses.append(pos)
		gws.append(gw)
		aws.append(aw)
	var count := ids.size()
	var lineup: Array = []
	lineup.resize(count)
	var strength := _strength_of(raws)
	var team := {"id": club_id, "name": str(info.get("name", "")),
		"short": str(info.get("short", "")), "abbr": str(info.get("abbr", "")),
		"country": str(info.get("country", "")),
		"region": str(info.get("region", "")),
		"competition_id": str(info.get("competition_id", "")),
		"formation": str(info.get("formation", TeamData.DEFAULT_FORMATION)),
		"starters": lineup, "strength": strength, "bench": []}
	clubs[club_id] = team
	attrs[club_id] = {"ids": ids, "pos": poses, "gw": gws, "aw": aws,
		"outfield": outfield, "lineup": lineup}
	stubs[club_id] = int(info.get("stub", 0)) if not info.is_empty() else 0
	if not _repo_ready:
		PLRepository.shared().competitions()
		_repo_ready = true
	_install_one(club_id)
	var comp := str(team.get("competition_id", ""))
	if comp == "":
		comp = "PL"
	_comps[comp] = true
	if int(stubs[club_id]) == 0:
		if not _sums.has(comp):
			_sums[comp] = {"attack": 0.0, "defence": 0.0, "clubs": 0}
		var eff := PoissonModel.effective(strength)
		var row: Dictionary = _sums[comp]
		row["attack"] = float(row["attack"]) + eff.x
		row["defence"] = float(row["defence"]) + eff.y
		row["clubs"] = int(row["clubs"]) + 1


func _strength_of(raws: Array) -> Dictionary:
	var attack_num := 0.0
	var attack_w := 0.0
	var mid_sum := 0.0
	var mid_n := 0
	var def_num := 0.0
	var def_w := 0.0
	for raw in raws:
		var row: Dictionary = raw
		var role := str(row.get("role", ""))
		var sho := float(row.get("sho", 50))
		var pas := float(row.get("pas", 50))
		var dri := float(row.get("dri", 50))
		var dfn := float(row.get("def", 50))
		var phy := float(row.get("phy", 50))
		var ovr := float(row.get("ovr", 50))
		if role == "GK":
			var div := float(row.get("gk_div", 30) if row.get("gk_div", null) != null else 30)
			var ref := float(row.get("gk_ref", 30) if row.get("gk_ref", null) != null else 30)
			var han := float(row.get("gk_han", 30) if row.get("gk_han", null) != null else 30)
			var keeper := div * 0.40 + ref * 0.35 + han * 0.25
			def_num += keeper * 1.6
			def_w += 1.6
			continue
		var push: float = AttrRoles.role_push(role)
		attack_num += (sho * 0.60 + dri * 0.30 + pas * 0.10) * (0.25 + push)
		attack_w += 0.25 + push
		if AttrRoles.is_mid(role):
			mid_sum += pas * 0.45 + dri * 0.30 + dfn * 0.25
			mid_n += 1
		if AttrRoles.is_defender(role) or role in ["RDM", "LDM", "CDM"]:
			def_num += (dfn * 0.70 + phy * 0.20 + ovr * 0.10) * (1.15 if AttrRoles.is_defender(role) else 0.65)
			def_w += 1.15 if AttrRoles.is_defender(role) else 0.65
	var midfield := mid_sum / float(mid_n) if mid_n > 0 else (attack_num / maxf(attack_w, 0.01) + def_num / maxf(def_w, 0.01)) * 0.5
	return {
		"attack": attack_num / maxf(attack_w, 0.01),
		"midfield": midfield,
		"defence": def_num / maxf(def_w, 0.01),
	}


func ensure_club(club_id: String) -> bool:
	if club_id == "" or clubs.has(club_id):
		return clubs.has(club_id)
	load_chunk([club_id])
	if clubs.has(club_id):
		_install_one(club_id)
	return clubs.has(club_id)


func xi(club_id: String) -> Array:
	if not ensure_club(club_id):
		return []
	return attrs.get(club_id, {}).get("lineup", [])


func attr(club_id: String) -> Dictionary:
	if not ensure_club(club_id):
		return {}
	return attrs.get(club_id, {})


func finish() -> void:
	if loaded:
		return
	loaded = true
	var path := PLDatabase.current_path()
	for comp in _comps.keys():
		var row: Dictionary = _sums.get(comp, {"attack": 0.0, "defence": 0.0, "clubs": 0})
		var count := int(row["clubs"])
		PoissonModel._means_cache[path + "|" + str(comp)] = {
			"attack": float(row["attack"]) / maxf(float(count), 1.0),
			"defence": float(row["defence"]) / maxf(float(count), 1.0),
			"clubs": count,
		}


func install_repository() -> void:
	var repo := PLRepository.shared()
	repo.competitions()
	for club_id in clubs.keys():
		_install_one(str(club_id))


func _install_one(club_id: String) -> void:
	var repo := PLRepository.shared()
	var team: Dictionary = clubs[club_id]
	repo._teams[club_id] = team
	var comp := str(team.get("competition_id", ""))
	repo._club_competitions[club_id] = comp
	repo._club_names[club_id] = str(team.get("name", ""))
	repo._club_abbrs[club_id] = str(team.get("abbr", ""))
	repo._club_shorts[club_id] = str(team.get("short", ""))
	repo._club_countries[club_id] = str(team.get("country", ""))
	repo._club_rows[club_id] = {"id": club_id, "name": str(team.get("name", "")),
		"short": str(team.get("short", "")), "abbr": str(team.get("abbr", "")),
		"country": str(team.get("country", "")), "region": str(team.get("region", "")),
		"competition_id": comp, "formation": str(team.get("formation", "")),
		"stub": int(stubs.get(club_id, 0))}
