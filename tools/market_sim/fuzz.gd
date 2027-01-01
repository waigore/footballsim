extends RefCounted


const START := "2026-08-20"
const BUDGET_MS := 120000
const MAX_DEALS := 400
const SPECIALS := ["window_edge_first", "clearance_pass", "clearance_fail", "force", "block",
	"obligation", "wage_refuse", "wage_force", "arrears", "cup", "uefa_win", "window_edge_last",
	"clause"]

static func run(options: Dictionary) -> Dictionary:
	var seed_value := int(str(options.get("seed", "7")))
	var clubs := maxi(int(str(options.get("clubs", "8"))), 2)
	var days := maxi(int(str(options.get("days", "30"))), 1)
	var deals := clampi(int(str(options.get("deals", "40"))), 1, MAX_DEALS)
	var stop_at := -1
	if options.has("stop-at") or options.has("stop_at"):
		var raw := options.get("stop-at", options.get("stop_at", "0"))
		stop_at = maxi(int(str(raw)), 0)
	var plant := str(options.get("plant", ""))
	var bench := _flag(options, "bench")
	var lite := _flag(options, "lite")
	if plant != "" and not MarketPlants.has(plant):
		return {"ok": false, "reason": "unknown_plant", "plant": plant}
	if plant != "" and not bool(MarketPlants.plant(plant).get("fuzz", false)):
		return {"ok": false, "reason": "unsupported_plant", "plant": plant}
	var started := Time.get_ticks_msec()
	var assert_breach := MarketConstraints.assert_on_breach
	MarketConstraints.assert_on_breach = false
	var season := _open_season(seed_value)
	if season == null:
		MarketConstraints.assert_on_breach = assert_breach
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var club_ids := _club_ids(clubs)
	if club_ids.size() < 2:
		season.close()
		MarketConstraints.assert_on_breach = assert_breach
		return {"ok": false, "reason": "not enough clubs"}
	for raw_club in club_ids:
		season.set_interest(str(raw_club), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var actions := _plan(days, deals, club_ids, rng, lite)
	var used := {}
	var transcript: Array = []
	var breaches: Array = []
	var covered := {}
	var executed := 0
	var planted := false
	for action in actions:
		var step := int(action.get("step", 0))
		if stop_at >= 0 and step > stop_at:
			break
		var kind := str(action.get("kind", ""))
		var result: Dictionary = _act(season, action, used, rng)
		var deal_id := str(result.get("deal", ""))
		var found: Array = []
		if kind == "month":
			MarketFinanceFlows.month(str(action.get("day", "")))
			found = _breaches_of(MarketConstraints.after_month())
			covered["month_tick"] = true
		elif kind == "clause":
			found = _breaches_of(MarketConstraints.scan("world"))
		elif deal_id != "":
			found = _breaches_of(MarketConstraints.after_deal(deal_id))
			found.append_array(_breaches_of(MarketConstraints.scan("news")))
		for key in result.get("cover", []):
			covered[str(key)] = true
		for key in action.get("cover", []):
			var item := str(key)
			if item == "window_edge":
				covered[item] = true
			elif item == "clearance_pass" and bool(result.get("signed", false)):
				covered[item] = true
			elif item == "clearance_fail" and str(result.get("state", "")) == "failed":
				covered[item] = true
			elif item == "force" and bool(result.get("signed", false)):
				covered[item] = true
			elif item == "block" and str(result.get("state", "")) == "blocked":
				covered[item] = true
			elif item == "obligation" and bool(result.get("signed", false)):
				covered[item] = true
		if plant != "" and not planted and deal_id != "" \
				and bool(result.get("signed", false)) and _plantable(deal_id):
			planted = true
			found.append_array(_plant(plant, deal_id))
		transcript.append({
			"step": step, "day": str(action.get("day", "")), "action": kind,
			"deal": deal_id, "state": str(result.get("state", "")),
			"reason": str(result.get("reason", "")), "breaches": _ids(found),
		})
		executed = step
		if not found.is_empty():
			breaches = found
			break
	var clause_probe := {}
	var clause_failure := ""
	if plant == "" and stop_at < 0 and breaches.is_empty():
		clause_probe = _clause_rule_probe(season)
		if bool(clause_probe.get("covered", false)):
			covered["clause_rule"] = true
			covered["clause_mandatory"] = true
			covered["clause_prohibited"] = true
			covered["clause_prospect"] = true
		if not bool(clause_probe.get("ok", false)):
			clause_failure = "the clause rule probe failed: %s" % ", ".join(PackedStringArray(
				clause_probe.get("problems", [])))
	var ai_probe := {}
	var ai_failure := ""
	if not lite and plant == "" and stop_at < 0 and breaches.is_empty() and clause_failure == "":
		ai_probe = _ai_rationale(season)
		if bool(ai_probe.get("covered", false)):
			covered["ai_rationale"] = true
		if bool(ai_probe.get("valuation", false)):
			covered["valuation"] = true
		if bool(ai_probe.get("seller_pricing", false)):
			covered["seller_pricing"] = true
		if not bool(ai_probe.get("ok", false)):
			ai_failure = "the AI rationale probe failed: %s" % ", ".join(PackedStringArray(
				ai_probe.get("problems", [])))
	season.close()
	var hash := _hash(JSON.stringify(transcript))
	var duration := Time.get_ticks_msec() - started
	var counts := MarketConstraints.registry_counts()
	var completed := stop_at < 0 or stop_at >= actions.size()
	var out := {
		"ok": breaches.is_empty() and (plant == "" or planted or not completed)
			and ai_failure == "" and clause_failure == "",
		"seed": seed_value, "clubs": club_ids.size(), "days": days,
		"deals": deals, "steps": actions.size(), "executed": executed,
		"transcript": transcript, "actions": transcript, "hash": hash, "covered": covered,
		"deferred": int(counts.get("deferred", 0)),
		"breaches": _ids(breaches), "breach": {},
	}
	if not breaches.is_empty():
		out["breach"] = {
			"seed": seed_value, "step": executed, "predicate": str(breaches[0].get("id", "")),
			"detail": str(breaches[0].get("detail", "")),
			"command": _replay(seed_value, clubs, days, deals, stop_at, plant, executed),
		}
	if not ai_probe.is_empty():
		out["ai"] = ai_probe
	if clause_failure != "":
		out["ok"] = false
		out["reason"] = clause_failure
	elif ai_failure != "":
		out["ok"] = false
		out["reason"] = ai_failure
	if plant != "" and not planted and completed:
		out["ok"] = false
		out["reason"] = "the plant was never reached"
	if completed and not lite and ai_failure == "" and clause_failure == "" \
			and _coverage_missing(covered, days):
		out["ok"] = false
		out["reason"] = "the corpus did not cover every required action"
	if bench:
		out["bench"] = {"duration_ms": duration, "budget_ms": BUDGET_MS,
			"ok": duration <= BUDGET_MS}
		out["ok"] = bool(out["ok"]) and duration <= BUDGET_MS
		MarketSandbox.say("fuzz --bench: %d ms (budget %d ms)" % [duration, BUDGET_MS])
	_say(out, duration)
	MarketConstraints.assert_on_breach = assert_breach
	return out


static func _open_season(seed_value: int) -> LeagueSeason:
	return MarketSandbox.open_cached("fuzz", seed_value, ["PL", "LL"], true, ["England"], true,
		true)


static func _say(out: Dictionary, duration: int) -> void:
	MarketSandbox.say("fuzz: seed=%d clubs=%d days=%d deals=%d steps=%d executed=%d" % [
		int(out["seed"]), int(out["clubs"]), int(out["days"]),
		int(out["deals"]), int(out["steps"]), int(out["executed"])])
	MarketSandbox.say("fuzz: transcript %s" % str(out["hash"]))
	MarketSandbox.say("fuzz: deferred %d" % int(out["deferred"]))
	var keys: Array = (out["covered"] as Dictionary).keys()
	keys.sort()
	MarketSandbox.say("fuzz: covered %s" % ", ".join(PackedStringArray(keys)))
	if not (out.get("breach", {}) as Dictionary).is_empty():
		var breach: Dictionary = out["breach"]
		MarketSandbox.say("fuzz: BREACH seed=%d step=%d predicate=%s detail=%s" % [
			int(breach["seed"]), int(breach["step"]), str(breach["predicate"]),
			str(breach["detail"])])
		MarketSandbox.say("fuzz: replay: %s" % str(breach["command"]))
	elif bool(out.get("ok", false)):
		MarketSandbox.say("fuzz: ok, 0 breaches (%.0f ms)" % float(duration))
	else:
		MarketSandbox.say("fuzz: %s" % str(out.get("reason", "failed")))


static func _replay(seed_value: int, clubs: int, days: int, deals: int,
		stop_at: int, plant: String, step: int) -> String:
	var stop := step if stop_at < 0 else stop_at
	var command := "tools/market_sim/run.sh fuzz --seed %d --clubs %d --days %d --deals %d" % [
		seed_value, clubs, days, deals]
	command += " --stop-at %d" % stop
	if plant != "":
		command += " --plant " + plant
	return command


static func _coverage_missing(covered: Dictionary, days: int) -> bool:
	var required := ["window_edge", "clearance_pass", "clearance_fail", "force", "block",
		"obligation", "wage_budget", "wage_override", "arrears_refuse",
		"arrears_completeness", "cup_settle", "uefa_win", "clause", "valuation",
		"seller_pricing"]
	if days >= 30:
		required.append("month_tick")
	required.append("ai_rationale")
	required.append("clause_rule")
	required.append("clause_mandatory")
	required.append("clause_prohibited")
	required.append("clause_prospect")
	for key in required:
		if not covered.has(str(key)):
			return true
	return false


static func _ai_rationale(season: LeagueSeason) -> Dictionary:
	var save: LeagueSave = season.save
	var day := FixtureCalendar.add_days(START, 1)
	if not MarketWindows.any_open(day):
		return {"ok": false, "covered": false, "reason": "window_closed",
			"problems": ["no window is open for the AI probe"]}
	_settle_wars(day)
	MarketSandbox.fund_wage_room()
	PLDatabase.execute("UPDATE club_finance SET cash = MAX(cash, 300000000);")
	MarketNeeds.invalidate()
	var before_deals := _ids_of("deal")
	var before_bids := _ids_of("market_bid")
	var before_loans := _ids_of("player_loan")
	var seed_value := absi(int(str(save.meta.get("seed", "0"))))
	var rules_ai: Dictionary = MarketRules.section("ai")
	var old_rate := float(rules_ai.get("deals_per_club_day", 0.028))
	rules_ai["deals_per_club_day"] = 1.0
	PLDatabase.execute(
		"UPDATE player_contract SET release_clause = 20000000 WHERE status = 'active';")
	MarketAi.run_day(save, day)
	rules_ai["deals_per_club_day"] = old_rate
	_settle_wars(day)
	_ai_loan(save, day, seed_value)
	var new_bids := _new_rows("market_bid", before_bids)
	var new_deals := _new_rows("deal", before_deals)
	var new_loans := _new_rows("player_loan", before_loans)
	var problems: Array = []
	var clause_rows := 0
	var pricing_rows := 0
	for row in new_bids:
		_check_row(row, "bid", problems)
		if _has_clause(row):
			clause_rows += 1
		if _has_pricing(row):
			pricing_rows += 1
	for row in new_deals:
		_check_row(row, "deal", problems)
		if _has_clause(row):
			clause_rows += 1
		if _has_pricing(row):
			pricing_rows += 1
	for row in new_loans:
		_check_row(row, "loan", problems)
	if clause_rows == 0:
		problems.append("no AI bid or deal recorded a release clause block")
	if pricing_rows == 0:
		problems.append("no AI bid or deal recorded a seller pricing block")
	var valuation_ok := true
	var seller_ok := true
	for item in MarketConstraints.scan("world").get("breaches", []):
		var raw_id := str((item as Dictionary).get("id", ""))
		if raw_id.begins_with("C-RAT") or raw_id == "C-VAL-01" or raw_id == "C-SELL-01":
			if raw_id == "C-VAL-01":
				valuation_ok = false
			if raw_id == "C-SELL-01":
				seller_ok = false
			problems.append("%s: %s" % [raw_id, str((item as Dictionary).get("detail", ""))])
	if new_bids.is_empty() or new_deals.is_empty() or new_loans.is_empty():
		problems.append("the AI created %d bids, %d deals and %d loans" % [new_bids.size(),
			new_deals.size(), new_loans.size()])
	return {"ok": problems.is_empty(),
		"covered": problems.is_empty() and not new_bids.is_empty() and not new_deals.is_empty()
			and not new_loans.is_empty(),
		"valuation": valuation_ok and problems.is_empty(),
		"seller_pricing": seller_ok and problems.is_empty() and pricing_rows > 0,
		"bids": new_bids.size(), "deals": new_deals.size(), "loans": new_loans.size(),
		"clause_rows": clause_rows, "pricing_rows": pricing_rows, "problems": problems}


static func _clause_rule_probe(season: LeagueSeason) -> Dictionary:
	var save: LeagueSave = season.save
	var problems: Array = []
	var marker := MarketClauses.marker()
	if marker < 0:
		return {"ok": false, "covered": false, "problems": ["no clause rule marker"]}
	for item in _breaches_of(MarketConstraints.scan("world")):
		if str((item as Dictionary).get("id", "")) == "C-CLAUSE-03":
			problems.append("%s: %s" % ["C-CLAUSE-03",
				str((item as Dictionary).get("detail", ""))])
	var deals_checked := 0
	var seed_value := MarketClauses.db_seed()
	for raw in PLDatabase.rows(
			"SELECT c.player_id, c.start_date, c.end_date, c.release_clause, "
			+ "p.pos, p.role, p.ovr, p.age, p.extras, COALESCE(d.potential, 0) AS dev_potential, "
			+ "COALESCE(cl.competition_id, '') AS competition_id, COALESCE(cl.country, '') AS country "
			+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
			+ "LEFT JOIN club cl ON cl.id = c.club_id "
			+ "LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE c.deal_id <> '' AND c.rowid > ? ORDER BY c.rowid LIMIT 4000;", [marker]):
		var row: Dictionary = raw
		deals_checked += 1
		var ovr := int(row.get("ovr", 0))
		var facts := {"id": str(row.get("player_id", "")),
			"pos": str(row.get("pos", row.get("role", ""))),
			"role": str(row.get("role", "")), "ovr": ovr, "age": int(row.get("age", 0))}
		var potential := MarketClauses.resolve_potential(ovr,
			int(row.get("dev_potential", 0)), row.get("extras", null))
		var expected := MarketClauses.price(facts,
			{"competition_id": str(row.get("competition_id", "")),
				"country": str(row.get("country", ""))},
			str(row.get("start_date", "")), str(row.get("end_date", "")), seed_value, potential)
		if int(row.get("release_clause", 0)) != expected:
			problems.append("the signed contract of %s stores clause %d but the rule expects %d"
				% [str(facts["id"]), int(row.get("release_clause", 0)), expected])
	var assoc_by_club := {}
	if PLDatabase.table_exists("club"):
		for crow in PLDatabase.rows("SELECT id, competition_id, country FROM club;"):
			var club_row: Dictionary = crow
			assoc_by_club[str(club_row.get("id", ""))] = MarketEligibility.association_of_club(
				club_row)
	var mandatory := MarketClauses.associations("mandatory_associations")
	var prohibited := MarketClauses.associations("prohibited_associations")
	var mandatory_count := 0
	var prohibited_count := 0
	for crow in PLDatabase.rows(
			"SELECT club_id, COUNT(*) AS n, "
			+ "SUM(CASE WHEN release_clause > 0 THEN 1 ELSE 0 END) AS pos "
			+ "FROM player_contract WHERE rowid > ? GROUP BY club_id;", [marker]):
		var row: Dictionary = crow
		var assoc := str(assoc_by_club.get(str(row.get("club_id", "")), ""))
		var positive := int(row.get("pos", 0))
		if mandatory.has(assoc):
			mandatory_count += positive
		elif prohibited.has(assoc) and positive == 0:
			prohibited_count += int(row.get("n", 0))
	var prospect := 0
	var max_age := MarketRules.count("clause", "prospect_max_age", 21)
	var gap := MarketRules.count("clause", "prospect_pot_gap", 4)
	for crow in PLDatabase.rows(
			"SELECT p.ovr, p.age, p.extras, COALESCE(d.potential, 0) AS dev_potential "
			+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
			+ "LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE c.rowid > ? AND c.release_clause > 0 AND p.age > 0 AND p.age <= ?;",
			[marker, max_age]):
		var row: Dictionary = crow
		var ovr := int(row.get("ovr", 0))
		var potential := MarketClauses.resolve_potential(ovr,
			int(row.get("dev_potential", 0)), row.get("extras", null))
		if potential >= ovr + gap:
			prospect += 1
	if deals_checked == 0:
		problems.append("no new-rule signed contract was scanned")
	if mandatory_count == 0:
		problems.append("no new-rule contract at a mandatory association club")
	if prohibited_count == 0:
		problems.append("no new-rule contract at a prohibited association club")
	if prospect == 0:
		problems.append("no new-rule prospect contract")
	return {"ok": problems.is_empty(), "covered": problems.is_empty(),
		"problems": problems, "deals_checked": deals_checked, "prospect": prospect,
		"mandatory": mandatory_count, "prohibited": prohibited_count}


static func _settle_wars(day: String) -> void:
	for row in PLDatabase.rows(
			"SELECT id, closes_on FROM market_war WHERE state = 'open' ORDER BY id;"):
		var closes := str((row as Dictionary).get("closes_on", day))
		MarketWars.resolve(str((row as Dictionary).get("id", "")), closes)


static func _ai_loan(save: LeagueSave, day: String, seed_value: int) -> void:
	for row in MarketTick.clubs():
		var club_id := str(row)
		if _prime_surplus(club_id):
			var out := MarketAiLoans.lend(save, day, club_id, seed_value)
			if bool(out.get("ok", false)):
				return


static func _prime_surplus(club_id: String) -> bool:
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
		+ " ORDER BY ovr DESC, id;", [club_id])
	if squad.is_empty():
		return false
	for row in squad:
		PLDatabase.execute("UPDATE player SET age = 26 WHERE id = ?;",
			[str((row as Dictionary).get("id", ""))])
	var last := str((squad[squad.size() - 1] as Dictionary).get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 19, ovr = 67 WHERE id = ?;", [last])
	return true


static func _ids_of(table: String) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists(table):
		return out
	for row in PLDatabase.rows("SELECT id FROM " + table + " ORDER BY id;"):
		out[str((row as Dictionary).get("id", ""))] = true
	return out


static func _new_rows(table: String, before: Dictionary) -> Array:
	var out: Array = []
	if not PLDatabase.table_exists(table):
		return out
	for row in PLDatabase.rows("SELECT * FROM " + table + " ORDER BY id;"):
		if before.has(str((row as Dictionary).get("id", ""))):
			continue
		out.append(row)
	return out


static func _has_clause(row: Dictionary) -> bool:
	var parsed: Variant = JSON.parse_string(str(row.get("rationale", "{}")))
	return parsed is Dictionary and (parsed as Dictionary).has("release_clause")


static func _has_pricing(row: Dictionary) -> bool:
	var parsed: Variant = JSON.parse_string(str(row.get("rationale", "{}")))
	return parsed is Dictionary and (parsed as Dictionary).has("pricing")


static func _check_row(row: Dictionary, label: String, problems: Array) -> void:
	var raw := str(row.get("rationale", ""))
	if MarketRationale.is_empty(raw):
		problems.append("an AI %s carries no rationale (%s)" % [label,
			str(row.get("id", ""))])
		return
	var found := ConstraintRationale.problems(raw)
	if not found.is_empty():
		problems.append("an AI %s has an invalid rationale (%s): %s" % [label,
			str(row.get("id", "")), str(found[0])])


static func _plan(days: int, deals: int, clubs: Array, rng: RandomNumberGenerator,
		lite: bool = false) -> Array:
	var pl := _even(clubs)
	var ll := _odd(clubs)
	var actions: Array = []
	var last := days - 1
	var seq := 0
	if lite:
		seq = _add(actions, seq, 0, "window_edge_first", pl[0], pl[mini(1, pl.size() - 1)],
			["window_edge"])
		seq = _add(actions, seq, mini(1, last), "force", pl[mini(2, pl.size() - 1)], pl[0],
			["force"])
		seq = _add(actions, seq, mini(1, last), "block", pl[0], pl[mini(1, pl.size() - 1)],
			["block"])
	else:
		seq = _add(actions, seq, 0, "window_edge_first", pl[0], pl[mini(1, pl.size() - 1)],
			["window_edge"])
		seq = _add(actions, seq, mini(1, last), "clearance_pass", pl[0], ll[0], ["clearance_pass"])
		seq = _add(actions, seq, mini(2, last), "clearance_fail", pl[mini(1, pl.size() - 1)],
			ll[mini(1, ll.size() - 1)], ["clearance_fail"])
		seq = _add(actions, seq, mini(3, last), "force", pl[mini(2, pl.size() - 1)], pl[0],
			["force"])
		seq = _add(actions, seq, mini(4, last), "block", pl[0], pl[mini(1, pl.size() - 1)],
			["block"])
		seq = _add(actions, seq, mini(5, last), "obligation", pl[0], pl[mini(1, pl.size() - 1)],
			["obligation"])
		seq = _add(actions, seq, mini(5, last), "wage_refuse", pl[mini(1, pl.size() - 1)],
			pl[mini(2, pl.size() - 1)], ["wage_budget"])
		seq = _add(actions, seq, mini(5, last), "wage_force", pl[mini(1, pl.size() - 1)],
			pl[mini(3, pl.size() - 1)], ["wage_override"])
		seq = _add(actions, seq, mini(6, last), "arrears", pl[mini(2, pl.size() - 1)],
			pl[mini(1, pl.size() - 1)], ["arrears_refuse", "arrears_completeness"])
		seq = _add(actions, seq, mini(7, last), "cup", "", "", ["cup_settle"])
		seq = _add(actions, seq, mini(8, last), "uefa_win", "", "", ["uefa_win"])
		seq = _add(actions, seq, mini(6, last), "clause", pl[0], pl[mini(1, pl.size() - 1)],
			["clause"])
		seq = _add(actions, seq, last, "window_edge_last", pl[0], pl[mini(2, pl.size() - 1)],
			["window_edge"])
		var remaining := maxi(deals - SPECIALS.size(), 0)
		for _i in range(remaining):
			var from := str(clubs[rng.randi_range(0, clubs.size() - 1)])
			var to := str(clubs[rng.randi_range(0, clubs.size() - 1)])
			if from == to:
				continue
			var pick := rng.randi_range(0, 9)
			var kind := "permanent"
			if pick == 0:
				kind = "force"
			elif pick == 1:
				kind = "block"
			seq = _add(actions, seq, rng.randi_range(0, last), kind, from, to, [])
		for day in range(days):
			if (day + 1) % 30 == 0:
				seq = _add(actions, seq, day, "month", "", "", [])
	actions.sort_custom(func(a, b):
		if str(a["day"]) == str(b["day"]):
			return int(a["seq"]) < int(b["seq"])
		return str(a["day"]) < str(b["day"]))
	for index in range(actions.size()):
		actions[index]["step"] = index + 1
	return actions


static func _add(actions: Array, seq: int, offset: int, kind: String, from: String, to: String,
		cover: Array) -> int:
	actions.append({"seq": seq, "day": FixtureCalendar.add_days(START, offset), "kind": kind,
		"from": from, "to": to, "cover": cover})
	return seq + 1


static func _even(clubs: Array) -> Array:
	var out: Array = []
	for index in range(0, clubs.size(), 2):
		out.append(str(clubs[index]))
	return out if not out.is_empty() else clubs.duplicate()


static func _odd(clubs: Array) -> Array:
	var out: Array = []
	for index in range(1, clubs.size(), 2):
		out.append(str(clubs[index]))
	if out.is_empty():
		out.append(str(clubs[clubs.size() - 1]))
	return out


static func _act(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator) -> Dictionary:
	match str(action.get("kind", "")):
		"clearance_pass":
			return _permanent(season, action, used, rng, "pass")
		"clearance_fail":
			return _permanent(season, action, used, rng, "fail")
		"force":
			return _force_deal(season, action, used, rng)
		"block":
			return _block_deal(season, action, used, rng)
		"obligation":
			return _obligation(season, action, used, rng)
		"wage_refuse":
			return _wage(season, action, used, rng, false)
		"wage_force":
			return _wage(season, action, used, rng, true)
		"arrears":
			return _arrears(season, action, used, rng)
		"cup":
			return _cup(season, action)
		"uefa_win":
			return _uefa_win(season, action)
		"clause":
			return _clause(season, action, used, rng)
		"month":
			return {}
		_:
			return _permanent(season, action, used, rng, "")


static func _permanent(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator, clearance: String) -> Dictionary:
	var from := str(action.get("from", ""))
	var to := str(action.get("to", ""))
	var player := _pick_player(from, used, rng)
	if player == "":
		return {}
	var terms := _terms(player, rng, false)
	var date := str(action.get("day", ""))
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		return {"reason": str(opened.get("reason", ""))}
	used[player] = true
	var agreed := MarketDeals.agree(deal_id, date, {"allow_all_list": true})
	var state := str(agreed.get("state", ""))
	if state == MarketDealRecords.CLEARANCE_PENDING:
		var mode := {"clearance": "pass", "defer": true}
		if clearance == "fail":
			mode = {"clearance": "fail"}
		var cleared := MarketDeals.resolve_clearance(deal_id, date, mode)
		state = str(cleared.get("state", ""))
		if clearance == "fail" or state != MarketDealRecords.AGREED:
			return _answer(cleared, deal_id)
		return _answer(MarketDeals.seal(deal_id, date, {"allow_all_list": true}), deal_id)
	if state != MarketDealRecords.AGREED:
		return _answer(agreed, deal_id)
	return _answer(MarketDeals.seal(deal_id, date, {"allow_all_list": true}), deal_id)


static func _force_deal(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator) -> Dictionary:
	var from := str(action.get("from", ""))
	var to := str(action.get("to", ""))
	var player := _pick_player(from, used, rng)
	if player == "":
		return {}
	var terms := _terms(player, rng, true)
	var date := str(action.get("day", ""))
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		return {"reason": str(opened.get("reason", ""))}
	used[player] = true
	return _answer(MarketDeals.force(deal_id, date), deal_id)


static func _block_deal(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator) -> Dictionary:
	var from := str(action.get("from", ""))
	var to := str(action.get("to", ""))
	var player := _pick_player(from, used, rng)
	if player == "":
		return {}
	var terms := _terms(player, rng, false)
	var date := str(action.get("day", ""))
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		return {"reason": str(opened.get("reason", ""))}
	used[player] = true
	return _answer(MarketDeals.block(deal_id, date, "fuzz"), deal_id)


static func _obligation(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator) -> Dictionary:
	var parent := str(action.get("from", ""))
	var loanee := str(action.get("to", ""))
	var player := _pick_player(parent, used, rng)
	if player == "":
		return {}
	var wage := maxi(int(MarketDealRecords.active_contract(player).get("wage", 2000)), 2000)
	var date := str(action.get("day", ""))
	var terms := {"wage": wage, "wage_loanee": wage, "fee": 0, "option_kind": "obligation",
		"buy_fee": 1000001, "years": 3, "trigger_kind": "season_end", "trigger_value": "",
		"start_date": date}
	var loan := MarketLoans.propose(season.save, parent, loanee, player, terms, date)
	var loan_id := str(loan.get("loan", ""))
	if loan_id == "":
		return {"reason": str(loan.get("reason", ""))}
	used[player] = true
	var sealed := MarketLoans.seal(loan_id, date)
	if str(sealed.get("state", "")) != MarketLoanRecords.ACTIVE:
		return {"reason": str(sealed.get("reason", ""))}
	var bought := MarketLoanObligations.trigger(loan_id, date, {"allow_all_list": true})
	var deal_id := str(bought.get("deal", ""))
	var state := ""
	if deal_id != "":
		state = str(MarketDealRecords.load(deal_id).get("state", ""))
	var out := {"deal": deal_id, "state": state, "reason": str(bought.get("reason", "")),
		"signed": state == MarketDealRecords.SIGNED, "cover": []}
	if state == MarketDealRecords.SIGNED:
		out["cover"] = ["obligation"]
	return out


static func _wage(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator, forced: bool) -> Dictionary:
	var from := str(action.get("from", ""))
	var to := str(action.get("to", ""))
	var player := _pick_player(from, used, rng)
	if player == "":
		return {}
	var kept := str(PLDatabase.row(
		"SELECT wage_budget FROM club_finance WHERE club_id = ?;", [to]).get("wage_budget", "0"))
	PLDatabase.execute("UPDATE club_finance SET wage_budget = 1 WHERE club_id = ?;", [to])
	var terms := _terms(player, rng, false)
	terms["fee"] = 0
	terms["wage"] = maxi(int(terms["wage"]), 5000)
	var date := str(action.get("day", ""))
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		PLDatabase.execute("UPDATE club_finance SET wage_budget = ? WHERE club_id = ?;",
			[int(kept), to])
		return {"reason": str(opened.get("reason", ""))}
	used[player] = true
	var out := {}
	if forced:
		out = _answer(MarketDeals.force(deal_id, date), deal_id)
	else:
		out = _answer(MarketDeals.agree(deal_id, date, {"allow_all_list": true}), deal_id)
	var cover: Array = []
	if not forced and str(out.get("reason", "")) == MarketDealRules.WAGE_BUDGET:
		cover.append("wage_budget")
	if forced and bool(out.get("signed", false)) and _stamped(deal_id, "wage_budget_override"):
		cover.append("wage_override")
	PLDatabase.execute("UPDATE club_finance SET wage_budget = ? WHERE club_id = ?;",
		[int(kept), to])
	out["cover"] = cover
	return out


static func _arrears(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator) -> Dictionary:
	var to := str(action.get("to", ""))
	var date := str(action.get("day", ""))
	PLDatabase.execute("UPDATE club_finance SET cash = -1000000 WHERE club_id = ?;", [to])
	MarketFinanceFlows.month(date)
	var cover: Array = []
	var player := _pick_player(to, used, rng)
	if player == "":
		return {"cover": cover}
	used[player] = true
	var competition := str(MarketDealRules.club_row(to).get("competition_id", ""))
	if str(MarketRegistrationGate.admit(player, to, competition).get("code", "")) \
			== MarketDealRules.ARREARS:
		cover.append("arrears_refuse")
	var exempt := MarketRegistrationGate.admit(player, to, competition, true)
	if str(exempt.get("code", "")) != MarketDealRules.ARREARS:
		cover.append("arrears_completeness")
	return {"deal": "", "state": "", "reason": str(exempt.get("code", "")), "signed": false,
		"cover": cover}


static func _cup(season: LeagueSeason, action: Dictionary) -> Dictionary:
	var competition_id := "FAC"
	var round := PLDatabase.row(
		"SELECT round_id FROM cup_round WHERE competition_id = ? AND status = 'open' "
		+ "ORDER BY position LIMIT 1;", [competition_id])
	var round_id := str(round.get("round_id", ""))
	var cover: Array = []
	if round_id != "":
		var date := str(action.get("day", ""))
		if date == "":
			date = str(season.save.current_date())
		LeaguePrizeSettle.cup_round(competition_id, round_id, date)
	var lines := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = ? AND counterparty LIKE 'FAC:%';",
		[MarketFinance.KIND_PRIZE]).get("n", 0))
	if lines > 0:
		cover.append("cup_settle")
	return {"deal": "", "state": "", "reason": "", "signed": false, "cover": cover}


static func _uefa_win(season: LeagueSeason, action: Dictionary) -> Dictionary:
	var clubs := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 2;")
	if clubs.size() < 2:
		return {"cover": []}
	var date := str(action.get("day", ""))
	var home := str((clubs[0] as Dictionary)["id"])
	var away := str((clubs[1] as Dictionary)["id"])
	PLDatabase.execute("INSERT OR REPLACE INTO league_table (club_id, competition_id, played, "
		+ "won, drawn, lost, gf, ga, points) VALUES (?, 'UCL', 1, 1, 0, 0, 2, 0, 3);", [home])
	var paid := LeaguePrizeSettle.uefa_win("UCL", "fuzz-ucl-win", home, away, 2, 0, date)
	var cover: Array = []
	if paid:
		cover.append("uefa_win")
	return {"deal": "", "state": "", "reason": "", "signed": false, "cover": cover}


static func _clause(season: LeagueSeason, action: Dictionary, used: Dictionary,
		rng: RandomNumberGenerator) -> Dictionary:
	var from := str(action.get("from", ""))
	var to := str(action.get("to", ""))
	if from == "" or to == "" or from == to:
		return {}
	var player := _pick_clause_player(from, used, rng)
	if player == "":
		return {}
	var contract := MarketDealRecords.active_contract(player)
	var clause := int(contract.get("release_clause", 0))
	if clause <= 0:
		return {}
	var rival := _rival_club(to, from)
	if rival == "":
		return {}
	var date := str(action.get("day", ""))
	var wage := maxi(int(contract.get("wage", 2000)), 2000)
	var base := {"kind": MarketDeals.PERMANENT, "wage": wage, "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var open_terms := base.duplicate(true)
	open_terms["fee"] = clause
	open_terms["clause_met"] = 0
	var war := MarketWars.open(season.save, to, player, open_terms, date)
	var war_id := str(war.get("war", ""))
	if war_id == "":
		return {}
	used[player] = true
	var cover: Array = []
	var join_terms := base.duplicate(true)
	join_terms["fee"] = clause + maxi(int(round(float(clause) * 0.25)), 1)
	join_terms["clause_met"] = 0
	var joined := MarketWars.join(war_id, rival, join_terms, date)
	if str(joined.get("action", "")) == "joined":
		cover.append("clause")
	var raised := MarketWars.raise(war_id, to, {"fee": join_terms["fee"]}, date)
	if bool(raised.get("ok", false)):
		cover.append("clause_raise")
	return {"deal": "", "state": str(war.get("state", "")), "reason": "", "signed": false,
		"cover": cover}


static func _pick_clause_player(club_id: String, used: Dictionary,
		rng: RandomNumberGenerator) -> String:
	var pool: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id FROM player p JOIN player_contract c ON c.player_id = p.id "
			+ "AND c.status = 'active' WHERE p.club_id = ? AND c.release_clause > 0 "
			+ "ORDER BY p.id;", [club_id]):
		var player_id := str(row.get("id", ""))
		if player_id != "" and not used.has(player_id):
			pool.append(player_id)
	if pool.is_empty():
		return ""
	return str(pool[rng.randi_range(0, pool.size() - 1)])


static func _rival_club(buyer: String, seller: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE stub = 0 AND id <> ? AND id <> ? "
		+ "AND competition_id = (SELECT competition_id FROM club WHERE id = ?) "
		+ "ORDER BY id LIMIT 1;", [buyer, seller, buyer]).get("id", ""))


static func _stamped(deal_id: String, reason: String) -> bool:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? AND reason = ?;",
		[deal_id, reason]).get("n", 0)) == 1


static func _answer(result: Dictionary, deal_id: String) -> Dictionary:
	var state := str(result.get("state", ""))
	return {"deal": deal_id, "state": state, "reason": str(result.get("reason", "")),
		"signed": state == MarketDealRecords.SIGNED}


static func _terms(player: String, rng: RandomNumberGenerator, huge: bool) -> Dictionary:
	var current := int(MarketDealRecords.active_contract(player).get("wage", 0))
	var fee: int = [0, 100000, 500000, 1000000][rng.randi_range(0, 3)]
	var wage := maxi(current + rng.randi_range(0, 2000), 5000)
	var years := rng.randi_range(2, 4)
	if huge:
		fee = 500000000
		wage = maxi(current + 2000000, 3000000)
	return {"fee": fee, "wage": wage, "years": years, "agent_fee": 0, "signing_bonus": 0,
		"sell_on": 0.0, "kind": MarketDeals.PERMANENT}


static func _pick_player(club_id: String, used: Dictionary,
		rng: RandomNumberGenerator) -> String:
	var pool: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id;",
			[club_id]):
		var player_id := str(row.get("id", ""))
		if player_id != "" and not used.has(player_id):
			pool.append(player_id)
	if pool.is_empty():
		return ""
	return str(pool[rng.randi_range(0, pool.size() - 1)])


static func _club_ids(count: int) -> Array:
	var pl := _competition_clubs("PL")
	var ll := _competition_clubs("LL")
	var out: Array = []
	var index := 0
	while out.size() < count and (index < pl.size() or index < ll.size()):
		if index < pl.size() and out.size() < count:
			out.append(pl[index])
		if index < ll.size() and out.size() < count:
			out.append(ll[index])
		index += 1
	return out


static func _competition_clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
			+ "ORDER BY id;", [competition_id]):
		out.append(str(row.get("id", "")))
	return out


static func _plantable(deal_id: String) -> bool:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty() or str(deal.get("god", "")) == "force":
		return false
	return int(deal.get("fee", 0)) > 0


static func _plant(plant: String, deal_id: String) -> Array:
	var spec := MarketPlants.plant(plant)
	if not bool(spec.get("fuzz", false)):
		return []
	MarketPlants.apply_sql(spec, deal_id)
	return _breaches_of(MarketConstraints.scan(MarketPlants.scope(spec, "deal"), deal_id,
		MarketPlants.overrides(spec, deal_id)))


static func _breaches_of(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if MarketConstraints.DEFERRED.has(str(item.get("id", ""))):
			continue
		out.append(item)
	return out


static func _ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		var raw_id := str(item.get("id", ""))
		if not out.has(raw_id):
			out.append(raw_id)
	return out


static func _hash(text: String) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(text.to_utf8_buffer())
	return context.finish().hex_encode()


static func _flag(options: Dictionary, key: String) -> bool:
	return str(options.get(key, "")).to_lower() in ["1", "true", "yes"]
