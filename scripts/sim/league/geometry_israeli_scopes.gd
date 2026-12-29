class_name GeometryIsraeliScopes
extends RefCounted


const IPL := "IPL"
const IL2 := "IL2"
const ISC := "ISC"
const ISSC := "ISSC"
const RANK := 18
const ACCESS := [
	["UCL", "Q2CH", "place", "1"],
	["UECL", "Q2MP", "place", "2"],
	["UECL", "Q2MP", "place", "3"],
	["UEL", "Q2", "cup", "ISC"],
]
const HOSTS := ["R1", "R32", "R16", "QF", "SF"]


static func league_breaches() -> Array:
	var found: Array = []
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, COUNT(*) AS n FROM club WHERE country = 'ISR' AND stub = 0 "
			+ "GROUP BY competition_id ORDER BY competition_id;"):
		counts[str(row.get("competition_id", ""))] = int(row.get("n", 0))
	if int(counts.get(IPL, 0)) != 14:
		found.append(_breach(SeasonGeometryConstraints.ID_MEMBERSHIP,
			"Ligat Ha'Al holds %d clubs, not 14" % int(counts.get(IPL, 0))))
	if int(counts.get(IL2, 0)) != 16:
		found.append(_breach(SeasonGeometryConstraints.ID_MEMBERSHIP,
			"Liga Leumit holds %d clubs, not 16" % int(counts.get(IL2, 0))))
	for cid in counts.keys():
		if cid != IPL and cid != IL2:
			found.append(_breach(SeasonGeometryConstraints.ID_DEEPEST,
				"%d ISR clubs sit outside the Israeli pyramid (%s)"
				% [int(counts[cid]), str(cid)]))
	var floor_places := int(LeagueRulesStore.declared(IL2).get("floor_places", 0))
	if floor_places != 2:
		found.append(_breach(SeasonGeometryConstraints.ID_DEEPEST,
			"Liga Leumit declares a closed floor of %d, not two" % floor_places))
	return found


static func pyramid_breaches() -> Array:
	var found: Array = []
	var top := LeagueRulesStore.declared(IPL)
	var bottom := LeagueRulesStore.declared(IL2)
	var down := int(top.get("relegation_places", 0))
	var up := int(bottom.get("promotion_places", 0))
	if down != 2 or up != 2:
		found.append(_breach(SeasonGeometryConstraints.ID_BALANCE,
			"IPL relegates %d and IL2 promotes %d, not two each way" % [down, up]))
	if int(top.get("relegation_playoff_places", 0)) != 0 \
			or str(bottom.get("playoff_format", "")) != "":
		found.append(_breach(SeasonGeometryConstraints.ID_BALANCE,
			"the Israeli pair declares a barrage"))
	return found


static func cup_breaches() -> Array:
	var found: Array = []
	var rows := PLDatabase.rows(
		"SELECT m.member_id, c.country, c.stub, c.competition_id FROM competition_member m "
		+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id = 'ISC' "
		+ "AND m.member_kind = 'club' AND m.role = 'R1';")
	if rows.is_empty():
		return []
	var seen := {}
	var tier_counts := {IPL: 0, IL2: 0, ISC: 0}
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("member_id", ""))
		if seen.has(club):
			found.append(_breach(SeasonGeometryConstraints.ID_CUP,
				"%s enters the Israel State Cup twice" % club))
			continue
		seen[club] = true
		if str(row.get("country", "")) != "ISR":
			found.append(_breach(SeasonGeometryConstraints.ID_CUP,
				"%s is not an ISR club in the Israel State Cup" % club))
			continue
		var tier := str(row.get("competition_id", ""))
		if int(row.get("stub", 0)) == 1:
			if tier != ISC:
				found.append(_breach(SeasonGeometryConstraints.ID_CUP,
					"stub %s outside ISC enters the Israel State Cup" % club))
				continue
			tier_counts[ISC] = int(tier_counts[ISC]) + 1
		elif tier == IPL or tier == IL2:
			tier_counts[tier] = int(tier_counts[tier]) + 1
		else:
			found.append(_breach(SeasonGeometryConstraints.ID_CUP,
				"%s is not an IPL, IL2 or ISC stub club" % club))
	if rows.size() != 64:
		found.append(_breach(SeasonGeometryConstraints.ID_CUP,
			"the Israel State Cup holds %d round-one entrants, not 64" % rows.size()))
	if int(tier_counts[IPL]) != 14 or int(tier_counts[IL2]) != 16 \
			or int(tier_counts[ISC]) != 34:
		found.append(_breach(SeasonGeometryConstraints.ID_CUP,
			"the Israel State Cup holds %d IPL, %d IL2 and %d stubs, not 14, 16 and 34"
			% [int(tier_counts[IPL]), int(tier_counts[IL2]), int(tier_counts[ISC])]))
	for raw in LeagueCup.rounds(ISC):
		var round_row: Dictionary = raw
		if int(round_row.get("legs", 1)) != 1:
			found.append(_breach(SeasonGeometryConstraints.ID_CUP,
				"Israel State Cup %s is not single leg" % str(round_row.get("id", ""))))
	found.append_array(_super_breaches())
	found.append_array(_host_breaches())
	return found


static func _super_breaches() -> Array:
	var rows := PLDatabase.rows(
		"SELECT m.member_id, c.country, c.stub FROM competition_member m "
		+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id = 'ISSC' "
		+ "AND m.member_kind = 'club' AND m.role = 'F';")
	if rows.is_empty():
		return []
	var found: Array = []
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("member_id", ""))
		if seen.has(club):
			found.append(_breach(SeasonGeometryConstraints.ID_CUP,
				"%s enters the Israel Super Cup twice" % club))
		seen[club] = true
		if str(row.get("country", "")) != "ISR" or int(row.get("stub", 0)) != 0:
			found.append(_breach(SeasonGeometryConstraints.ID_CUP,
				"%s is not an ISR league club in the Israel Super Cup" % club))
	if rows.size() != 2:
		found.append(_breach(SeasonGeometryConstraints.ID_CUP,
			"the Israel Super Cup holds %d clubs, not two" % rows.size()))
	return found


static func _host_breaches() -> Array:
	var found: Array = []
	for rid in HOSTS:
		var host := str(LeagueCup.round_rule(ISC, str(rid)).get("host", ""))
		if host != "lower":
			found.append(_breach(SeasonGeometryConstraints.ID_HOST,
				"Israel State Cup %s is marked %s, not lower" % [str(rid), host]))
	var final := LeagueCup.round_rule(ISC, "F")
	var final_host := str(final.get("host", ""))
	if final_host != "neutral":
		found.append(_breach(SeasonGeometryConstraints.ID_HOST,
			"Israel State Cup F is marked %s, not neutral" % final_host))
	if not str(final.get("venue", "")).contains("Teddy Stadium"):
		found.append(_breach(SeasonGeometryConstraints.ID_HOST,
			"Israel State Cup final left Teddy Stadium, Jerusalem"))
	var super_host := str(LeagueCup.round_rule(ISSC, "F").get("host", ""))
	if super_host != "champion":
		found.append(_breach(SeasonGeometryConstraints.ID_HOST,
			"Israel Super Cup F is marked %s, not champion" % super_host))
	return found


static func access_breaches() -> Array:
	var found := _shape_breaches()
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	if str(save.meta.get("uefa", "off")) != "on":
		return found
	var totals := {"UCL": 0, "UEL": 0, "UECL": 0}
	for cid in LeagueUefa.IDS:
		var rows := LeagueEuropeEntries.reading(save, str(cid))
		for key in rows.keys():
			var note: Dictionary = rows[key]
			if str(note.get("association", "")) != "ISR":
				continue
			totals[str(cid)] = int(totals[str(cid)]) + 1
			found.append_array(_entry_faults(str(key), str(cid), note))
	if totals["UCL"] + totals["UEL"] + totals["UECL"] == 0:
		return found
	if int(totals["UCL"]) != 1 or int(totals["UEL"]) != 1 or int(totals["UECL"]) != 2:
		found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
			"Israel holds %d ISR UCL, %d UEL and %d UECL places, not 1, 1 and 2"
			% [int(totals["UCL"]), int(totals["UEL"]), int(totals["UECL"])]))
	return found


static func _entry_faults(club: String, competition_id: String, note: Dictionary) -> Array:
	var found: Array = []
	if LeagueUefa.association_of(club) != "ISR":
		found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
			"%s fills an ISR %s place but is %s"
			% [club, competition_id, LeagueUefa.association_of(club)]))
	if str(note.get("kind", "")) == "playoff":
		found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
			"%s holds a play-off slot Israel does not run" % club))
	var round_id := str(note.get("round", ""))
	if competition_id == "UCL" and round_id != "Q2CH":
		found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
			"%s fills an ISR UCL place in %s, not Q2CH" % [club, round_id]))
	if competition_id == "UEL":
		if round_id != "Q2":
			found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
				"%s fills an ISR UEL place in %s, not Q2" % [club, round_id]))
		var source := str(note.get("source", ""))
		if not source.contains("ISRAEL STATE CUP") and not source.contains("CASCADE FALLBACK"):
			found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
				"%s fills Israel's UEL place without the Israel State Cup source" % club))
	if competition_id == "UECL" and round_id != "Q2MP":
		found.append(_breach(SeasonGeometryConstraints.ID_ACCESS,
			"%s fills an ISR UECL place in %s, not Q2MP" % [club, round_id]))
	return found


static func _shape_breaches() -> Array:
	var got: Array = []
	for raw in PLDatabase.rows(
			"SELECT competition_id, round_id, slot_kind, slot_detail FROM uefa_access_rank "
			+ "WHERE rank = ? ORDER BY competition_id, round_id, slot_detail;", [RANK]):
		var row: Dictionary = raw
		got.append([str(row.get("competition_id", "")), str(row.get("round_id", "")),
			str(row.get("slot_kind", "")), str(row.get("slot_detail", ""))])
	if got == ACCESS:
		return []
	return [_breach(SeasonGeometryConstraints.ID_ACCESS,
		"rank %d access is %s, not Israel's four-place shape" % [RANK, str(got)])]


static func split_breaches() -> Array:
	var found: Array = []
	for cid in IsraeliSplit.META.keys():
		found.append_array(_split_league(str(cid)))
	return found


static func _split_league(cid: String) -> Array:
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return []
	var spec: Dictionary = IsraeliSplit.SPECS[cid]
	var after := int(spec["after"])
	var lock := IsraeliSplit.locked(save, cid)
	if not save.actives.has(cid) and lock.is_empty():
		return []
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;", [cid, after])
	if int(row.get("total", 0)) == int(spec["pre"]) \
			and int(row.get("done", 0)) == int(spec["pre"]) and lock.is_empty():
		return [_breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s field is complete but no group lock was written" % cid)]
	if lock.is_empty():
		return []
	var sizes: Dictionary = IsraeliSplit.SIZES[cid]
	var legs: Dictionary = IsraeliSplit.LEGS[cid]
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	if top.size() != int(sizes["top"]) or bottom.size() != int(sizes["bottom"]):
		return [_breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s groups are not %d and %d"
			% [cid, int(sizes["top"]), int(sizes["bottom"])])]
	var found: Array = []
	for club_id in top:
		if bottom.has(str(club_id)):
			found.append(_breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s sits in both %s groups" % [str(club_id), cid]))
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [cid, after])
	if post.is_empty():
		found.append(_breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s split is locked but not installed" % cid))
		return found
	var want := 0
	for fx in post:
		if top.has(str(fx["home_club_id"])) != top.has(str(fx["away_club_id"])):
			found.append(_breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s and %s meet across the %s groups"
				% [str(fx["home_club_id"]), str(fx["away_club_id"]), cid]))
	for band in ["top", "bottom"]:
		var members: Array = lock.get(band, [])
		var size := int(sizes[band])
		var band_legs := int(legs[band])
		want += size * (size - 1) / 2 * band_legs
		var label := "%s %s" % [cid,
			"Championship Group" if band == "top" else "Relegation Group"]
		found.append_array(GeometrySplitBandScopes.band_faults(label, members, post,
			(size - 1) * band_legs, band_legs))
	if found.is_empty() and post.size() != want:
		found.append(_breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s split holds %d fixtures, not %d" % [cid, post.size(), want]))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(id, detail)
