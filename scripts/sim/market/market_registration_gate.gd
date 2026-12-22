class_name MarketRegistrationGate
extends RefCounted


const WRITE_FAILED := "write_failed"

static var force_write_failure := false


static func admit(player_id: String, club_id: String, competition_id: String,
		exempt: bool = false) -> Dictionary:
	var player := MarketRegistration.player_of(player_id)
	if player.is_empty():
		return {"ok": false, "code": "no_player"}
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	if club.is_empty():
		return {"ok": false, "code": "no_club"}
	if not exempt and MarketFinance.in_arrears(club_id):
		return {"ok": false, "code": MarketDealRules.ARREARS}
	if MarketFFPMeasure.embargoed(club_id):
		return {"ok": false, "code": MarketDealRules.FFP}
	var association := MarketEligibility.association_of_club(club)
	var counts := MarketRegistration.tally(club_id, competition_id)
	var reasons := MarketEligibility.admits(competition_id, association, counts, {
		"player_id": player_id,
		"nationality": str(player.get("nationality", "")),
		"age": int(player.get("age", 0)),
		"date_of_birth": str(player.get("date_of_birth", "")),
		"homegrown_club_id": str(player.get("homegrown_club_id", "")),
		"club_id": club_id,
		"exempt": MarketLists.under_21(player_id),
	})
	if not reasons.is_empty():
		return {"ok": false, "code": str(reasons[0]), "reasons": reasons}
	return {"ok": true, "code": MarketRegistration.OK, "counts": counts}


static func permit(player_id: String, club_id: String) -> Dictionary:
	var player := MarketRegistration.player_of(player_id)
	if player.is_empty():
		return {"ok": false, "state": MarketRegistration.INELIGIBLE,
			"reason": MarketRegistration.PERMIT, "ovr": 0, "floor": 0}
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	var association := MarketEligibility.association_of_club(club)
	var nationality := str(player.get("nationality", ""))
	var ovr := int(player.get("ovr", 0))
	var floor := MarketEligibility.permit_threshold(association)
	if association == "" or not MarketTurkey.is_foreign(nationality, association):
		return {"ok": true, "state": MarketRegistration.OK, "reason": "", "ovr": ovr,
			"floor": floor}
	if floor <= 0 or ovr >= floor:
		return {"ok": true, "state": MarketRegistration.OK, "reason": "", "ovr": ovr,
			"floor": floor}
	return {"ok": false, "state": MarketRegistration.INELIGIBLE,
		"reason": MarketRegistration.PERMIT, "ovr": ovr, "floor": floor}


static func register(player_id: String, club_id: String, competition_id: String,
		kind: String = "permanent", deal_id: String = "", season_index: int = 0,
		date: String = "", free_agent: bool = false, exempt: bool = false,
		in_window: bool = false) -> Dictionary:
	if not MarketRegistration.available():
		return {"ok": false, "code": "no_save"}
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	if club.is_empty():
		return {"ok": false, "code": "no_club"}
	if date != "" and not free_agent and not in_window:
		var country := MarketEligibility.association_of_club(club)
		if MarketWindows.open_window(date, country).is_empty():
			return {"ok": false, "code": MarketDealRules.WINDOW_CLOSED}
	var verdict := admit(player_id, club_id, competition_id, exempt)
	if not bool(verdict.get("ok", false)):
		return verdict
	var player := MarketRegistration.player_of(player_id)
	var homegrown := str(player.get("homegrown_club_id", ""))
	var association := MarketEligibility.association_of_club(club)
	var gate := permit(player_id, club_id)
	if not bool(gate.get("ok", false)):
		if not write(player_id, competition_id, club_id, kind, MarketRegistration.INELIGIBLE,
				MarketRegistration.PERMIT, deal_id, season_index, homegrown, association,
				MarketRegistration.INELIGIBLE, MarketRegistration.PERMIT):
			return {"ok": false, "code": WRITE_FAILED}
		return {"ok": true, "code": MarketRegistration.OK,
			"state": MarketRegistration.INELIGIBLE, "reason": MarketRegistration.PERMIT}
	if not write(player_id, competition_id, club_id, kind, MarketRegistration.REGISTERED, "",
			deal_id, season_index, homegrown, association, MarketRegistration.OK, ""):
		return {"ok": false, "code": WRITE_FAILED}
	return {"ok": true, "code": MarketRegistration.OK, "state": MarketRegistration.REGISTERED,
		"reason": ""}


static func verify(player_id: String, club_id: String, competition_id: String,
		kind: String, deal_id: String = "", season_index: int = -1) -> String:
	var player := MarketRegistration.player_of(player_id)
	var homegrown := str(player.get("homegrown_club_id", ""))
	if homegrown == "":
		homegrown = club_id if not player.is_empty() else ""
	var index := season_index
	if index < 0:
		index = LeagueSave.current.season_index() if LeagueSave.current != null else 0
	var club_row := PLDatabase.row(
		"SELECT id, competition_id, country FROM club WHERE id = ?;", [club_id])
	var association := MarketEligibility.association_of_club(club_row)
	write(player_id, competition_id, club_id, kind, MarketRegistration.REGISTERED, "", deal_id,
		index, homegrown, association, MarketRegistration.OK, "")
	return MarketRegistration.REGISTERED


static func write(player_id: String, competition_id: String, club_id: String, kind: String,
		state: String, reason: String, deal_id: String, season_index: int,
		homegrown_club_id: String, association: String, permit_state: String,
		permit_reason: String) -> bool:
	if force_write_failure:
		return false
	var exempt := 0
	for found in PLDatabase.rows(
			"SELECT u21_exempt FROM player_registration WHERE player_id = ? AND competition_id = ?;",
			[player_id, competition_id]):
		exempt = int(found.get("u21_exempt", 0))
	if exempt == 0 and MarketLists.under_21(player_id):
		exempt = 1
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, kind, "
		+ "state, reason, deal_id, season_index, homegrown_club_id, association, permit_state, "
		+ "permit_reason, u21_exempt) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[player_id, competition_id, club_id, kind, state, reason, deal_id, season_index,
		 homegrown_club_id, association, permit_state, permit_reason, exempt])


static func close(player_id: String, club_id: String, deal_id: String = "") -> int:
	if player_id == "" or club_id == "" or not MarketRegistration.available():
		return 0
	PLDatabase.execute(
		"UPDATE player_registration SET state = 'closed', reason = 'moved', deal_id = ? "
		+ "WHERE club_id = ? AND player_id = ? AND state <> 'closed';",
		[deal_id, club_id, player_id])
	return 1
