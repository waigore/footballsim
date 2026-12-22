class_name CompetitionProjectionContext
extends RefCounted


const UEFA_COMPETITIONS := ["UCL", "UEL", "UECL"]


static func uefa(season: LeagueSeason, iso: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	if save == null:
		return {"on": false, "slots": [], "notes": []}
	var bound := CompetitionProjectionAccess.binding(save, save.season_index() + 1)
	var slots: Array = []
	for cid in UEFA_COMPETITIONS:
		slots.append_array(CompetitionProjectionAccess.slot_text(
			CompetitionProjectionAccess.bundle(bound, str(cid), iso), iso))
	var on := str(save.meta.get("uefa", "off")) == "on"
	var notes: Array = []
	if not on:
		notes.append("UEFA OFF IN THIS SAVE")
	var eps := eps_leaders(save)
	if not eps.is_empty():
		notes.append("LIVE EPS · " + " / ".join(PackedStringArray(eps)))
	var holders := title_holders(save, save.season_index())
	if not holders.is_empty():
		notes.append("TITLE HOLDERS · " + " / ".join(PackedStringArray(holders)))
	if not on or not save.actives.has(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))):
		notes.append("CARRIED OVER ENTRANTS, NO DOMESTIC TABLE")
	var source := LeagueEuropeCalendar.source_note(save, iso)
	if source != "":
		notes.append(source)
	return {"on": on, "iso": iso, "effective": save.season_index() + 1,
		"slots": slots, "notes": notes}


static func conmebol(season: LeagueSeason, competition_id: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var on: bool = save != null and str(save.meta.get("conmebol", "off")) == "on"
	var notes := CompetitionProjectionConmebol.notes(season, competition_id)
	if not on and not notes.has("CONMEBOL OFF IN THIS SAVE"):
		notes.append("CONMEBOL OFF IN THIS SAVE")
	return {"on": on, "notes": notes}


static func eps_leaders(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return []
	var single := LeagueUefaCoefficients.single_season(save, save.season_index() - 1)
	var order: Array = []
	for iso in single.keys():
		order.append(str(iso))
	order.sort_custom(func(a: String, b: String) -> bool:
		var left := float(single[a])
		var right := float(single[b])
		if left != right:
			return left > right
		return a < b
	)
	var out: Array = []
	for iso in order:
		if out.size() >= LeagueUefaAccess.EPS_COUNT:
			break
		out.append(str(iso))
	return out


static func title_holders(save: LeagueSave, played_season: int) -> Array:
	var out: Array = []
	if save == null:
		return out
	for row in PLDatabase.rows(
			"SELECT competition_id, winner_club_id FROM uefa_honours "
			+ "WHERE season_index = ? AND winner_club_id <> '' ORDER BY competition_id;",
			[played_season]):
		out.append("%s · %s" % [str(row["competition_id"]),
			LeagueUefa.club_name(str(row["winner_club_id"]))])
	return out


static func association_entrants(save: LeagueSave, iso: String) -> Array:
	var out: Array = []
	if save == null:
		return out
	for row in PLDatabase.rows(
			"SELECT m.competition_id, m.member_id, m.role FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE m.member_kind = 'club' "
			+ "AND c.country = ? AND m.competition_id IN ('UCL', 'UEL', 'UECL', 'LIB', 'SUD') "
			+ "ORDER BY m.competition_id, m.member_id;", [iso]):
		out.append({
			"club_id": str(row["member_id"]),
			"name": LeagueUefa.club_name(str(row["member_id"])),
			"competition": str(row["competition_id"]),
			"round": str(row["role"]),
			"round_label": LeagueEurope.badge(str(row["role"])),
		})
	return out
