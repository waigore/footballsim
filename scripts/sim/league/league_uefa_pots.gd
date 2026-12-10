class_name LeagueUefaPots
extends RefCounted


const POTS := 4


static func ranked(save: LeagueSave, competition_id: String, season_index: int,
		clubs: Array) -> Array:
	var values := LeagueUefaCoefficients.seeding_values(save, season_index)
	var latest := LeagueUefaCoefficients.club_five_year(save, season_index)
	var title_holder := _ucl_title_holder(save, season_index)
	var out: Array = []
	for club_id in clubs:
		out.append(str(club_id))
	out.sort_custom(func(a: String, b: String) -> bool:
		if a == title_holder:
			return true
		if b == title_holder:
			return false
		var left := float(values.get(a, 0.0))
		var right := float(values.get(b, 0.0))
		if left != right:
			return left > right
		var left_latest := float(latest.get(a, 0.0))
		var right_latest := float(latest.get(b, 0.0))
		if left_latest != right_latest:
			return left_latest > right_latest
		return LeagueUefa.club_name(a) < LeagueUefa.club_name(b)
	)
	return out


static func pots(save: LeagueSave, competition_id: String, season_index: int,
		clubs: Array, count: int = POTS) -> Array:
	var order := ranked(save, competition_id, season_index, clubs)
	var out: Array = []
	var size := int(ceil(float(order.size()) / float(maxi(count, 1))))
	for index in range(count):
		var start := index * size
		if start >= order.size():
			break
		out.append(order.slice(start, mini(start + size, order.size())))
	return out


static func band(save: LeagueSave, competition_id: String, season_index: int,
		clubs: Array, club_id: String) -> int:
	var order := ranked(save, competition_id, season_index, clubs)
	var size := maxi(int(ceil(float(order.size()) / float(POTS))), 1)
	var at := order.find(club_id)
	if at < 0:
		return POTS
	return mini(at / size + 1, POTS)


static func _ucl_title_holder(save: LeagueSave, season_index: int) -> String:
	if save == null or not save.ensure_open():
		return ""
	var at := season_index - 1
	while at >= -5:
		var row := PLDatabase.row(
			"SELECT winner_club_id FROM uefa_honours WHERE season_index = ? "
			+ "AND competition_id = 'UCL';", [at])
		if not row.is_empty() and str(row.get("winner_club_id", "")) != "":
			return str(row["winner_club_id"])
		at -= 1
	return ""
