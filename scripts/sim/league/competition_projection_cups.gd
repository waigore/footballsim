class_name CompetitionProjectionCups
extends RefCounted


static func cup_active(season: LeagueSeason, cup_id: String) -> bool:
	return season != null and season.save != null \
		and LeagueCupActive.ids(season.save).has(cup_id)


static func cup_winner(season: LeagueSeason, cup_id: String) -> String:
	return LeagueCupState.winner(cup_id) if cup_active(season, cup_id) else ""


static func winners(season: LeagueSeason, overrides: Dictionary) -> Dictionary:
	var cups := {}
	var modes: Variant = overrides.get("cups", {})
	var focus := str(overrides.get("club_id", ""))
	var active := LeagueCupActive.ids(season.save)
	for entry in association_cups():
		var row: Dictionary = entry
		var cup := str(row["cup"])
		var winner := ""
		if active.has(cup):
			winner = LeagueCupState.winner(cup)
		var mode := mode_of(modes, cup)
		if mode == "focus":
			winner = focus
		elif mode == "cascade":
			winner = ""
		elif mode == "outside":
			winner = outside_winner(season, str(row["iso"]), focus)
		cups[cup] = winner
	var playoff := str(overrides.get("europe_playoff", ""))
	if playoff == "focus":
		EuropePlayoffs.focus(cups, focus, LeagueUefa.association_of(focus))
	elif playoff != "":
		EuropePlayoffs.focus(cups, "", "")
	else:
		EuropePlayoffs.focus(cups, "", "")
		var settled: Variant = SeasonSettle.stored_payload(season)
		if settled is Dictionary:
			cups.merge(EuropePlayoffs.winners(settled), true)
	return cups


static func outside_winner(season: LeagueSeason, iso: String, focus: String) -> String:
	var league := str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))
	if league == "" or season.record == null or season.save == null:
		return ""
	if not season.save.actives.has(league):
		return ""
	var table: Array = CompetitionProjectionTables.table(season, league)
	for index in range(table.size() - 1, -1, -1):
		var club := str((table[index] as Dictionary).get("club_id", ""))
		if club != focus:
			return club
	return ""


static func provisional(season: LeagueSeason, overrides: Dictionary,
		cups: Dictionary) -> bool:
	var active := LeagueCupActive.ids(season.save)
	var modes: Variant = overrides.get("cups", {})
	for entry in association_cups():
		var cup := str((entry as Dictionary)["cup"])
		if mode_of(modes, cup) != "":
			continue
		if active.has(cup) and str(cups.get(cup, "")) == "":
			return true
	return false


static func notes(season: LeagueSeason, overrides: Dictionary, cups: Dictionary,
		provisional: bool) -> Array:
	var out: Array = []
	var active := LeagueCupActive.ids(season.save)
	var modes: Variant = overrides.get("cups", {})
	for cup in LeagueEuropePicks.CUP_NAMES.keys():
		var name := str(LeagueEuropePicks.CUP_NAMES[cup])
		if not active.has(str(cup)):
			out.append("%s OFF · LEAGUE PLACE" % name)
			continue
		if provisional and mode_of(modes, str(cup)) == "" and str(cups.get(cup, "")) == "":
			out.append("IF %s WINNER IS ALREADY IN THE TOP SPOTS" % name)
	return out


static func off_notes(competition_id: String) -> Array:
	var out: Array = []
	for entry in association_cups():
		var row: Dictionary = entry
		if str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(str(row["iso"]), "")) != competition_id:
			continue
		var cup := str(row["cup"])
		out.append("%s OFF · LEAGUE PLACE"
			% str(LeagueEuropePicks.CUP_NAMES.get(cup, cup)))
	return out


static func association_cups() -> Array:
	var out: Array = []
	for iso in LeagueEuropePicks.CUP_BY_ASSOCIATION.keys():
		var per_iso: Dictionary = LeagueEuropePicks.CUP_BY_ASSOCIATION[iso]
		for key in per_iso.keys():
			out.append({"iso": str(iso), "cup": str(per_iso[key])})
	return out


static func mode_of(modes: Variant, cup: String) -> String:
	if not (modes is Dictionary):
		return ""
	return str((modes as Dictionary).get(cup, ""))
