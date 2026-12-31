class_name SeasonMidseasonTables
extends RefCounted


const FIELDS := ["played", "won", "drawn", "lost", "gf", "ga", "points",
	"home_played", "home_won", "home_drawn", "home_lost", "home_gf", "home_ga",
	"away_played", "away_won", "away_drawn", "away_lost", "away_gf", "away_ga"]

var rows := {}
var meta := {}
var season_index := 0


func _init(index: int = 0) -> void:
	season_index = index


func _row_for(club_id: String, competition_id: String, key: String) -> PackedInt32Array:
	var row_v: Variant = rows.get(key)
	if row_v is PackedInt32Array:
		return row_v
	var fresh := PackedInt32Array()
	fresh.resize(FIELDS.size())
	rows[key] = fresh
	meta[key] = [club_id, competition_id]
	return fresh


func add_match(home_id: String, away_id: String, cid: String, home_goals: int,
		away_goals: int, win_pts: int, draw_pts: int) -> void:
	var hkey := home_id + "|" + cid
	var akey := away_id + "|" + cid
	var home := _row_for(home_id, cid, hkey)
	var away := _row_for(away_id, cid, akey)
	home[0] += 1
	home[4] += home_goals
	home[5] += away_goals
	home[7] += 1
	home[11] += home_goals
	home[12] += away_goals
	away[0] += 1
	away[4] += away_goals
	away[5] += home_goals
	away[13] += 1
	away[17] += away_goals
	away[18] += home_goals
	if home_goals > away_goals:
		home[1] += 1
		home[8] += 1
		home[6] += win_pts
		away[3] += 1
		away[16] += 1
	elif home_goals == away_goals:
		home[2] += 1
		home[9] += 1
		home[6] += draw_pts
		away[2] += 1
		away[15] += 1
		away[6] += draw_pts
	else:
		away[1] += 1
		away[14] += 1
		away[6] += win_pts
		home[3] += 1
		home[10] += 1
	rows[hkey] = home
	rows[akey] = away


func add_side(club_id: String, competition_id: String, goals_for: int,
		goals_against: int, win_pts: int, draw_pts: int, side: String) -> void:
	var key := club_id + "|" + competition_id
	var row := _row_for(club_id, competition_id, key)
	row[0] += 1
	row[4] += goals_for
	row[5] += goals_against
	if goals_for > goals_against:
		row[1] += 1
		row[6] += win_pts
	elif goals_for == goals_against:
		row[2] += 1
		row[6] += draw_pts
	else:
		row[3] += 1
	if side != "":
		var p := 7 if side == "home" else 13
		row[p] += 1
		row[p + 4] += goals_for
		row[p + 5] += goals_against
		if goals_for > goals_against:
			row[p + 1] += 1
		elif goals_for == goals_against:
			row[p + 2] += 1
		else:
			row[p + 3] += 1
	rows[key] = row


func apply_locks(save: LeagueSave) -> void:
	if save == null:
		return
	_add_deltas(save.meta.get("slg_split_lock", "{}"), "GSL")
	for key in save.meta.keys():
		if str(key).begins_with("split_lock_"):
			_add_deltas(save.meta[key], "")


func _add_deltas(raw: Variant, fixed_cid: String) -> void:
	if str(raw) == "":
		return
	var parsed: Variant = JSON.parse_string(str(raw))
	if not (parsed is Dictionary):
		return
	var cid := fixed_cid if fixed_cid != "" else str((parsed as Dictionary).get("competition_id", ""))
	var deltas: Variant = (parsed as Dictionary).get("pts_delta", {})
	if not (deltas is Dictionary):
		return
	for club_id in (deltas as Dictionary).keys():
		var key := "%s|%s" % [str(club_id), cid]
		var row_v: Variant = rows.get(key)
		if row_v is PackedInt32Array:
			var row: PackedInt32Array = row_v
			row[6] += int((deltas as Dictionary)[club_id])
			rows[key] = row


func subtract_points(key: String, points: int) -> void:
	var row_v: Variant = rows.get(key)
	if not (row_v is PackedInt32Array):
		return
	var row: PackedInt32Array = row_v
	row[6] -= points
	rows[key] = row


func rows_for(keys: Array, erase_rows: bool = false) -> Array:
	var out: Array = []
	for key in keys:
		var entry: Array = meta[key]
		var arr: PackedInt32Array = rows[key]
		var row := {"club": str(entry[0]), "comp": str(entry[1]), "season": season_index}
		for i in range(FIELDS.size()):
			row[FIELDS[i]] = arr[i]
		out.append(row)
		if erase_rows:
			rows.erase(key)
			meta.erase(key)
	return out


func clear() -> void:
	rows.clear()
	meta.clear()
