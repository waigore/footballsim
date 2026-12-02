class_name StrongestXI
extends RefCounted


const FAMILY := {
	"GK": "GK",
	"RB": "FB", "LB": "FB",
	"RCB": "CB", "LCB": "CB", "CB": "CB",
	"RDM": "PIVOT", "LDM": "PIVOT", "CDM": "PIVOT", "CM": "PIVOT",
	"RW": "WING", "LW": "WING", "RM": "WING", "LM": "WING",
	"CAM": "CAM", "ST": "ST",
}

const EXACT_BONUS := 12.0
const FAMILY_BONUS := 5.0


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	var club_id := str(team.get("id", ""))
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var ineligible := {}
	for player_id in SquadList.ineligible_ids(club_id, competition_id):
		ineligible[str(player_id)] = true
	for id in MarketRegistration.ineligible_ids(club_id, competition_id, stage):
		ineligible[str(id)] = true
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var fit: Array = []
	var fallback: Array = []
	for p in pool:
		var id := str(p.get("id", ""))
		if id == "" or ineligible.has(id):
			continue
		if unavailable.has(id):
			fallback.append(p)
		else:
			fit.append(p)
	var formation := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	var slots: Array = TeamData.jobs(formation)
	var used := {}
	var chosen := {}
	_fill(chosen, used, fit, slots)
	var gk := slots.find("GK")
	var extra: Array = fallback if fit.size() < 11 else []
	var keepers_fit := 0
	for p in fit:
		if str(p.get("role", "")) == "GK":
			keepers_fit += 1
	if not extra.is_empty():
		_fill(chosen, used, extra, slots, keepers_fit > 0)
		for i in range(slots.size()):
			if chosen.has(i):
				continue
			var spare := _best_outfield(extra, used)
			if spare.is_empty():
				break
			used[str(spare["id"])] = true
			chosen[i] = spare
	_top_up(chosen, used, fit, extra, slots, keepers_fit > 0)
	if gk >= 0:
		_nominate_stand_in(chosen, used, fit, extra, gk)
	var out: Array = []
	for i in range(slots.size()):
		if chosen.has(i):
			var pd: Dictionary = (chosen[i] as Dictionary).duplicate()
			pd["shirt"] = i + 1
			out.append(pd)
	return out


static func _top_up(chosen: Dictionary, used: Dictionary, fit: Array, fallback: Array,
		slots: Array, allow_gk: bool) -> void:
	for i in range(slots.size()):
		if chosen.has(i):
			continue
		var cand: Variant = null
		if str(slots[i]) == "GK":
			if allow_gk:
				cand = KeeperNomination.pick(_unused(fit, used) + _unused(fallback, used))
			else:
				cand = KeeperNomination.stand_in(_unused(fit, used) + _unused(fallback, used))
		else:
			var best := _best(fit, used, str(slots[i]))
			if best.is_empty():
				best = _best(fallback, used, str(slots[i]))
			if not best.is_empty():
				cand = best
		if cand == null:
			break
		used[str(cand["id"])] = true
		chosen[i] = cand


static func _nominate_stand_in(chosen: Dictionary, used: Dictionary, fit: Array,
		fallback: Array, gk: int) -> void:
	var seated = chosen.get(gk, null)
	if seated != null and str(seated.get("role", "")) == "GK":
		return
	var fit_ids := {}
	for p in fit:
		fit_ids[str(p.get("id", ""))] = true
	var best_slot := -1
	var best_fit := false
	for i in chosen:
		if int(i) == gk:
			continue
		var p = chosen[i]
		if str(p.get("role", "")) == "GK":
			continue
		var is_fit := fit_ids.has(str(p.get("id", "")))
		if best_slot < 0 or (is_fit and not best_fit) \
				or (is_fit == best_fit and KeeperNomination.better(p, chosen[best_slot])):
			best_slot = int(i)
			best_fit = is_fit
	if best_slot < 0:
		return
	if seated != null and str(seated.get("id", "")) == str(chosen[best_slot].get("id", "")):
		return
	var moved = chosen[best_slot]
	chosen[gk] = moved
	if seated != null:
		chosen[best_slot] = seated
		return
	var spare: Variant = KeeperNomination.stand_in(_unused(fit, used) + _unused(fallback, used))
	if spare != null:
		used[str(spare["id"])] = true
		chosen[best_slot] = spare
	else:
		chosen.erase(best_slot)


static func _unused(pool: Array, used: Dictionary) -> Array:
	var out: Array = []
	for p in pool:
		var id := str(p.get("id", ""))
		if id != "" and not used.has(id):
			out.append(p)
	return out


static func _fill(chosen: Dictionary, used: Dictionary, pool: Array, slots: Array,
		allow_gk: bool = true) -> void:
	for i in range(slots.size()):
		if chosen.has(i):
			continue
		if str(slots[i]) == "GK" and not allow_gk:
			continue
		var best := _best(pool, used, str(slots[i]))
		if best.is_empty():
			continue
		used[str(best["id"])] = true
		chosen[i] = best


static func _best_outfield(pool: Array, used: Dictionary) -> Dictionary:
	var best := {}
	var best_score := -1.0
	for p in pool:
		var id := str(p.get("id", ""))
		if id == "" or used.has(id) or str(p.get("role", "")) == "GK":
			continue
		var score := float(p.get("ovr", 0))
		if _wins(score, p, best_score, best):
			best_score = score
			best = p
	return best


static func _wins(score: float, p: Dictionary, best_score: float, best: Dictionary) -> bool:
	if score != best_score:
		return score > best_score
	if best.is_empty():
		return true
	var mine := int(p.get("number", 0))
	var theirs := int(best.get("number", 0))
	if mine != theirs:
		return mine < theirs
	return str(p.get("id", "")) < str(best.get("id", ""))


static func _best(pool: Array, used: Dictionary, slot: String) -> Dictionary:
	var best := {}
	var best_score := -1.0
	for p in pool:
		var id := str(p.get("id", ""))
		if id == "" or used.has(id):
			continue
		var role := str(p.get("role", ""))
		var score := float(p.get("ovr", 0))
		if role == slot:
			score += EXACT_BONUS
		elif str(FAMILY.get(role, role)) == str(FAMILY.get(slot, slot)):
			score += FAMILY_BONUS
		elif slot == "GK" or role == "GK":
			continue
		if _wins(score, p, best_score, best):
			best_score = score
			best = p
	return best


static func apply(club_id: String, competition_id: String = "", stage: String = "") -> bool:
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return false
	var xi := pick(team, competition_id, stage)
	if xi.is_empty():
		return false
	var order := {}
	for i in range(xi.size()):
		order[str(xi[i]["id"])] = i + 1
	var rows := PLDatabase.rows("SELECT id FROM player WHERE club_id = ?;", [club_id])
	for i in range(rows.size()):
		var id := str(rows[i]["id"])
		var starter := order.has(id)
		PLDatabase.execute(
			"UPDATE player SET squad = ?, ord = ? WHERE id = ?;",
			["starters" if starter else "bench", int(order.get(id, 100 + i)), id],
		)
	LineupConstraints.after_xi(team, competition_id, stage, xi)
	return true


static func apply_all() -> int:
	var count := 0
	var ids: Array = []
	for cid in PLCompetitions.active_ids():
		ids.append_array(TeamData.team_ids(str(cid)))
	if ids.is_empty():
		ids = TeamData.team_ids()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for id in ids:
		if apply(str(id)):
			count += 1
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return count
