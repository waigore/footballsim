class_name CompetitionProjectionAfcLive
extends RefCounted


const PICKS := {
	"LS": ["ACLE", "LS", "LEAGUE STAGE"],
	"PS": ["ACLE", "PS", "ACLE PS"],
	"GS": ["ACL2", "GS", "GROUP STAGE"],
}
const PREFIX := {"JPN": "J1", "KOR": "K LEAGUE 1", "AUS": "A-LEAGUE"}
const CUP_NAMES := {"JPN": "EMPEROR'S CUP", "KOR": "KOREA CUP", "AUS": "AUSTRALIA CUP"}
const FEEDS := "FEEDS AFC %s"


static func runs(season: LeagueSeason) -> bool:
	return season != null and season.save != null and LeagueAfc.runs(season.save)


static func entries(season: LeagueSeason, iso: String, rows: Array) -> Dictionary:
	var nation: Dictionary = LeagueAfcEntries.NATIONS.get(iso, {})
	var cup := str(nation.get("cup", ""))
	var winner := CompetitionProjectionAsia.cup_winner(season, cup)
	var undecided := CompetitionProjectionAsia.cup_on(season, cup) and winner == ""
	var holders := next_holders(season.save)
	var planned := LeagueAfcEntries.plan(season.save, {
		"tables": {iso: CompetitionProjectionAsia.ids(rows)},
		"cups": {iso: winner}, "holders": holders})
	var list: Array = (planned["lists"] as Dictionary).get(iso, [])
	var kinds := LeagueAfcEntries.kinds(iso)
	var order := CompetitionProjectionAsia.ids(rows)
	var out := {}
	for i in range(mini(list.size(), kinds.size())):
		var kind := str(kinds[i])
		var club := str(list[i])
		if not PICKS.has(kind) or (kind == "GS" and undecided):
			continue
		var spec: Array = PICKS[kind]
		out[club] = CompetitionProjectionAsia.pick(str(spec[0]), str(spec[1]), str(spec[2]),
			reason(iso, club, kind, order, winner, holders))
	return out


static func reason(iso: String, club: String, kind: String, order: Array, winner: String,
		holders: Dictionary) -> String:
	for cid in holders.keys():
		if str(holders[cid]) == club:
			return "%s HOLDER" % str(cid)
	if kind == "GS" and club == winner:
		return "%s WINNER" % str(CUP_NAMES.get(iso, "CUP"))
	var at := order.find(club)
	if at < 0:
		return "CARRIED OVER"
	return "%s %s" % [str(PREFIX.get(iso, iso)), CompetitionProjectionAsia.ordinal(at + 1)]


static func next_holders(save: LeagueSave) -> Dictionary:
	var out := {}
	for cid in LeagueAfc.IDS:
		var won := str(save.meta.get(LeagueAfcDraw.WINNER_META % cid, ""))
		if won != "":
			out[str(cid)] = won
	return out


static func feeds(season: LeagueSeason, league: String) -> String:
	var finish := str(season.save.rules_for(league).get("season_end", ""))
	if finish.length() < 10:
		return FEEDS % "NEXT SEASON"
	var year := int(finish.left(4))
	if finish > "%d%s" % [year, LeagueAfcDraw.DRAW_DAY]:
		year += 1
	return FEEDS % ("%d/%02d" % [year, (year + 1) % 100])


static func notes(season: LeagueSeason, iso: String, league: String) -> Array:
	var out: Array = [feeds(season, league)]
	var cup := str((LeagueAfcEntries.NATIONS.get(iso, {}) as Dictionary).get("cup", ""))
	var name := str(CUP_NAMES.get(iso, "CUP"))
	if not CompetitionProjectionAsia.cup_on(season, cup):
		out.append("%s OFF · ACL TWO PASSES DOWN THE TABLE" % name)
	elif CompetitionProjectionAsia.cup_winner(season, cup) == "":
		out.append("ACL TWO · %s WINNER TO BE DECIDED" % name)
	return out


static func sync_bands(save: LeagueSave) -> int:
	if save == null or not LeagueAfc.runs(save):
		return 0
	var done := 0
	for iso in LeagueAfcEntries.NATIONS.keys():
		var nation: Dictionary = LeagueAfcEntries.NATIONS[iso]
		var league := str(nation["league"])
		if not save.actives.has(league):
			continue
		var rules: Dictionary = save.rules_for(league).duplicate(true)
		rules["competition_id"] = league
		var raw: Variant = rules.get("afc", {})
		var afc: Dictionary = (raw as Dictionary).duplicate() if raw is Dictionary else {}
		var counts := LeagueAfcEntries.counts(str(iso))
		if not afc.has("ACLE PO") and int(afc.get("ACLE", -1)) == int(counts["LS"]) \
				and int(afc.get("ACLE PS", -1)) == int(counts["PS"]):
			continue
		afc.erase("ACLE PO")
		afc["ACLE"] = int(counts["LS"])
		afc["ACLE PS"] = int(counts["PS"])
		afc["ACL2"] = str(nation["cup"])
		rules["afc"] = afc
		LeagueRules.write(league, rules)
		save.rules_by[league] = LeagueRules.normalize(rules)
		if not save.actives.is_empty() and str(save.actives[0]) == league:
			save.rules = save.rules_by[league]
		done += 1
	return done
