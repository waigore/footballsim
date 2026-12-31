class_name SeasonMidseasonFormStore
extends RefCounted


var season_index := 0
var persistent := false
var plain_insert := false
var clubs: Dictionary = {}
var forms: Dictionary = {}
var form_order: Array = []
var form_order_pos := 0


func _init(index: int = 0, persistent_mode: bool = false, legacy: Dictionary = {},
		plain_forms: bool = false) -> void:
	season_index = index
	persistent = persistent_mode
	plain_insert = plain_forms
	forms = legacy


func add(player_id: String, fixture_id: String, kickoff: String, rating: float,
		goals: int, assists: int, result: String) -> void:
	var row: Array = [player_id, fixture_id, kickoff, season_index, rating, goals, assists,
		result]
	var list: Array
	if forms.has(player_id):
		list = forms[player_id]
	else:
		list = []
		forms[player_id] = list
	var count := list.size()
	if count == 0:
		list.append(row)
		return
	if _after(row, list[count - 1]):
		if count < PlayerForm.LIMIT:
			list.append(row)
		else:
			list.remove_at(0)
			list.append(row)
		return
	var pos := count
	while pos > 0 and not _after(row, list[pos - 1]):
		pos -= 1
	if pos == 0 and count >= PlayerForm.LIMIT:
		return
	list.insert(pos, row)
	if list.size() > PlayerForm.LIMIT:
		list.remove_at(0)


func add_team(club_id: String, ids: PackedStringArray, defs: PackedByteArray,
		fixture_id: String, kickoff: String, result: String, clean: bool,
		goals: PackedInt32Array, goal_touch: Array,
		assists: PackedInt32Array, assist_touch: Array, day: int = -1) -> void:
	if not persistent:
		return
	var line: Dictionary
	if clubs.has(club_id):
		line = clubs[club_id]
	else:
		line = {"ids": ids, "defs": defs, "matches": []}
		clubs[club_id] = line
	if day < 0:
		day = FixtureCalendar.days_from(kickoff)
	var matches: Array = line["matches"]
	if matches.size() >= PlayerForm.LIMIT:
		var oldest: Array = matches[0]
		if day < int(oldest[2]) \
				or (day == int(oldest[2]) and fixture_id <= str(oldest[0])):
			return
	var entry: Array = [fixture_id, kickoff, day, result, clean,
		_pairs(goals, goal_touch), _pairs(assists, assist_touch)]
	var pos := matches.size()
	while pos > 0:
		var prev: Array = matches[pos - 1]
		var prev_day := int(prev[2])
		if prev_day < day or (prev_day == day and str(prev[0]) <= fixture_id):
			break
		pos -= 1
	matches.insert(pos, entry)
	if matches.size() > PlayerForm.LIMIT:
		matches.remove_at(0)


static func _pairs(buffer: PackedInt32Array, touched: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for raw in touched:
		var index := int(raw)
		out.append(index)
		out.append(int(buffer[index]))
	return out


static func _after(a: Array, b: Array) -> bool:
	if a[2] != b[2]:
		return a[2] > b[2]
	return a[1] > b[1]


func flush(limit: int = 0) -> int:
	if persistent:
		if clubs.is_empty():
			return 0
		var out: Array = []
		for club_id in clubs.keys():
			var line: Dictionary = clubs[club_id]
			var ids: PackedStringArray = line["ids"]
			var defs: PackedByteArray = line["defs"]
			var count := ids.size()
			for raw in (line["matches"] as Array):
				var entry: Array = raw
				var fixture_id := str(entry[0])
				var kickoff := str(entry[1])
				var result := str(entry[3])
				var bonus := 0.0
				if result == PlayerForm.RESULT_WIN:
					bonus = PlayerForm.WIN
				elif result == PlayerForm.RESULT_LOSS:
					bonus = PlayerForm.LOSS
				var clean := bool(entry[4])
				var goal_list := PackedInt32Array()
				goal_list.resize(count)
				var goal_pairs: PackedInt32Array = entry[5]
				for k in range(0, goal_pairs.size(), 2):
					goal_list[int(goal_pairs[k])] = int(goal_pairs[k + 1])
				var assist_list := PackedInt32Array()
				assist_list.resize(count)
				var assist_pairs: PackedInt32Array = entry[6]
				for k in range(0, assist_pairs.size(), 2):
					assist_list[int(assist_pairs[k])] = int(assist_pairs[k + 1])
				for i in range(count):
					if ids[i] == "":
						continue
					var goals := int(goal_list[i])
					var assists := int(assist_list[i])
					var rating: float = PlayerForm.BASE + PlayerForm.GOAL * float(goals) \
						+ PlayerForm.ASSIST * float(assists) + bonus
					if clean and defs[i] == 1:
						rating += PlayerForm.CLEAN_SHEET
					out.append([ids[i], fixture_id, kickoff, season_index,
						clampf(rating, PlayerForm.FLOOR, PlayerForm.CEILING), goals, assists,
						result])
			clubs.erase(club_id)
			if limit > 0 and out.size() >= limit:
				break
		if out.is_empty():
			return 0
		SeasonMidseasonWrite.forms(out, plain_insert)
		return out.size()
	var out2: Array = []
	if form_order_pos >= form_order.size():
		form_order = forms.keys()
		form_order.sort()
		form_order_pos = 0
	while form_order_pos < form_order.size() and (limit <= 0 or out2.size() < limit):
		var player_id := str(form_order[form_order_pos])
		var list: Array = forms.get(player_id, [])
		while not list.is_empty() and (limit <= 0 or out2.size() < limit):
			out2.append(list.pop_back())
		if not list.is_empty():
			break
		forms.erase(player_id)
		form_order_pos += 1
	if out2.is_empty():
		return 0
	SeasonMidseasonWrite.forms(out2, plain_insert)
	return out2.size()


func clear() -> void:
	clubs.clear()
	forms.clear()
	form_order.clear()
	form_order_pos = 0
