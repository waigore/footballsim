class_name MarketDealRules
extends RefCounted


const OK := "ok"
const WINDOW_CLOSED := "window_closed"
const NOT_AT_CLUB := "not_at_club"
const LIVE_DEAL := "live_deal"
const LIVE_WAR := "live_war"
const TERMS := "terms_incomplete"
const CONSENT := "refused_consent"
const NO_CASH := "no_cash"
const ARREARS := "arrears"
const WAGE_BUDGET := "wage_budget"
const FFP := "ffp"
const LIST := "list_refused"
const CLEARANCE := "no_clearance"
const BLOCKED := "god_blocked"
const ACADEMY := "academy_player"
const NAME_CLASH := "name_clash"
const ORDER := [
	"window", "club", "terms", "consent", "cash", "wage_budget", "ffp", "list",
]

static func validate(deal: Dictionary, date: String, mode: Dictionary = {}) -> Dictionary:
	if deal.is_empty():
		return fail(TERMS, "no deal")
	if MarketDealRecords.vetoed(str(deal.get("player_id", "")), str(deal.get("to_club_id", "")),
			str(deal.get("window_id", ""))):
		return fail(BLOCKED, "god blocked this buyer this window")
	if MarketDealRecords.war_blocked(str(deal.get("player_id", "")),
			str(deal.get("window_id", ""))):
		return fail(BLOCKED, "god blocked this player this window")
	for name in ORDER:
		var verdict := check(str(name), deal, date, mode)
		if not bool(verdict.get("ok", false)):
			return verdict
	return pass_with("")


static func check(name: String, deal: Dictionary, date: String, mode: Dictionary = {}) -> Dictionary:
	if bool(mode.get("sealed", false)):
		return sealed_check(name, deal, mode)
	match name:
		"window":
			return window(deal, date)
		"club":
			return club(deal, mode)
		"terms":
			return terms(deal)
		"consent":
			return consent(deal, mode)
		"cash":
			return cash(deal, mode)
		"wage_budget":
			return wage_budget(deal, mode)
		"ffp":
			return ffp(deal, mode)
		"list":
			return list_check(deal, mode)
	return pass_with("")


static func sealed_check(name: String, deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	match name:
		"window":
			return pass_with("sealed")
		"club":
			return club(deal, mode)
		"terms":
			return terms(deal)
	if str(deal.get("god", "")) == "force":
		if name == "wage_budget":
			return pass_with("wage_budget_override")
		if name == "ffp":
			return pass_with("ffp_override")
		if name == "list":
			return pass_with("arrears_override")
	return pass_with("at signing")


static func window(deal: Dictionary, date: String) -> Dictionary:
	if bool(deal.get("obligation", false)) or str(deal.get("kind", "")) == "loan_converted":
		return pass_with("obligation")
	if str(deal.get("reason", "")) == "cleared":
		return pass_with("cleared")
	var free_agent := is_free_agent(deal)
	var buyer := club_row(str(deal.get("to_club_id", "")))
	if buyer.is_empty():
		return fail(TERMS, "no buying club")
	var seller := club_row(str(deal.get("from_club_id", "")))
	var kind: String = MarketWindows.FREE_AGENT if free_agent else MarketWindows.FEE
	var verdict := MarketWindows.allows(kind, date, MarketWindows.country_of_club(buyer),
		MarketWindows.country_of_club(seller))
	if not bool(verdict.get("ok", false)):
		return fail(WINDOW_CLOSED, str(verdict.get("reason", "window_closed")))
	return pass_with(str(verdict.get("window_id", "")))


static func club(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	var player := PLDatabase.row("SELECT id, club_id, roster, name FROM player WHERE id = ?;",
		[str(deal.get("player_id", ""))])
	if player.is_empty():
		return fail(NOT_AT_CLUB, "no such player")
	if bool(mode.get("sealed", false)):
		if str(player.get("club_id", "x")) != str(deal.get("to_club_id", "")):
			return fail(NOT_AT_CLUB, "the player is not at the buying club")
		return pass_with("sealed")
	if str(player.get("roster", PlayerRoster.SENIOR)) == PlayerRoster.ACADEMY:
		return fail(ACADEMY, "an academy player cannot move on the market")
	if is_obligation(deal) or str(deal.get("kind", "")) == "loan_option":
		if str(player.get("club_id", "x")) != str(deal.get("to_club_id", "")):
			return fail(NOT_AT_CLUB, "the loanee does not hold the player")
		return pass_with("obligation")
	if str(player.get("club_id", "x")) != str(deal.get("from_club_id", "")):
		return fail(NOT_AT_CLUB, "the player is not at the selling club")
	if not MarketLoanRecords.active_for(str(deal.get("player_id", ""))).is_empty():
		return fail(NOT_AT_CLUB, "the player is out on loan")
	var live := MarketDealRecords.live_for(str(deal.get("player_id", "")),
		str(deal.get("id", "")))
	if not live.is_empty():
		return fail(LIVE_DEAL, str(live.get("id", "")))
	var war := MarketWars.live_for(str(deal.get("player_id", "")))
	if not war.is_empty() and str(war.get("id", "")) != str(deal.get("war_id", "")):
		return fail(LIVE_WAR, str(war.get("id", "")))
	if JobPeople.clashes(str(player.get("name", "")),
			JobPeople.club_names(str(deal.get("to_club_id", "")), true)):
		return fail(NAME_CLASH, "shares the manager's name")
	return pass_with("")


static func terms(deal: Dictionary) -> Dictionary:
	var to_club := str(deal.get("to_club_id", ""))
	if to_club == "" or to_club == str(deal.get("from_club_id", "")):
		return fail(TERMS, "no move")
	var fee := int(deal.get("fee", 0))
	var wage := int(deal.get("wage", 0))
	var years := int(deal.get("years", 0))
	if fee < MarketRules.count("deal", "fee_min", 0):
		return fail(TERMS, "the fee is below the floor")
	if wage < MarketRules.count("deal", "wage_min", 1):
		return fail(TERMS, "the wage is missing")
	if years < MarketRules.count("deal", "years_min", 1) \
			or years > MarketRules.count("deal", "years_max", 5):
		return fail(TERMS, "the term is off its band")
	return pass_with("")


static func consent(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	if bool(mode.get("force", false)) or is_obligation(deal):
		return pass_with("forced")
	if MarketAttribution.clause_met(str(deal.get("player_id", "")), int(deal.get("fee", 0))):
		return pass_with("release_clause")
	var current := int(MarketDealRecords.active_contract(str(deal.get("player_id", ""))).get(
		"wage", 0))
	if current > 0 and int(deal.get("wage", 0)) < current:
		return fail(CONSENT, "the wage is below his contract")
	return pass_with("")


static func cash(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	if bool(mode.get("force", false)) or is_obligation(deal):
		return pass_with("forced")
	var buyer := str(deal.get("to_club_id", ""))
	var needed := MarketAttribution.buyer_cost(deal)
	if needed <= 0:
		return pass_with("")
	if not MarketFinance.can_afford(buyer, needed):
		return fail(NO_CASH, "the buying club cannot afford the deal")
	return pass_with("")


static func wage_budget(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	if bool(mode.get("force", false)) or str(deal.get("god", "")) == "force":
		return pass_with("wage_budget_override")
	if bool(mode.get("completeness", false)):
		return pass_with("completeness")
	if is_obligation(deal):
		return pass_with("obligation")
	if not wage_fits(deal):
		var room := wage_headroom(str(deal.get("to_club_id", "")),
			str(deal.get("player_id", "")))
		return fail(WAGE_BUDGET, "the wage bill would pass the budget by %s"
			% MarketWages.money(int(deal.get("wage", 0)) * 52 - room))
	return pass_with("")


static func wage_fits(deal: Dictionary) -> bool:
	var room := wage_headroom(str(deal.get("to_club_id", "")), str(deal.get("player_id", "")))
	if room < 0:
		return true
	return int(deal.get("wage", 0)) * 52 <= room


static func wage_headroom(club_id: String, player_id: String = "") -> int:
	var ceiling := MarketFinance.wage_budget(club_id)
	if ceiling <= 0:
		return -1
	var bill := MarketFinance.annual_wages(club_id)
	var held: Dictionary = {}
	if player_id != "":
		held = MarketDealRecords.active_contract(player_id)
	if not held.is_empty() and str(held.get("club_id", "")) == club_id:
		bill -= int(held.get("wage", 0)) * 52
	return maxi(ceiling - bill, 0)


static func ffp(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	if bool(mode.get("force", false)):
		return pass_with("ffp_override")
	if is_obligation(deal):
		return pass_with("obligation_breach")
	var verdict := MarketFFPCommit.check_at_commit(deal, mode)
	if not bool(verdict.get("ok", false)):
		return fail(FFP, str(verdict.get("note", "the deal breaches the club's headroom")))
	return pass_with("")


static func is_obligation(deal: Dictionary) -> bool:
	return bool(deal.get("obligation", false)) \
		or str(deal.get("kind", "")) == "loan_converted"


static func list_check(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	if str(mode.get("list", "")) == "refuse":
		return fail(LIST, "the squad list refuses the registration")
	if bool(mode.get("allow_all_list", false)):
		return pass_with("")
	if bool(mode.get("force", false)):
		return pass_with("forced")
	var verdict := list_verdict(deal, mode)
	if not bool(verdict.get("ok", true)) and not bool(verdict.get("registration", false)):
		return verdict
	return pass_with("")


static func list_verdict(deal: Dictionary, mode: Dictionary = {}) -> Dictionary:
	var buyer := str(deal.get("to_club_id", ""))
	var player := str(deal.get("player_id", ""))
	var registration := ""
	for competition_id in SquadList.entries(buyer):
		var checked := SquadListEligibility.verdict(buyer, str(competition_id), player)
		if not bool(checked.get("ok", true)):
			registration = str(checked.get("code", LIST))
	var domestic := str(club_row(buyer).get("competition_id", ""))
	if domestic != "" and player != "":
		var listed := MarketRegistrationGate.admit(player, buyer, domestic,
			bool(mode.get("completeness", false)))
		if not bool(listed.get("ok", false)):
			var code := str(listed.get("code", LIST))
			if code == ARREARS:
				return fail(ARREARS, "the club is in arrears and cannot register him")
			registration = code
	if registration != "":
		return {"ok": false, "code": registration, "registration": true,
			"detail": "not registered: %s" % registration}
	return pass_with("")


static func is_free_agent(deal: Dictionary) -> bool:
	if str(deal.get("from_club_id", "")) == "":
		return true
	if int(deal.get("fee", 0)) > 0:
		return false
	return MarketDealRecords.active_contract(str(deal.get("player_id", ""))).is_empty()


static func club_row(club_id: String) -> Dictionary:
	if club_id == "":
		return {}
	return PLRepository.shared().club_row(club_id)


static func pass_with(note: String) -> Dictionary:
	return {"ok": true, "code": OK, "detail": note}


static func fail(code: String, detail: String) -> Dictionary:
	return {"ok": false, "code": code, "detail": detail}
