class_name FeederNetworkConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["network"]
const DOMAIN := "feeder-network"

const ID_SHAPE := "C-FEED-01"
const ID_RETAINER := "C-FEED-02"
const ID_LOANS := "C-FEED-04"
const ID_SELL_ON := FeederPipelineChecks.ID_SELL_ON
const ID_RESIDENCY := FeederPipelineChecks.ID_RESIDENCY
const ID_LOAN_BACK := FeederPipelineChecks.ID_LOAN_BACK

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null or not ClubLinks.available():
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_shape())
	found.append_array(_retainers())
	found.append_array(_loans())
	found.append_array(FeederPipelineChecks.sell_on())
	found.append_array(FeederPipelineChecks.residency())
	found.append_array(FeederPipelineChecks.loan_back())
	return _finish(scope, found)


static func checked_ids() -> Array:
	return [ID_SHAPE, ID_RETAINER, ID_LOAN_BACK, ID_LOANS, ID_SELL_ON, ID_RESIDENCY]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("feeder_network")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)


static func _shape() -> Array:
	var out: Array = []
	var pairs := {}
	var edges := {}
	for row in ClubLinks.active():
		var parent := str(row.get("parent_club_id", ""))
		var feeder := str(row.get("feeder_club_id", ""))
		if parent == feeder:
			out.append(breach(ID_SHAPE, "%s links %s to itself" % [str(row.get("id", "")), parent]))
			continue
		var key := ClubLinks.pair_key(parent, feeder)
		if pairs.has(key):
			out.append(breach(ID_SHAPE, "%s and %s share two active links" % [parent, feeder]))
		pairs[key] = true
		if str(row.get("kind", "")) == ClubLinks.AFFILIATION:
			var next: Array = edges.get(parent, [])
			next.append(feeder)
			edges[parent] = next
	for start in edges.keys():
		if _cycles(str(start), edges):
			out.append(breach(ID_SHAPE, "the affiliations from %s close a retainer loop" % str(start)))
			break
	return out


static func _cycles(start: String, edges: Dictionary) -> bool:
	var seen := {}
	var stack: Array = (edges.get(start, []) as Array).duplicate()
	while not stack.is_empty():
		var here := str(stack.pop_back())
		if here == start:
			return true
		if seen.has(here):
			continue
		seen[here] = true
		stack.append_array(edges.get(here, []))
	return false


static func _retainers() -> Array:
	var out: Array = []
	var books := {}
	for row in PLDatabase.rows(
			"SELECT season_index, club_id, counterparty, amount FROM club_ledger "
			+ "WHERE kind = ? ORDER BY id;", [MarketFinance.KIND_AFFILIATION]):
		var key := "%d|%s" % [int(row.get("season_index", 0)),
			ClubLinks.pair_key(str(row.get("club_id", "")), str(row.get("counterparty", "")))]
		var book: Dictionary = books.get(key, {"debits": 0, "credits": 0, "net": 0})
		var amount := int(row.get("amount", 0))
		book["net"] = int(book["net"]) + amount
		if amount < 0:
			book["debits"] = int(book["debits"]) + 1
		elif amount > 0:
			book["credits"] = int(book["credits"]) + 1
		books[key] = book
	for key in books.keys():
		var book: Dictionary = books[key]
		if int(book["debits"]) > 1 or int(book["credits"]) > 1:
			out.append(breach(ID_RETAINER, "%s paid more than one retainer" % str(key)))
		if int(book["net"]) != 0:
			out.append(breach(ID_RETAINER, "%s retainer rows sum to %d" % [str(key),
				int(book["net"])]))
	return out


static func _loans() -> Array:
	var out: Array = []
	var pairs := {}
	var ins := {}
	var outs := {}
	for row in PLDatabase.rows(
			"SELECT parent_club_id, loanee_club_id, season_index FROM player_loan "
			+ "WHERE status = 'active';"):
		var season := int(row.get("season_index", 0))
		var parent := str(row.get("parent_club_id", ""))
		var loanee := str(row.get("loanee_club_id", ""))
		_bump(pairs, "%d|%s" % [season, ClubLinks.pair_key(parent, loanee)])
		_bump(ins, "%d|%s" % [season, loanee])
		_bump(outs, "%d|%s" % [season, parent])
	var clubs := {}
	for row in ClubLinks.active():
		var parent := str(row.get("parent_club_id", ""))
		var feeder := str(row.get("feeder_club_id", ""))
		var ceiling := int(row.get("max_pair_loans", 0))
		if ceiling > 4:
			out.append(breach(ID_LOANS, "%s sets a pair ceiling of %d" % [str(row.get("id", "")),
				ceiling]))
		var cap := ceiling if ceiling > 0 else MarketLoanRules.cap("cap_pair", 2)
		var key := ClubLinks.pair_key(parent, feeder)
		for mark in pairs.keys():
			if str(mark).ends_with("|" + key) and int(pairs[mark]) > cap:
				out.append(breach(ID_LOANS, "%s holds %d loans over a cap of %d" % [
					str(mark), int(pairs[mark]), cap]))
		clubs[parent] = true
		clubs[feeder] = true
	out.append_array(_global(clubs, ins, MarketLoanRules.cap("cap_in", 6), "in"))
	out.append_array(_global(clubs, outs, MarketLoanRules.cap("cap_out", 6), "out"))
	return out


static func _bump(counts: Dictionary, key: String) -> void:
	counts[key] = int(counts.get(key, 0)) + 1


static func _global(clubs: Dictionary, counts: Dictionary, cap: int, side: String) -> Array:
	var out: Array = []
	for mark in counts.keys():
		var club_id := str(mark).get_slice("|", 1)
		if clubs.has(club_id) and int(counts[mark]) > cap:
			out.append(breach(ID_LOANS, "%s holds %d loans %s over a cap of %d" % [
				str(mark), int(counts[mark]), side, cap]))
	return out


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
