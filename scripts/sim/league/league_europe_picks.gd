class_name LeagueEuropePicks
extends RefCounted


const CUP_NAMES := {
	"FAC": "FA CUP", "EFLC": "LEAGUE CUP", "CDR": "COPA DEL REY",
	"DFBP": "DFB POKAL", "CI": "COPPA ITALIA", "KNVB": "KNVB BEKER",
	"CDF": "COUPE DE FRANCE", "TDP": "TACA DE PORTUGAL",
	"CC": "CROKY CUP", "SCUP": "SCOTTISH CUP", "GFC": "GREEK CUP", "CZC": "MOL CUP",
	"TK": "TURKIYE KUPASI", "NMC": "NM CUPEN", "OFC": "ÖFB-CUP",
	"PP": "PUCHAR POLSKI", "DBP": "DBU POKALEN", "SC": "SWISS CUP", "SVC": "SVENSKA CUPEN",
	"ISC": "ISRAEL STATE CUP",
}
const CUP_BY_ASSOCIATION := {
	"ENG": {"UEL": "FAC", "UECL": "EFLC"},
	"ESP": {"UEL": "CDR"},
	"GER": {"UEL": "DFBP"},
	"ITA": {"UEL": "CI"},
	"NED": {"UEL": "KNVB"},
	"FRA": {"UEL": "CDF"},
	"POR": {"UEL": "TDP"},
	"BEL": {"UEL": "CC"},
	"SCO": {"UEL": "SCUP"},
	"GRE": {"UEL": "GFC"},
	"CZE": {"UEL": "CZC"},
	"TUR": {"UEL": "TK"},
	"NOR": {"UEL": "NMC"},
	"AUT": {"UEL": "OFC"},
	"POL": {"UEL": "PP"},
	"DEN": {"UEL": "DBP"},
	"SUI": {"UEL": "SC"},
	"SWE": {"UEL": "SVC"},
	"ISR": {"UEL": "ISC"},
}
const ASSOCIATION_LEAGUE := {"ENG": "PL", "ESP": "LL", "GER": "BL", "ITA": "SA", "NED": "ER",
	"FRA": "FL", "POR": "LP1", "BEL": "JP", "SCO": "SPL", "GRE": "GSL", "TUR": "TSL",
	"CZE": "CZ1", "NOR": "ELS", "AUT": "ABL", "POL": "EKS", "DEN": "DSL", "SUI": "SSL",
	"SWE": "ASV", "ISR": "IPL"}

static var _iso_by_league: Dictionary = {}


static func iso_of(competition_id: String) -> String:
	if _iso_by_league.is_empty():
		for iso in ASSOCIATION_LEAGUE.keys():
			_iso_by_league[str(ASSOCIATION_LEAGUE[iso])] = str(iso)
	return str(_iso_by_league.get(competition_id, ""))


static func association_league(competition_id: String) -> bool:
	return iso_of(competition_id) != ""


static func fill(iso: String, competition_id: String, rounds: Dictionary, places: Array,
		cups: Dictionary, taken: Dictionary = {}, allow_carried: bool = true) -> Array:
	var picks: Array = []
	var league := str(ASSOCIATION_LEAGUE.get(iso, iso))
	for key in rounds.keys():
		var entry: Dictionary = rounds[key]
		var round_id := str(entry.get("round", key))
		var slots := int(entry.get("slots", 0))
		var source := str(entry.get("source", "base"))
		var kind := str(entry.get("slot_kind", "place"))
		for _slot in range(slots):
			var pick := draw(iso, round_id, source, kind, places, taken, league,
				competition_id, cups, allow_carried)
			if pick.is_empty():
				continue
			taken[str(pick["club"])] = true
			picks.append(pick)
	return picks


static func draw(iso: String, round_id: String, source: String, slot_kind: String,
		places: Array, taken: Dictionary, league: String, competition_id: String,
		cups: Dictionary = {}, allow_carried: bool = true) -> Dictionary:
	if source == "eps":
		var holder := best_unentered(iso, taken, places)
		if holder == "":
			return {}
		return {"comp": competition_id, "round": round_id, "club": holder,
			"source": "EPS", "kind": "eps"}
	if source == "th":
		var champion := title_holder(iso, taken)
		if champion == "":
			return {}
		return {"comp": competition_id, "round": round_id, "club": champion,
			"source": holder_label(champion, competition_id), "kind": "holder"}
	if slot_kind == "playoff" and EuropePlayoffs.has(iso):
		var playoff := str(cups.get(EuropePlayoffs.cup_key(iso), ""))
		if playoff != "" and not taken.has(playoff):
			return {"comp": competition_id, "round": round_id, "club": playoff,
				"source": EuropePlayoffs.SOURCE, "kind": "playoff"}
	if slot_kind == "cup" and iso == "LIE":
		var lie := SwissCrossBorder.lie_club_id()
		if lie == "" or taken.has(lie):
			return {}
		return {"comp": competition_id, "round": round_id, "club": lie,
			"source": "LIECHTENSTEIN CUP WINNER", "kind": "cup"}
	if slot_kind == "cup":
		var cup := cup_of(iso, competition_id, round_id)
		var winner := str(cups.get(cup, ""))
		if iso == "NED":
			var resolved := DutchEurope.cup_slot(places, winner)
			var dutch := str(resolved["club"])
			if dutch != "" and not taken.has(dutch):
				return {"comp": competition_id, "round": round_id, "club": dutch,
					"source": str(resolved["source"]), "kind": "cup"}
		elif iso == "GRE":
			var greek_slot := GreekEurope.cup_slot(places, winner, taken)
			var greek := str(greek_slot.get("club", ""))
			if greek != "":
				return {"comp": competition_id, "round": round_id, "club": greek,
					"source": str(greek_slot.get("source", "")), "kind": "cup"}
		elif winner != "" and not taken.has(winner) \
				and (iso != "SUI" or SwissCrossBorder.eligible(winner)):
			return {"comp": competition_id, "round": round_id, "club": winner,
				"source": str(CUP_NAMES.get(cup, cup)) + " WINNER", "kind": "cup"}
	var club := first(iso, places, taken)
	var label := ""
	var kind := "place"
	if club == "":
		club = carried(iso, taken) if allow_carried else ""
		if club == "":
			return {}
		label = "CARRIED OVER" if iso in ASSOCIATION_LEAGUE else "STUB SLOT"
		kind = "fallback"
	elif iso in ASSOCIATION_LEAGUE:
		label = "%s %s" % [league, ordinal(place_index(places, club) + 1)]
		kind = "place"
	else:
		label = "STUB SLOT"
		kind = "place"
	if slot_kind == "cup":
		kind = "fallback"
		label = "CASCADE FALLBACK · " + label
	return {"comp": competition_id, "round": round_id, "club": club,
		"source": label, "kind": kind}


static func cup_of(iso: String, competition_id: String, round_id: String) -> String:
	var known: Variant = (CUP_BY_ASSOCIATION.get(iso, {}) as Dictionary).get(competition_id, "")
	if known is String and str(known) != "":
		return str(known)
	for row in PLDatabase.rows(
			"SELECT slot_detail FROM uefa_access_rank WHERE competition_id = ? "
			+ "AND round_id = ? AND slot_kind = 'cup' LIMIT 1;", [competition_id, round_id]):
		return str(row["slot_detail"])
	return ""


static func place_index(places: Array, club_id: String) -> int:
	return maxi(places.find(club_id), 0)


static func first(iso: String, places: Array, taken: Dictionary) -> String:
	for club_id in places:
		var club := str(club_id)
		if taken.has(club):
			continue
		if iso == "SUI" and not SwissCrossBorder.eligible(club):
			continue
		return club
	return ""


static func best_unentered(iso: String, taken: Dictionary, places: Array = []) -> String:
	for club_id in places:
		var ranked := str(club_id)
		if taken.has(ranked) or has_entry(ranked):
			continue
		if iso == "SUI" and not SwissCrossBorder.eligible(ranked):
			continue
		return ranked
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE country = ? ORDER BY id;", [iso]):
		ids.append(str(row["id"]))
	ids.sort_custom(func(a: String, b: String) -> bool:
		return strength(a) > strength(b)
	)
	for club_id in ids:
		if taken.has(club_id):
			continue
		if has_entry(club_id):
			continue
		return club_id
	return ""


static func strength(club_id: String) -> float:
	var row := PLDatabase.row(
		"SELECT AVG(ovr) AS s FROM player WHERE club_id = ? AND squad = 'starter';", [club_id])
	if row.get("s", null) != null:
		return float(row["s"])
	var top := PLDatabase.row(
		"SELECT AVG(ovr) AS s FROM (SELECT ovr FROM player WHERE club_id = ?"
		+ PlayerRoster.senior() + " ORDER BY ovr DESC LIMIT 11);", [club_id])
	return float(top["s"]) if top.get("s", null) != null else 0.0


static func has_entry(club_id: String) -> bool:
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND role NOT LIKE 'drop:%' LIMIT 1;", [club_id])
	return not row.is_empty()


static func title_holder(iso: String, taken: Dictionary) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM uefa_honours WHERE winner_club_id <> '' "
		+ "ORDER BY season_index DESC, competition_id LIMIT 1;")
	var club_id := str(row.get("winner_club_id", ""))
	if club_id == "" or taken.has(club_id):
		return ""
	if LeagueUefa.association_of(club_id) != iso:
		return ""
	return club_id


static func holder_label(club_id: String, competition_id: String) -> String:
	if club_id == "":
		return ""
	var row := PLDatabase.row(
		"SELECT competition_id FROM uefa_honours WHERE winner_club_id = ? "
		+ "ORDER BY season_index DESC, competition_id LIMIT 1;", [club_id])
	var won := str(row.get("competition_id", ""))
	if won == "UCL":
		return "UCL TITLE HOLDER"
	if won == "UEL":
		return "UEL TITLE HOLDER"
	return competition_id + " TITLE HOLDER"


static func carried(iso: String, taken: Dictionary) -> String:
	for row in PLDatabase.rows(
			"SELECT m.member_id FROM competition_member m WHERE m.member_kind = 'club' "
			+ "AND m.role NOT LIKE 'drop:%' AND m.competition_id IN ('UCL','UEL','UECL') "
			+ "AND m.member_id IN (SELECT id FROM club WHERE country = ?) "
			+ "ORDER BY m.competition_id, m.member_id;", [iso]):
		var club_id := str(row["member_id"])
		if taken.has(club_id):
			continue
		return club_id
	return ""


static func ordinal(place: int) -> String:
	var tail := "TH"
	if place % 100 < 11 or place % 100 > 13:
		tail = {1: "ST", 2: "ND", 3: "RD"}.get(place % 10, "TH")
	return "%d%s" % [place, tail]
