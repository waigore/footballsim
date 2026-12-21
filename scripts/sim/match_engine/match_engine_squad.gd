extends "res://scripts/sim/match_engine/match_engine_core.gd"


const XG_SCALE := MatchPricingSheet.XG_SCALE
const XG_CONTEST_ELASTICITY := MatchPricingSheet.XG_CONTEST_ELASTICITY
const XG_HOME_EDGE := MatchPricingSheet.XG_HOME_EDGE


var xg_form: Array = [1.0, 1.0]


func style_of(t: int) -> Dictionary:
	return live_style[t]


func push_of(p) -> float:
	if manager == null:
		return AttrRoles.role_push(p.role)
	return AttrRoles.role_push(p.role) + manager.tactics_for(p.team).duty_offset(p.role)


func _calibrate_finishing() -> void:
	var h := str(teams[0]["id"])
	var a := str(teams[1]["id"])
	var form := MatchPricingSheet.xg_form(h, a, {
		"weather": condition_weather, "home": condition_home,
		"away": condition_away, "total": condition_total,
	})
	xg_form[0] = form[0]
	xg_form[1] = form[1]


var _squad_rev := 0
var _team_cache := [[], []]
var _team_cache_rev := -1
var _outfield_cache := [[], []]
var _outfield_cache_rev := -1


func team_players(t: int) -> Array:
	if _team_cache_rev != _squad_rev:
		_team_cache[0].clear()
		_team_cache[1].clear()
		for q in players:
			if not q.sent_off:
				_team_cache[q.team].append(q)
		_team_cache_rev = _squad_rev
	return _team_cache[t]

func outfield_of(t: int) -> Array:
	if _outfield_cache_rev != _squad_rev:
		team_players(0)
		_outfield_cache[0].clear()
		_outfield_cache[1].clear()
		for side in range(2):
			for q in _team_cache[side]:
				if not q.is_gk:
					_outfield_cache[side].append(q)
		_outfield_cache_rev = _squad_rev
	return _outfield_cache[t]

func _touch_squad() -> void:
	_squad_rev += 1


func home_factor(p) -> float:
	if p.team == home_team:
		return 1.0 + home_advantage
	return 1.0 - home_advantage * 0.5


func kit_color(t: int) -> Color:
	return Kits.shirt(teams[t])

func _blank_stats() -> Dictionary:
	return {
		"possession": 0.0, "shots": 0, "on_target": 0, "goals": 0, "xg": 0.0,
		"passes": 0, "passes_ok": 0, "tackles": 0, "fouls": 0, "corners": 0,
		"offsides": 0, "saves": 0, "yellow": 0, "red": 0, "distance": 0.0,
		"big_chances": 0, "woodwork": 0, "handballs": 0, "injuries": 0,
		"interceptions": 0,
	}


func _build_squads() -> void:
	players.clear()
	appeared.clear()
	by_id.clear()
	for t in range(2):
		var data: Dictionary = teams[t]["data"]
		var source: Array = data["starters"]
		var key := "home" if t == 0 else "away"
		var given: Array = squad_sides.get(key, [])
		if not given.is_empty():
			source = given
		var nominated: Variant = KeeperNomination.pick(source)
		var keeper_key := ""
		if nominated is Dictionary:
			keeper_key = str((nominated as Dictionary).get("id", ""))
		var formation := str(data.get("formation", TeamData.DEFAULT_FORMATION))
		var seats := _seat_shirts(source, keeper_key)
		var i = 0
		for pd in source:
			var p = _make_player(pd, t, t * 100 + i, str(pd.get("id", "")) == keeper_key,
				formation, int(seats[i]))
			players.append(p)
			appeared.append(p)
			by_id[p.id] = p
			i += 1
	_touch_squad()
	_recompute_finishing_mean()
	LineupSeating.audit("kickoff", self)


func _seat_shirts(source: Array, keeper_key: String) -> Array:
	var raw := {}
	var shirts: Array = []
	var ok := true
	for pd in source:
		var s := int((pd as Dictionary).get("shirt", 0))
		if s < 1 or s > source.size() or raw.has(s):
			ok = false
			break
		raw[s] = true
		shirts.append(s)
	if not ok:
		shirts.clear()
		for i in range(source.size()):
			shirts.append(i + 1)
	if keeper_key != "":
		var keeper_row := -1
		for i in range(shirts.size()):
			if str((source[i] as Dictionary).get("id", "")) == keeper_key:
				keeper_row = i
				break
		if keeper_row >= 0 and shirts[keeper_row] != 1:
			var one := shirts.find(1)
			if one >= 0:
				shirts[one] = shirts[keeper_row]
			shirts[keeper_row] = 1
	return shirts


func _recompute_finishing_mean() -> void:
	for t in range(2):
		var total := 0.0
		var count := 0
		for q in players:
			if q.team != t or q.sent_off or q.is_gk:
				continue
			total += Attrs.shooting_skill(q)
			count += 1
		team_finishing_mean[t] = total / float(maxi(count, 1))


func sides_dict() -> Dictionary:
	var out := {"home": [], "away": []}
	for p in players:
		var pd := {
			"id": p.key, "name": p.name, "number": p.number, "role": p.role,
			"pos": p.pos_label, "shirt": p.shirt,
			"ovr": p.attr["ovr"], "pac": p.attr["pac"], "sho": p.attr["sho"],
			"pas": p.attr["pas"], "dri": p.attr["dri"], "def": p.attr["def"],
			"phy": p.attr["phy"], "height": p.attr.get("height", 180),
			"gk": p.gk.duplicate(true), "subs": p.subs.duplicate(true),
		}
		if p.team == 0:
			out["home"].append(pd)
		else:
			out["away"].append(pd)
	return out

func _make_player(pd: Dictionary, t: int, id_in: int, keeper: bool = false,
		formation: String = "", shirt: int = 0) -> MatchPlayer:
	var p = MatchPlayer.new()
	p.id = id_in
	p.key = str(pd.get("id", ""))
	p.team = t
	p.name = pd["name"]
	p.number = pd["number"]
	p.role = pd["role"]
	p.pos_label = pd["pos"]
	p.subs = (pd.get("subs", {}) as Dictionary).duplicate(true)
	var faces := _live_faces(pd)
	p.attr = {
		"ovr": pd["ovr"], "pac": faces["pac"], "sho": faces["sho"], "pas": faces["pas"],
		"dri": faces["dri"], "def": faces["def"], "phy": faces["phy"],
		"sta": pd.get("sta", pd["phy"]), "height": pd.get("height", 180),
	}
	p.gk = pd.get("gk", {}).duplicate(true)
	p.is_gk = keeper or p.role == "GK"
	if keeper:
		p.pos_label = "GK"
	p.shirt = shirt
	if formation != "" and p.shirt > 0 and TeamData.is_catalogue(formation):
		p.base = TeamData.slot_at(formation, p.shirt - 1)
	else:
		p.base = TeamData.formation_slot(teams[t]["data"], "GK" if keeper else p.role)
	p.target = Vector2.ZERO
	_fill_attr_cache(p)
	p.stamina_start = MatchStaminaSheet.start_stamina(bench_rules, p.key)
	p.stamina = p.stamina_start
	if AttrLiveConstraints.enabled and not p.subs.is_empty():
		AttrLiveConstraints.audit("blend", {"subs": p.subs, "face": p.attr, "has_subs": true})
	return p


func ball_owner():
	if ball.owner_id < 0:
		return null
	return by_id.get(ball.owner_id, null)

func teammates_of(p) -> Array:
	var out := []
	for q in team_players(p.team):
		if q.id != p.id:
			out.append(q)
	return out

func opponents_of(p) -> Array:
	var out := []
	for q in team_players(1 - p.team):
		out.append(q)
	return out

func nearest_opponent(pos: Vector2, t: int):
	var best = null
	var bd = 1e9
	for q in players:
		if q.team == t or q.sent_off:
			continue
		var d = pos.distance_squared_to(q.pos)
		if d < bd:
			bd = d
			best = q
	return best

func nearest_opponent_dist(pos: Vector2, t: int) -> float:
	var q = nearest_opponent(pos, t)
	if q == null:
		return 99.0
	return pos.distance_to(q.pos)

func pressure_on(p) -> float:
	var pressure = 0.0
	for q in players:
		if q.team == p.team or q.sent_off:
			continue
		var d = p.pos.distance_to(q.pos)
		if d < 6.0:
			pressure += (1.0 - d / 6.0)
	return clampf(pressure, 0.0, 2.5)
