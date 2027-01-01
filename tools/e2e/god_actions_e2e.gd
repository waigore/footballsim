extends SceneTree

const SCRIPT_PATH := "res://tools/e2e/god_actions_e2e.gd"
const LEG := "god-actions"
const SEED := 3171
const FEE := 100_000
const BUY_FEE := 100_000
const WALL_BUDGET_SEC := 900.0
const MAIN_SCENE := "res://scenes/main.tscn"

var gate: E2ERuntimeGate = null
var scratch: E2EScratch = null
var main: Node = null
var league = null
var screen = null
var wiki = null
var season = null
var save = null
var date := ""
var slug := ""
var started_msec := 0
var phase := "boot"
var failures: Array = []

var all_clubs: Array = []
var roles := {}
var picks := {}

var war1_id := ""
var war1_winner_bid := ""
var war2_id := ""
var deal1_id := ""
var loan1_id := ""
var loan2_id := ""
var converted_deal_id := ""


func _initialize() -> void:
	started_msec = Time.get_ticks_msec()
	_run_god_actions.call_deferred()


func _run_god_actions() -> void:
	MarketConstraints.assert_on_breach = false
	gate = E2ERuntimeGate.new()
	gate.attach(LEG)
	scratch = E2EScratch.new()
	scratch.setup(LEG, true, false)
	await _boot()
	if failures.is_empty():
		await _phase0()
	if failures.is_empty():
		await _phase1()
	if failures.is_empty():
		await _phase2()
	if failures.is_empty():
		await _phase3()
	if failures.is_empty():
		await _phase4()
	if failures.is_empty():
		await _phase5()
	_finish()


func _finish() -> void:
	var clean_runtime := gate.check(phase)
	if not clean_runtime and failures.is_empty():
		failures.append("unexpected engine error during %s" % phase)
	var code := 0
	if failures.is_empty():
		print("GOD_ACTIONS OK %s" % JSON.stringify(picks))
	else:
		code = 1
		printerr("GOD_ACTIONS FAIL count=%d first=%s" % [failures.size(), str(failures[0])])
		_write_fail_file()
	LeagueSave.close()
	if main != null:
		main.free()
		main = null
	scratch.cleanup()
	gate.detach()
	quit(code)


func _write_fail_file() -> void:
	if gate == null or gate.fail_file.is_empty():
		return
	var rows: Array = []
	for msg in failures:
		rows.append({"file": SCRIPT_PATH, "line": 0, "message": str(msg), "frame": ""})
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": LEG,
		"script": SCRIPT_PATH,
		"phase": phase,
		"summary": str(failures[0]) if not failures.is_empty() else "",
		"replay": "godot --headless --path . --script %s" % SCRIPT_PATH,
		"error_count": rows.size(),
		"errors": rows,
		"missing_expected": [],
	}
	var dir := gate.fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var fh := FileAccess.open(gate.fail_file, FileAccess.WRITE)
	if fh == null:
		return
	fh.store_string(JSON.stringify(payload, "  "))
	fh.close()


func _fail(msg: String) -> void:
	failures.append("[%s] %s" % [phase, msg])
	printerr("GOD_ACTIONS FAIL [%s] %s" % [phase, msg])


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
	return cond


func _phase(name: String) -> void:
	var clean := gate.check(phase)
	if not clean:
		_fail("unexpected engine error during %s" % phase)
	phase = name
	print("GOD_ACTIONS phase=%s" % name)


func _click(id: String) -> bool:
	if screen == null:
		_fail("screen missing for click %s" % id)
		return false
	screen.click(id)
	return true


func _god_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _boot() -> void:
	main = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	await _god_frames(4)
	_check(main.get("menus") != null, "main scene has no menus")
	if failures.is_empty():
		main.menus.shell.prefs_path = scratch.prefs_path
	LeagueSave.close()
	LeagueSave.dir = scratch.new_save_dir("god-actions")
	season = LeagueSeason.create("God Actions E2E", "fixture_days", "", SEED, ["PL"], false)
	_check(season != null, "lean PL season was not created")
	if not failures.is_empty():
		return
	save = season.save
	date = str(save.current_date())
	slug = str(save.slug)
	league = main.menus.league
	wiki = main.wiki_host
	league.show_season(season)
	await _god_frames(2)
	screen = league.screen
	_check(screen != null, "league screen missing")
	if screen != null:
		_check(screen.mode != "setup" or _click("setup:skip"), "dismiss initial setup")
		_check(screen.mode == LeagueScreen.MODE_HUB, "League Hub active after setup (mode=%s)" % str(screen.mode))
	_check(not screen.market_confirm.is_open(), "market confirm closed at boot")
	_check(not screen.input.watch_confirm.is_open(), "watch confirm closed at boot")
	_check(not wiki.is_open() and not wiki.is_showing(), "wiki overlay closed at boot")
	_check(LeagueInterest.count(save) == 0, "no followed clubs at boot")
	_check(PLDatabase.get_db() != null, "save database open")


func _room_desc(a: Dictionary, b: Dictionary) -> bool:
	if int(a["room"]) == int(b["room"]):
		return str(a["id"]) < str(b["id"])
	return int(a["room"]) > int(b["room"])


func _probe_deal(seller: String, buyer: String, pid: String, terms: Dictionary) -> Dictionary:
	return {
		"id": "probe",
		"kind": "permanent",
		"season_index": int(save.season_index()),
		"state": "proposed",
		"from_club_id": seller,
		"to_club_id": buyer,
		"player_id": pid,
		"fee": int(terms["fee"]),
		"wage": int(terms["wage"]),
		"years": int(terms["years"]),
		"agent_fee": int(terms["agent_fee"]),
		"signing_bonus": int(terms["signing_bonus"]),
		"sell_on": float(terms["sell_on"]),
		"window_id": "",
		"reason": "",
		"god": "",
		"war_id": "",
		"deal_terms": "{}",
		"rationale": "{}",
		"signed_on": "",
	}


func _pick_seller(buyer: String, used_clubs: Dictionary, avoid_clause: bool = false) -> Dictionary:
	for cid in all_clubs:
		if str(cid) == buyer or used_clubs.has(str(cid)):
			continue
		var pids: Array = []
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ord;",
				[str(cid)]):
			pids.append(str(row["id"]))
		for pid in pids:
			var contract: Dictionary = MarketDealRecords.active_contract(pid)
			var wage := int(contract.get("wage", 0))
			if wage <= 0:
				continue
			if avoid_clause and int(contract.get("release_clause", 0)) > 0:
				continue
			var seed_rationale := MarketRationale.build(
				MarketRationale.SQUAD_DEPTH, buyer, pid, date, FEE, wage)
			var parsed: Variant = JSON.parse_string(seed_rationale)
			var floor := FEE
			if parsed is Dictionary:
				var pricing: Variant = (parsed as Dictionary).get("pricing", {})
				if pricing is Dictionary:
					floor = maxi(FEE, int((pricing as Dictionary).get("refusal_floor", FEE)))
			var terms := {
				"fee": floor, "wage": wage, "years": 3, "agent_fee": 0, "signing_bonus": 0,
				"sell_on": 0.0,
				"rationale": MarketRationale.build(
					MarketRationale.SQUAD_DEPTH, buyer, pid, date, floor, wage),
			}
			var verdict: Dictionary = MarketDealRules.validate(
				_probe_deal(str(cid), buyer, pid, terms), date, {})
			if bool(verdict.get("ok", false)):
				used_clubs[str(cid)] = true
				return {"club": str(cid), "player": pid, "terms": terms}
	return {}


func _rationale_floor(buyer_id: String, player_id: String, fee: int, wage: int) -> int:
	var text := MarketRationale.build(
		MarketRationale.SQUAD_DEPTH, buyer_id, player_id, date, fee, wage)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		var pricing: Variant = (parsed as Dictionary).get("pricing", {})
		if pricing is Dictionary:
			return maxi(FEE, int((pricing as Dictionary).get("refusal_floor", FEE)))
	return FEE


func _pick_war(win_buyer: String, rival_buyer: String, used_clubs: Dictionary,
		want_winner: bool) -> Dictionary:
	for cid in all_clubs:
		var seller := str(cid)
		if seller == win_buyer or seller == rival_buyer or used_clubs.has(seller):
			continue
		var pids: Array = []
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ord;",
				[seller]):
			pids.append(str(row["id"]))
		for pid in pids:
			var contract: Dictionary = MarketDealRecords.active_contract(pid)
			var wage := int(contract.get("wage", 0))
			if wage <= 0:
				continue
			var clause := int(contract.get("release_clause", 0))
			var floor := _rationale_floor(win_buyer, pid, FEE, wage)
			if not want_winner:
				var fee2 := maxi(FEE, floor)
				if clause > 0 and fee2 > clause:
					continue
				var rationale2 := MarketRationale.build(
					MarketRationale.SQUAD_DEPTH, win_buyer, pid, date, fee2, wage)
				if fee2 < _rationale_floor(win_buyer, pid, fee2, wage):
					continue
				var terms2 := {
					"fee": fee2, "wage": wage, "years": 3, "agent_fee": 0, "signing_bonus": 0,
					"sell_on": 0.0, "rationale": rationale2,
				}
				used_clubs[seller] = true
				return {"club": seller, "player": pid, "terms": terms2}
			var rival_floor := _rationale_floor(rival_buyer, pid, FEE, wage)
			var rival_fee := maxi(floor, rival_floor)
			var win_fee := rival_fee + 1
			if clause > 0:
				if clause < rival_floor:
					continue
				rival_fee = clause
				win_fee = maxi(clause + 1, maxi(floor, rival_floor))
			var win_terms := {
				"fee": win_fee, "wage": wage, "years": 3, "agent_fee": 0, "signing_bonus": 0,
				"sell_on": 0.0,
				"rationale": MarketRationale.build(
					MarketRationale.SQUAD_DEPTH, win_buyer, pid, date, win_fee, wage),
			}
			if win_fee < _rationale_floor(win_buyer, pid, win_fee, wage):
				continue
			var verdict: Dictionary = MarketDealRules.validate(
				_probe_deal(seller, win_buyer, pid, win_terms), date, {})
			if not bool(verdict.get("ok", false)):
				continue
			var rival_terms := {
				"fee": rival_fee, "wage": wage, "years": 3, "agent_fee": 0, "signing_bonus": 0,
				"sell_on": 0.0,
				"rationale": MarketRationale.build(
					MarketRationale.SQUAD_DEPTH, rival_buyer, pid, date, rival_fee, wage),
			}
			used_clubs[seller] = true
			return {"club": seller, "player": pid, "terms": win_terms, "rival_terms": rival_terms}
	return {}


func _loan_terms(wage: int, option_kind: String, fee: int,
		loanee_id: String, player_id: String) -> Dictionary:
	return {
		"wage": wage,
		"wage_loanee": wage,
		"start_date": date,
		"end_date": FixtureCalendar.add_days(date, 300),
		"fee": fee,
		"option_kind": option_kind,
		"buy_fee": BUY_FEE if option_kind == "option" else 0,
		"trigger_kind": "",
		"trigger_value": "",
		"years": 3,
		"rationale": MarketRationale.build(
			MarketRationale.DEV_LOAN, loanee_id, player_id, date, fee, wage),
	}


func _stage_inputs() -> bool:
	phase = "stage_inputs"
	for row in PLDatabase.rows("SELECT club_id FROM club_seat ORDER BY club_id;"):
		all_clubs.append(str(row["club_id"]))
	_check(all_clubs.size() >= 12, "enough PL clubs (%d)" % all_clubs.size())
	if not failures.is_empty():
		return false
	var ranked: Array = []
	for cid in all_clubs:
		ranked.append({"id": str(cid), "room": int(MarketDealRules.wage_headroom(str(cid)))})
	ranked.sort_custom(_room_desc)
	var buyers: Array = []
	for i in range(6):
		buyers.append(str(ranked[i]["id"]))
	var used_clubs := {}
	for b in buyers:
		used_clubs[b] = true
	var w_bid := str(buyers[0])
	var r_bid := str(buyers[1])
	var w_war2 := str(buyers[2])
	var d_buyer := str(buyers[3])
	var loanee1 := str(buyers[4])
	var loanee2 := str(buyers[5])

	var war1 := _pick_war(w_bid, r_bid, used_clubs, true)
	_check(not war1.is_empty(), "valid war1 seller/buyer/player")
	var war2 := _pick_war(w_war2, "", used_clubs, false)
	_check(not war2.is_empty(), "valid war2 seller/buyer/player")
	var deal1 := _pick_seller(d_buyer, used_clubs)
	_check(not deal1.is_empty(), "valid deal1 seller/buyer/player")
	var loan1 := _pick_seller(loanee1, used_clubs)
	_check(not loan1.is_empty(), "valid loan1 parent/loanee/player")
	var loan2 := _pick_seller(loanee2, used_clubs)
	_check(not loan2.is_empty(), "valid loan2 parent/loanee/player")
	if not failures.is_empty():
		return false

	roles = {
		"war1": war1, "r_bid": r_bid,
		"war2": war2,
		"deal1": deal1,
		"loan1": loan1,
		"loan2": loan2,
	}

	var remaining: Array = []
	for cid in all_clubs:
		if not used_clubs.has(str(cid)):
			remaining.append(str(cid))

	_check(remaining.size() >= 4, "enough unused clubs for jobs/academy/ffp")
	var club_a := ""
	var club_b := ""
	for cid in remaining:
		var seat := JobSeat.row(str(cid))
		if str(seat.get("state", "")) == "seated" and str(seat.get("manager_id", "")) != "":
			if club_a == "":
				club_a = str(cid)
			elif club_b == "":
				club_b = str(cid)
			else:
				break
	_check(club_a != "" and club_b != "", "two seated job clubs")

	var academy := {}
	for cid in remaining:
		if str(cid) == club_a or str(cid) == club_b:
			continue
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY ord;",
				[str(cid)]):
			var pid := str(row["id"])
			if bool(AcademyPromotion.can_promote(pid, "god", date).get("ok", false)):
				academy = {"club": str(cid), "player": pid}
				break
		if not academy.is_empty():
			break
	_check(not academy.is_empty(), "academy-eligible player in an unused PL club")

	var ffp_club := ""
	for cid in remaining:
		if str(cid) == club_a or str(cid) == club_b or str(cid) == str(academy.get("club", "")):
			continue
		ffp_club = str(cid)
		break
	_check(ffp_club != "", "ffp club")

	var mgrs: Array = JobView.unemployed(16)
	var cand_mgr := ""
	var new_mgr := ""
	for entry in mgrs:
		var mid := str((entry as Dictionary).get("manager_id", ""))
		if mid == "":
			continue
		if cand_mgr == "":
			if not JobAppoint.blocked(club_a, mid):
				cand_mgr = mid
		elif new_mgr == "" and mid != cand_mgr:
			if not JobAppoint.blocked(club_a, mid):
				new_mgr = mid
				break
	_check(cand_mgr != "" and new_mgr != "", "two candidate managers")
	if not failures.is_empty():
		return false

	roles["club_a"] = club_a
	roles["club_b"] = club_b
	roles["academy"] = academy
	roles["ffp_club"] = ffp_club
	roles["cand_mgr"] = cand_mgr
	roles["new_mgr"] = new_mgr

	var spare: Array = []
	for cid in all_clubs:
		if not used_clubs.has(str(cid)) and str(cid) != club_a and str(cid) != club_b \
				and str(cid) != str(academy.get("club", "")) and str(cid) != ffp_club:
			spare.append(str(cid))
	roles["spare"] = spare
	return true


func _fixtures_on(day: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture WHERE substr(kickoff, 1, 10) = ? ORDER BY kickoff, id;",
			[day]):
		out.append(row)
	return out


func _pick_interest_clubs() -> bool:
	var spare: Array = roles.get("spare", [])
	var today_rows := _fixtures_on(date)
	var playing := {}
	for fx in today_rows:
		playing[str((fx as Dictionary).get("home_club_id", ""))] = true
		playing[str((fx as Dictionary).get("away_club_id", ""))] = true
	var club_1 := ""
	var club_2 := ""
	for cid in spare:
		if playing.has(str(cid)) and club_1 == "":
			club_1 = str(cid)
		elif club_1 != "" and str(cid) != club_1 and club_2 == "":
			club_2 = str(cid)
	if club_1 == "":
		for cid in playing.keys():
			if str(cid) != "":
				club_1 = str(cid)
				break
	if club_2 == "":
		for cid in all_clubs:
			if str(cid) != club_1 and str(cid) != str(roles.get("club_a", "")) \
					and str(cid) != str(roles.get("club_b", "")) and str(cid) != str(roles.get("ffp_club", "")):
				club_2 = str(cid)
				break
	_check(club_1 != "" and club_2 != "", "interest clubs selected")
	roles["club_1"] = club_1
	roles["club_2"] = club_2
	var pids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ord;", [club_1]):
		pids.append(str(row["id"]))
	_check(pids.size() >= 2, "two players at club_1")
	if pids.size() >= 2:
		roles["p1"] = pids[0]
		roles["p2"] = pids[1]
	return failures.is_empty()


func _phase0() -> void:
	_phase("phase0_boot")
	_check(date.length() == 10, "save date is ISO (%s)" % date)
	var window: Dictionary = MarketWindows.state(date, "ENG")
	_check(bool(window.get("open", false)), "summer window open on %s" % date)
	_check(LeagueInterest.setup_done(save), "setup dismissed and persisted")
	_check(screen.mode == LeagueScreen.MODE_HUB, "hub mode")
	_check(not screen.market_confirm.is_open(), "no market confirm open")
	_check(not screen.input.watch_confirm.is_open(), "no watch confirm open")
	_check(not wiki.is_open(), "no wiki overlay open")
	_phase("stage_inputs")
	if not _stage_inputs():
		return
	if not _pick_interest_clubs():
		return
	picks = {
		"club_a": roles["club_a"], "club_b": roles["club_b"],
		"academy_club": roles["academy"]["club"], "academy_player": roles["academy"]["player"],
		"ffp_club": roles["ffp_club"], "club_1": roles["club_1"],
		"p1": roles["p1"], "p2": roles["p2"],
	}
	print("GOD_ACTIONS picks=%s" % JSON.stringify(picks))


func _db_count(table: String, where: String, args: Array) -> int:
	var row := PLDatabase.row("SELECT COUNT(*) AS n FROM %s WHERE %s;" % [table, where], args)
	return int(row.get("n", 0))


func _phase1() -> void:
	_phase("phase1_market")
	var war1: Dictionary = roles["war1"]
	var war2: Dictionary = roles["war2"]
	var deal1: Dictionary = roles["deal1"]
	var loan1: Dictionary = roles["loan1"]
	var loan2: Dictionary = roles["loan2"]
	var r_bid := str(roles.get("r_bid", ""))
	var war1_seller := str(war1["club"])
	var war1_player := str(war1["player"])
	var war1_terms: Dictionary = war1["terms"]
	var win_buyer := ""
	# Recompute the buyer assignments deterministically the same way as _stage_inputs.
	var ranked: Array = []
	for cid in all_clubs:
		ranked.append({"id": str(cid), "room": int(MarketDealRules.wage_headroom(str(cid)))})
	ranked.sort_custom(_room_desc)
	win_buyer = str(ranked[0]["id"])
	var w_war2 := str(ranked[2]["id"])
	var d_buyer := str(ranked[3]["id"])
	var loanee1 := str(ranked[4]["id"])
	var loanee2 := str(ranked[5]["id"])

	var open1: Dictionary = MarketWars.open(
		save, r_bid, war1_player, war1["rival_terms"], date)
	_check(bool(open1.get("ok", false)), "war1 open ok: %s" % JSON.stringify(open1))
	war1_id = str(open1.get("war", ""))
	if war1_id == "":
		war1_id = str(PLDatabase.row(
			"SELECT id FROM market_war WHERE player_id = ? AND state = 'open';",
			[war1_player]).get("id", ""))
	_check(war1_id != "", "war1 id")
	var join1: Dictionary = MarketWars.join(war1_id, win_buyer, war1_terms, date)
	_check(str(join1.get("action", "")) == "joined" or bool(join1.get("ok", false)),
		"war1 winning bid joined: %s" % JSON.stringify(join1))
	var bids1: Array = PLDatabase.rows(
		"SELECT id, buyer_id FROM market_bid WHERE war_id = ? AND state = 'active' ORDER BY id;", [war1_id])
	_check(bids1.size() == 2, "war1 has two live bids")
	for row in bids1:
		if str(row["buyer_id"]) == win_buyer:
			war1_winner_bid = str(row["id"])
	_check(war1_winner_bid != "", "war1 winning bid id")

	var open2: Dictionary = MarketWars.open(save, w_war2, war2["player"], war2["terms"], date)
	_check(bool(open2.get("ok", false)), "war2 open ok: %s" % JSON.stringify(open2))
	war2_id = str(open2.get("war", ""))
	if war2_id == "":
		war2_id = str(PLDatabase.row(
			"SELECT id FROM market_war WHERE player_id = ? AND state = 'open';",
			[war2["player"]]).get("id", ""))
	_check(war2_id != "", "war2 id")
	var bids2: Array = PLDatabase.rows(
		"SELECT id, buyer_id FROM market_bid WHERE war_id = ? AND state = 'active' ORDER BY id;", [war2_id])
	_check(bids2.size() == 1, "war2 has a live bid")
	var war2_bid := str(bids2[0]["id"]) if bids2.size() > 0 else ""

	var propose1: Dictionary = MarketDeals.propose(
		save, deal1["club"], d_buyer, deal1["player"], deal1["terms"], date)
	_check(bool(propose1.get("ok", false)) or str(propose1.get("deal", "")) != "",
		"deal1 propose: %s" % JSON.stringify(propose1))
	deal1_id = str(propose1.get("deal", ""))
	if deal1_id == "":
		deal1_id = str(PLDatabase.row(
			"SELECT id FROM deal WHERE player_id = ? AND state = 'proposed';",
			[deal1["player"]]).get("id", ""))
	_check(deal1_id != "", "deal1 id")

	var loan1_wage := int(loan1["terms"]["wage"])
	var loan1_terms := _loan_terms(
		loan1_wage, "none", 0, loanee1, str(loan1["player"]))
	var propose_l1: Dictionary = MarketLoans.propose(
		save, loan1["club"], loanee1, loan1["player"], loan1_terms, date)
	loan1_id = str(propose_l1.get("loan", ""))
	if loan1_id == "":
		loan1_id = str(PLDatabase.row(
			"SELECT id FROM player_loan WHERE player_id = ? AND status = 'active';",
			[loan1["player"]]).get("id", ""))
	_check(loan1_id != "", "loan1 id: %s" % JSON.stringify(propose_l1))
	if loan1_id != "":
		var seal_l1: Dictionary = MarketLoans.seal(loan1_id, date)
		_check(str(seal_l1.get("state", "")) == "active" or bool(seal_l1.get("ok", false)),
			"loan1 seal: %s" % JSON.stringify(seal_l1))

	var loan2_wage := int(loan2["terms"]["wage"])
	var loan2_terms := _loan_terms(
		loan2_wage, "option", BUY_FEE, loanee2, str(loan2["player"]))
	var propose_l2: Dictionary = MarketLoans.propose(
		save, loan2["club"], loanee2, loan2["player"], loan2_terms, date)
	loan2_id = str(propose_l2.get("loan", ""))
	if loan2_id == "":
		loan2_id = str(PLDatabase.row(
			"SELECT id FROM player_loan WHERE player_id = ? AND status = 'active';",
			[loan2["player"]]).get("id", ""))
	_check(loan2_id != "", "loan2 id: %s" % JSON.stringify(propose_l2))
	if loan2_id != "":
		var seal_l2: Dictionary = MarketLoans.seal(loan2_id, date)
		_check(str(seal_l2.get("state", "")) == "active" or bool(seal_l2.get("ok", false)),
			"loan2 seal: %s" % JSON.stringify(seal_l2))

	roles["win_buyer"] = win_buyer
	roles["w_war2"] = w_war2
	roles["d_buyer"] = d_buyer
	roles["loanee1"] = loanee1
	roles["loanee2"] = loanee2
	roles["war2_bid"] = war2_bid

	_check(_click("nav:transfers"), "nav transfers")
	_check(screen.mode == LeagueScreen.MODE_TRANSFERS, "transfers mode")
	if failures.is_empty() == false:
		return

	var tabs: Dictionary = LeagueMarketView.hub(screen)
	var loan_rows: Array = tabs.get("loans", [])
	var found1 := false
	var found2 := false
	for row in loan_rows:
		if str((row as Dictionary).get("id", "")) == loan1_id:
			found1 = true
			_check(bool(row.get("can_recall", false)), "loan1 row can_recall")
		if str((row as Dictionary).get("id", "")) == loan2_id:
			found2 = true
			_check(bool(row.get("can_exercise", false)), "loan2 row can_exercise")
	_check(found1 and found2, "both loans listed in transfers hub")

	var buyer_cash_before := int(MarketFinance.club(win_buyer).get("cash", 0))
	var seller_cash_before := int(MarketFinance.club(war1_seller).get("cash", 0))
	var buyer_ledger_before := _db_count("club_ledger", "club_id = ?", [win_buyer])
	var seller_ledger_before := _db_count("club_ledger", "club_id = ?", [war1_seller])
	var news_before := _db_count("market_news", "player_id = ?", [war1_player])

	_check(_click("war:" + war1_id), "open war1")
	_check(screen.mode == LeagueScreen.MODE_WAR, "war1 mode")
	var wview: Dictionary = LeagueMarketWarView.war(screen)
	_check(str(wview.get("state", "")) == "open", "war1 open view")
	_check((wview.get("bids", []) as Array).size() == 2, "war1 renders two bid rows")
	_check(_click("war:pick:" + war1_winner_bid), "pick winning bid")
	wview = LeagueMarketWarView.war(screen)
	_check(str(wview.get("pick", "")) == war1_winner_bid, "picked bid shown")
	_check(_click("war:rationale:" + war1_winner_bid), "war rationale toggle")
	wview = LeagueMarketWarView.war(screen)
	_check(str(wview.get("rationale_open", "")) == war1_winner_bid, "war rationale view open")
	_check(_click("market:act:forcewar"), "forcewar opens confirm")
	_check(screen.market_confirm.is_open(), "forcewar confirm open")
	screen.market_confirm.cancel(screen)
	_check(not screen.market_confirm.is_open(), "forcewar confirm cancelled")
	_check(str(PLDatabase.row("SELECT state FROM market_war WHERE id = ?;", [war1_id]).get("state", "")) == "open",
		"war1 stays open after cancel")
	_check(_click("market:act:forcewar"), "forcewar reopen")
	_check(screen.market_confirm.is_open(), "forcewar confirm reopened")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	_check(str(PLDatabase.row("SELECT state FROM market_war WHERE id = ?;", [war1_id]).get("state", "")) == "settled",
		"war1 settled after confirm")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [war1_player]).get("club_id", "")) == win_buyer,
		"war1 player moved to winner")
	_check(int(MarketFinance.club(win_buyer).get("cash", 0)) < buyer_cash_before,
		"war1 buyer cash decreased")
	_check(int(MarketFinance.club(war1_seller).get("cash", 0)) > seller_cash_before,
		"war1 seller cash increased")
	_check(_db_count("club_ledger", "club_id = ?", [win_buyer]) > buyer_ledger_before,
		"war1 buyer ledger entry")
	_check(_db_count("club_ledger", "club_id = ?", [war1_seller]) > seller_ledger_before,
		"war1 seller ledger entry")
	_check(_db_count("market_news", "player_id = ?", [war1_player]) > news_before,
		"war1 market news recorded")

	_check(_click("war:" + war2_id), "open war2")
	_check(_click("war:pick:" + war2_bid), "pick war2 bid")
	_check(_click("market:act:blockwar"), "blockwar opens confirm")
	_check(screen.market_confirm.is_open(), "blockwar confirm open")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	_check(str(PLDatabase.row("SELECT state FROM market_war WHERE id = ?;", [war2_id]).get("state", "")) == "blocked",
		"war2 blocked")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [war2["player"]]).get("club_id", "")) == str(war2["club"]),
		"war2 player stayed")
	_check(_db_count("market_war_block", "player_id = ?", [war2["player"]]) > 0, "war2 veto block row")

	var dview: Dictionary = {}
	_check(_click("deal:" + deal1_id), "open deal1")
	_check(screen.mode == LeagueScreen.MODE_DEAL, "deal1 mode")
	dview = LeagueMarketDealView.deal(screen)
	_check(str(dview.get("state", "")) == "proposed", "deal1 proposed view")
	_check(str(dview.get("rationale_raw", "")) != "", "deal1 rationale stored")
	var briefing_before := str(dview.get("briefing", ""))
	_check(_click("deal:rationale"), "deal rationale toggle")
	dview = LeagueMarketDealView.deal(screen)
	_check(bool(dview.get("rationale_open", false)), "deal rationale panel open")
	_check(str(dview.get("briefing_rationale", "")) != "", "deal rationale copy renders")
	_check(_click("market:act:block"), "block deal confirm open")
	_check(screen.market_confirm.is_open(), "deal block confirm open")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	_check(str(PLDatabase.row("SELECT state FROM deal WHERE id = ?;", [deal1_id]).get("state", "")) == "blocked",
		"deal1 blocked")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [deal1["player"]]).get("club_id", "")) == str(deal1["club"]),
		"deal1 player stayed after block")
	dview = LeagueMarketDealView.deal(screen)
	_check(str(dview.get("state", "")) == "blocked", "deal1 blocked view")
	_check(briefing_before != str(dview.get("briefing", "")), "deal1 briefing changed")
	_check(_click("market:act:rewrite"), "rewrite deal confirm open")
	_check(screen.market_confirm.is_open(), "deal rewrite confirm open")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	var rew_state := str(PLDatabase.row("SELECT state FROM deal WHERE id = ?;", [deal1_id]).get("state", ""))
	_check(rew_state != "blocked" and rew_state in ["agreed", "proposed", "negotiating"],
		"deal1 re-opened on rewrite (state=%s)" % rew_state)
	dview = LeagueMarketDealView.deal(screen)
	_check(str(dview.get("state", "")) == rew_state, "deal1 view follows rewritten state")
	var deal_buyer_before := int(MarketFinance.club(d_buyer).get("cash", 0))
	var deal_seller_before := int(MarketFinance.club(str(deal1["club"])).get("cash", 0))
	var deal_ledger_buyer_before := _db_count("club_ledger", "club_id = ?", [d_buyer])
	var deal_ledger_seller_before := _db_count("club_ledger", "club_id = ?", [str(deal1["club"])])
	var deal_news_before := _db_count("market_news", "player_id = ?", [str(deal1["player"])])
	_check(_click("market:act:force"), "force deal confirm open")
	_check(screen.market_confirm.is_open(), "deal force confirm open")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	_check(str(PLDatabase.row("SELECT state FROM deal WHERE id = ?;", [deal1_id]).get("state", "")) == "signed",
		"deal1 signed")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [deal1["player"]]).get("club_id", "")) == d_buyer,
		"deal1 player moved to buyer")
	_check(int(MarketFinance.club(d_buyer).get("cash", 0)) < deal_buyer_before, "deal1 buyer cash decreased")
	_check(int(MarketFinance.club(str(deal1["club"])).get("cash", 0)) > deal_seller_before, "deal1 seller cash increased")
	_check(_db_count("club_ledger", "club_id = ?", [d_buyer]) > deal_ledger_buyer_before, "deal1 buyer ledger")
	_check(_db_count("club_ledger", "club_id = ?", [str(deal1["club"])]) > deal_ledger_seller_before, "deal1 seller ledger")
	_check(_db_count("market_news", "player_id = ?", [str(deal1["player"])]) > deal_news_before, "deal1 market news")
	dview = LeagueMarketDealView.deal(screen)
	_check(str(dview.get("state", "")) == "signed", "deal1 signed view")

	_check(_click("nav:transfers"), "transfers for loans")
	_check(_click("loan:pick:" + loan1_id), "pick loan1")
	_check(_click("market:act:recall"), "recall opens confirm")
	_check(screen.market_confirm.is_open(), "recall confirm open")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	var loan1_row := PLDatabase.row("SELECT * FROM player_loan WHERE id = ?;", [loan1_id])
	_check(str(loan1_row.get("status", "")) == "returned", "loan1 returned")
	_check(str(loan1_row.get("return_reason", "")) == "god_recall", "loan1 return_reason god_recall")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [str(loan1["player"])]).get("club_id", "")) == str(loan1["club"]),
		"loan1 player back at parent")
	var notice: String = str(LeagueMarketNotice.current(screen, date))
	if notice == "":
		var hv: Dictionary = LeagueMarketView.hub(screen)
		notice = str(hv.get("notice", ""))
	_check(notice != "", "recall completion notice appears")

	_check(_click("loan:pick:" + loan2_id), "pick loan2")
	_check(_click("market:act:exercise"), "exercise opens confirm")
	_check(screen.market_confirm.is_open(), "exercise confirm open")
	screen.market_confirm.answer(screen)
	await _god_frames(1)
	var loan2_row := PLDatabase.row("SELECT * FROM player_loan WHERE id = ?;", [loan2_id])
	_check(str(loan2_row.get("status", "")) == "converted", "loan2 converted")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [str(loan2["player"])]).get("club_id", "")) == loanee2,
		"loan2 player permanently at loanee")
	converted_deal_id = str(loan2_row.get("deal_id", ""))
	if converted_deal_id == "":
		converted_deal_id = str(PLDatabase.row(
			"SELECT id FROM deal WHERE player_id = ? AND kind = 'loan_option' ORDER BY id DESC LIMIT 1;",
			[str(loan2["player"])]).get("id", ""))
	_check(converted_deal_id != "", "converted deal id")
	if converted_deal_id != "":
		var cd := PLDatabase.row("SELECT state, kind FROM deal WHERE id = ?;", [converted_deal_id])
		_check(str(cd.get("state", "")) == "signed" and str(cd.get("kind", "")) == "loan_option",
			"converted loan_option deal signed")
		_check(screen.mode == LeagueScreen.MODE_DEAL, "UI navigates to converted deal (%s)" % str(screen.mode))
		_check(str(screen.deal_id) == converted_deal_id, "screen.deal_id is converted deal")
	var war_view_after: Dictionary = {}
	if _click("war:" + war1_id):
		war_view_after = LeagueMarketWarView.war(screen)
		_check(str(war_view_after.get("state", "")) == "settled", "war1 view settled")
		_check(not bool(war_view_after.get("can_act", true)), "war1 view not actionable")


func _phase2() -> void:
	_phase("phase2_jobs")
	var club_a := str(roles["club_a"])
	var club_b := str(roles["club_b"])
	var cand_mgr := str(roles["cand_mgr"])
	var new_mgr := str(roles["new_mgr"])
	_check(_click("nav:jobs"), "nav jobs")
	_check(screen.mode == LeagueScreen.MODE_JOBS, "jobs mode")
	var seat_a_before := JobSeat.row(club_a)
	var old_a := str(seat_a_before.get("manager_id", ""))
	_check(old_a != "", "club_a has seated manager")
	var news_before := _db_count("job_news", "club_id = ?", [club_a])
	_check(_click("job:" + club_a), "open job for club_a")
	_check(screen.mode == LeagueScreen.MODE_JOB, "job view mode")
	_check(_click("jsack:" + club_a), "jsack club_a")
	var seat_a := JobSeat.row(club_a)
	_check(str(seat_a.get("state", "")) == "vacant", "club_a seat vacant")
	var caretaker_a := str(seat_a.get("caretaker_id", ""))
	_check(caretaker_a != "", "club_a caretaker assigned")
	var spell_row := PLDatabase.row(
		"SELECT ended_on, exit_reason FROM manager_spell WHERE manager_id = ? AND club_id = ? ORDER BY id DESC LIMIT 1;",
		[old_a, club_a])
	_check(str(spell_row.get("ended_on", "")) != "" or str(spell_row.get("exit_reason", "")) != "",
		"previous manager spell closed")
	_check(_db_count("job_news", "club_id = ?", [club_a]) > news_before, "sack job_news entry")
	var ep_a := JobView.episode_for(club_a)
	if ep_a != "":
		_check(_click("job:" + ep_a), "open vacancy job view")
		var jv: Dictionary = JobView.episode(screen)
		_check(bool(jv.get("searching", false)), "job view reflects searching vacancy")
		_check(str(jv.get("manager_id", "")) == caretaker_a, "job view shows caretaker coverage")
	else:
		_fail("vacancy episode missing after sack")
	_check(_click("jblock:" + club_a + ":" + cand_mgr), "jblock candidate")
	_check(JobAppoint.blocked(club_a, cand_mgr), "candidate blocked")
	_check(_db_count("job_block", "club_id = ? AND manager_id = ?", [club_a, cand_mgr]) > 0, "job_block row present")
	_check(_click("junblock:" + club_a + ":" + cand_mgr), "junblock candidate")
	_check(not JobAppoint.blocked(club_a, cand_mgr), "candidate unblocked")
	_check(_db_count("job_block", "club_id = ? AND manager_id = ?", [club_a, cand_mgr]) == 0, "job_block row gone")
	_check(_click("jpick:" + club_a), "jpick club_a")
	_check(screen.mode == LeagueScreen.MODE_JOB_PICK, "job picker mode")
	_check(_click("jappoint:" + club_a + ":" + new_mgr), "jappoint new_mgr")
	var seat_after := JobSeat.row(club_a)
	_check(str(seat_after.get("state", "")) == "seated", "club_a seated after appointment")
	_check(str(seat_after.get("manager_id", "")) == new_mgr, "club_a manager_id is new_mgr")
	var career_before := str(PLDatabase.row("SELECT * FROM manager_career WHERE manager_id = ?;", [new_mgr]))
	var career_row_before := PLDatabase.row("SELECT * FROM manager_career WHERE manager_id = ?;", [new_mgr])
	_check(not career_row_before.is_empty(), "new manager career row exists")
	_check(_click("jobman:" + new_mgr), "jobman opens manager page")
	await _god_frames(1)
	_check(wiki.is_open() or wiki.is_showing(), "manager overlay open")
	var cur: Dictionary = wiki.screen.current()
	_check(str(cur.get("page", "")) == WikiModel.MANAGER and str(cur.get("id", "")) == new_mgr,
		"manager page over league (%s)" % JSON.stringify(cur))
	var page_data: Variant = wiki.screen.page_data
	_check(_contains_ci(page_data, _club_name(club_a)), "manager page shows club_a as current club")
	_check(_contains_ci(page_data, "career"), "manager page shows career section")
	wiki.close()
	await _god_frames(1)
	_check(not wiki.is_open(), "manager overlay closed cleanly")

	_check(_click("jsack:" + club_b), "jsack club_b")
	var seat_b := JobSeat.row(club_b)
	_check(str(seat_b.get("state", "")) == "vacant", "club_b vacant")
	var caretaker_b := str(seat_b.get("caretaker_id", ""))
	_check(caretaker_b != "", "club_b caretaker assigned")
	_check(_click("jpromote:" + club_b), "jpromote club_b caretaker")
	var seat_b_after := JobSeat.row(club_b)
	_check(str(seat_b_after.get("state", "")) == "seated", "club_b seated after promotion")
	_check(str(seat_b_after.get("manager_id", "")) == caretaker_b, "club_b manager is caretaker")
	roles["career_before"] = career_before
	roles["new_mgr"] = new_mgr


func _club_name(cid: String) -> String:
	var row := PLDatabase.row("SELECT name FROM club WHERE id = ?;", [cid])
	return str(row.get("name", cid))


func _contains_ci(data: Variant, needle: String) -> bool:
	var want := needle.to_lower()
	if data is String:
		return (data as String).to_lower().contains(want)
	if data is Array:
		for item in data:
			if _contains_ci(item, needle):
				return true
		return false
	if data is Dictionary:
		for key in data.keys():
			if _contains_ci(data[key], needle):
				return true
			if _contains_ci(str(key), needle):
				return true
		return false
	return false


func _contains_exact(data: Variant, needle: String) -> bool:
	if data is String:
		return (data as String).contains(needle)
	if data is Array:
		for item in data:
			if _contains_exact(item, needle):
				return true
		return false
	if data is Dictionary:
		for key in data.keys():
			if _contains_exact(data[key], needle):
				return true
			if str(key) == needle:
				return true
		return false
	return false


func _phase3() -> void:
	_phase("phase3_wiki")
	_check(_click("nav:fixtures"), "return hub before wiki phase")
	_check(screen.mode == LeagueScreen.MODE_HUB, "hub active before wiki phase")
	var acad: Dictionary = roles["academy"]
	var pid := str(acad["player"])
	var club_p := str(acad["club"])
	league._on_entity_requested(WikiModel.PLAYER, pid)
	await _god_frames(1)
	_check(wiki.is_open() or wiki.is_showing(), "academy player overlay open")
	var cur: Dictionary = wiki.screen.current()
	_check(str(cur.get("page", "")) == WikiModel.PLAYER and str(cur.get("id", "")) == pid,
		"player page over league (%s)" % JSON.stringify(cur))
	var page_data: Variant = wiki.screen.page_data
	_check(_contains_exact(page_data, "promote:" + pid), "promote door present for academy player")
	wiki.screen.click("promote:" + pid)
	_check(wiki.screen.promote.is_open(), "promote modal open")
	wiki.screen.click("promote_no")
	_check(not wiki.screen.promote.is_open(), "promote modal closed on cancel")
	_check(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;", [pid]).get("roster", "")) == "academy",
		"promote cancel leaves player academy")
	wiki.screen.click("promote:" + pid)
	_check(wiki.screen.promote.is_open(), "promote modal reopened")
	wiki.screen.click("promote_yes")
	await _god_frames(1)
	_check(not wiki.screen.promote.is_open(), "promote modal closed on confirm")
	_check(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;", [pid]).get("roster", "")) == "senior",
		"player roster senior")
	var contract: Dictionary = MarketDealRecords.active_contract(pid)
	_check(not contract.is_empty(), "promoted player active contract")
	_check(str(contract.get("club_id", "")) == club_p, "promoted contract at club_p")
	_check(_db_count("player_contract", "player_id = ? AND club_id = ?", [pid, club_p]) > 0, "player_contract row")
	page_data = wiki.screen.page_data
	_check(not _contains_exact(page_data, "promote:" + pid), "promote button hidden after promotion")
	_check(not _contains_exact(page_data, "ROSTER") and _contains_exact(page_data, "SQUAD"),
		"refreshed player page reflects senior status")
	wiki.close()
	await _god_frames(1)
	_check(not wiki.is_open(), "player overlay closed")

	var club_c := str(roles["ffp_club"])
	var next_season := int(save.season_index()) + 1
	var booked := MarketFFPSanctions.book(club_c, "PL", 6, MarketFFP.BREACH, date, next_season)
	_check(bool(booked), "ffp pending deduction booked")
	_check(int(MarketFFPSanctions.pending_points(club_c)) == 6, "pending points 6 before clear")
	league._on_entity_requested(WikiModel.TEAM, club_c)
	await _god_frames(1)
	cur = wiki.screen.current()
	_check(str(cur.get("page", "")) == WikiModel.TEAM and str(cur.get("id", "")) == club_c,
		"club page over league (%s)" % JSON.stringify(cur))
	page_data = wiki.screen.page_data
	_check(_contains_exact(page_data, "ffp_clear:" + club_c), "ffp clear door present")
	wiki.screen.click("ffp_clear:" + club_c)
	_check(wiki.screen.ffp_clear.is_open(), "ffp clear modal open")
	wiki.screen.click("ffp_clear_no")
	_check(not wiki.screen.ffp_clear.is_open(), "ffp clear modal closed on cancel")
	_check(int(MarketFFPSanctions.pending_points(club_c)) == 6, "pending 6 after cancel")
	wiki.screen.click("ffp_clear:" + club_c)
	_check(wiki.screen.ffp_clear.is_open(), "ffp clear modal reopened")
	wiki.screen.click("ffp_clear_yes")
	await _god_frames(1)
	_check(not wiki.screen.ffp_clear.is_open(), "ffp clear modal closed on confirm")
	_check(int(MarketFFPSanctions.pending_points(club_c)) == 0, "pending 0 after clear")
	var pen := PLDatabase.row(
		"SELECT voided FROM season_penalty WHERE club_id = ? AND season_index = ? ORDER BY rowid DESC LIMIT 1;",
		[club_c, next_season])
	_check(int(pen.get("voided", 0)) == 1, "season_penalty voided")
	page_data = wiki.screen.page_data
	_check(not _contains_exact(page_data, "ffp_clear:" + club_c), "ffp clear button hidden after clear")
	wiki.close()
	await _god_frames(1)
	_check(not wiki.is_open(), "club overlay closed")
	_check(screen.mode == LeagueScreen.MODE_HUB, "league hub active after wiki overlay")


func _phase4() -> void:
	_phase("phase4_interest")
	var club_1 := str(roles["club_1"])
	var club_2 := str(roles["club_2"])
	var p1 := str(roles["p1"])
	var p2 := str(roles["p2"])
	_check(_click("nav:interest"), "nav interest")
	_check(screen.mode == LeagueScreen.MODE_INTEREST, "interest mode")
	_check(_click("interest:add:" + club_1), "follow club_1")
	_check(LeagueInterest.follows(save, club_1), "club_1 followed immediately")
	_check(_db_count("league_interest", "club_id = ?", [club_1]) > 0, "league_interest row persisted")
	_check(_click("interest:add:" + club_2), "follow club_2")
	_check(_click("interest:remove:" + club_2), "unfollow club_2")
	_check(not LeagueInterest.follows(save, club_2), "club_2 unfollowed")
	_check(_db_count("league_interest", "club_id = ?", [club_2]) == 0, "club_2 not in league_interest")
	_check(_click("nav:player_interest"), "nav player interest")
	_check(screen.mode == LeagueScreen.MODE_PLAYER_INTEREST, "player interest mode")
	_check(_click("pint:add:" + p1), "star p1")
	_check(_click("pint:add:" + p2), "star p2")
	_check(_db_count("player_interest", "player_id = ?", [p1]) > 0, "p1 persisted")
	_check(_db_count("player_interest", "player_id = ?", [p2]) > 0, "p2 persisted")
	_check(_click("pint:remove:" + p2), "unstar p2")
	_check(_db_count("player_interest", "player_id = ?", [p1]) > 0, "p1 kept")
	_check(_db_count("player_interest", "player_id = ?", [p2]) == 0, "p2 removed")
	_check(_click("nav:fixtures"), "nav fixtures")
	_check(screen.mode == LeagueScreen.MODE_HUB, "hub mode")
	_check(_click(LeagueHubFilters.INTEREST_CHIP), "interest hub chip")
	var view: Dictionary = screen.current_view()
	var plan: Array = view.get("plan", [])
	var fl: Dictionary = LeagueHubFilters.flags(view, plan)
	_check(bool(fl.get("interest", false)), "interest hub filter flag set")
	var shown: Array = LeagueHubFilters.shown(plan, fl)
	_check(not shown.is_empty(), "filtered hub shows at least one followed fixture")
	for fx in shown:
		var row: Dictionary = fx
		var involves := str(row.get("home_club_id", "")) == club_1 or str(row.get("away_club_id", "")) == club_1
		_check(involves, "filtered hub row involves club_1 (%s)" % JSON.stringify(row))
	_check(not _contains_ci(shown, club_2), "filtered hub excludes unfollowed club_2")

	var fx_rows: Array = PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE watched = 1 AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?) ORDER BY kickoff, id;",
		[club_1, club_1])
	_check(fx_rows.size() >= 2, "two watched upcoming fixtures for club_1 (%d)" % fx_rows.size())
	if fx_rows.size() < 2:
		return
	var fx_1 := str(fx_rows[0]["id"])
	var fx_2 := str(fx_rows[1]["id"])
	_check(_click("toggle:" + fx_1), "toggle fx_1")
	_check(screen.input.watch_confirm.is_open(), "watch confirm open for fx_1")
	_check(_click("watch:cancel"), "watch cancel")
	_check(not screen.input.watch_confirm.is_open(), "watch confirm closed on cancel")
	_check(int(PLDatabase.row("SELECT watched FROM league_fixture WHERE id = ?;", [fx_1]).get("watched", 0)) == 1,
		"fx_1 stays watched after cancel")
	_check(_click("toggle:" + fx_1), "toggle fx_1 again")
	_check(screen.input.watch_confirm.is_open(), "watch confirm reopen")
	_check(_click("watch:match"), "watch match-only")
	_check(screen.input.watch_confirm.is_open(), "watch confirm remains open after match-only")
	_check(_click("watch:confirm"), "watch confirm match-only")
	_check(not screen.input.watch_confirm.is_open(), "watch confirm closed match-only")
	_check(int(PLDatabase.row("SELECT watched FROM league_fixture WHERE id = ?;", [fx_1]).get("watched", 1)) == 0,
		"fx_1 unwatched match-only")
	_check(LeagueInterest.watch_pref(save, club_1), "club_1 watch pref remains true")
	_check(_click("toggle:" + fx_2), "toggle fx_2")
	_check(screen.input.watch_confirm.is_open(), "watch confirm open fx_2")
	_check(_click("watch:club:" + club_1), "watch club-wide")
	_check(screen.input.watch_confirm.is_open(), "watch confirm remains open after club-wide pick")
	_check(_click("watch:confirm"), "watch confirm club-wide")
	_check(not screen.input.watch_confirm.is_open(), "watch confirm closed club-wide")
	_check(not LeagueInterest.watch_pref(save, club_1), "club_1 watch pref false")
	var remaining_watched := _db_count(
		"league_fixture", "watched = 1 AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?)",
		[club_1, club_1])
	_check(remaining_watched == 0, "all club_1 upcoming fixtures unwatched (%d)" % remaining_watched)


func _quick_save() -> void:
	var ok := _click("sys:quick")
	_check(ok, "quick save door accepted")
	await _god_frames(1)
	var status := ""
	if screen.state != null and screen.state.get("sys") != null:
		status = str((screen.state.get("sys") as Dictionary).get("status", ""))
	_check(status != "", "quick save status shown (%s)" % status)


func _has_match_stamp(club_a: String, manager: String) -> bool:
	return _db_count("job_fixture_stat", "club_id = ? AND manager_id = ?", [club_a, manager]) > 0


func _phase5() -> void:
	_phase("phase5_continue")
	var club_a := str(roles["club_a"])
	var new_mgr := str(roles["new_mgr"])
	if screen.mode != LeagueScreen.MODE_HUB:
		_check(_click("nav:fixtures"), "return hub before quick save")
	await _quick_save()
	_check(_click("nav:fixtures"), "hub before continue")
	var stamp_before := _has_match_stamp(club_a, new_mgr)
	var career_before_row := PLDatabase.row("SELECT * FROM manager_career WHERE manager_id = ?;", [new_mgr])
	var before_str := JSON.stringify(career_before_row)
	var advanced := false
	for i in range(24):
		if LeagueBusy.busy(screen):
			LeagueBusy.run_to_end(screen)
			await process_frame
		_check(not LeagueBusy.busy(screen), "busy idle before continue #%d" % i)
		var ok := _click("continue")
		if not ok:
			break
		if not LeagueBusy.busy(screen):
			await _god_frames(1)
		if LeagueBusy.busy(screen):
			LeagueBusy.run_to_end(screen)
			await _god_frames(1)
		if _has_match_stamp(club_a, new_mgr):
			advanced = true
			break
	_check(not stamp_before, "no stamp before first matchday")
	_check(advanced, "Continue played first PL matchday and stamped job_fixture_stat")
	if advanced:
		var stamp_row := PLDatabase.row(
			"SELECT fixture_id, manager_id FROM job_fixture_stat WHERE club_id = ? AND manager_id = ? LIMIT 1;",
			[club_a, new_mgr])
		_check(not stamp_row.is_empty(), "job_fixture_stat row for new_mgr")
		var played := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played' AND (home_club_id = ? OR away_club_id = ?);",
			[club_a, club_a]).get("n", 0))
		_check(played > 0, "club_a has a played fixture")
	var career_after_row := PLDatabase.row("SELECT * FROM manager_career WHERE manager_id = ?;", [new_mgr])
	_check(not career_after_row.is_empty(), "manager_career row after Continue")
	_check(JSON.stringify(career_after_row) != before_str, "manager career numbers matured after Continue")
	roles["career_after"] = JSON.stringify(career_after_row)
	if screen.mode != LeagueScreen.MODE_HUB:
		_check(_click("nav:fixtures"), "return hub for final save")
	await _quick_save()

	_phase("phase5_reload")
	league.detach_season()
	LeagueSave.close()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	_check(LeagueSeason.active == null, "active season detached before reload")
	league.open_save(slug)
	await _god_frames(2)
	screen = league.screen
	season = screen.season
	_check(season != null, "season reloaded from disk")
	if season != null:
		save = season.save
		date = str(save.current_date())
		_check(str(save.slug) == slug, "reloaded same save slug")
		if screen.mode != LeagueScreen.MODE_HUB:
			_check(_click("setup:skip"), "reloaded hub active")
		_check(screen.mode == LeagueScreen.MODE_HUB, "reloaded hub mode (%s)" % str(screen.mode))
		_check(not wiki.is_open(), "no wiki overlay after reload")
		_check(not screen.market_confirm.is_open(), "no market confirm after reload")
		_check(not screen.input.watch_confirm.is_open(), "no watch confirm after reload")
		await _verify_persisted()


func _verify_persisted() -> void:
	var war1: Dictionary = roles["war1"]
	var war2: Dictionary = roles["war2"]
	var deal1: Dictionary = roles["deal1"]
	var loan1: Dictionary = roles["loan1"]
	var loan2: Dictionary = roles["loan2"]
	var club_a := str(roles["club_a"])
	var club_b := str(roles["club_b"])
	var new_mgr := str(roles["new_mgr"])
	var cand_mgr := str(roles["cand_mgr"])
	var club_1 := str(roles["club_1"])
	var club_2 := str(roles["club_2"])
	var p1 := str(roles["p1"])
	var p2 := str(roles["p2"])
	var acad: Dictionary = roles["academy"]
	var ffp_club := str(roles["ffp_club"])

	_check(str(PLDatabase.row("SELECT state FROM market_war WHERE id = ?;", [war1_id]).get("state", "")) == "settled",
		"reloaded war1 settled")
	_check(str(PLDatabase.row("SELECT state FROM market_war WHERE id = ?;", [war2_id]).get("state", "")) == "blocked",
		"reloaded war2 blocked")
	_check(_db_count("market_war_block", "player_id = ?", [war2["player"]]) > 0, "reloaded war block row")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [war1["player"]]).get("club_id", "")) == str(roles["win_buyer"]),
		"reloaded war1 player at winner")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [war2["player"]]).get("club_id", "")) == str(war2["club"]),
		"reloaded war2 player at seller")
	_check(str(PLDatabase.row("SELECT state FROM deal WHERE id = ?;", [deal1_id]).get("state", "")) == "signed",
		"reloaded deal1 signed")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [deal1["player"]]).get("club_id", "")) == str(roles["d_buyer"]),
		"reloaded deal1 player at buyer")
	_check(_db_count("deal", "id = ?", [deal1_id]) > 0, "deal1 row present")
	var l1 = PLDatabase.row("SELECT status, return_reason FROM player_loan WHERE id = ?;", [loan1_id])
	_check(str(l1.get("status", "")) == "returned" and str(l1.get("return_reason", "")) == "god_recall",
		"reloaded loan1 returned god_recall")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [loan1["player"]]).get("club_id", "")) == str(loan1["club"]),
		"reloaded loan1 player at parent")
	var l2 = PLDatabase.row("SELECT status, deal_id FROM player_loan WHERE id = ?;", [loan2_id])
	_check(str(l2.get("status", "")) == "converted", "reloaded loan2 converted")
	_check(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [loan2["player"]]).get("club_id", "")) == str(roles["loanee2"]),
		"reloaded loan2 player at loanee")
	if converted_deal_id != "":
		var cd := PLDatabase.row("SELECT state, kind FROM deal WHERE id = ?;", [converted_deal_id])
		_check(str(cd.get("state", "")) == "signed" and str(cd.get("kind", "")) == "loan_option",
			"reloaded converted loan_option deal signed")
	_check(_db_count("club_ledger", "club_id = ?", [str(roles["win_buyer"])]) > 0, "reloaded war buyer ledger rows")
	_check(_db_count("club_ledger", "club_id = ?", [str(war1["club"])]) > 0, "reloaded war seller ledger rows")
	_check(_db_count("club_ledger", "club_id = ?", [str(roles["d_buyer"])]) > 0, "reloaded deal buyer ledger rows")
	_check(_db_count("club_ledger", "club_id = ?", [str(deal1["club"])]) > 0, "reloaded deal seller ledger rows")
	_check(_db_count("market_news", "player_id = ?", [str(war1["player"])]) > 0, "reloaded market news rows")
	_check(_db_count("market_news", "player_id = ?", [str(deal1["player"])]) > 0, "reloaded deal news rows")

	var seat_a := JobSeat.row(club_a)
	_check(str(seat_a.get("state", "")) == "seated" and str(seat_a.get("manager_id", "")) == new_mgr,
		"reloaded club_a manager is new_mgr")
	var seat_b := JobSeat.row(club_b)
	_check(str(seat_b.get("state", "")) == "seated", "reloaded club_b seated")
	_check(not JobAppoint.blocked(club_a, cand_mgr), "reloaded candidate unblocked")
	_check(_db_count("job_block", "club_id = ? AND manager_id = ?", [club_a, cand_mgr]) == 0, "reloaded no job_block row")
	_check(_has_match_stamp(club_a, new_mgr), "reloaded job_fixture_stat match stamp")
	_check(_db_count("job_news", "club_id = ?", [club_a]) > 0, "reloaded job_news sack entry")
	_check(JSON.stringify(PLDatabase.row("SELECT * FROM manager_career WHERE manager_id = ?;", [new_mgr]))
		== str(roles["career_after"]), "reloaded manager career numbers persisted")

	var acad_pid := str(acad["player"])
	_check(str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;", [acad_pid]).get("roster", "")) == "senior",
		"reloaded academy player roster senior")
	_check(not MarketDealRecords.active_contract(acad_pid).is_empty(), "reloaded promoted contract active")
	_check(int(MarketFFPSanctions.pending_points(ffp_club)) == 0, "reloaded FFP pending cleared")
	var pen := PLDatabase.row(
		"SELECT voided FROM season_penalty WHERE club_id = ? ORDER BY rowid DESC LIMIT 1;", [ffp_club])
	_check(int(pen.get("voided", 0)) == 1, "reloaded FFP penalty voided")

	_check(LeagueInterest.follows(save, club_1), "reloaded club_1 followed")
	_check(not LeagueInterest.follows(save, club_2), "reloaded club_2 not followed")
	_check(_db_count("league_interest", "club_id = ?", [club_1]) > 0, "reloaded league_interest persisted")
	_check(_db_count("player_interest", "player_id = ?", [p1]) > 0, "reloaded p1 starred")
	_check(_db_count("player_interest", "player_id = ?", [p2]) == 0, "reloaded p2 unstarred")
	_check(not LeagueInterest.watch_pref(save, club_1), "reloaded club_1 watch pref false")
	_check(_db_count(
		"league_fixture", "watched = 1 AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?)",
		[club_1, club_1]) == 0, "reloaded no watched club_1 fixtures")

	# UI views after reload.
	_check(_click("nav:transfers"), "reloaded nav transfers")
	_check(_click("war:" + war1_id), "reloaded open war1 view")
	var wv: Dictionary = LeagueMarketWarView.war(screen)
	_check(str(wv.get("state", "")) == "settled", "reloaded war1 view settled")
	_check(_click("war:" + war2_id), "reloaded open war2 view")
	var wv2: Dictionary = LeagueMarketWarView.war(screen)
	_check(str(wv2.get("state", "")) == "blocked", "reloaded war2 view blocked")
	_check(_click("deal:" + deal1_id), "reloaded open deal1 view")
	var dv: Dictionary = LeagueMarketDealView.deal(screen)
	_check(str(dv.get("state", "")) == "signed", "reloaded deal1 view signed")
	if converted_deal_id != "":
		_check(_click("deal:" + converted_deal_id), "reloaded open converted deal view")
		var cv: Dictionary = LeagueMarketDealView.deal(screen)
		_check(str(cv.get("state", "")) == "signed", "reloaded converted deal view signed")
	_check(_click("nav:transfers"), "reloaded transfers hub")
	var hubv: Dictionary = LeagueMarketView.hub(screen)
	for row in (hubv.get("loans", []) as Array):
		_check(str(row.get("id", "")) != loan1_id and str(row.get("id", "")) != loan2_id,
			"reloaded returned/converted loans not active in hub")

	_check(_click("jobman:" + new_mgr), "reloaded manager overlay")
	await _god_frames(1)
	_check(wiki.is_open() or wiki.is_showing(), "reloaded manager overlay open")
	var mcur: Dictionary = wiki.screen.current()
	_check(str(mcur.get("page", "")) == WikiModel.MANAGER and str(mcur.get("id", "")) == new_mgr,
		"reloaded manager overlay page")
	var mdata: Variant = wiki.screen.page_data
	_check(_contains_ci(mdata, _club_name(club_a)), "reloaded manager page shows club_a")
	_check(_contains_ci(mdata, "career"), "reloaded manager page career")
	wiki.close()
	await _god_frames(1)
	_check(not wiki.is_open(), "reloaded manager overlay closes")

	league._on_entity_requested(WikiModel.PLAYER, acad_pid)
	await _god_frames(1)
	_check(not _contains_exact(wiki.screen.page_data, "promote:" + acad_pid),
		"reloaded player page hides promote")
	wiki.close()
	await _god_frames(1)
	league._on_entity_requested(WikiModel.TEAM, ffp_club)
	await _god_frames(1)
	_check(not _contains_exact(wiki.screen.page_data, "ffp_clear:" + ffp_club),
		"reloaded team page hides ffp clear")
	wiki.close()
	await _god_frames(1)

	_check(_click("nav:interest"), "reloaded interest view")
	_check(screen.mode == LeagueScreen.MODE_INTEREST, "reloaded interest mode")
	_check(_contains_ci(screen.current_view(), _club_name(club_1)), "reloaded interest view shows club_1")
	_check(_click("nav:player_interest"), "reloaded player interest view")
	_check(screen.mode == LeagueScreen.MODE_PLAYER_INTEREST, "reloaded player interest mode")
	var p1_name := str(PLDatabase.row("SELECT name FROM player WHERE id = ?;", [p1]).get("name", ""))
	_check(_contains_ci(screen.current_view(), p1_name), "reloaded player interest view shows p1")

	_check(_click("nav:fixtures"), "reloaded hub before filter")
	_check(_click(LeagueHubFilters.INTEREST_CHIP), "reloaded interest chip")
	var view: Dictionary = screen.current_view()
	var plan: Array = view.get("plan", [])
	var fl: Dictionary = LeagueHubFilters.flags(view, plan)
	_check(bool(fl.get("interest", false)), "reloaded interest filter flag")
	var shown: Array = LeagueHubFilters.shown(plan, fl)
	_check(not shown.is_empty(), "reloaded filtered hub shows club_1 fixtures")
	for fx in shown:
		var row: Dictionary = fx
		_check(str(row.get("home_club_id", "")) == club_1 or str(row.get("away_club_id", "")) == club_1,
			"reloaded filtered hub row scoped to club_1")
	_check(not _contains_ci(shown, club_2), "reloaded filtered hub excludes club_2")

	var c_scan := MarketConstraints.scan("world")
	_check(bool(c_scan.get("ok", false)), "market constraints zero breaches %s" % str(c_scan.get("breaches", [])))
	_check(bool(JobsConstraints.scan("world").get("ok", false)), "jobs constraints zero breaches")
	_check(bool(InterestConstraints.scan("interest").get("ok", false)), "interest constraints zero breaches")
	_check(bool(PlayerInterestConstraints.scan("player_interest").get("ok", false)),
		"player interest constraints zero breaches")
	_check(not wiki.is_open(), "no overlay open at end")
	_check(not screen.market_confirm.is_open(), "no market confirm open at end")
	_check(not screen.input.watch_confirm.is_open(), "no watch confirm open at end")
