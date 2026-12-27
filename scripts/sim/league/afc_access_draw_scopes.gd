class_name AfcAccessDrawScopes
extends RefCounted


static func zones(ctx: Dictionary) -> Array:
	var found: Array = []
	var zones := AfcAccessReads.zone_map()
	for fx in AfcAccessConstraints.fixtures(ctx):
		var cid := str(fx["competition_id"])
		if not (AfcAccessConstraints.LOCAL_STAGES.get(cid, []) as Array).has(
				str(fx["stage"])):
			continue
		var home := _zone(zones, fx["home_country"])
		var away := _zone(zones, fx["away_country"])
		if home == "" or home != away:
			found.append(_breach(AfcAccessConstraints.ID_ZONES,
				"%s %s pairs %s (%s) with %s (%s)"
				% [cid, str(fx["stage"]), str(fx["home"]), home,
					str(fx["away"]), away]))
	for row in AfcAccessConstraints.groups(ctx):
		var letter_zone := LeagueAfcGroups.zone_of_group(str(row["group_id"]))
		if letter_zone != _zone(zones, row["country"]):
			found.append(_breach(AfcAccessConstraints.ID_ZONES,
				"ACL2 group %s (%s) holds %s"
				% [str(row["group_id"]), letter_zone, str(row["club_id"])]))
	return found


static func finals(ctx: Dictionary) -> Array:
	var found: Array = []
	var zones := AfcAccessReads.zone_map()
	for fx in AfcAccessConstraints.fixtures(ctx):
		var cid := str(fx["competition_id"])
		if str(AfcAccessConstraints.CROSS_STAGES.get(cid, "")) != str(fx["stage"]):
			continue
		var home := _zone(zones, fx["home_country"])
		var away := _zone(zones, fx["away_country"])
		if home == "" or away == "" or home == away:
			found.append(_breach(AfcAccessConstraints.ID_FINALS,
				"%s %s is %s v %s, not East v West"
				% [cid, str(fx["stage"]), home, away]))
	return found


static func new_zealand(ctx: Dictionary) -> Array:
	var found: Array = []
	for row in AfcAccessConstraints.members(ctx):
		if str(row["country"]) == AfcAccessReads.INELIGIBLE:
			found.append(_breach(AfcAccessConstraints.ID_NEW_ZEALAND,
				"%s enters %s %s from New Zealand"
				% [str(row["member_id"]), str(row["competition_id"]), str(row["role"])]))
	for fx in AfcAccessConstraints.fixtures(ctx):
		for side in ["home", "away"]:
			if str(fx[side + "_country"]) == AfcAccessReads.INELIGIBLE:
				found.append(_breach(AfcAccessConstraints.ID_NEW_ZEALAND,
					"%s plays %s %s from New Zealand"
					% [str(fx[side]), str(fx["competition_id"]), str(fx["stage"])]))
	var holders: Dictionary = ctx.get("holders", AfcAccessReads.holders(LeagueSave.current))
	for cid in holders.keys():
		if LeagueAfcSeeds.association_of(str(holders[cid])) \
				== AfcAccessConstraints.AUSTRALIA:
			return found
	var own: Dictionary = AfcAccessReads.access().get(AfcAccessConstraints.AUSTRALIA, {})
	for key in AfcAccessReads.KINDS.keys():
		var parts := str(key).split("|")
		var seated := 0
		for row in AfcAccessConstraints.members(ctx):
			if str(row["competition_id"]) == parts[0] and str(row["role"]) == parts[1] \
					and str(row["country"]) == AfcAccessConstraints.AUSTRALIA:
				seated += 1
		var want := int(own.get(str(AfcAccessReads.KINDS[key]), 0))
		if seated != want:
			found.append(_breach(AfcAccessConstraints.ID_NEW_ZEALAND,
				"Australia fills %d %s %s places, not %d"
				% [seated, parts[0], parts[1], want]))
	return found


static func _zone(zones: Dictionary, country: Variant) -> String:
	return str(zones.get(str(country), ""))


static func _breach(id: String, detail: String) -> Dictionary:
	return AfcAccessConstraints.breach(id, detail)
