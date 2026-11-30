class_name MarketLoanObligations
extends RefCounted


static func due(save: LeagueSave, date: String) -> Array:
	var out: Array = []
	if not MarketLoans.available() or date == "":
		return out
	var stop := season_end(save)
	for loan in MarketLoanRecords.all_active():
		var end := str(loan.get("end_date", ""))
		if end == "":
			continue
		if stop != "" and stop < end:
			end = stop
		if date >= end:
			out.append(str(loan.get("id", "")))
	return out


static func review(save: LeagueSave, date: String) -> Dictionary:
	var triggered := fire(save, date)
	var returned := 0
	for loan_id in due(save, date):
		var out := MarketLoans.return_loan(str(loan_id), date)
		if str(out.get("state", "")) == MarketLoanRecords.RETURNED:
			returned += 1
	return {"returned": returned, "converted": triggered}


static func fire(save: LeagueSave, date: String) -> int:
	var fired := 0
	for loan in MarketLoanRecords.all_active():
		var kind := str(loan.get("trigger_kind", ""))
		if kind == "":
			continue
		if not triggered(save, loan, date):
			continue
		var out := MarketLoans.buy(str(loan.get("id", "")), date)
		if str(out.get("state", "")) == MarketLoanRecords.CONVERTED:
			fired += 1
	return fired


static func trigger(loan_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	return MarketLoans.buy(loan_id, date, mode)


static func triggered(save: LeagueSave, loan: Dictionary, date: String) -> bool:
	var kind := str(loan.get("trigger_kind", ""))
	if kind == "":
		return false
	var value := str(loan.get("trigger_value", ""))
	var player_id := str(loan.get("player_id", ""))
	var loanee := str(loan.get("loanee_club_id", ""))
	match kind:
		"appearances_n":
			var needed := maxi(int(value), 1)
			var apps := int(PLDatabase.row(
				"SELECT COALESCE(SUM(apps), 0) AS n FROM league_player_stat "
				+ "WHERE club_id = ? AND player_id = ?;", [loanee, player_id]).get("n", 0))
			return apps >= needed
		"club_promoted":
			return promoted(save, loanee)
		"league_position":
			return position_met(loanee, int(value))
		"season_end":
			return season_over(save, date)
	return false


static func season_end(save: LeagueSave) -> String:
	if save == null:
		return ""
	var competition_id := str(save.actives[0]) if not save.actives.is_empty() else ""
	return str(save.rules_for(competition_id).get("season_end", ""))


static func promoted(save: LeagueSave, club_id: String) -> bool:
	if save == null:
		return false
	var payload := linked_payload(save)
	for key in ["pyramid", "promotion"]:
		var part: Dictionary = payload.get(key, {})
		if part.is_empty():
			continue
		for entry in part.get("to_top", []):
			if str(entry) == club_id:
				return true
		for entry in part.get("links", []):
			if (entry as Dictionary).get("to_top", []).has(club_id):
				return true
	return false


static func linked_payload(save: LeagueSave) -> Dictionary:
	if save == null:
		return {}
	var stored: Variant = save.meta.get("linked_end", "")
	if stored is String and str(stored) != "":
		var parsed: Variant = JSON.parse_string(str(stored))
		if parsed is Dictionary:
			return parsed
	return {}


static func position_met(club_id: String, wanted: int) -> bool:
	if wanted <= 0:
		return false
	var competition_id := MarketLoanRegister.competition_of(club_id)
	if competition_id == "":
		return false
	var table: Array = LeagueLedger.table(competition_id)
	for i in range(table.size()):
		if str((table[i] as Dictionary).get("club_id", "")) == club_id:
			return i + 1 <= wanted
	return false


static func season_over(save: LeagueSave, date: String) -> bool:
	if save == null:
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played';")
	if int(row.get("n", 0)) == 0:
		return true
	if save.actives.is_empty():
		return false
	var end := str(save.rules_for(str(save.actives[0])).get("season_end", ""))
	return end != "" and date >= end
