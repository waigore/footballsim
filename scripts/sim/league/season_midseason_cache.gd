class_name SeasonMidseasonCache
extends RefCounted


const CHUNK_CLUBS := 128
const PROCESS_STEP := 8

var clubs := {}
var stubs := {}
var attrs := {}
var loaded := false
var install_repo := true
var _pending_ids: Array = []
var _pending_info := {}
var _pending_players := {}
var _pending_index := 0
var _sums := {}
var _comps := {}
var means := {}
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
	var raw := str(PLDatabase.row(
		"SELECT json_group_array(json_array(id, name, short, abbr, country, "
		+ "competition_id, formation, stub, region)) AS rows FROM (SELECT id, name, short, "
		+ "abbr, country, competition_id, formation, stub, region FROM club WHERE id IN ("
		+ marks + "));", ids).get("rows", "[]"))
	if raw != "" and raw != "null":
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Array:
			for item in (parsed as Array):
				if item is Array:
					_pending_info[str((item as Array)[0])] = item
	var raw_players := str(PLDatabase.row(
		"SELECT json_group_array(json_array(id, club_id, role, pos, sho, pas, dri, def, "
		+ "phy, ovr, gk_div, gk_han, gk_ref)) AS rows FROM (SELECT id, club_id, role, pos, "
		+ "sho, pas, dri, def, phy, ovr, gk_div, gk_han, gk_ref FROM player WHERE club_id IN ("
		+ marks + ")" + PlayerRoster.senior() + " AND squad <> 'bench' "
		+ "ORDER BY club_id, ord);", ids).get("rows", "[]"))
	if raw_players != "" and raw_players != "null":
		var parsed_players: Variant = JSON.parse_string(raw_players)
		if parsed_players is Array:
			for item in (parsed_players as Array):
				if not item is Array:
					continue
				var arr: Array = item
				var club_id := str(arr[1])
				if not _pending_players.has(club_id):
					_pending_players[club_id] = []
				(_pending_players[club_id] as Array).append(arr)


func process_pending(limit: int = 0) -> void:
	var stop: int = _pending_ids.size() if limit <= 0 else mini(_pending_index + limit,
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
	var info_v: Variant = _pending_info.get(club_id)
	var info: Array = info_v if info_v is Array else []
	var raws: Array = _pending_players.get(club_id, [])
	var outfield := 0
	for raw in raws:
		var arr: Array = raw
		if str(arr[2]) != "GK" and str(arr[3]) != "GK":
			outfield += 1
	var metrics := _squad_metrics(raws, outfield)
	var ids: PackedStringArray = metrics["ids"]
	var defs: PackedByteArray = metrics["defs"]
	var gws: PackedFloat64Array = metrics["gw"]
	var aws: PackedFloat64Array = metrics["aw"]
	var gw_cum: PackedFloat64Array = metrics["gw_cum"]
	var aw_cum: PackedFloat64Array = metrics["aw_cum"]
	var count := ids.size()
	var miss := PoissonModel.short_missing(count)
	var short_f := Vector2(pow(PoissonModel.SHORT_OWN, miss),
		pow(PoissonModel.SHORT_OPP, miss))
	var lineup: Array = _lineup_entries(raws)
	var eff := PoissonModel.effective(metrics["strength"])
	var comp: String = str(info[5]) if info.size() > 5 else ""
	if comp == "":
		comp = "PL"
	var team := {"id": club_id, "name": str(info[1]) if info.size() > 1 else "",
		"short": str(info[2]) if info.size() > 2 else "",
		"abbr": str(info[3]) if info.size() > 3 else "",
		"country": str(info[4]) if info.size() > 4 else "",
		"region": str(info[8]) if info.size() > 8 else "",
		"competition_id": comp,
		"formation": str(info[6]) if info.size() > 6 and str(info[6]) != "" \
			else TeamData.DEFAULT_FORMATION,
		"starters": lineup, "strength": metrics["strength"], "bench": []}
	clubs[club_id] = team
	attrs[club_id] = [ids, gws, aws, gw_cum, aw_cum, float(metrics["gw_total"]),
		float(metrics["aw_total"]), defs, eff, comp, count, lineup, outfield, short_f,
		Vector2.ZERO, str(metrics["gk_id"])]
	stubs[club_id] = int(info[7]) if info.size() > 7 and info[7] != null else 0
	if install_repo:
		if not _repo_ready:
			PLRepository.shared().competitions()
			_repo_ready = true
		_install_one(club_id)
	_comps[comp] = true
	if int(stubs[club_id]) == 0:
		if not _sums.has(comp):
			_sums[comp] = {"attack": 0.0, "defence": 0.0, "clubs": 0}
		var row: Dictionary = _sums[comp]
		row["attack"] = float(row["attack"]) + eff.x
		row["defence"] = float(row["defence"]) + eff.y
		row["clubs"] = int(row["clubs"]) + 1


func _squad_metrics(raws: Array, outfield: int) -> Dictionary:
	var ids := PackedStringArray()
	var defs := PackedByteArray()
	var gws := PackedFloat64Array()
	var aws := PackedFloat64Array()
	var gk_id := ""
	var attack_num := 0.0
	var attack_w := 0.0
	var mid_sum := 0.0
	var mid_n := 0
	var def_num := 0.0
	var def_w := 0.0
	for raw in raws:
		var arr: Array = raw
		var role := str(arr[2])
		var pos := str(arr[3])
		var sho: float = float(arr[4]) if arr[4] != null else 50.0
		var pas: float = float(arr[5]) if arr[5] != null else 50.0
		var dri: float = float(arr[6]) if arr[6] != null else 50.0
		var dfn: float = float(arr[7]) if arr[7] != null else 50.0
		var phy: float = float(arr[8]) if arr[8] != null else 50.0
		var ovr: float = float(arr[9]) if arr[9] != null else 50.0
		var gw := 0.0
		var aw := 0.0
		if not (outfield > 0 and (role == "GK" or pos == "GK")):
			gw = float(MatchEvents.GOAL_SHARE.get(role, 0.01)) * (0.55 + sho / 100.0)
			aw = float(MatchEvents.ASSIST_SHARE.get(role, 0.01)) * (0.55 + pas / 100.0)
		ids.append(str(arr[0]))
		if role == "GK" and gk_id == "":
			gk_id = str(arr[0])
		defs.append(1 if pos == "GK" or TeamData.DEFENDER_JOBS.has(pos) else 0)
		gws.append(gw)
		aws.append(aw)
		if role == "GK":
			var div: float = float(arr[10]) if arr[10] != null else 30.0
			var han: float = float(arr[11]) if arr[11] != null else 30.0
			var ref: float = float(arr[12]) if arr[12] != null else 30.0
			var keeper: float = div * 0.40 + ref * 0.35 + han * 0.25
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
			def_num += (dfn * 0.70 + phy * 0.20 + ovr * 0.10) 				* (1.15 if AttrRoles.is_defender(role) else 0.65)
			def_w += 1.15 if AttrRoles.is_defender(role) else 0.65
	var midfield: float = mid_sum / float(mid_n) if mid_n > 0 else (
		attack_num / maxf(attack_w, 0.01) + def_num / maxf(def_w, 0.01)) * 0.5
	var gw_cum := PackedFloat64Array()
	var aw_cum := PackedFloat64Array()
	var gw_total := 0.0
	var aw_total := 0.0
	for i in range(gws.size()):
		gw_total += gws[i]
		aw_total += aws[i]
		gw_cum.append(gw_total)
		aw_cum.append(aw_total)
	return {"ids": ids, "defs": defs, "gw": gws, "aw": aws,
		"gw_cum": gw_cum, "aw_cum": aw_cum, "gw_total": gw_total, "aw_total": aw_total,
		"gk_id": gk_id,
		"strength": {"attack": attack_num / maxf(attack_w, 0.01), "midfield": midfield,
			"defence": def_num / maxf(def_w, 0.01)}}


func _lineup_entries(raws: Array) -> Array:
	var out: Array = []
	for i in range(raws.size()):
		var entry := _lineup_entry(raws[i] as Array)
		entry["number"] = i + 1
		out.append(entry)
	return out


func _lineup_entry(arr: Array) -> Dictionary:
	return {
		"id": str(arr[0]), "role": str(arr[2]), "pos": str(arr[3]),
		"sho": float(arr[4]) if arr[4] != null else 50.0,
		"pas": float(arr[5]) if arr[5] != null else 50.0,
		"dri": float(arr[6]) if arr[6] != null else 50.0,
		"def": float(arr[7]) if arr[7] != null else 50.0,
		"phy": float(arr[8]) if arr[8] != null else 50.0,
		"ovr": float(arr[9]) if arr[9] != null else 50.0,
		"gk": {
			"div": float(arr[10]) if arr[10] != null else 30.0,
			"han": float(arr[11]) if arr[11] != null else 30.0,
			"ref": float(arr[12]) if arr[12] != null else 30.0,
		},
	}


func ensure_club(club_id: String) -> bool:
	if club_id == "" or clubs.has(club_id):
		return clubs.has(club_id)
	load_chunk([club_id])
	if clubs.has(club_id) and install_repo:
		_install_one(club_id)
	return clubs.has(club_id)


func xi(club_id: String) -> Array:
	if not ensure_club(club_id):
		return []
	var data: Variant = attrs.get(club_id)
	return (data as Array)[11] if data is Array and (data as Array).size() > 11 else []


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
		var attack := float(row["attack"]) / maxf(float(count), 1.0)
		var defence := float(row["defence"]) / maxf(float(count), 1.0)
		means[str(comp)] = Vector2(attack, defence)
		PoissonModel._means_cache[path + "|" + str(comp)] = {
			"attack": attack,
			"defence": defence,
			"clubs": count,
		}
	for club_id in attrs.keys():
		var data: Array = attrs[club_id]
		var mean: Variant = means.get(str(data[9]))
		data[14] = mean if mean is Vector2 else Vector2.ZERO


func install_repository() -> void:
	if not install_repo:
		return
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
