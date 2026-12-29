class_name SeasonMidseasonFormStore
extends RefCounted


var season_index := 0
var persistent := false
var clubs: Dictionary = {}
var recs: Array = []
var fx_ids := PackedStringArray()
var fx_kickoffs := PackedStringArray()
var fx_days := PackedInt32Array()
var fx_index: Dictionary = {}
var forms: Dictionary = {}
var form_order: Array = []
var form_order_pos := 0


func _init(index: int = 0, persistent_mode: bool = false, legacy: Dictionary = {}) -> void:
	season_index = index
	persistent = persistent_mode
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


func add_side(club_id: String, ids: PackedStringArray, fixture_id: String,
		kickoff: String, ratings: Array, goals: Array, assists: Array,
		result: String, chrono_mode: bool = false) -> void:
	if not persistent:
		for i in range(ids.size()):
			var pid := ids[i]
			if pid == "":
				continue
			add(pid, fixture_id, kickoff, float(ratings[i]), int(goals[i]),
				int(assists[i]), result)
		return
	var line: Dictionary
	if clubs.has(club_id):
		line = clubs[club_id]
	else:
		var base := recs.size()
		recs.resize(base + ids.size())
		for k in range(ids.size()):
			var fresh := PackedFloat64Array()
			fresh.resize(34)
			recs[base + k] = fresh
		line = {"base": base, "ids": ids}
		clubs[club_id] = line
	var base_i := int(line["base"])
	var token := int(fx_index.get(fixture_id, -1))
	var day := 0
	if token < 0:
		token = fx_ids.size()
		fx_ids.append(fixture_id)
		fx_kickoffs.append(kickoff)
		day = FixtureCalendar.days_from(kickoff)
		fx_days.append(day)
		fx_index[fixture_id] = token
	else:
		day = fx_days[token]
	var code := 0
	if result == PlayerForm.RESULT_WIN:
		code = 1
	elif result == PlayerForm.RESULT_LOSS:
		code = -1
	if chrono_mode:
		_add_chrono(base_i, ids, token, day, code, ratings, goals, assists)
		return
	_add_sorted(base_i, ids, fixture_id, token, day, code, ratings, goals, assists)


func _add_chrono(base_i: int, ids: PackedStringArray, token: int, day: int, code: int,
		ratings: Array, goals: Array, assists: Array) -> void:
	for i in range(ids.size()):
		if ids[i] == "":
			continue
		var arr: PackedFloat64Array = recs[base_i + i]
		var count := int(arr[30])
		var slot := 0
		if count < PlayerForm.LIMIT:
			slot = count
			arr[30] = float(count + 1)
		else:
			slot = int(arr[31])
			arr[31] = float((slot + 1) % PlayerForm.LIMIT)
		arr[slot] = float(token)
		arr[5 + slot] = float(day)
		arr[10 + slot] = float(ratings[i])
		arr[15 + slot] = float(goals[i])
		arr[20 + slot] = float(assists[i])
		arr[25 + slot] = float(code)
		arr[32] = float(day)
		arr[33] = float(token)


func _add_sorted(base_i: int, ids: PackedStringArray, fixture_id: String, token: int,
		day: int, code: int, ratings: Array, goals: Array, assists: Array) -> void:
	for i in range(ids.size()):
		if ids[i] == "":
			continue
		var arr: PackedFloat64Array = recs[base_i + i]
		var count := int(arr[30])
		var chrono := count == 0
		if not chrono:
			var last_day := int(arr[32])
			chrono = day > last_day or (day == last_day
				and fixture_id >= fx_ids[int(arr[33])])
		var slot := 0
		if chrono:
			if count < PlayerForm.LIMIT:
				slot = count
				arr[30] = float(count + 1)
			else:
				slot = int(arr[31])
				arr[31] = float((slot + 1) % PlayerForm.LIMIT)
			arr[32] = float(day)
			arr[33] = float(token)
		else:
			var min_slot := 0
			var min_day := int(arr[5])
			var min_id := fx_ids[int(arr[0])]
			for j in range(1, count):
				var dj := int(arr[5 + j])
				var fj := fx_ids[int(arr[j])]
				if dj < min_day or (dj == min_day and fj < min_id):
					min_slot = j
					min_day = dj
					min_id = fj
			if day < min_day or (day == min_day and fixture_id <= min_id):
				continue
			slot = min_slot
		arr[slot] = float(token)
		arr[5 + slot] = float(day)
		arr[10 + slot] = float(ratings[i])
		arr[15 + slot] = float(goals[i])
		arr[20 + slot] = float(assists[i])
		arr[25 + slot] = float(code)
		if not chrono:
			var low := 0
			var low_d := int(arr[5])
			var low_id := fx_ids[int(arr[0])]
			for j in range(1, count):
				var dj2 := int(arr[5 + j])
				var fj2 := fx_ids[int(arr[j])]
				if dj2 < low_d or (dj2 == low_d and fj2 < low_id):
					low = j
					low_d = dj2
					low_id = fj2
			arr[31] = float(low)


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
			var base := int(line["base"])
			for i in range(ids.size()):
				var rec: Variant = recs[base + i]
				if not rec is PackedFloat64Array:
					continue
				var arr: PackedFloat64Array = rec
				var count := int(arr[30])
				for slot in range(count):
					var tok := int(arr[slot])
					var rc := int(arr[25 + slot])
					var result := "D"
					if rc > 0:
						result = "W"
					elif rc < 0:
						result = "L"
					out.append([ids[i], fx_ids[tok], fx_kickoffs[tok], season_index,
						arr[10 + slot], int(arr[15 + slot]), int(arr[20 + slot]), result])
				recs[base + i] = null
			clubs.erase(club_id)
			if limit > 0 and out.size() >= limit:
				break
		if out.is_empty():
			return 0
		SeasonMidseasonWrite.forms(out)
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
	SeasonMidseasonWrite.forms(out2)
	return out2.size()


func clear() -> void:
	clubs.clear()
	recs.clear()
	fx_ids.clear()
	fx_kickoffs.clear()
	fx_days.clear()
	fx_index.clear()
	forms.clear()
	form_order.clear()
	form_order_pos = 0
