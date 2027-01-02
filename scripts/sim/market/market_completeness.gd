class_name MarketCompleteness
extends RefCounted


const MINIMUM := 11


static func ensure_day(save: LeagueSave, day: String) -> int:
	if save == null or day == "" or not MarketDeals.available():
		return 0
	var clubs := clubs_on(day)
	var signed := 0
	for club_id in clubs:
		signed += ensure_club(str(club_id), day)
	return signed


static func clubs_on(day: String) -> Array:
	var out: Array = []
	var scope := ""
	if PLDatabase.table_exists("save_competition"):
		scope = (" JOIN save_competition s ON s.competition_id = c.competition_id "
			+ "AND s.active = 1 AND s.detail = 'full'")
	var sql := ("SELECT DISTINCT id FROM (SELECT f.home_club_id AS id FROM league_fixture f "
		+ "JOIN club c ON c.id = f.home_club_id" + scope
		+ " WHERE f.kickoff = ? AND f.status = 'pending' "
		+ "UNION SELECT f.away_club_id AS id FROM league_fixture f "
		+ "JOIN club c ON c.id = f.away_club_id" + scope
		+ " WHERE f.kickoff = ? AND f.status = 'pending') ORDER BY id;")
	for row in PLDatabase.rows(sql, [day, day]):
		var club_id := str(row.get("id", ""))
		if club_id != "":
			out.append(club_id)
	return out


static func ensure_club(club_id: String, day: String) -> int:
	if club_id == "":
		return 0
	var need := shortfall(club_id)
	var want_players := int(need.get("players", 0))
	var want_keepers := int(need.get("keepers", 0))
	if want_players <= 0 and want_keepers <= 0:
		return 0
	var signed := _promote_ready(club_id, day, want_players, want_keepers)
	var left := shortfall(club_id)
	want_players = int(left.get("players", 0))
	want_keepers = int(left.get("keepers", 0))
	for player in MarketContracts.free_agents(300):
		if want_players <= 0 and want_keepers <= 0:
			break
		var keeper := str(player.get("pos", "")) == "GK"
		if keeper and want_keepers > 0:
			if _sign(club_id, player, day):
				want_keepers -= 1
				signed += 1
			continue
		if not keeper and want_players > 0:
			if _sign(club_id, player, day):
				want_players -= 1
				signed += 1
	return signed


static func _promote_ready(club_id: String, day: String, want_players: int,
		want_keepers: int) -> int:
	var promoted := 0
	MarketClauses.arm_marker(LeagueSave.current)
	var low := MarketClauses.top_rowid()
	for row in PLDatabase.rows(
			"SELECT id, pos FROM player WHERE club_id = ? AND roster = 'academy' "
			+ "ORDER BY ovr DESC, id;", [club_id]):
		if want_players <= 0 and want_keepers <= 0:
			break
		var player_id := str(row.get("id", ""))
		var keeper := str(row.get("pos", "")) == "GK"
		if keeper and want_keepers <= 0:
			continue
		if not keeper and want_players <= 0:
			continue
		if not bool(AcademyPromotion.promote(player_id, day, "ai", true, false).get("ok", false)):
			continue
		promoted += 1
		if keeper:
			want_keepers -= 1
		else:
			want_players -= 1
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	return promoted


static func shortfall(club_id: String) -> Dictionary:
	var available := 0
	var keepers := 0
	var out_ids := {}
	for row in PLDatabase.rows(
			"SELECT player_id FROM league_absence WHERE club_id = ?;", [club_id]):
		out_ids[str(row.get("player_id", ""))] = true
	for row in PLDatabase.rows(
			"SELECT p.id, p.pos FROM player p WHERE p.club_id = ?" + PlayerRoster.senior() + ";",
		[club_id]):
		var player_id := str(row.get("id", ""))
		if out_ids.has(player_id):
			continue
		available += 1
		if str(row.get("pos", "")) == "GK":
			keepers += 1
	return {
		"players": maxi(MINIMUM - available, 0),
		"keepers": maxi(1 - keepers, 0),
	}


static func _sign(club_id: String, player: Dictionary, day: String) -> bool:
	var player_id := str(player.get("id", ""))
	if player_id == "":
		return false
	var base := MarketValuation.base_value(player, {}, day)
	var wage := MarketValuation.weekly_wage(base, 0)
	var terms := {
		"fee": 0, "wage": wage, "years": 1,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
		"rationale": MarketRationale.build(MarketRationale.FREE_AGENT_TOPUP, club_id,
			player_id, day, 0, wage, {"ask": 0}),
		"ai": true,
	}
	var opened := MarketDeals.propose(null, "", club_id, player_id, terms, day)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		return false
	var mode := {"completeness": true}
	var agreed := MarketDeals.agree(deal_id, day, mode)
	if str(agreed.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING:
		return false
	if not bool(agreed.get("ok", false)):
		return false
	var done := MarketDeals.seal(deal_id, day, mode)
	MarketNeeds.forget(club_id)
	return str(done.get("state", "")) == MarketDealRecords.SIGNED
