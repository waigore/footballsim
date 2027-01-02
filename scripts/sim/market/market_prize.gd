class_name MarketPrize
extends RefCounted


const LEAGUE := "league"
const CUP := "cup"
const SUPERCUP := "supercup"
const UEFA := "uefa"
const CONMEBOL := "conmebol"


static func rules() -> Dictionary:
	return MarketRules.section("prize")


static func league_prize(competition_id: String, place: int, clubs: int) -> int:
	if place <= 0 or clubs <= 0:
		return 0
	var data := rules()
	var pools: Dictionary = data.get("pool", {})
	var total := float(pools.get(competition_id, data.get("default_pool", 0)))
	return int(round(total * _curve(place, clubs)))


static func cup_pool(competition_id: String, shape: String) -> int:
	var data := rules()
	if shape == SUPERCUP:
		var supers: Dictionary = data.get("supercup", {})
		return int(supers.get(competition_id, data.get("supercup_default", 0)))
	var cups: Dictionary = data.get("cup", {})
	return int(cups.get(competition_id, data.get("cup_default", 0)))


static func cup_champion(competition_id: String, shape: String) -> int:
	var data := rules()
	var key := "supercup_round_weight" if shape == SUPERCUP else "cup_round_weight"
	var weight := float(data.get(key, 0.4))
	return int(round(float(cup_pool(competition_id, shape)) * weight))


static func cup_round_pot(competition_id: String, shape: String, round_index: int,
		rounds: int) -> int:
	if round_index < 0 or rounds <= 0:
		return 0
	var data := rules()
	var key := "supercup_round_weight" if shape == SUPERCUP else "cup_round_weight"
	var weight := float(data.get(key, 0.4))
	var spread := 0.0
	for i in range(rounds):
		spread += pow(1.0 - weight, float(i))
	var strength := pow(1.0 - weight, float(rounds - 1 - round_index))
	var open_pool := float(cup_pool(competition_id, shape)) * (1.0 - weight)
	return int(round(open_pool * strength / spread))


static func uefa_rule(competition_id: String) -> Dictionary:
	var data: Variant = rules().get("uefa", {})
	if not data is Dictionary:
		return {}
	var row: Variant = (data as Dictionary).get(competition_id, {})
	return row if row is Dictionary else {}


static func uefa_place(competition_id: String, place: int, clubs: int) -> int:
	var rule := uefa_rule(competition_id)
	if rule.is_empty() or place <= 0 or clubs <= 0:
		return 0
	return int(round(float(rule.get("place_pool", 0)) * _curve(place, clubs)))


static func uefa_win(competition_id: String) -> int:
	return int(uefa_rule(competition_id).get("win_bonus", 0))


static func uefa_round_pot(competition_id: String, round_id: String) -> int:
	var table: Dictionary = uefa_rule(competition_id).get("knockout", {})
	return int(table.get(round_id, 0))


static func conmebol_rule(competition_id: String) -> Dictionary:
	var data: Variant = rules().get(CONMEBOL, {})
	if not data is Dictionary:
		return {}
	var row: Variant = (data as Dictionary).get(competition_id, {})
	return row if row is Dictionary else {}


static func conmebol_group_participation(competition_id: String) -> int:
	return int(conmebol_rule(competition_id).get("group_participation", 0))


static func conmebol_win(competition_id: String) -> int:
	return int(conmebol_rule(competition_id).get("win_bonus", 0))


static func conmebol_round_pot(competition_id: String, round_id: String) -> int:
	var table: Dictionary = conmebol_rule(competition_id).get("knockout", {})
	return int(table.get(round_id, 0))


static func conmebol_champion(competition_id: String) -> int:
	return int(conmebol_rule(competition_id).get("champion", 0))


static func share(pot: int, participants: int) -> int:
	if pot <= 0 or participants <= 0:
		return 0
	return int(round(float(pot) / float(participants)))


static func tag(competition_id: String, where: String) -> String:
	return "%s:%s" % [competition_id, where]


static var defer_payments := false
static var deferred: Array = []


static func begin_defer() -> void:
	defer_payments = true
	deferred.clear()


static func end_defer() -> void:
	defer_payments = false
	deferred.clear()


static func take_deferred() -> Array:
	var out: Array = deferred.duplicate(true)
	deferred.clear()
	return out


static func paid(club_id: String, counterparty: String, season_index: int) -> bool:
	if club_id == "" or counterparty == "":
		return false
	return not PLDatabase.row(
		"SELECT id FROM club_ledger WHERE club_id = ? AND kind = ? AND counterparty = ? "
		+ "AND season_index = ? LIMIT 1;",
		[club_id, MarketFinance.KIND_PRIZE, counterparty, season_index]).is_empty()


static func pay(club_id: String, date: String, amount: int, counterparty: String,
		season_index: int) -> bool:
	if amount <= 0 or club_id == "":
		return false
	if _fast_only_club(club_id):
		return false
	if defer_payments:
		deferred.append({"club": club_id, "date": date, "amount": amount,
			"counterparty": counterparty, "season": season_index})
		return true
	if paid(club_id, counterparty, season_index):
		return false
	return MarketFinance.post_in_season(club_id, date, season_index, MarketFinance.KIND_PRIZE,
		amount, counterparty)


static func season_index(competition_id: String = "") -> int:
	var save: LeagueSave = LeagueSave.current
	if save == null:
		return 0
	if competition_id != "":
		return LeagueCycles.index_for(save, competition_id)
	return save.season_index()


static func financially_active(club_id: String) -> bool:
	return not _fast_only_club(club_id)


static func _fast_only_club(club_id: String) -> bool:
	var save: LeagueSave = LeagueSave.current
	if save == null or not PLDatabase.table_exists("club_finance"):
		return false
	var comp := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ? LIMIT 1;", [club_id])
		.get("competition_id", ""))
	if comp == "" or not save.fast_competition_ids().has(comp):
		return false
	return PLDatabase.row(
		"SELECT 1 AS n FROM club_finance WHERE club_id = ? LIMIT 1;", [club_id]).is_empty()


static func _curve(place: int, clubs: int) -> float:
	var rank := float(clampi(place, 1, clubs))
	return 0.5 + 0.5 * ((float(clubs) - rank + 1.0) / float(clubs))
