class_name LeagueAfcHolders
extends RefCounted


static func seat(lists: Dictionary, reserves: Dictionary, holders: Dictionary) -> void:
	var elite := str(holders.get(LeagueAfc.ELITE, ""))
	if elite != "":
		place(lists, reserves, elite, "LS")
	var two := str(holders.get(LeagueAfc.TWO, ""))
	if two != "" and two != elite and kind_of(lists, two) != "LS":
		place(lists, reserves, two, "PS")


static func kind_of(lists: Dictionary, club: String) -> String:
	for iso in lists.keys():
		var at := (lists[iso] as Array).find(club)
		if at >= 0:
			var slots := LeagueAfcEntries.kinds(str(iso))
			return str(slots[at]) if at < slots.size() else ""
	return ""


static func place(lists: Dictionary, reserves: Dictionary, club: String, kind: String) -> void:
	var own := LeagueAfcSeeds.association_of(club)
	var first := LeagueAfcEntries.kinds(own).find(kind)
	if first >= 0 and lists.has(own):
		_move_up(lists[own], LeagueAfcEntries.kinds(own).size(), club, first)
		return
	var lender := lender_for(own, kind)
	if lender == "" or not lists.has(lender):
		return
	_borrow(lists, reserves, own, lender, club, kind)


static func lender_for(own: String, kind: String) -> String:
	var zone := LeagueAfcSeeds.zone_of_association(own)
	if zone == "":
		return ""
	var best := ""
	for iso in LeagueAfcEntries.associations():
		var code := str(iso)
		if LeagueAfcSeeds.zone_of_association(code) != zone:
			continue
		if int(LeagueAfcEntries.counts(code)[kind]) > 0:
			best = code
	return best


static func _move_up(list: Array, size: int, club: String, first: int) -> void:
	var was := list.find(club)
	if was >= 0:
		list.remove_at(was)
	list.insert(mini(first, list.size()), club)
	while list.size() > size:
		list.pop_back()


static func _borrow(lists: Dictionary, reserves: Dictionary, own: String, lender: String,
		club: String, kind: String) -> void:
	var list: Array = lists[lender]
	var slots := LeagueAfcEntries.kinds(lender)
	var last := slots.rfind(kind)
	if last < 0 or last >= list.size():
		return
	var vacated := false
	if lists.has(own):
		var was := (lists[own] as Array).find(club)
		if was >= 0:
			(lists[own] as Array).remove_at(was)
			vacated = true
	var displaced := str(list[last])
	list[last] = club
	var dropped := displaced
	var gs := slots.find("GS")
	if gs > last and gs < list.size():
		dropped = str(list[gs])
		list[gs] = displaced
	if not vacated:
		return
	var spare: Array = reserves.get(own, [])
	(lists[own] as Array).append(str(spare.pop_front()) if not spare.is_empty() else dropped)
