class_name ConstraintArrears
extends RefCounted


const GATE_CAP := 3


static func ids() -> Array:
	return ["C-ARREARS-01", "C-ARREARS-02"]


static func check(ctx: Dictionary) -> Array:
	if not ["world", "month"].has(str(ctx.get("scope", ""))):
		return []
	var out: Array = []
	out.append_array(_flag())
	out.append_array(_gate(ctx))
	out.append_array(_stamps())
	return out


static func _flag() -> Array:
	var out: Array = []
	if not MarketFinance.available():
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, cash, in_arrears FROM club_finance ORDER BY club_id LIMIT 400;"):
		var cash := int(row.get("cash", 0))
		var red := int(row.get("in_arrears", 0)) != 0
		if red != (cash < 0):
			out.append(ConstraintCommon.breach("C-ARREARS-01",
				"%s holds %d and reads in arrears %s" % [str(row.get("club_id", "")), cash,
					str(red)]))
	return out


static func _gate(ctx: Dictionary) -> Array:
	var out: Array = []
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player ORDER BY id LIMIT 1;").get("id", ""))
	if player_id == "":
		return out
	var held: Array = ctx.get("gate", [])
	var index := 0
	for row in PLDatabase.rows(
			"SELECT f.club_id AS club_id, c.competition_id AS competition_id FROM club_finance f "
			+ "JOIN club c ON c.id = f.club_id WHERE f.in_arrears <> 0 "
			+ "ORDER BY f.club_id LIMIT ?;", [GATE_CAP]):
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		var refused: Dictionary = MarketRegistrationGate.admit(player_id, club_id,
			competition_id)
		if index < held.size():
			refused = held[index]
		index += 1
		if bool(refused.get("ok", false)):
			out.append(ConstraintCommon.breach("C-ARREARS-02",
				"%s admitted an incoming registration in arrears" % club_id))
		elif str(refused.get("code", "")) != MarketDealRules.ARREARS:
			out.append(ConstraintCommon.breach("C-ARREARS-02",
				"%s refused with '%s', not arrears" % [club_id, str(refused.get("code", ""))]))
		var exempt := MarketRegistrationGate.admit(player_id, club_id, competition_id, true)
		if str(exempt.get("code", "")) == MarketDealRules.ARREARS:
			out.append(ConstraintCommon.breach("C-ARREARS-02",
				"%s ignored the completeness exemption" % club_id))
	return out


static func _stamps() -> Array:
	var out: Array = []
	var sql := "SELECT e.deal_id AS deal_id, COUNT(*) AS n, COALESCE(d.state, '') AS state, "
	sql += "COALESCE(d.god, '') AS god FROM deal_event e LEFT JOIN deal d ON d.id = e.deal_id "
	sql += "WHERE e.reason = 'arrears_override' GROUP BY e.deal_id "
	sql += "ORDER BY e.deal_id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		var deal_id := str(row.get("deal_id", ""))
		var counted := int(row.get("n", 0))
		if counted > 1:
			out.append(ConstraintCommon.breach("C-ARREARS-02",
				"a signing carries %d arrears override stamps" % counted, deal_id))
		if str(row.get("state", "")) != "signed" or str(row.get("god", "")) != "force":
			out.append(ConstraintCommon.breach("C-ARREARS-02",
				"an arrears override rides a signing god did not force", deal_id))
	return out
