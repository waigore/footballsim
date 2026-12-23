class_name MarketFFPMeasure
extends RefCounted


static func window_years() -> int:
	return maxi(MarketRules.count("ffp", "window_years", 3), 1)


static func deduction_points() -> int:
	return maxi(MarketRules.count("ffp", "deduction_points", 6), 0)


static func allowed_loss(association: String) -> int:
	var table: Variant = MarketRules.section("ffp").get("allowed_loss", {})
	if table is Dictionary and (table as Dictionary).has(association):
		return int((table as Dictionary)[association])
	return MarketRules.count("ffp", "default_allowed_loss", 45000000)


static func association_of(club_id: String) -> String:
	if club_id == "":
		return ""
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	return MarketEligibility.association_of_club(club)


static func season_index() -> int:
	if LeagueSave.current != null:
		return LeagueSave.current.season_index()
	return 0


static func term(kind: String) -> String:
	if [MarketFinance.KIND_GATE, MarketFinance.KIND_COMMERCIAL,
			MarketFinance.KIND_PRIZE].has(kind):
		return MarketFFP.TERM_REVENUE
	if [MarketFinance.KIND_WAGE, MarketFinance.KIND_AMORTISATION,
			MarketFinance.KIND_AGENT, MarketFinance.KIND_RELEASE,
			MarketFinance.KIND_MANAGEMENT].has(kind):
		return MarketFFP.TERM_COST
	if [MarketFinance.KIND_FEE, MarketFinance.KIND_SELL_ON, MarketFinance.KIND_SOLIDARITY,
			MarketFinance.KIND_TRAINING, MarketFinance.KIND_FFP,
			MarketFinance.KIND_AFFILIATION].has(kind):
		return MarketFFP.TERM_CAPITAL
	return ""


static func unmapped_kinds() -> Array:
	var out: Array = []
	for kind in MarketFinance.KINDS:
		if term(str(kind)) == "":
			out.append(str(kind))
	return out


static func kinds_of(name: String) -> Array:
	var out: Array = []
	for kind in MarketFinance.KINDS:
		if term(str(kind)) == name:
			out.append(str(kind))
	return out


static func earnings(club_id: String, first_season: int, last_season: int) -> Dictionary:
	var revenue := 0
	var wages := 0
	var amortisation := 0
	var agent := 0
	var released := 0
	var management := 0
	for row in PLDatabase.rows(
			"SELECT kind, COALESCE(SUM(amount), 0) AS total FROM club_ledger "
			+ "WHERE club_id = ? AND season_index >= ? AND season_index <= ? GROUP BY kind;",
			[club_id, first_season, last_season]):
		var kind := str(row["kind"])
		var total := int(row["total"])
		if term(kind) == MarketFFP.TERM_REVENUE:
			revenue += total
			continue
		if term(kind) != MarketFFP.TERM_COST:
			continue
		match kind:
			MarketFinance.KIND_WAGE:
				wages += absi(total)
			MarketFinance.KIND_AMORTISATION:
				amortisation += absi(total)
			MarketFinance.KIND_AGENT:
				agent += absi(total)
			MarketFinance.KIND_RELEASE:
				released += absi(total)
			MarketFinance.KIND_MANAGEMENT:
				management += absi(total)
	var measure := revenue - wages - amortisation - agent - released - management
	return {
		"revenue": revenue, "wages": wages, "amortisation": amortisation,
		"agent": agent, "release": released, "management": management, "measure": measure,
		"first_season": first_season, "last_season": last_season,
	}


static func measure(club_id: String, season: int = -1) -> Dictionary:
	var last := season
	if last < 0:
		last = season_index()
	var first := maxi(last - window_years() + 1, 0)
	var out := earnings(club_id, first, last)
	out["club_id"] = club_id
	out["association"] = association_of(club_id)
	out["allowed"] = allowed_loss(str(out["association"]))
	out["headroom"] = int(out["allowed"]) + int(out["measure"])
	return out


static func compliant(club_id: String, season: int = -1) -> bool:
	return int(measure(club_id, season)["headroom"]) >= 0


static func monitored(season_index_value: int) -> bool:
	return season_index_value <= 0


static func headroom(club_id: String, season: int = -1) -> int:
	return int(measure(club_id, season)["headroom"])


static func status(club_id: String, season: int = -1) -> Dictionary:
	var index := season
	if index < 0:
		index = season_index()
	var counted := measure(club_id, index)
	var out := counted.duplicate()
	if monitored(index):
		out["state"] = MarketFFP.MONITORED
		out["compliant"] = true
		return out
	out["state"] = MarketFFP.COMPLIANT if int(counted["headroom"]) >= 0 else MarketFFP.BREACH
	out["compliant"] = int(counted["headroom"]) >= 0
	return out


static func sanctioned(club_id: String, season: int = -1) -> bool:
	var index := season
	if index < 0:
		index = season_index()
	if monitored(index):
		return false
	return not compliant(club_id, index)


static func embargoed(club_id: String, season: int = -1) -> bool:
	return sanctioned(club_id, season)
