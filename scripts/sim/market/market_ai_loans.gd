class_name MarketAiLoans
extends RefCounted


const SURPLUS := "surplus"
const NON_EU := "non_eu"


static func run_day(save: LeagueSave, day: String) -> int:
	if save == null or day == "" or not MarketLoans.available() or not MarketWindows.any_open(day):
		return 0
	var rate := MarketRules.number("pipeline", "dev_loan_rate", 0.01)
	if rate <= 0.0:
		return 0
	var seed_value := absi(int(str(save.meta.get("seed", "0"))))
	var made := 0
	for club_id in MarketTick.clubs():
		if MarketSeed.unit(seed_value, "dev_loan|%s|%s" % [day, str(club_id)], 41) >= rate:
			continue
		if bool(lend(save, day, str(club_id), seed_value).get("ok", false)):
			made += 1
	return made


static func lend(save: LeagueSave, day: String, club_id: String, seed_value: int) -> Dictionary:
	var lender := MarketDealRules.club_row(club_id)
	if lender.is_empty() or not MarketPipeline.european(str(lender.get("country", ""))):
		return {}
	var pick := candidate(club_id, str(lender.get("competition_id", "")))
	if pick.is_empty():
		return {}
	var player_id := str(pick["id"])
	var loanee := destination(club_id, int(pick["ovr"]), seed_value, day)
	if loanee == "":
		return {}
	var contract := MarketContracts.active_of_player(player_id)
	var wage := int(contract.get("wage", 0))
	if wage < MarketRules.count("deal", "wage_min", 1):
		return {}
	var share := loanee_share(club_id, loanee, wage)
	var link := ClubLinks.between(club_id, loanee)
	var linked_feeder := not link.is_empty() and str(link.get("parent_club_id", "")) == club_id
	var rationale := MarketRationale.build(MarketRationale.DEV_LOAN, loanee, player_id, day, 0,
		share, {"ask": 0, "why": str(pick["why"]),
			"parent_median": MarketLoanBack.squad_median(club_id),
			"linked_feeder": linked_feeder})
	var terms := {
		"start_date": day, "days": MarketRules.count("pipeline", "dev_loan_days", 300),
		"wage": wage, "wage_loanee": share,
		"option_kind": "none",
		"rationale": rationale,
	}
	var opened := MarketLoans.propose(save, club_id, loanee, player_id, terms, day)
	var loan_id := str(opened.get("loan", ""))
	if loan_id == "":
		return {}
	var sealed := MarketLoans.seal(loan_id, day)
	sealed["why"] = str(pick["why"])
	return sealed


static func candidate(club_id: String, competition_id: String) -> Dictionary:
	var squad := PLDatabase.rows(
		"SELECT p.id, p.ovr, p.age, p.nationality FROM player p WHERE p.club_id = ?"
		+ PlayerRoster.senior() + " AND NOT EXISTS (SELECT 1 FROM player_loan l WHERE "
		+ "l.player_id = p.id AND l.status = 'active') ORDER BY p.ovr, p.id;",
		[club_id])
	if squad.is_empty():
		return {}
	var median := int((squad[int(squad.size() / 2)] as Dictionary).get("ovr", 0))
	var gap := MarketRules.count("pipeline", "dev_loan_gap", 4)
	var max_age := MarketRules.count("pipeline", "dev_loan_max_age", 21)
	var association := MarketEligibility.association_of_club({"competition_id": competition_id})
	var non_eu: Array = []
	for row in squad:
		var age := int(row.get("age", 0))
		if age > 0 and age <= max_age and int(row.get("ovr", 0)) < median - gap:
			return {"id": str(row.get("id", "")), "ovr": int(row.get("ovr", 0)), "why": SURPLUS}
		if MarketEligibility.is_non_eu(str(row.get("nationality", "")), association,
				str(row.get("id", ""))):
			non_eu.append(row)
	var cap := MarketEligibility.non_eu_cap(association, competition_id)
	if cap < 0 or non_eu.size() <= cap:
		return {}
	var spare: Dictionary = non_eu[0]
	return {"id": str(spare.get("id", "")), "ovr": int(spare.get("ovr", 0)), "why": NON_EU}


static func destination(club_id: String, ovr: int, seed_value: int, day: String) -> String:
	for link in ClubLinks.for_club(club_id):
		if str(link.get("parent_club_id", "")) == club_id and int(link.get("max_pair_loans", 0)) > 0:
			return str(link.get("feeder_club_id", ""))
	var lender_league := str(MarketDealRules.club_row(club_id).get("competition_id", ""))
	var home := LeagueTiers.country_of(lender_league)
	var bridge: Variant = MarketRules.section("pipeline").get("bridge_leagues", [])
	var leagues: Array = []
	for competition_id in (bridge if bridge is Array else []):
		if LeagueTiers.country_of(str(competition_id)) != home \
				and MarketNeeds.tier_median(str(competition_id)) <= ovr + 2:
			leagues.append(str(competition_id))
	var options: Array = []
	for row in PLDatabase.select_in("SELECT id FROM club WHERE stub = 0 AND", "competition_id",
			leagues, " ORDER BY id"):
		options.append(str(row.get("id", "")))
	if options.is_empty():
		return ""
	return str(options[MarketSeed.mix(seed_value, "dev_loan_to|%s|%s" % [day, club_id], 42)
		% options.size()])


static func loanee_share(parent: String, loanee: String, wage: int) -> int:
	var link := ClubLinks.between(parent, loanee)
	var parent_pct := MarketRules.count("pipeline", "dev_loan_parent_pct", 50)
	if not link.is_empty() and str(link.get("parent_club_id", "")) == parent \
			and int(link.get("loan_wage_parent", 0)) > 0:
		parent_pct = int(link.get("loan_wage_parent", 0))
	return wage - int(round(float(wage) * float(clampi(parent_pct, 0, 100)) / 100.0))
