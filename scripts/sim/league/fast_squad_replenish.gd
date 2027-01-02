class_name FastSquadReplenish
extends RefCounted


const CONTRACT_COLUMNS := ["player_id", "club_id", "season_index", "start_date", "end_date",
	"wage", "signing_bonus", "agent_fee", "release_clause", "option_years", "status",
	"deal_id", "declined"]


static func apply(save: LeagueSave, season_index: int, date: String,
		competitions: Array = []) -> Dictionary:
	var out := {"ok": false, "reason": "", "clubs": 0, "players": 0, "by_club": {}}
	if save == null or not save.ensure_open():
		out["reason"] = "no_save"
		return out
	var fast := _fast_competitions(save, competitions)
	if fast.is_empty():
		out["ok"] = true
		return out
	var start := date if date != "" else save.current_date()
	var plan := _build_plan(save, fast, season_index, start)
	var player_rows: Array = plan["players"]
	if player_rows.is_empty():
		out["ok"] = true
		return out
	if not _write_plan(save, plan):
		out["reason"] = "write_failed"
		return out
	MarketFinance.invalidate()
	PLRepository.shared().invalidate()
	SeasonFastCache.invalidate(save.path)
	out["ok"] = true
	out["clubs"] = (plan["by_club"] as Dictionary).size()
	out["players"] = player_rows.size()
	out["by_club"] = plan["by_club"]
	return out


static func _build_plan(save: LeagueSave, fast: Array, season_index: int,
		start: String) -> Dictionary:
	var out := {"players": [], "contracts": [], "by_club": {}}
	var season_key := "R%d-" % season_index
	var snapshot := FastSquadRoster.read(fast, season_key)
	var clubs: Array = snapshot["clubs"]
	if clubs.is_empty():
		return out
	var state: Dictionary = snapshot["state"]
	var medians: Dictionary = snapshot["medians"]
	var seed := int(str(save.meta.get("seed", "0")))
	var player_rows: Array = out["players"]
	var contract_rows: Array = out["contracts"]
	var by_club: Dictionary = out["by_club"]
	for raw in clubs:
		var club: Dictionary = raw
		var made := FastSquadMint.plan_club(club, state, medians, seed, season_index, start,
			season_key, player_rows, contract_rows)
		if made > 0:
			by_club[str(club.get("id", ""))] = made
	return out


static func _write_plan(save: LeagueSave, plan: Dictionary) -> bool:
	var low := MarketClauses.top_rowid()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if not MarketClauses.arm_marker(save):
		PLDatabase.transaction("ROLLBACK;")
		return false
	var wrote_players := PLDatabase.insert_many("player", YouthIntake.PLAYER_COLUMNS,
		plan["players"] as Array)
	var wrote_contracts := wrote_players and PLDatabase.insert_many("player_contract",
		CONTRACT_COLUMNS, plan["contracts"] as Array)
	if not wrote_players or not wrote_contracts:
		PLDatabase.transaction("ROLLBACK;")
		return false
	PLDatabase.transaction("COMMIT;")
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	return true


static func _fast_competitions(save: LeagueSave, competitions: Array) -> Array:
	var out: Array = []
	var seen := {}
	var source: Array = competitions if not competitions.is_empty() \
		else save.fast_competition_ids()
	for raw in source:
		var cid := str(raw)
		if seen.has(cid):
			continue
		seen[cid] = true
		if save.is_fast(cid):
			out.append(cid)
	return out
