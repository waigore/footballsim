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
	var slots: Array = TeamData.slots(str(team.get("formation", "4-2-3-1"))).keys()
	var used := {}
	var chosen := {}
	_fill(chosen, used, fit, slots)
	var gk := slots.find("GK")
	if gk >= 0 and not chosen.has(gk):
		var spare := _best_outfield(fit, used)
		if not spare.is_empty():
			used[str(spare["id"])] = true
			chosen[gk] = spare
	if fit.size() < 11:
		_fill(chosen, used, fallback, slots)
		for i in range(slots.size()):
			if chosen.has(i):
				continue
			var spare := _best_outfield(fallback, used)
			if spare.is_empty():
				break
			used[str(spare["id"])] = true
			chosen[i] = spare
	var out: Array = []
	for i in range(slots.size()):
		if chosen.has(i):
			out.append(chosen[i])
	return out


static func _fill(chosen: Dictionary, used: Dictionary, pool: Array, slots: Array) -> void:
	for i in range(slots.size()):
		if chosen.has(i):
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
		if score > best_score:
			best_score = score
			best = p
	return best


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
		if score > best_score:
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
