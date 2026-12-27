class_name IsraeliProjection
extends RefCounted


static func rule_notes(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Israel":
		return []
	var out: Array = []
	if int(rules.get("split_after", 0)) > 0:
		if competition_id == "IPL":
			out.append("6/8 FULL-POINTS SPLIT AFTER M26")
			out.append("CHAMPIONSHIP GROUP 1–6 · 36 MATCHDAYS · DOUBLE ROUND ROBIN")
			out.append("RELEGATION GROUP 7–14 · 33 MATCHDAYS · SINGLE ROUND ROBIN")
			out.append("BAND-LOCKED FINAL ORDER · 13TH–14TH RELEGATED TO IL2 · NO BARRAGE")
		elif competition_id == "IL2":
			out.append("8/8 FULL-POINTS SPLIT AFTER M30")
			out.append("PROMOTION GROUP 1–8 · RELEGATION GROUP 9–16 · SINGLE ROUND ROBIN")
			out.append("BAND-LOCKED FINAL ORDER · 1ST–2ND PROMOTED TO IPL · NO BARRAGE")
			out.append("15TH–16TH READ RELEGATED · CLOSED FLOOR OF 2")
	out.append("ISRAEL STATE CUP · 64 CLUBS · ISRAEL SUPER CUP")
	return out
