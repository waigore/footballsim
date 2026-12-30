class_name WikiCompetitions
extends RefCounted


const ACCENT := "#f7c948"

const SHORT := {
	"BL": "BL", "BL2": "2.BL", "CH": "CHAMP", "LL": "LA LIGA",
	"L1": "L1", "L2": "L2", "NL": "NL", "PL": "PL", "SA": "SERIE A", "SB": "SERIE B",
	"SC3": "SERIE C", "SD": "SERIE D", "CI": "COPPA ITALIA", "SCI": "SUPERCOPPA",
	"FL": "LIGUE 1", "FL2": "LIGUE 2", "CDF": "COUPE DE FRANCE", "TDC": "TROPHEE DES CHAMPIONS",
	"LP1": "LIGA PORTUGAL", "LP2": "LIGA PORTUGAL 2", "TDP": "TACA DE PORTUGAL",
	"TDL": "TACA DA LIGA", "SCO": "SUPERTACA",
	"JP": "PRO LEAGUE", "CPL": "CHALLENGER PRO LEAGUE", "CC": "CROKY CUP",
	"BSC": "BELGIAN SUPER CUP",
	"TSL": "SUPER LIG", "TL1": "1. LIG", "TK": "TURKIYE KUPASI", "TSK": "SUPER KUPA",
	"GSL": "SUPER LEAGUE 1", "GSL2": "SUPER LEAGUE 2",
	"GFC": "GREEK CUP", "GSC": "GREEK SUPER CUP",
	"CZ1": "CHANCE LIGA", "CZ2": "CHANCE NARODNI LIGA", "CZC": "MOL CUP",
	"ELS": "ELITESERIEN", "OBO": "OBOS-LIGAEN", "NMC": "NM CUPEN",
	"ABL": "BUNDESLIGA AUT", "AL2": "2. LIGA", "OFC": "ÖFB-CUP",
	"EKS": "EKSTRAKLASA", "PL1": "I LIGA", "PP": "PUCHAR POLSKI", "SPP": "SUPERPUCHAR POLSKI",
	"DSL": "3F SUPERLIGA", "DSL2": "BETINIA LIGA", "DBP": "DBU POKALEN",
	"SSL": "SWISS SUPER LEAGUE", "SCL": "SWISS CHALLENGE LEAGUE", "SC": "SWISS CUP",
	"IPL": "LIGAT HA'AL", "IL2": "LIGA LEUMIT", "ISC": "ISRAEL STATE CUP",
	"ISSC": "ISRAEL SUPER CUP",
	"ASV": "ALLSVENSKAN", "SUP": "SUPERETTAN", "SVC": "SVENSKA CUPEN",
	"APD": "PRIMERA ARG", "APN": "PRIMERA NAC", "CPA": "PRIMERA A COL", "CPB": "PRIMERA B COL",
	"URU1": "PRIMERA URU", "URU2": "SEGUNDA URU", "ECU1": "SERIE A ECU", "ECU2": "SERIE B ECU",
	"CHI1": "PRIMERA CHI", "CHI2": "PRIMERA B CHI",
	"UCL": "UCL", "UEL": "UEL", "UECL": "UECL",
}

const DISPLAY := {
	"APD": "PRIMERA DIVISIÓN ARG", "CHI1": "PRIMERA DIVISIÓN CHI",
	"URU1": "PRIMERA DIVISIÓN URU",
	"CPB": "PRIMERA B COL", "CHI2": "PRIMERA B CHI",
	"ECU1": "SERIE A ECU", "ECU2": "SERIE B ECU",
}


static func index(active_id: String) -> Dictionary:
	var items: Array = []
	var save := LeagueSave.current
	for comp in PLCompetitions.all():
		var id := str(comp["id"])
		var item := {
			"text": str(DISPLAY.get(id, str(comp["short_name"]).to_upper())),
			"short": str(SHORT.get(id, str(comp["short_name"]).to_upper())),
			"accent": ACCENT if id == active_id else "",
			"country": LeagueTiers.country_of(id),
			"detail": _detail_of(save, id),
		}
		if id != active_id:
			item["target"] = {"page": WikiModel.LEAGUE, "id": id}
		items.append(item)
	for comp in PLRepository.shared().continentals():
		var id := str(comp.get("id", ""))
		if not PLCompetitions.season_owns(id):
			continue
		var item := {
			"text": str(comp.get("short_name", id)).to_upper(),
			"short": str(SHORT.get(id, id)),
			"accent": ACCENT if id == active_id else "",
			"detail": _detail_of(save, id),
		}
		if id != active_id:
			item["target"] = {"page": WikiModel.LEAGUE, "id": id}
		items.append(item)
	for comp in PLRepository.shared().cups():
		var cid := str(comp.get("id", ""))
		if cid == "" or not LeagueCup.is_cup(cid):
			continue
		var cup_item := {
			"text": str(comp.get("short_name", cid)).to_upper(),
			"short": str(SHORT.get(cid, str(comp.get("short_name", cid)).to_upper())),
			"accent": ACCENT if cid == active_id else "",
			"detail": _detail_of(save, cid),
		}
		if cid != active_id:
			cup_item["target"] = {"page": WikiModel.CUP, "id": cid}
		items.append(cup_item)
	var ordered: Array = []
	var fast_items: Array = []
	for item in items:
		if str((item as Dictionary).get("detail", "full")) == "fast":
			fast_items.append(item)
		else:
			ordered.append(item)
	ordered.append_array(fast_items)
	items = ordered
	for key in ["text", "short"]:
		_distinct(items, key)
	return {"k": "chips", "strip": true, "items": items}


static func _detail_of(save: LeagueSave, competition_id: String) -> String:
	if save == null or competition_id == "":
		return "full"
	if CompetitionRules.kind(competition_id) == "league":
		return save.detail_of(competition_id)
	if CompetitionRules.is_cup(competition_id):
		return LeagueCup.detail_of(save, competition_id)
	if CompetitionRules.is_continental(competition_id):
		return LeagueContinental.detail_of(save, competition_id)
	return "full"


static func _distinct(items: Array, key: String) -> void:
	var seen := {}
	for item in items:
		var label := str((item as Dictionary).get(key, ""))
		seen[label] = int(seen.get(label, 0)) + 1
	for item in items:
		var country := str((item as Dictionary).get("country", ""))
		if country == "" or int(seen.get(str(item[key]), 0)) < 2:
			continue
		item[key] = "%s · %s" % [str(item[key]), country.to_upper()]


static func link(competition_id: String) -> Dictionary:
	var comp := PLCompetitions.one(competition_id)
	if comp.is_empty():
		return {"k": "chips", "items": []}
	return {"k": "chips", "items": [{
		"text": str(comp["short_name"]).to_upper(),
		"target": {"page": WikiModel.LEAGUE, "id": str(comp["id"])},
		"accent": ACCENT,
	}]}
