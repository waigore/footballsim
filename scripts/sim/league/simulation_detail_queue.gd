class_name SimulationDetailQueue
extends RefCounted


const CODE_UNKNOWN_COUNTRY := "unknown_country"
const CODE_UNKNOWN_COMPETITION := "unknown_competition"
const CODE_INVALID_FLOOR := "invalid_floor"
const CODE_INVALID_DETAIL := "invalid_detail"
const CODE_LAST_FULL := "last_full_league"
const CODE_WRITE_FAILED := "write_failed"
const LAST_FULL_REASON := "At least one league must stay in Full Simulation."


static func queue_nation_floor(save: LeagueSave, country: String, floor_id: String) -> Dictionary:
	if save == null:
		return _error(CODE_UNKNOWN_COUNTRY, "No save is open.")
	var chain := SimulationDetailReads.active_chain(save, country)
	if chain.is_empty():
		return _error(CODE_UNKNOWN_COUNTRY, "Unknown nation: %s." % country)
	var floor_index := -1
	if floor_id != "":
		floor_index = chain.find(floor_id)
		if floor_index < 0:
			return _error(CODE_INVALID_FLOOR,
				"That league is not in %s's active pyramid." % country)
	var desired := SimulationDetailReads.effective_map(save)
	for i in range(chain.size()):
		var cid: String = str(chain[i])
		var target: String = SimulationDetailReads.FAST
		if i <= floor_index:
			target = SimulationDetailReads.FULL
		desired[cid] = target
	return _commit(save, desired)


static func queue_competition(save: LeagueSave, competition_id: String,
		target_detail: String) -> Dictionary:
	if target_detail != SimulationDetailReads.FULL \
			and target_detail != SimulationDetailReads.FAST:
		return _error(CODE_INVALID_DETAIL, "Detail must be Full or Fast.")
	if save == null or not save.actives.has(competition_id):
		return _error(CODE_UNKNOWN_COMPETITION, "Unknown competition: %s." % competition_id)
	var full: Array = []
	for raw in save.actives:
		var cid: String = str(raw)
		if SimulationDetailReads.effective_detail(save, cid) == SimulationDetailReads.FULL:
			full.append(cid)
	var next_full: Array = LeagueTiers.cascading_on(full, competition_id)
	if target_detail == SimulationDetailReads.FAST:
		next_full = LeagueTiers.cascading_off(full, competition_id)
	var desired := {}
	for raw in save.actives:
		var cid: String = str(raw)
		var target: String = SimulationDetailReads.FAST
		if next_full.has(cid):
			target = SimulationDetailReads.FULL
		desired[cid] = target
	return _commit(save, desired)


static func cancel_nation(save: LeagueSave, country: String) -> Dictionary:
	if save == null:
		return _error(CODE_UNKNOWN_COUNTRY, "No save is open.")
	var ids: Array = []
	for raw in save.actives:
		var cid: String = str(raw)
		if SimulationDetailReads.nation_of(cid) == country:
			ids.append(cid)
	if ids.is_empty():
		return _error(CODE_UNKNOWN_COUNTRY, "Unknown nation: %s." % country)
	var desired := SimulationDetailReads.effective_map(save)
	for raw in ids:
		var cid: String = str(raw)
		desired[cid] = save.detail_of(cid)
	return _commit(save, desired)


static func cancel_competition(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null or not save.actives.has(competition_id):
		return _error(CODE_UNKNOWN_COMPETITION, "Unknown competition: %s." % competition_id)
	var desired := SimulationDetailReads.effective_map(save)
	desired[competition_id] = save.detail_of(competition_id)
	return _commit(save, desired)


static func cancel_all(save: LeagueSave) -> Dictionary:
	if save == null:
		return _error(CODE_UNKNOWN_COMPETITION, "No save is open.")
	var desired := SimulationDetailReads.effective_map(save)
	for raw in save.actives:
		var cid: String = str(raw)
		desired[cid] = save.detail_of(cid)
	return _commit(save, desired)


static func _problems(save: LeagueSave, desired: Dictionary) -> Dictionary:
	var hosts := SimulationDetailReads.hosts_of(save)
	var full_count := 0
	for raw in save.actives:
		var cid: String = str(raw)
		var target: String = str(desired.get(cid,
			SimulationDetailReads.effective_detail(save, cid)))
		if target == SimulationDetailReads.FULL:
			full_count += 1
			continue
		var held := SimulationDetailReads.lock_against(cid, hosts)
		if bool(held["locked"]):
			return _error(str(held["code"]), str(held["reason"]))
	if full_count == 0:
		return _error(CODE_LAST_FULL, LAST_FULL_REASON)
	return {"ok": true, "code": "", "reason": ""}


static func _commit(save: LeagueSave, desired: Dictionary) -> Dictionary:
	var verdict := _problems(save, desired)
	if not bool(verdict["ok"]):
		return verdict
	var binds: Array = []
	var pending_count := 0
	for raw in save.actives:
		var cid: String = str(raw)
		var stored: String = save.detail_of(cid)
		var target: String = str(desired.get(cid, stored))
		var want: String = target if target != stored else ""
		if want != "":
			pending_count += 1
		if want != save.pending_detail_of(cid):
			binds.append([want, cid])
	if not binds.is_empty():
		PLDatabase.transaction("BEGIN TRANSACTION;")
		var wrote := PLDatabase.update_many(
			"UPDATE save_competition SET pending_detail = ? WHERE competition_id = ?;", binds)
		if not wrote:
			PLDatabase.transaction("ROLLBACK;")
			return _error(CODE_WRITE_FAILED, "The simulation detail could not be saved.")
		PLDatabase.transaction("COMMIT;")
		save.reload()
	var changed: int = binds.size()
	return {"ok": true, "code": "", "reason": "", "changed": changed, "pending_count": pending_count}


static func _error(code: String, reason: String) -> Dictionary:
	return {"ok": false, "code": code, "reason": reason}
