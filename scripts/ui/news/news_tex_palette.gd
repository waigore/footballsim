class_name NewsTexPalette
extends RefCounted


const CLUB_PREFIXES := ["club_", "other_club_", "home_club_", "to_club_", "from_club_",
	"away_club_"]


static func palette(facts: Dictionary, prefix: String) -> Dictionary:
	if str(facts.get(prefix + "id", "")) == "":
		return WikiClubPalette.neutral()
	var club := {"color": facts.get(prefix + "color", "")}
	var dark := str(facts.get(prefix + "color_dark", ""))
	var light := str(facts.get(prefix + "color_light", ""))
	if dark != "":
		club["color_dark"] = dark
	if light != "":
		club["color_light"] = light
	return WikiClubPalette.from_club(club)


static func club_prefix(facts: Dictionary) -> String:
	for prefix in CLUB_PREFIXES:
		if str(facts.get(prefix + "id", "")) != "":
			return prefix
	return ""


static func buyer_prefix(facts: Dictionary) -> String:
	if str(facts.get("to_club_id", "")) != "":
		return "to_club_"
	if str(facts.get("other_club_id", "")) != "":
		return "other_club_"
	return ""


static func opaque(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 1.0)


static func mix(a: Color, b: Color, t: float) -> Color:
	var k := clampf(t, 0.0, 1.0)
	return Color(lerpf(a.r, b.r, k), lerpf(a.g, b.g, k), lerpf(a.b, b.b, k), 1.0)
