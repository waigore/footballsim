class_name MarketPurse
extends RefCounted


const TV_SHARE := "tv_share"


static func size(competition_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = ?;", [competition_id])
	return int(row.get("n", 0))


static func section() -> Dictionary:
	return MarketRules.section("prize")


static func prize(competition_id: String, place: int, clubs: int) -> int:
	if place <= 0 or clubs <= 0:
		return 0
	var pool: Dictionary = section().get("pool", {})
	var total := float(pool.get(competition_id, section().get("default_pool", 4000000)))
	var rank := float(clampi(place, 1, clubs))
	return int(round(total * (0.5 + 0.5 * ((float(clubs) - rank + 1.0) / float(clubs)))))


static func cup_pool(competition_id: String) -> int:
	var spec: Dictionary = section().get("cup", {})
	var pool: Dictionary = spec.get("pool", {})
	return int(pool.get(competition_id, spec.get("default_pool", 8000000)))


static func cup_round_pot(competition_id: String) -> int:
	var spec: Dictionary = section().get("cup", {})
	return int(round(float(cup_pool(competition_id))
		* float(spec.get("round_share", 0.12))))


static func cup_champion(competition_id: String) -> int:
	var spec: Dictionary = section().get("cup", {})
	return int(round(float(cup_pool(competition_id))
		* float(spec.get("champion_share", 0.30))))


static func uefa_base(competition_id: String) -> int:
	var table: Dictionary = section().get("uefa", {}).get("base", {})
	return int(table.get(competition_id, 0))


static func uefa_win(competition_id: String) -> int:
	var table: Dictionary = section().get("uefa", {}).get("win", {})
	return int(table.get(competition_id, 0))


static func uefa_place(competition_id: String, place: int, clubs: int) -> int:
	if place <= 0 or clubs <= 0:
		return 0
	var spec: Dictionary = section().get("uefa", {})
	var share := float(spec.get("place_share", 0.25))
	var base := float(uefa_base(competition_id)) * share
	var rank := float(clampi(place, 1, clubs))
	return int(round(base * (0.5 + 0.5 * ((float(clubs) - rank + 1.0) / float(clubs)))))


static func uefa_round_pot(competition_id: String, round_id: String) -> int:
	var spec: Dictionary = section().get("uefa", {})
	var table: Dictionary = spec.get("round_pot", {})
	return int(table.get(round_id, 0)) * maxi(uefa_base(competition_id) / 20000000, 1)


static func opening(revenue: int, competition_id: String, clubs: int) -> int:
	var share := float(MarketRules.section("finance").get("opening_cash_share", 0.15))
	var mid := (clubs + 1) / 2
	return int(round(float(revenue) * share)) + prize(competition_id, mid, clubs)


static func reputation(revenue: int, position: int, clubs: int) -> int:
	var form := 0.0
	if clubs > 0 and position > 0:
		form = 12.0 * (1.0 - float(position - 1) / float(clubs))
	return clampi(int(round(6.0 + float(revenue) / 1500000.0 + form)), 1, 99)


static func marks(count: int) -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(count):
		out.append("?")
	return out
