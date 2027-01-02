class_name StatCohortValues
extends RefCounted

const FINANCE_FIELDS := {
	"club.cash": "cash", "club.reputation": "reputation", "club.wage_budget": "wage_budget",
}
const STYLE_FIELDS := {
	"club.style_possession": "style_possession", "club.style_tempo": "style_tempo",
	"club.style_press": "style_press", "club.style_line": "style_line",
	"club.style_width": "style_width", "club.style_directness": "style_directness",
	"club.style_crossing": "style_crossing", "club.style_aggression": "style_aggression",
}
const ACADEMY_FIELDS := {
	"club.academy_facilities": "facilities", "club.academy_coaching": "coaching",
	"club.academy_mentoring": "mentoring",
}
const SEASON_FIELDS := {
	"club.season_position": "position", "club.season_points": "points",
	"club.season_played": "played", "club.season_won": "won",
	"club.season_drawn": "drawn", "club.season_lost": "lost",
	"club.season_gf": "gf", "club.season_ga": "ga",
}
const FACE_COLUMNS := {
	"player.overall": "ovr", "player.pac": "pac", "player.sho": "sho",
	"player.pas": "pas", "player.dri": "dri", "player.def": "def", "player.phy": "phy",
}
const GK_COLUMNS := {
	"player.gk_div": "gk_div", "player.gk_han": "gk_han", "player.gk_kic": "gk_kic",
	"player.gk_ref": "gk_ref", "player.gk_spd": "gk_spd",
}

var _epoch := -1
var _stamp := -1
var _cache := {}
var _base := {}
var _rows := {}
var _filtered := {}


func _sync() -> void:
	if _epoch != PLDatabase.db_epoch or _stamp != PLDatabase.write_stamp:
		_cache.clear()
		_base.clear()
		_rows.clear()
		_filtered.clear()
		_epoch = PLDatabase.db_epoch
		_stamp = PLDatabase.write_stamp


func _base_dict(key: String, loader: Callable) -> Dictionary:
	_sync()
	if not _base.has(key):
		_base[key] = loader.call()
	var found: Variant = _base[key]
	return found if found is Dictionary else {}


func _clubs() -> Dictionary:
	return _base_dict("clubs", func() -> Dictionary: return StatCohortReads.eligible_clubs())


func _cohort_club_ids(eff: String, scope_id: String) -> Array:
	var out: Array = []
	var clubs := _clubs()
	for raw_id in clubs.keys():
		var cid := str(raw_id)
		var row: Dictionary = clubs[raw_id]
		var keep := false
		if eff == StatMetrics.WORLD:
			keep = true
		elif eff == StatMetrics.LEAGUE:
			keep = str(row.get("competition_id", "")) == scope_id
		elif eff == StatMetrics.COUNTRY:
			keep = str(row.get("country", "")) == scope_id
		elif eff == StatMetrics.CONTINENT:
			keep = str(row.get("continent", "")) == scope_id
		if keep:
			out.append(cid)
	out.sort()
	return out


func _players(eff: String, scope_id: String) -> Dictionary:
	var key := "players|%s|%s" % [eff, scope_id]
	if not _base.has(key):
		var club_ids := _cohort_club_ids(eff, scope_id)
		_base[key] = StatCohortPlayerReads.player_base(club_ids, eff == StatMetrics.WORLD)
	var found: Variant = _base[key]
	return found if found is Dictionary else {}


func _values_for(metric_id: String, meta: Dictionary, eff: String, scope_id: String,
		pos: String) -> Dictionary:
	if str(meta["kind"]) == StatMetrics.CLUB:
		return _club_values(metric_id, eff, scope_id)
	var raw := _player_values(metric_id, eff, scope_id)
	if pos == "":
		return raw
	var players := _players(eff, scope_id)
	var out := {}
	for raw_id in raw.keys():
		var pid := str(raw_id)
		var prow: Dictionary = players.get(pid, {})
		if prow.is_empty():
			continue
		var p := str(prow.get("pos", prow.get("role", "")))
		if str(MarketValuation.FAMILY.get(p, p)) == pos:
			out[pid] = float(raw[raw_id])
	return out


func _club_values(metric_id: String, eff: String, scope_id: String) -> Dictionary:
	var allowed := {}
	for cid in _cohort_club_ids(eff, scope_id):
		allowed[str(cid)] = true
	var clubs := _clubs()
	var out := {}
	if FINANCE_FIELDS.has(metric_id):
		if not PLDatabase.table_exists("club_finance"):
			return out
		var finance := _base_dict("finance", func() -> Dictionary:
			return StatCohortReads.club_finance())
		var field := str(FINANCE_FIELDS[metric_id])
		for cid in allowed.keys():
			if finance.has(cid):
				out[cid] = float((finance[cid] as Dictionary).get(field, 0.0))
		return out
	if metric_id == "club.wage_bill":
		if not PLDatabase.table_exists("club_finance") \
				or not PLDatabase.table_exists("player_contract"):
			return out
		var finance := _base_dict("finance", func() -> Dictionary:
			return StatCohortReads.club_finance())
		var bills := _base_dict("wage_bill", func() -> Dictionary:
			return StatCohortReads.club_wage_bill())
		for cid in allowed.keys():
			if finance.has(cid):
				out[cid] = float(bills.get(cid, 0.0))
		return out
	if metric_id == "club.ffp_headroom":
		if not PLDatabase.table_exists("club_finance") \
				or not PLDatabase.table_exists("club_ledger"):
			return out
		var finance := _base_dict("finance", func() -> Dictionary:
			return StatCohortReads.club_finance())
		var headroom := _base_dict("ffp_headroom", func() -> Dictionary:
			return StatCohortReads.club_ffp_headroom(_clubs()))
		for cid in allowed.keys():
			if finance.has(cid) and headroom.has(cid):
				out[cid] = float(headroom[cid])
		return out
	if metric_id == "club.capacity":
		for cid in allowed.keys():
			var value: Variant = (clubs[cid] as Dictionary).get("capacity", null)
			if value != null:
				out[cid] = float(value)
		return out
	if STYLE_FIELDS.has(metric_id):
		var field := str(STYLE_FIELDS[metric_id])
		for cid in allowed.keys():
			var value: Variant = (clubs[cid] as Dictionary).get(field, null)
			if value != null:
				out[cid] = float(value)
		return out
	if ACADEMY_FIELDS.has(metric_id):
		if not PLDatabase.table_exists("club_academy"):
			return out
		var academy := _base_dict("academy", func() -> Dictionary:
			return StatCohortReads.club_academy())
		var field := str(ACADEMY_FIELDS[metric_id])
		for cid in allowed.keys():
			if academy.has(cid):
				out[cid] = float((academy[cid] as Dictionary).get(field, 0.0))
		return out
	if StatCohortExtraValues.handles_club(metric_id):
		return StatCohortExtraValues.club_values(self, metric_id, eff, scope_id, allowed)
	_club_special_values(metric_id, allowed, clubs, out)
	return out


func _club_special_values(metric_id: String, allowed: Dictionary, clubs: Dictionary,
		out: Dictionary) -> void:
	if metric_id == "club.uefa_five_year":
		var five := _base_dict("uefa_club_five", func() -> Dictionary:
			return StatCohortReads.uefa_club_five())
		out.merge(_restrict(five, allowed))
		return
	if metric_id == "club.uefa_seeding":
		var seeding := _base_dict("uefa_seeding", func() -> Dictionary:
			return StatCohortReads.uefa_seeding(_clubs()))
		out.merge(_restrict(seeding, allowed))
		return
	if metric_id == "club.uefa_association":
		var assoc := _base_dict("uefa_assoc_five", func() -> Dictionary:
			return StatCohortReads.uefa_association_five())
		for cid in allowed.keys():
			var iso := str((clubs[cid] as Dictionary).get("country", ""))
			if iso != "" and assoc.has(iso):
				out[cid] = float(assoc[iso])
		return
	if metric_id == "club.conmebol_rank":
		var conmebol := _base_dict("conmebol_ranks", func() -> Dictionary:
			return StatCohortReads.conmebol_ranks())
		out.merge(_restrict(conmebol, allowed))
		return
	if metric_id == "club.afc_rank":
		var afc := _base_dict("afc_ranks", func() -> Dictionary:
			return StatCohortReads.afc_ranks())
		out.merge(_restrict(afc, allowed))
		return
	if SEASON_FIELDS.has(metric_id) or metric_id == "club.season_gd":
		var table := _base_dict("season_table", func() -> Dictionary:
			return StatCohortReads.season_table())
		for cid in allowed.keys():
			if not table.has(cid):
				continue
			var row: Dictionary = table[cid]
			if metric_id == "club.season_gd":
				out[cid] = float(row.get("gf", 0.0)) - float(row.get("ga", 0.0))
			else:
				out[cid] = float(row.get(str(SEASON_FIELDS[metric_id]), 0.0))


func _player_values(metric_id: String, eff: String, scope_id: String) -> Dictionary:
	var players := _players(eff, scope_id)
	var out := {}
	if FACE_COLUMNS.has(metric_id) or GK_COLUMNS.has(metric_id):
		var column := str(GK_COLUMNS.get(metric_id, FACE_COLUMNS.get(metric_id, "")))
		for raw_id in players.keys():
			var value: Variant = (players[raw_id] as Dictionary).get(column, null)
			if value != null:
				out[str(raw_id)] = float(value)
		return out
	if StatMetrics.is_detailed(metric_id):
		var key := metric_id.substr(7)
		var cache_key := "detail|%s|%s|%s" % [key, eff, scope_id]
		if not _base.has(cache_key):
			_base[cache_key] = StatCohortPlayerReads.player_detailed(key,
				_cohort_club_ids(eff, scope_id), eff == StatMetrics.WORLD)
		var raw: Variant = _base[cache_key]
		return _restrict(raw if raw is Dictionary else {}, players)
	if metric_id == "player.market_value":
		return _restrict(_market_values(eff, scope_id), players)
	if metric_id == "player.wage":
		if not PLDatabase.table_exists("player_contract"):
			return out
		var contracts := _base_dict("contracts", func() -> Dictionary:
			return StatCohortPlayerReads.contracts())
		for raw_id in players.keys():
			var pid := str(raw_id)
			if contracts.has(pid):
				out[pid] = float((contracts[pid] as Dictionary).get("wage", 0.0))
		return out
	if metric_id == "player.wage_ask":
		var bases := _base_values(eff, scope_id)
		var contracts := {}
		if PLDatabase.table_exists("player_contract"):
			contracts = _base_dict("contracts", func() -> Dictionary:
				return StatCohortPlayerReads.contracts())
		for raw_id in players.keys():
			var pid := str(raw_id)
			if not bases.has(pid):
				continue
			var wage := int((contracts.get(pid, {}) as Dictionary).get("wage", 0))
			out[pid] = float(MarketValuation.weekly_wage(int(bases[pid]), wage))
		return out
	if metric_id == "player.form":
		if not PLDatabase.table_exists("player_form"):
			return out
		var forms := _base_dict("forms", func() -> Dictionary:
			return StatCohortPlayerReads.forms())
		return _restrict(forms, players)
	if metric_id.begins_with("player.season_"):
		return _season_values(metric_id, players)
	if metric_id.begins_with("player.career_"):
		return _career_values(metric_id, players)
	if StatCohortExtraValues.handles_player(metric_id):
		return StatCohortExtraValues.player_values(self, metric_id, eff, scope_id, players)
	return out


func _season_values(metric_id: String, players: Dictionary) -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save != null and (metric_id == "player.season_starts"
			or metric_id == "player.season_minutes"):
		return out
	if metric_id == "player.season_clean_sheets" \
			and not StatCohortPlayerReads.clean_sheets_available("season"):
		return out
	var stats := _base_dict("season_stats", func() -> Dictionary:
		return StatCohortPlayerReads.season_stats())
	for raw_id in players.keys():
		var pid := str(raw_id)
		if not stats.has(pid):
			continue
		var line: Dictionary = stats[pid]
		if metric_id == "player.season_apps":
			out[pid] = float(line.get("apps", 0.0))
		elif metric_id == "player.season_starts":
			out[pid] = float(line.get("starts", 0.0))
		elif metric_id == "player.season_minutes":
			out[pid] = float(line.get("minutes", 0.0))
		elif metric_id == "player.season_goals":
			out[pid] = float(line.get("goals", 0.0))
		elif metric_id == "player.season_assists":
			out[pid] = float(line.get("assists", 0.0))
		elif metric_id == "player.season_cards":
			out[pid] = float(line.get("yellow", 0.0)) + float(line.get("red", 0.0))
		elif metric_id == "player.season_goal_contributions":
			out[pid] = float(line.get("goals", 0.0)) + float(line.get("assists", 0.0))
		elif metric_id == "player.season_clean_sheets":
			if not _is_keeper(players[raw_id]):
				continue
			out[pid] = float(line.get("clean_sheets", 0.0))
	return out


func _career_values(metric_id: String, players: Dictionary) -> Dictionary:
	var out := {}
	if LeagueSave.current == null and metric_id == "player.career_cards":
		return out
	if metric_id == "player.career_clean_sheets" \
			and not StatCohortPlayerReads.clean_sheets_available("career"):
		return out
	var stats := _base_dict("career_stats", func() -> Dictionary:
		return StatCohortPlayerReads.career_stats())
	for raw_id in players.keys():
		var pid := str(raw_id)
		if not stats.has(pid):
			continue
		var line: Dictionary = stats[pid]
		if metric_id == "player.career_apps":
			out[pid] = float(line.get("apps", 0.0))
		elif metric_id == "player.career_goals":
			out[pid] = float(line.get("goals", 0.0))
		elif metric_id == "player.career_assists":
			out[pid] = float(line.get("assists", 0.0))
		elif metric_id == "player.career_cards":
			out[pid] = float(line.get("yellow", 0.0)) + float(line.get("red", 0.0))
		elif metric_id == "player.career_goal_contributions":
			out[pid] = float(line.get("goals", 0.0)) + float(line.get("assists", 0.0))
		elif metric_id == "player.career_clean_sheets":
			if not _is_keeper(players[raw_id]):
				continue
			out[pid] = float(line.get("clean_sheets", 0.0))
	return out


func _is_keeper(row: Dictionary) -> bool:
	return str(row.get("role", "")) == "GK" or str(row.get("pos", "")) == "GK"


func _restrict(source: Dictionary, allowed: Dictionary) -> Dictionary:
	var out := {}
	for raw_id in allowed.keys():
		var id := str(raw_id)
		if source.has(id):
			out[id] = float(source[id])
	return out


func _market_values(eff: String, scope_id: String) -> Dictionary:
	_sync()
	var key := "market_values|%s|%s" % [eff, scope_id]
	if _base.has(key):
		var cached: Variant = _base[key]
		return cached if cached is Dictionary else {}
	var players := _players(eff, scope_id)
	var contracts := {}
	if PLDatabase.table_exists("player_contract"):
		contracts = _base_dict("contracts", func() -> Dictionary:
			return StatCohortPlayerReads.contracts())
	var season := _base_dict("season_stats", func() -> Dictionary:
		return StatCohortPlayerReads.season_stats())
	var potentials := _base_dict("potentials", func() -> Dictionary:
		return StatCohortPlayerReads.potentials())
	var out := StatCohortPlayerReads.market_values(players, contracts, season, potentials)
	_base[key] = out
	return out


func _base_values(eff: String, scope_id: String) -> Dictionary:
	_sync()
	var key := "base_values|%s|%s" % [eff, scope_id]
	if _base.has(key):
		var cached: Variant = _base[key]
		return cached if cached is Dictionary else {}
	var players := _players(eff, scope_id)
	var contracts := {}
	if PLDatabase.table_exists("player_contract"):
		contracts = _base_dict("contracts", func() -> Dictionary:
			return StatCohortPlayerReads.contracts())
	var season := _base_dict("season_stats", func() -> Dictionary:
		return StatCohortPlayerReads.season_stats())
	var out := StatCohortPlayerReads.base_values(players, contracts, season)
	_base[key] = out
	return out
