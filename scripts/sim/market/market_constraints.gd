class_name MarketConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["deal", "world", "month", "rollback", "boot", "permit", "news"]

const MONEY := preload("res://scripts/sim/market/constraints/constraint_money.gd")
const AMORT := preload("res://scripts/sim/market/constraints/constraint_amort.gd")
const FFP := preload("res://scripts/sim/market/constraints/constraint_ffp.gd")
const DEAL := preload("res://scripts/sim/market/constraints/constraint_deal.gd")
const REG := preload("res://scripts/sim/market/constraints/constraint_reg.gd")
const CUP_TIED := preload("res://scripts/sim/market/constraints/constraint_cup_tied.gd")
const LISTING := preload("res://scripts/sim/market/constraints/constraint_listing.gd")
const FORCE := preload("res://scripts/sim/market/constraints/constraint_force.gd")
const CASH := preload("res://scripts/sim/market/constraints/constraint_cash.gd")
const LOAN := preload("res://scripts/sim/market/constraints/constraint_loan.gd")
const BOOT := preload("res://scripts/sim/market/constraints/constraint_boot.gd")
const WAGE := preload("res://scripts/sim/market/constraints/constraint_wage.gd")
const ARREARS := preload("res://scripts/sim/market/constraints/constraint_arrears.gd")
const PRIZE := preload("res://scripts/sim/market/constraints/constraint_prize.gd")
const PERMIT := preload("res://scripts/sim/market/constraints/constraint_permit.gd")
const CLEARANCE := preload("res://scripts/sim/market/constraints/constraint_clearance.gd")
const CLAUSE := preload("res://scripts/sim/market/constraints/constraint_clause.gd")
const NEWS := preload("res://scripts/sim/market/constraints/constraint_news.gd")
const RATIONAL := preload("res://scripts/sim/market/constraints/constraint_rationale.gd")
const FAST := preload("res://scripts/sim/market/constraints/constraint_fast.gd")
const VALUATION := preload("res://scripts/sim/market/constraints/constraint_valuation.gd")
const SELLER := preload("res://scripts/sim/market/constraints/constraint_seller_pricing.gd")

const FAMILIES := {
	"deal": [MONEY, AMORT, FFP, DEAL, REG, CUP_TIED, LISTING, FORCE, CASH, LOAN, PERMIT,
		CLEARANCE, RATIONAL, SELLER],
	"world": [MONEY, AMORT, FFP, DEAL, REG, CUP_TIED, LISTING, FORCE, LOAN, WAGE, ARREARS,
		PRIZE, PERMIT, CLEARANCE, RATIONAL, FAST, CLAUSE, VALUATION, SELLER],
	"month": [WAGE, ARREARS, PRIZE],
	"rollback": [MONEY],
	"boot": [BOOT, MONEY],
	"permit": [PERMIT],
	"news": [NEWS],
}

static var assert_on_breach := true
static var _armed := {}
static var _counts := {}


static func after_deal(deal_id: String) -> Dictionary:
	return _finish("deal", _run("deal", deal_id))


static func after_world() -> Dictionary:
	return _finish("world", _run("world", ""))


static func after_creation(low: int, high: int = -1, seed_value: int = -1) -> Array:
	if not MarketFinance.available():
		return []
	var through := high if high >= 0 else MarketClauses.top_rowid()
	if through <= low:
		return []
	var seed := seed_value if seed_value >= 0 else MarketClauses.seed_value()
	var found := ConstraintClause.creation_breaches(low, through, seed)
	if found.is_empty():
		return []
	_finish("world", found)
	return found


static func after_month() -> Dictionary:
	return _finish("month", _run("month", ""))


static func after_bootstrap() -> Dictionary:
	return _finish("boot", _run("boot", ""))


static func arm_rollback() -> void:
	if not MarketFinance.available():
		_armed = {}
		return
	_armed = {"cash": total_cash(), "ledger": ledger_mark()}


static func after_rollback() -> Dictionary:
	var breaches := _run("rollback", "")
	var armed := _armed
	_armed = {}
	if armed.is_empty():
		return _finish("rollback", breaches)
	if int(armed.get("cash", 0)) != total_cash():
		breaches.append(breach("C-MONEY-03", "the rollback moved total cash"))
	if int(armed.get("ledger", 0)) != ledger_mark():
		breaches.append(breach("C-MONEY-03", "the rollback left ledger rows behind"))
	return _finish("rollback", breaches)


static func total_cash() -> int:
	if not MarketFinance.available():
		return 0
	return int(PLDatabase.row("SELECT COALESCE(SUM(cash), 0) AS n FROM club_finance;").get("n", 0))


static func ledger_mark() -> int:
	if not MarketFinance.available():
		return 0
	return int(PLDatabase.row("SELECT COALESCE(MAX(id), 0) AS n FROM club_ledger;").get("n", 0))


static func breach(id: String, detail: String, deal_id: String = "") -> Dictionary:
	return {"id": id, "detail": detail, "deal_id": deal_id}


static func registry_counts() -> Dictionary:
	if _counts.is_empty():
		_counts = ConstraintRegistry.counts("market")
	return _counts


static func checked_ids() -> Array:
	var out: Array = []
	var seen := {}
	for scope in FAMILIES:
		for family in FAMILIES[scope]:
			for id in family.ids():
				if not seen.has(str(id)):
					seen[str(id)] = true
					out.append(str(id))
	out.sort()
	return out


static func scan(scope: String, deal_id: String = "", overrides: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	return _finish(scope, _run(scope, deal_id, overrides))


static func _run(scope: String, deal_id: String, overrides: Dictionary = {}) -> Array:
	if not MarketFinance.available():
		return []
	var ctx := context(scope, deal_id)
	for key in overrides:
		ctx[key] = overrides[key]
	var out: Array = []
	for family in FAMILIES.get(scope, []):
		out.append_array(family.check(ctx))
	return out


static func context(scope: String, deal_id: String = "") -> Dictionary:
	var ctx := {"scope": scope, "deal_id": deal_id if scope == "deal" else ""}
	if scope == "deal" and deal_id != "":
		ctx["bundle"] = bundle(deal_id)
	if scope == "world" and LeagueSave.current != null:
		ctx["submitted"] = str(LeagueSave.current.meta.get("lists_submitted", "")) == "1"
	return ctx


static func bundle(deal_id: String) -> Dictionary:
	var sql := "SELECT d.*, " + ConstraintCommon.HOME_CLUB + " AS player_club, "
	sql += "COALESCE(c.club_id, '') AS contract_club, COALESCE(r.competition_id, '') AS reg_competition, "
	sql += "COALESCE(r.club_id, '') AS reg_club, COALESCE(r.state, '') AS reg_state, "
	sql += "COALESCE(f.cash, 0) AS buyer_cash, COALESCE(f.in_arrears, 0) AS buyer_arrears FROM deal d "
	sql += "LEFT JOIN player p ON p.id = d.player_id "
	sql += "LEFT JOIN player_contract c ON c.player_id = d.player_id AND c.status = 'active' "
	sql += "LEFT JOIN club b ON b.id = d.to_club_id "
	sql += "LEFT JOIN player_registration r ON r.player_id = d.player_id "
	sql += "AND r.club_id = d.to_club_id AND r.competition_id = b.competition_id "
	sql += "LEFT JOIN club_finance f ON f.club_id = d.to_club_id WHERE d.id = ?;"
	var deal := PLDatabase.row(sql, [deal_id])
	if deal.is_empty():
		return {}
	return {
		"deal": deal,
		"pending": not PLDatabase.row(
			"SELECT player_id FROM player_registration WHERE club_id = ? AND player_id = ? "
			+ "AND state = 'pending';", [str(deal.get("to_club_id", "")),
				str(deal.get("player_id", ""))]).is_empty(),
		"ledger": PLDatabase.rows(
			"SELECT kind, amount, date, club_id FROM club_ledger WHERE deal_id = ?;", [deal_id]),
		"schedule": PLDatabase.rows(
			"SELECT season_index, amount, posted, voided FROM amort_schedule WHERE deal_id = ? "
			+ "ORDER BY season_index;", [deal_id]),
		"events": PLDatabase.rows(
			"SELECT state, reason FROM deal_event WHERE deal_id = ?;", [deal_id]),
		"live": int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM deal WHERE player_id = ? AND id <> ? AND state IN "
			+ "('proposed', 'negotiating', 'agreed', 'clearance_pending');",
			[str(deal.get("player_id", "")), deal_id]).get("n", 0)),
	}


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish_unique("market", scope, _unique(found), assert_on_breach, registry_counts(),
		MarketFinance.available())


static func _unique(found: Array) -> Array:
	var out: Array = []
	var seen := {}
	for item in found:
		var key := "%s|%s|%s" % [str(item.get("id", "")), str(item.get("deal_id", "")),
			str(item.get("detail", ""))]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
	return out


static func breaches() -> Array:
	if not MarketFinance.available():
		return []
	return ConstraintBreaches.breaches_for("market")


static func clear() -> void:
	if not MarketFinance.available():
		return
	ConstraintBreaches.clear_domain("market")
