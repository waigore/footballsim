class_name MarketConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["deal", "world", "month", "rollback", "boot", "permit"]
const CAP := ConstraintBreaches.CAP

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

const FAMILIES := {
	"deal": [MONEY, AMORT, FFP, DEAL, REG, CUP_TIED, LISTING, FORCE, CASH, LOAN, PERMIT,
		CLEARANCE],
	"world": [MONEY, AMORT, FFP, DEAL, REG, CUP_TIED, LISTING, FORCE, LOAN, WAGE, ARREARS,
		PRIZE, PERMIT, CLEARANCE],
	"month": [WAGE, ARREARS, PRIZE],
	"rollback": [MONEY],
	"boot": [BOOT, MONEY],
	"permit": [PERMIT],
}

static var assert_on_breach := true
static var _armed := {}
static var _counts := {}


static func after_deal(deal_id: String) -> Dictionary:
	return _finish("deal", _run("deal", deal_id))


static func after_world() -> Dictionary:
	return _finish("world", _run("world", ""))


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


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	if not _counts.is_empty():
		return _counts
	var text := FileAccess.get_file_as_string("res://data/market_constraints.json")
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return out
	for entry in (parsed as Dictionary).get("predicates", []):
		if not entry is Dictionary:
			continue
		out["total"] = int(out["total"]) + 1
		var tiers: Array = (entry as Dictionary).get("tiers", [])
		var model_ahead := tiers.has("C") and not tiers.has("A") \
			and (entry as Dictionary).get("deferred") is Dictionary
		if tiers.is_empty() or model_ahead:
			out["deferred"] = int(out["deferred"]) + 1
		else:
			out["checked"] = int(out["checked"]) + 1
	_counts = out
	return out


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
	var sql := "SELECT d.*, COALESCE(p.club_id, '') AS player_club, "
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
	var unique := _unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "market constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return {
		"ok": unique.is_empty(), "scope": scope, "checked": int(counts["checked"]),
		"deferred": int(counts["deferred"]), "total": int(counts["total"]),
		"breaches": unique, "count": unique.size(),
	}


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


static func _record(found: Array) -> void:
	if not MarketFinance.available():
		return
	ConstraintBreaches.record("market", found)


static func breaches() -> Array:
	if not MarketFinance.available():
		return []
	return ConstraintBreaches.breaches_for("market")


static func clear() -> void:
	if not MarketFinance.available():
		return
	ConstraintBreaches.clear_domain("market")
