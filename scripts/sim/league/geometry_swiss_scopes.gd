class_name GeometrySwissScopes
extends RefCounted


static func breaches() -> Array:
	var found: Array = []
	found.append_array(_club_breaches())
	found.append_array(_cup_breaches())
	found.append_array(_entries_breaches())
	found.append_array(_trophy_breaches())
	return found


static func split_breaches() -> Array:
	return GeometrySplitBandScopes.two_band_breaches({"cid": "SSL", "after": TwoBandSplit.AFTER,
		"pre": TwoBandSplit.PRE, "band": TwoBandSplit.HALF, "rounds": TwoBandSplit.ROUNDS,
		"legs": 1, "name": "Swiss Super League",
		"labels": ["Championship Group", "Relegation Group"], "lock": TwoBandSplit.locked})


static func _club_breaches() -> Array:
	var found: Array = []
	var lie := PLDatabase.rows(
		"SELECT id, competition_id, stub FROM club WHERE country = 'LIE' ORDER BY id;")
	if lie.size() != 1:
		found.append(_breach("%d LIE clubs exist, not one" % lie.size()))
		return found
	var row: Dictionary = lie[0]
	if int(row.get("stub", 0)) != 0:
		found.append(_breach("%s is a LIE stub" % str(row.get("id", ""))))
	var tier := str(row.get("competition_id", ""))
	if tier != "SSL" and tier != "SCL":
		found.append(_breach("%s sits outside the Swiss pyramid (%s)"
			% [str(row.get("id", "")), tier]))
	return found


static func _cup_breaches() -> Array:
	var rows := PLDatabase.rows(
		"SELECT m.member_id, c.country, c.stub, c.competition_id FROM competition_member m "
		+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id = 'SC' "
		+ "AND m.member_kind = 'club' AND m.role = 'R1';")
	if rows.is_empty():
		return []
	var found: Array = []
	var seen := {}
	var stubs := 0
	var league := 0
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("member_id", ""))
		if seen.has(club):
			found.append(_breach("%s enters the Swiss Cup twice" % club))
			continue
		seen[club] = true
		var country := str(row.get("country", ""))
		if country == SwissCrossBorder.CROSS:
			found.append(_breach("%s enters the Swiss Cup" % club))
			continue
		if int(row.get("stub", 0)) == 1:
			if country == SwissCrossBorder.ASSOCIATION \
					and str(row.get("competition_id", "")) == "SC":
				stubs += 1
			else:
				found.append(_breach("stub %s enters the Swiss Cup" % club))
			continue
		var tier := str(row.get("competition_id", ""))
		if country != SwissCrossBorder.ASSOCIATION or (tier != "SSL" and tier != "SCL"):
			found.append(_breach("%s is not a Swiss league club" % club))
			continue
		league += 1
	if rows.size() != 64:
		found.append(_breach("the Swiss Cup holds %d round-one entrants, not 64" % rows.size()))
	if stubs != 43:
		found.append(_breach("the Swiss Cup holds %d SUI stubs, not 43" % stubs))
	if league != 21:
		found.append(_breach("the Swiss Cup holds %d SSL/SCL SUI clubs, not 21" % league))
	return found


static func _entries_breaches() -> Array:
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return []
	var found: Array = []
	var any := false
	var lie := 0
	for cid in LeagueUefa.IDS:
		var rows := LeagueEuropeEntries.reading(save, str(cid))
		for key in rows.keys():
			any = true
			var club := str(key)
			var note: Dictionary = rows[key]
			var iso := str(note.get("association", ""))
			var assoc := LeagueUefa.association_of(club)
			if iso == "SUI" and assoc != "SUI":
				found.append(_breach("%s fills a SUI %s place but is %s"
					% [club, str(cid), assoc]))
			if assoc != SwissCrossBorder.CROSS:
				continue
			lie += 1
			if str(cid) != "UECL":
				found.append(_breach("%s fills a %s slot outside LIE's UECL place"
					% [club, str(cid)]))
			elif str(note.get("kind", "")) != "cup" \
					or str(note.get("source", "")) != "LIECHTENSTEIN CUP WINNER":
				found.append(_breach("%s lacks the LIECHTENSTEIN CUP WINNER source"
					% club))
	if any and lie != 1:
		found.append(_breach("Liechtenstein holds %d UEFA entries, not one" % lie))
	return found


static func _trophy_breaches() -> Array:
	if not PLDatabase.table_exists("job_trophy"):
		return []
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT t.club_id, c.country FROM job_trophy t JOIN club c ON c.id = t.club_id "
			+ "WHERE t.competition_id = 'SSL';"):
		if str(row.get("country", "")) == SwissCrossBorder.CROSS:
			found.append(_breach("%s is recorded as Swiss champion"
				% str(row.get("club_id", ""))))
	return found


static func _breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SWISS, detail)
