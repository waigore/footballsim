class_name LeagueTableBands
extends RefCounted


const BANDS := ["ucl", "uel", "uecl", "relegation"]
const ASIA_BANDS := ["acle", "acle_ps"]


static func bands_for(rules: Dictionary, competition_id: String = "") -> Array:
	var out: Array = LeagueFinalsRules.bands(rules)
	if int(rules.get("promotion_places", 0)) > 0:
		out.append("promotion")
		if int(rules.get("promotion_playoff_places", 0)) > 0:
			out.append("barrage" if str(rules.get("playoff_format", "")) == SwissBarrage.FORMAT
				else "playoff")
	else:
		for band in BANDS.slice(0, BANDS.size() - 1):
			if int(rules.get(band + "_places", 0)) > 0:
				out.append(str(band))
		var asia := asia_places(rules)
		for i in ASIA_BANDS.size():
			if int(asia[i]) > 0:
				out.append(str(ASIA_BANDS[i]))
		if int(rules.get("europe_playoff_places", 0)) > 0 or competition_id == "DSL":
			out.append("europe_playoff")
	if int(rules.get("relegation_playoff_places", 0)) > 0:
		out.append("barrage")
	if int(rules.get("playout_places", 0)) > 0:
		out.append("playout")
	if not bool(rules.get("closed", false)):
		out.append("relegation")
	return out


static func zone_for(row: Dictionary, rules: Dictionary, competition_id: String = "") -> String:
	var band := LeagueRules.zone(int(row.get("position", 0)), rules)
	if band == "playoff" and str(rules.get("playoff_format", "")) == SwissBarrage.FORMAT:
		band = "barrage"
	if bool(row.get("filial", false)) and (band == "promotion" or band == "playoff"):
		if LeagueTiers.country_of(competition_id) != "Italy" \
				or bool(row.get("u23_blocked", false)):
			return ""
	if band == "" and str(row.get("competition_id", "")) == "DSL" \
			and DanishEuropePlayoff.band_positions().has(int(row.get("position", 0))):
		return "europe_playoff"
	if band != "" or int(rules.get("promotion_places", 0)) > 0:
		return band
	var asia := asia_places(rules)
	var position := int(row.get("position", 0))
	if position >= 1 and position <= int(asia[0]):
		return str(ASIA_BANDS[0])
	if position >= 1 and position <= int(asia[0]) + int(asia[1]):
		return str(ASIA_BANDS[1])
	return band


static func asia_places(rules: Dictionary) -> Array:
	var raw: Variant = rules.get("afc", {})
	if not raw is Dictionary or (raw as Dictionary).has("ineligible_country") \
			or not LeagueFinalsRules.bands(rules).is_empty():
		return [0, 0]
	var afc: Dictionary = raw
	return [int(afc.get("ACLE", 0)), int(afc.get("ACLE PO", afc.get("ACLE PS", 0)))]


static func labels_for(bands: Array, short: bool, competition_id: String = "") -> Array:
	var out: Array = []
	for band in bands:
		var label := LeagueRules.zone_label(str(band))
		if str(band) == "promotion":
			label = "PROM" if competition_id in ["SCL", "IL2"] else "UP"
		elif str(band) == "playoff":
			label = "PLAY-OFF" if not short and sweden(competition_id) else "PLO"
		elif str(band) == "playout":
			label = "PLY" if short else "PLAY-OUT"
		elif str(band) == "barrage":
			if sweden(competition_id):
				label = "PLO" if short else "PLAY-OFF"
			else:
				label = "BARR" if short else "BARRAGE"
		elif str(band) == "relegation":
			label = "REL" if short else "RELEGATION"
		elif str(band) == ASIA_BANDS[0]:
			label = "ACLE"
		elif str(band) == ASIA_BANDS[1]:
			label = "ACLE PS" if short else "ACLE PRELIM"
		out.append(label)
	return out


static func sweden(competition_id: String) -> bool:
	return competition_id != "" and LeagueTiers.country_of(competition_id) == "Sweden"
