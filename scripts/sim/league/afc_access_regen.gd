class_name AfcAccessRegen
extends RefCounted


const ID := "C-AFC-06"
const HOLDER_KIND := {"ACLE": "LS", "ACL2": "PS"}


static func check(ctx: Dictionary) -> Array:
	var members: Array = ctx.get("members", [])
	var holders: Dictionary = ctx.get("holders", {})
	var found: Array = []
	found.append_array(_duplicates(members))
	found.append_array(_drops(members))
	found.append_array(_origins(members, ctx.get("authored", {}), ctx.get("active", []),
		holders))
	found.append_array(_totals(members, holders))
	found.append_array(_seated(members, holders))
	found.append_array(_world(members, holders, ctx))
	return found


static func _world(members: Array, holders: Dictionary, ctx: Dictionary) -> Array:
	if not bool(ctx.get("world", _live_world())):
		return []
	var found: Array = []
	var shipped: Dictionary = ctx.get("shipped", _shipped_lists())
	var authored: Dictionary = ctx.get("authored", {})
	var held := holders.values()
	for row in _entrants(members):
		var club := str(row["member_id"])
		var iso := str(row["country"])
		if shipped.has(iso):
			if not (shipped[iso] as Array).has(club) and not held.has(club):
				found.append(ConstraintDomain.breach(ID,
					"%s enters from %s outside its archived league table and cup winner"
					% [club, iso]))
		elif not held.has(club) and str(authored.get(club, "")) != iso:
			found.append(ConstraintDomain.breach(ID,
				"%s enters from unshipped %s outside its authored list" % [club, iso]))
	return found


static func _live_world() -> bool:
	var save := LeagueSave.current
	return save != null and save.is_world()


static func _shipped_lists() -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save == null:
		return out
	for iso in LeagueAfcEntries.NATIONS.keys():
		var code := str(iso)
		var table: Array = LeagueAfcEntries.archived(save, code)
		if table.is_empty():
			continue
		var winner := LeagueAfcEntries.cup_winner(save, code)
		if winner != "":
			table.append(winner)
		out[code] = table
	return out


static func _entrants(members: Array) -> Array:
	return members.filter(func(row: Dictionary) -> bool:
		return not str(row["role"]).begins_with("drop:"))


static func _duplicates(members: Array) -> Array:
	var found: Array = []
	var seats := {}
	for row in _entrants(members):
		var club := str(row["member_id"])
		if seats.has(club):
			found.append(ConstraintDomain.breach(ID, "%s enters both %s and %s %s"
				% [club, str(seats[club]), str(row["competition_id"]), str(row["role"])]))
		seats[club] = "%s %s" % [str(row["competition_id"]), str(row["role"])]
	return found


static func _drops(members: Array) -> Array:
	var found: Array = []
	var prelim := {}
	for row in members:
		if str(row["competition_id"]) == LeagueAfc.ELITE and str(row["role"]) == LeagueAfc.PRELIM:
			prelim[str(row["member_id"])] = true
	for row in members:
		if str(row["role"]).begins_with("drop:") and not prelim.has(str(row["member_id"])):
			found.append(ConstraintDomain.breach(ID, "%s drops into %s without an ACLE PS seat"
				% [str(row["member_id"]), str(row["competition_id"])]))
	return found


static func _origins(members: Array, authored: Dictionary, active: Array,
		holders: Dictionary) -> Array:
	var found: Array = []
	var zones := AfcAccessReads.zone_map()
	var held := holders.values()
	var affected := _affected(members, holders)
	var seen := {}
	for row in _entrants(members):
		var club := str(row["member_id"])
		var iso := str(row["country"])
		seen[club] = true
		if iso == "":
			found.append(ConstraintDomain.breach(ID, "%s has no seeded club row" % club))
		elif not zones.has(iso):
			found.append(ConstraintDomain.breach(ID, "%s enters from %s, outside the AFC"
				% [club, iso]))
		elif not active.has(iso) and not held.has(club) and str(authored.get(club, "")) != iso:
			found.append(ConstraintDomain.breach(ID, "%s is not an authored %s entrant"
				% [club, iso]))
	for club in authored.keys():
		var iso := str(authored[club])
		if not seen.has(club) and not active.has(iso) and not affected.has(iso):
			found.append(ConstraintDomain.breach(ID, "inactive %s left authored %s out"
				% [iso, str(club)]))
	return found


static func _country(members: Array, club: String) -> String:
	for row in members:
		if str(row["member_id"]) == club:
			return str(row["country"])
	return LeagueAfcSeeds.association_of(club)


static func _holds(members: Array, club: String, competition_id: String, role: String) -> bool:
	for row in members:
		if str(row["member_id"]) == club and str(row["competition_id"]) == competition_id \
				and str(row["role"]) == role:
			return true
	return false


static func shifts(members: Array, holders: Dictionary) -> Dictionary:
	var table := AfcAccessReads.access()
	var zones := AfcAccessReads.zone_map()
	var out := {}
	for cid in holders.keys():
		var club := str(holders[cid])
		var iso := _country(members, club)
		var kind := str(HOLDER_KIND.get(str(cid), ""))
		if club == "" or kind == "" or not table.has(iso):
			continue
		if str(cid) == LeagueAfc.TWO and _holds(members, club, LeagueAfc.ELITE, "LS"):
			continue
		if int((table[iso] as Dictionary).get(kind, 0)) > 0:
			continue
		var lender := ""
		for other in table.keys():
			if zones.get(str(other), "") != zones.get(iso, "") \
					or int((table[other] as Dictionary).get(kind, 0)) <= 0:
				continue
			if lender == "" or AfcAccessReads.rank_of(str(other)) > AfcAccessReads.rank_of(lender):
				lender = str(other)
		out[iso] = _widen(out.get(iso, [0, 0]), 0, 1)
		if lender != "":
			out[lender] = _widen(out.get(lender, [0, 0]), -1, 0)
	return out


static func _widen(span: Array, lo: int, hi: int) -> Array:
	return [int(span[0]) + lo, int(span[1]) + hi]


static func _affected(members: Array, holders: Dictionary) -> Dictionary:
	var out := shifts(members, holders)
	for club in holders.values():
		out[_country(members, str(club))] = true
	return out


static func _totals(members: Array, holders: Dictionary) -> Array:
	var found: Array = []
	var table := AfcAccessReads.access()
	var want := shifts(members, holders)
	var got := {}
	for row in _entrants(members):
		got[str(row["country"])] = int(got.get(str(row["country"]), 0)) + 1
	for iso in table.keys():
		var places := 0
		for kind in (table[iso] as Dictionary).keys():
			places += int((table[iso] as Dictionary)[kind])
		var span: Array = want.get(str(iso), [0, 0])
		var seated := int(got.get(str(iso), 0))
		if seated < places + int(span[0]) or seated > places + int(span[1]):
			found.append(ConstraintDomain.breach(ID, "%s enters %d clubs, its places name %d"
				% [str(iso), seated, places]))
	return found


static func _seated(members: Array, holders: Dictionary) -> Array:
	var found: Array = []
	var elite := str(holders.get(LeagueAfc.ELITE, ""))
	if elite != "" and not _holds(members, elite, LeagueAfc.ELITE, "LS"):
		found.append(ConstraintDomain.breach(ID, "ACLE holder %s has no league-stage seat"
			% elite))
	var two := str(holders.get(LeagueAfc.TWO, ""))
	if two != "" and not _holds(members, two, LeagueAfc.ELITE, "LS") \
			and not _holds(members, two, LeagueAfc.ELITE, "PS"):
		found.append(ConstraintDomain.breach(ID, "ACL2 holder %s has no ACLE seat" % two))
	return found
