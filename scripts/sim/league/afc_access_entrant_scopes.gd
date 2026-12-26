class_name AfcAccessEntrantScopes
extends RefCounted


static func entrants(ctx: Dictionary) -> Array:
	var found: Array = []
	found.append_array(_elite(ctx))
	found.append_array(_two(ctx))
	return found


static func _places(kind: String) -> Dictionary:
	var zones := AfcAccessReads.zone_map()
	var table := AfcAccessReads.access()
	var out := {LeagueAfc.WEST: 0, LeagueAfc.EAST: 0}
	for iso in table.keys():
		var zone := str(zones.get(str(iso), ""))
		if out.has(zone):
			out[zone] = int(out[zone]) + int((table[iso] as Dictionary).get(kind, 0))
	return out


static func _seated(members: Array, competition_id: String, role: String) -> Dictionary:
	var zones := AfcAccessReads.zone_map()
	var out := {LeagueAfc.WEST: 0, LeagueAfc.EAST: 0, "": 0}
	for row in members:
		if str(row["competition_id"]) != competition_id or str(row["role"]) != role:
			continue
		var zone := str(zones.get(str(row["country"]), ""))
		out[zone] = int(out[zone]) + 1
	return out


static func _compare(id: String, label: String, got: Dictionary, want: Dictionary) -> Array:
	var found: Array = []
	for zone in LeagueAfc.ZONES:
		if int(got.get(zone, 0)) != int(want.get(zone, 0)):
			found.append(_breach(id, "%s seats %d %s clubs, the access list names %d"
				% [label, int(got.get(zone, 0)), str(zone), int(want.get(zone, 0))]))
	if int(got.get("", 0)) > 0:
		found.append(_breach(id, "%s seats %d clubs from outside both zones"
			% [label, int(got[""])]))
	return found


static func _elite(ctx: Dictionary) -> Array:
	var members := AfcAccessConstraints.members(ctx)
	var found := _compare(AfcAccessConstraints.ID_ELITE, "ACLE LS",
		_seated(members, LeagueAfc.ELITE, "LS"), _places("LS"))
	found.append_array(_compare(AfcAccessConstraints.ID_ELITE, "ACLE PS",
		_seated(members, LeagueAfc.ELITE, "PS"), _places("PS")))
	var total := 0
	for row in members:
		if str(row["competition_id"]) == LeagueAfc.ELITE \
				and not str(row["role"]).begins_with("drop:"):
			total += 1
	if total != AfcAccessConstraints.ELITE_TOTAL:
		found.append(_breach(AfcAccessConstraints.ID_ELITE,
			"ACLE has %d entrants, the format names %d"
			% [total, AfcAccessConstraints.ELITE_TOTAL]))
	var games := int(LeagueAfcLeaguePhase.spec().get("matches", 8))
	for zone in LeagueAfc.ZONES:
		var played := _appearances(AfcAccessConstraints.fixtures(ctx), LeagueAfc.ELITE,
			"LS", str(zone))
		if played.is_empty():
			continue
		if played.size() != AfcAccessConstraints.ZONE_FIELD:
			found.append(_breach(AfcAccessConstraints.ID_ELITE,
				"the %s league stage holds %d clubs, not %d"
				% [str(zone), played.size(), AfcAccessConstraints.ZONE_FIELD]))
		for club in played.keys():
			if int(played[club]) != int(games):
				found.append(_breach(AfcAccessConstraints.ID_ELITE,
					"%s plays %d league-stage games, not %d"
					% [str(club), int(played[club]), int(games)]))
	return found


static func _appearances(fixtures: Array, competition_id: String, stage: String,
		zone: String) -> Dictionary:
	var zones := AfcAccessReads.zone_map()
	var out := {}
	for fx in fixtures:
		if str(fx["competition_id"]) != competition_id or str(fx["stage"]) != stage:
			continue
		for side in ["home", "away"]:
			if str(zones.get(str(fx[side + "_country"]), "")) == zone:
				out[str(fx[side])] = int(out.get(str(fx[side]), 0)) + 1
	return out


static func _two(ctx: Dictionary) -> Array:
	var members := AfcAccessConstraints.members(ctx)
	var found := _compare(AfcAccessConstraints.ID_TWO, "ACL2 GS",
		_seated(members, LeagueAfc.TWO, "GS"), _places("GS"))
	found.append_array(_compare(AfcAccessConstraints.ID_TWO, "ACL2 PS",
		_seated(members, LeagueAfc.TWO, "PS"), _places("PS2")))
	var drops := _seated(members, LeagueAfc.TWO, "drop:GS")
	var dropped := int(drops[LeagueAfc.WEST]) + int(drops[LeagueAfc.EAST]) + int(drops[""])
	var done := bool(ctx.get("prelim_done",
		LeagueAfc.stage_complete(LeagueAfc.ELITE, LeagueAfc.PRELIM)))
	if done or dropped > 0:
		var want := {LeagueAfc.WEST: AfcAccessConstraints.DROPS_PER_ZONE,
			LeagueAfc.EAST: AfcAccessConstraints.DROPS_PER_ZONE}
		found.append_array(_compare(AfcAccessConstraints.ID_TWO, "ACL2 drop:GS", drops, want))
	var total := dropped
	for row in members:
		if str(row["competition_id"]) == LeagueAfc.TWO \
				and not str(row["role"]).begins_with("drop:"):
			total += 1
	if done and total != AfcAccessConstraints.TWO_TOTAL:
		found.append(_breach(AfcAccessConstraints.ID_TWO,
			"ACL2 has %d entrants, the format names %d"
			% [total, AfcAccessConstraints.TWO_TOTAL]))
	found.append_array(_group_sizes(AfcAccessConstraints.groups(ctx)))
	return found


static func _group_sizes(groups: Array) -> Array:
	var found: Array = []
	if groups.is_empty():
		return found
	var sizes := {}
	for row in groups:
		sizes[str(row["group_id"])] = int(sizes.get(str(row["group_id"]), 0)) + 1
	var spec := LeagueAfcGroups.spec()
	if sizes.size() != int(spec.get("groups", 8)):
		found.append(_breach(AfcAccessConstraints.ID_TWO, "ACL2 drew %d groups, not %d"
			% [sizes.size(), int(spec.get("groups", 8))]))
	for group_id in sizes.keys():
		if int(sizes[group_id]) != int(spec.get("size", 4)):
			found.append(_breach(AfcAccessConstraints.ID_TWO, "ACL2 group %s holds %d clubs"
				% [str(group_id), int(sizes[group_id])]))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return AfcAccessConstraints.breach(id, detail)
