class_name MarketListsSubmitRun
extends RefCounted


const STEP_BUDGET_USEC := 8000


static func begin(club_id: String, competition_id: String = "",
		date: String = "") -> Dictionary:
	var state := {"done": false, "phase": "prep", "club_id": club_id,
		"competition_id": competition_id, "date": date, "frozen": 0, "young": [],
		"mature": [], "index": 0, "repair": {}, "repaired": {},
		"result": {"ok": false, "code": "no_club"}}
	if club_id == "" or not MarketRegistration.available():
		state["done"] = true
		return state
	if date == "" and LeagueSave.current != null:
		date = LeagueSave.current.current_date()
		state["date"] = date
	if date == "":
		state["done"] = true
		state["result"] = {"ok": false, "code": "no_date"}
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	var club_id := str(state["club_id"])
	var competition_id := str(state["competition_id"])
	var date := str(state["date"])
	var phase := str(state["phase"])
	if phase == "prep":
		var country := MarketLists._country_of(club_id)
		if country != "" and MarketWindows.open_window(date, country).is_empty():
			state["result"] = {"ok": false, "code": MarketDealRules.WINDOW_CLOSED}
			state["done"] = true
			return true
		var frozen := 0
		var index: int = LeagueSave.current.season_index() \
			if LeagueSave.current != null else 0
		var young: Array = []
		var mature: Array = []
		for row in PLDatabase.rows(
				"SELECT r.player_id, r.u21_exempt, r.season_index, p.age, p.date_of_birth "
				+ "FROM player_registration r JOIN player p ON p.id = r.player_id "
				+ "WHERE r.club_id = ? AND r.state <> 'closed' AND r.state <> 'unlisted'"
				+ ("" if competition_id == "" else " AND r.competition_id = ?") + ";",
				[club_id] if competition_id == "" else [club_id, competition_id]):
			var flag := 1 if MarketLists.young_on(int(row.get("age", 0)),
				str(row.get("date_of_birth", "")), date) else 0
			if flag == 1:
				frozen += 1
			if int(row.get("u21_exempt", 0)) == flag \
					and int(str(row.get("season_index", "0"))) == index:
				continue
			if flag == 1:
				young.append(str(row["player_id"]))
			else:
				mature.append(str(row["player_id"]))
		state["frozen"] = frozen
		state["index"] = index
		state["young"] = young
		state["mature"] = mature
		state["phase"] = "flags"
		return false
	if phase == "flags":
		MarketLists._flag(club_id, competition_id, state["young"], 1,
			int(state["index"]))
		MarketLists._flag(club_id, competition_id, state["mature"], 0,
			int(state["index"]))
		state["repair"] = MarketRepairRun.begin(club_id, competition_id, date)
		state["phase"] = "repair"
		return false
	if phase == "repair":
		var rep: Dictionary = state["repair"]
		if not MarketRepairRun.step(rep, budget_usec):
			return false
		state["repaired"] = rep["out"]
		state["phase"] = "finish"
		return false
	var repaired: Dictionary = state["repaired"]
	var used := int(repaired["used"]) if repaired.has("used") \
		else MarketLists.slots_used(club_id, competition_id)
	state["result"] = {"ok": true, "code": "ok",
		"state": MarketLists.list_state(club_id, competition_id),
		"frozen": int(state["frozen"]), "used": used,
		"slots": MarketLists.slots(competition_id),
		"shed": int(repaired.get("shed", 0)),
		"relisted": int(repaired.get("relisted", 0)),
		"blocking": str(repaired.get("blocking", ""))}
	state["done"] = true
	return true
