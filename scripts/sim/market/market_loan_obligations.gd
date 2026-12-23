class_name MarketLoanObligations
extends RefCounted


static func due(save: LeagueSave, date: String) -> Array:
	var out: Array = []
	if not MarketLoans.available() or date == "":
		return out
	var stop := season_end(save)
	var kept := MarketLoanBack.loan_ids()
	for loan in MarketLoanRecords.all_active():
		var end := str(loan.get("end_date", ""))
		if end == "":
			continue
		if stop != "" and stop < end and not kept.has(str(loan.get("id", ""))):
			end = stop
		if date >= end:
			out.append(str(loan.get("id", "")))
	return out


static func review(save: LeagueSave, date: String) -> Dictionary:
	var triggered := fire(save, date)
	var exercised := exercise_options(save, date)
	var returned := 0
	for loan_id in due(save, date):
		var out := MarketLoans.return_loan(str(loan_id), date)
		if str(out.get("state", "")) == MarketLoanRecords.RETURNED:
			returned += 1
	return {"returned": returned, "converted": triggered, "exercised": exercised}


static func fire(save: LeagueSave, date: String) -> int:
	var fired := 0
	for loan in MarketLoanRecords.all_active():
		if str(loan.get("option_kind", "none")) != "obligation":
			continue
		var kind := str(loan.get("trigger_kind", ""))
		if kind == "":
			continue
		if not triggered(save, loan, date):
			continue
		var out := MarketLoans.buy(str(loan.get("id", "")), date)
		if str(out.get("state", "")) == MarketLoanRecords.CONVERTED:
			fired += 1
	return fired


static func exercise_options(save: LeagueSave, date: String) -> int:
	var exercised := 0
	for loan in MarketLoanRecords.all_active():
		if str(loan.get("option_kind", "none")) != "option":
			continue
		if not need_positive(loan):
			continue
		var out := MarketLoans.exercise_option(str(loan.get("id", "")), date)
		if str(out.get("state", "")) == MarketLoanRecords.CONVERTED:
			exercised += 1
	return exercised


static func need_positive(loan: Dictionary) -> bool:
	var loanee := str(loan.get("loanee_club_id", ""))
	var player := PLRepository.shared().player(str(loan.get("player_id", "")))
	if loanee == "" or player.is_empty():
		return false
	var group := MarketNeeds.group_of(str(player.get("pos", "")))
	var profile := MarketNeeds.profile(loanee)
	var row: Dictionary = (profile.get("groups", {}) as Dictionary).get(group, {})
	return float(row.get("severity", 0.0)) > 0.0


static func trigger(loan_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	match str(loan.get("option_kind", "none")):
		"obligation":
			return MarketLoans.buy(loan_id, date, mode)
		"option":
			return MarketLoans.exercise_option(loan_id, date, mode)
	var out := MarketLoans.answer(loan_id)
	out["ok"] = false
	out["reason"] = "no_buy"
	return out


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
			return appearances_of(loanee, player_id, int(loan.get("season_index", 0))) >= needed
		"club_promoted":
			return promoted(save, loanee)
		"league_position":
			return loanee_league_over(loanee) and position_met(loanee, int(value))
		"season_end":
			return loanee_league_over(loanee)
	return false


static func appearances_of(loanee_club_id: String, player_id: String, season_index: int) -> int:
	if loanee_club_id == "" or player_id == "":
		return 0
	var row := PLDatabase.row(
		"SELECT COALESCE(SUM(apps), 0) AS n FROM league_player_stat "
		+ "WHERE club_id = ? AND player_id = ? AND season_index = ?;",
		[loanee_club_id, player_id, season_index])
	return int(row.get("n", 0))


static func loanee_league_over(loanee_club_id: String) -> bool:
	var competition_id := MarketLoanRegister.competition_of(loanee_club_id)
	if competition_id == "":
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND (home_club_id = ? OR away_club_id = ?) AND status <> 'played';",
		[competition_id, loanee_club_id, loanee_club_id])
	return int(row.get("n", 0)) == 0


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
