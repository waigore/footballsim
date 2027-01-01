class_name MarketLoanBack
extends RefCounted


const TABLE := "deal_loan_back"
const REASON := "loan_back"


static func available() -> bool:
	return PLDatabase.table_exists(TABLE)


static func wants(player: Dictionary, seller: String, buyer: String) -> bool:
	var age := int(player.get("age", 0))
	if age < MarketRules.count("pipeline", "loan_back_min_age", 17) \
			or age > MarketRules.count("pipeline", "loan_back_max_age", 20):
		return false
	if not MarketPipeline.upward(_country(seller), _country(buyer)):
		return false
	return age < 18 or int(player.get("ovr", 0)) < squad_median(buyer)


static func squad_median(club_id: String) -> int:
	var rows := PLDatabase.rows("SELECT p.ovr FROM player p WHERE p.club_id = ?"
		+ PlayerRoster.senior() + " ORDER BY p.ovr;", [club_id])
	if rows.is_empty():
		return 0
	return int((rows[int(rows.size() / 2)] as Dictionary).get("ovr", 0))


static func requested(deal: Dictionary) -> bool:
	var terms: Variant = JSON.parse_string(str(deal.get("deal_terms", "")))
	return terms is Dictionary and bool((terms as Dictionary).get(REASON, false))


static func until(seller: String, player: Dictionary, day: String) -> String:
	var low := FixtureCalendar.add_days(day, MarketRules.count("loan", "days_min", 28))
	var high := FixtureCalendar.add_days(day, MarketRules.count("loan", "days_max", 330))
	var league := str(MarketDealRules.club_row(seller).get("competition_id", ""))
	var month_day := str(LeagueRulesTemplates.template(league).get("season_end", "")).substr(5)
	var end := high
	if month_day.length() == 5:
		end = "%s-%s" % [low.substr(0, 4), month_day]
		if end < low:
			end = "%04d-%s" % [int(low.substr(0, 4)) + 1, month_day]
	var born := str(player.get("date_of_birth", ""))
	if born.length() >= 10 and int(player.get("age", 0)) < 18:
		var adult := "%04d%s" % [int(born.substr(0, 4)) + 18, born.substr(4, 6)]
		if adult > end:
			end = adult
	if end < low:
		return low
	return high if end > high else end


static func attach(deal: Dictionary, date: String) -> Dictionary:
	var player_id := str(deal.get("player_id", ""))
	var buyer := str(deal.get("to_club_id", ""))
	var seller := str(deal.get("from_club_id", ""))
	if not available() or not MarketLoans.available():
		return {"ok": false, "reason": "no_table"}
	var player := PLDatabase.row("SELECT id, age, date_of_birth FROM player WHERE id = ?;",
		[player_id])
	var wage := int(deal.get("wage", 0))
	var terms := {
		"start_date": date, "end_date": until(seller, player, date), "wage": wage,
		"wage_loanee": 0, "option_kind": "none",
		"season_index": int(deal.get("season_index", 0)), "windowed": false,
		"rationale": MarketRationale.normalize(deal.get("rationale", "")),
	}
	var loan_id := str(MarketLoans.propose(null, buyer, seller, player_id, terms, date).get(
		"loan", ""))
	if loan_id == "":
		return {"ok": false, "reason": "no_loan"}
	var sealed := MarketLoans.seal(loan_id, date, false)
	if str(sealed.get("state", "")) != MarketLoanRecords.ACTIVE:
		return {"ok": false, "reason": str(sealed.get("reason", "loan"))}
	PLDatabase.execute(
		"INSERT OR REPLACE INTO deal_loan_back (deal_id, loan_id, player_id, buyer_club_id, "
		+ "seller_club_id, until, created_on) VALUES (?, ?, ?, ?, ?, ?, ?);",
		[str(deal.get("id", "")), loan_id, player_id, buyer, seller, str(terms["end_date"]),
			date])
	return {"ok": true, "loan": loan_id, "until": str(terms["end_date"])}


static func buy(save: LeagueSave, seller: String, buyer: String, player_id: String, fee: int,
		date: String) -> Dictionary:
	var wage := maxi(int(MarketContracts.active_of_player(player_id).get("wage", 0)),
		MarketRules.count("deal", "wage_min", 1))
	var terms := {"kind": MarketDeals.PERMANENT, "fee": fee, "wage": wage, "years": 4,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0, REASON: true}
	var deal_id := str(MarketDeals.propose(save, seller, buyer, player_id, terms, date).get(
		"deal", ""))
	if deal_id == "":
		return {"ok": false, "reason": "no_deal"}
	return force(deal_id, date)


static func force(deal_id: String, date: String) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	if str(deal.get("state", "")) == MarketDealRecords.SIGNED:
		return MarketDeals.answer(deal_id)
	var terms: Variant = JSON.parse_string(str(deal.get("deal_terms", "")))
	var merged: Dictionary = terms if terms is Dictionary else {}
	merged[REASON] = true
	MarketDealRecords.update(deal_id, {"deal_terms": JSON.stringify(merged)})
	var out := MarketDeals.force(deal_id, date)
	if str(out.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING:
		out = MarketDeals.force(deal_id, date)
	return out


static func loan_ids() -> Dictionary:
	var out := {}
	if not available():
		return out
	for row in PLDatabase.rows("SELECT loan_id FROM deal_loan_back;"):
		out[str(row.get("loan_id", ""))] = true
	return out


static func of_deal(deal_id: String) -> Dictionary:
	if deal_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT b.*, l.status FROM deal_loan_back b JOIN player_loan l ON l.id = b.loan_id "
		+ "WHERE b.deal_id = ?;", [deal_id])


static func of_player(player_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT b.*, l.status FROM deal_loan_back b JOIN player_loan l ON l.id = b.loan_id "
		+ "WHERE b.player_id = ? ORDER BY b.created_on DESC LIMIT 1;", [player_id])


static func _country(club_id: String) -> String:
	return str(MarketDealRules.club_row(club_id).get("country", ""))
