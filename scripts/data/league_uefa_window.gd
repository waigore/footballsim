class_name LeagueUefaWindow
extends RefCounted


const WINDOW := 4


static func _club_window(season_index: int) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT season_index, club_id, total FROM uefa_club_coefficient "
			+ "WHERE season_index BETWEEN ? AND ?;", [season_index - WINDOW, season_index]):
		var at := int(row["season_index"])
		var bucket: Array = out.get(at, [])
		bucket.append(row)
		out[at] = bucket
	return out


static func club_five_year(save: LeagueSave, season_index: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	var out: Dictionary = {}
	var by_season := _club_window(season_index)
	for offset in range(WINDOW + 1):
		for row in (by_season.get(season_index - offset, []) as Array):
			var club_id := str(row["club_id"])
			out[club_id] = snappedf(float(out.get(club_id, 0.0)) + float(row["total"]), 0.001)
	for row in PLDatabase.rows(
			"SELECT club_id, coefficient FROM uefa_club_prior "
			+ "WHERE season_index BETWEEN ? AND ?;",
			[season_index - WINDOW, mini(season_index, -1)]):
		var club_id := str(row["club_id"])
		out[club_id] = snappedf(float(out.get(club_id, 0.0)) + float(row["coefficient"]), 0.001)
	return out
