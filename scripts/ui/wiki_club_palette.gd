class_name WikiClubPalette
extends RefCounted


static func from_club(club: Dictionary) -> Dictionary:
	if club.is_empty():
		return neutral()
	var primary := _parse_color(club.get("color", null))
	if primary.a <= 0.0:
		return neutral()
	var sec_raw := _pick_secondary(club, primary)
	var bar := clamp_luminance(primary, UiTokens.WIKI_BAR_LOW, UiTokens.WIKI_BAR_HIGH)
	var ink := clamp_luminance(primary, UiTokens.WIKI_INK_LOW, UiTokens.WIKI_INK_HIGH)
	var secondary := clamp_luminance(sec_raw, UiTokens.WIKI_SECONDARY_LOW,
		UiTokens.WIKI_SECONDARY_HIGH)
	var active := clamp_luminance(primary, UiTokens.WIKI_ACTIVE_LOW, UiTokens.WIKI_ACTIVE_HIGH)
	var wash_tint := UiTokens.WIKI_WASH_TINT_BRIGHT if primary.get_luminance() > UiTokens.WIKI_ENVELOPE_BRIGHT \
		else UiTokens.WIKI_WASH_TINT
	var wash_mix := UiTokens.C_BG.lerp(bar, wash_tint)
	var surface_mix := UiTokens.C_PANEL.lerp(bar, UiTokens.WIKI_SURFACE_TINT)
	return {
		"themed": true,
		"bar": bar,
		"ink": ink,
		"wash": Color(wash_mix.r, wash_mix.g, wash_mix.b, 1.0),
		"surface": Color(surface_mix.r, surface_mix.g, surface_mix.b, UiTokens.C_PANEL.a),
		"secondary": secondary,
		"active": active,
	}


static func neutral() -> Dictionary:
	return {
		"themed": false,
		"bar": UiTokens.C_GOLD,
		"ink": UiTokens.C_GOLD,
		"wash": UiTokens.C_BG,
		"surface": UiTokens.C_PANEL,
		"secondary": UiTokens.C_PANEL_LIGHT,
		"active": UiTokens.C_GOLD,
	}


static func clamp_luminance(c: Color, low: float, high: float) -> Color:
	var lum := c.get_luminance()
	var out := c
	if lum < low:
		out = c.lerp(Color.WHITE, (low - lum) / maxf(1.0 - lum, 0.0001))
	elif lum > high:
		out = c.lerp(Color.BLACK, (lum - high) / maxf(lum, 0.0001))
	return Color(out.r, out.g, out.b, 1.0)


static func _parse_color(raw: Variant) -> Color:
	if raw is Color:
		return raw as Color
	var text := str(raw).strip_edges()
	if text == "":
		return Color(0, 0, 0, 0)
	return Color.from_string(text, Color(0, 0, 0, 0))


static func _pick_secondary(club: Dictionary, primary: Color) -> Color:
	for key in ["shorts", "color_light", "color_dark"]:
		var cand := _parse_color(club.get(key, null))
		if cand.a <= 0.0:
			continue
		var delta := maxf(maxf(absf(primary.r - cand.r), absf(primary.g - cand.g)),
			absf(primary.b - cand.b))
		if delta >= UiTokens.WIKI_SECONDARY_DELTA:
			return cand
	return UiTokens.C_PANEL_LIGHT
