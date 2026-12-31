class_name MarketRepairRun
extends RefCounted


static func begin(club_id: String, competition_id: String, date: String = "") -> Dictionary:
	var state := {"done": false, "phase": "loop", "club_id": club_id,
		"competition_id": competition_id, "date": date, "guard": 0, "shed_now": {},
		"out": {"ok": true, "club_id": club_id, "competition_id": competition_id,
			"shed": 0, "relisted": 0, "released": 0, "blocking": "", "used": 0}}
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		state["phase"] = "invalid"
		state["out"] = {"ok": false, "code": "no_club"}
	return state


static func step(state: Dictionary, budget_usec: int = -1) -> bool:
	if bool(state.get("done", false)):
		return true
	var club_id := str(state["club_id"])
	var competition_id := str(state["competition_id"])
	var date := str(state["date"])
	var out: Dictionary = state["out"]
	var phase := str(state["phase"])
	if phase == "invalid":
		state["done"] = true
		return true
	if phase == "loop":
		var guard := int(state["guard"])
		if not MarketRepair.over(club_id, competition_id) or guard >= 64:
			state["phase"] = "relist"
			return false
		state["guard"] = guard + 1
		var pick := MarketRepair.next_candidate(club_id, competition_id)
		if pick == "":
			out["blocking"] = MarketRepairFloors.stacking_block(club_id, competition_id)
			state["phase"] = "relist"
			return false
		if bool(MarketRepair.shed(club_id, pick, competition_id, date).get("ok", false)):
			out["shed"] = int(out["shed"]) + 1
			(state["shed_now"] as Dictionary)[pick] = true
			return false
		state["phase"] = "relist"
		return false
	if phase == "relist":
		out["relisted"] = MarketRepair.relist(club_id, competition_id, date,
			state["shed_now"])
		out["used"] = MarketLists.slots_used(club_id, competition_id)
		state["phase"] = "check"
		return false
	if phase == "check":
		if MarketRepair.over(club_id, competition_id):
			out["ok"] = false
			out["code"] = "provisional"
			out["blocking"] = MarketRepairFloors.stacking_block(club_id, competition_id)
		state["done"] = true
		return true
	state["done"] = true
	return true
