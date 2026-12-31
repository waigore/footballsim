class_name MarketRationaleCopy
extends RefCounted


const TRACKS := ["prospect", "squad_depth", "quality_upgrade", "first_option", "shed_target",
	"dev_loan", "option_exercise", "free_agent_topup"]
const WEIGHT_SOURCES := {
	"multi_club": "Multi-club feeder", "affiliation": "Affiliated feeder",
	"scouting_pact": "Scouting pact", "corridor": "Transfer corridor",
	"base": "General scouting",
}
const GROUP_LABELS := {
	"GK": "goalkeepers", "DEF": "defenders", "MID": "midfielders", "ATT": "attackers",
}


static func parse(raw: Variant) -> Dictionary:
	var snap := _snap(raw)
	if snap.is_empty() or not _valid(snap):
		return {}
	return snap


static func valid(raw: Variant) -> bool:
	return not parse(raw).is_empty()


static func compact(raw: Variant) -> String:
	return _compact_snap(parse(raw))


static func subtitle(source: Variant) -> String:
	var player := {}
	var snap := parse(source)
	if not snap.is_empty():
		var block: Variant = snap.get("player", {})
		player = block if block is Dictionary else {}
	elif source is Dictionary:
		player = source
	if player.is_empty() or str(player.get("pos", "")) == "":
		return ""
	var parts := PackedStringArray([str(player.get("pos", "")).to_upper()])
	parts.append("AGE %d" % int(player.get("age", 0)))
	if player.has("ovr"):
		parts.append("OVR %d" % int(player.get("ovr", 0)))
	var pot: Variant = player.get("pot", null)
	if pot != null and int(pot) > 0:
		parts.append("POT %d" % int(pot))
	return " · ".join(parts)


static func sections(raw: Variant, current_fee: int = 0) -> Array:
	var snap := parse(raw)
	if snap.is_empty():
		return []
	var group: Dictionary = snap.get("buyer_group", {})
	return [
		{"heading": "TRIGGER", "lines": _trigger_lines(snap)},
		{"heading": "PLAYER", "lines": _player_lines(snap)},
		{"heading": "BUYER %s" % str(group.get("group", "")), "lines": _group_lines(group)},
		{"heading": "FINANCES", "lines": _finance_lines(snap, current_fee)},
	]


static func severity_band(severity: float) -> String:
	if severity <= 0.0:
		return "None"
	if severity < 0.25:
		return "Low"
	if severity < 0.50:
		return "Moderate"
	if severity < 0.75:
		return "High"
	return "Urgent"


static func weight_source(kind: String) -> String:
	return str(WEIGHT_SOURCES.get(kind, "General scouting"))


static func group_label(group: String) -> String:
	return str(GROUP_LABELS.get(group, "players"))


static func _snap(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	if not (raw is String):
		return {}
	var text := str(raw).strip_edges()
	if text == "" or text == "{}":
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


static func _valid(snap: Dictionary) -> bool:
	var version: Variant = snap.get("v", 0)
	if not (version is int or version is float) or float(version) != 1.0:
		return false
	if not TRACKS.has(str(snap.get("track", ""))):
		return false
	return snap.get("player") is Dictionary and snap.get("buyer_group") is Dictionary \
		and snap.get("finance") is Dictionary


static func _compact_snap(snap: Dictionary) -> String:
	if snap.is_empty():
		return ""
	var track := str(snap.get("track", ""))
	var player: Dictionary = snap.get("player", {})
	var group: Dictionary = snap.get("buyer_group", {})
	match track:
		"prospect":
			var line := _prospect_line(snap)
			var block: Dictionary = snap.get("prospect", {})
			var source := str(block.get("weight_kind", "base"))
			if source != "base":
				line += " · " + weight_source(source)
			return line
		"squad_depth":
			return "Squad depth needed · %d/%d %s (best %d)" % [
				int(group.get("depth", 0)), int(group.get("required", 0)),
				group_label(str(group.get("group", ""))), int(group.get("best_ovr", 0))]
		"quality_upgrade":
			return "Quality upgrade · %s best %d vs league median %d" % [
				_capitalize(group_label(str(group.get("group", "")))),
				int(group.get("best_ovr", 0)), int(group.get("league_median", 0))]
		"first_option":
			return "First-option match · Affiliated parent club right"
		"shed_target":
			return _shed_target_line(group)
		"dev_loan":
			var loan: Dictionary = snap.get("loan", {})
			return "Development loan · Non-EU quota relief" \
				if str(loan.get("why", "")) == "non_eu" \
				else "Development loan · Surplus U21 minutes"
		"option_exercise":
			var loan: Dictionary = snap.get("loan", {})
			return "Loan buy-out · Mandatory obligation" \
				if str(loan.get("kind", "")) == "obligation" \
				else "Loan buy-out · Option exercised"
		"free_agent_topup":
			return "Free-agent cover · Matchday squad floor"
	return ""


static func _prospect_line(snap: Dictionary) -> String:
	var player: Dictionary = snap.get("player", {})
	var group: Dictionary = snap.get("buyer_group", {})
	var block: Dictionary = snap.get("prospect", {})
	var pot := int(player.get("pot", 0))
	var gap := int(block.get("pot_gap", pot - int(group.get("league_median", 0))))
	return "Prospect target · POT %d (%+d vs league median)" % [pot, gap]


static func _shed_target_line(group: Dictionary) -> String:
	var line := "Listed target · Seller marked available"
	var required := int(group.get("required", 0))
	if required <= 0:
		return line
	return "%s · Buying club has %d of %d %s" % [line, int(group.get("depth", 0)),
		required, group_label(str(group.get("group", "")))]


static func _trigger_lines(snap: Dictionary) -> Array:
	var track := str(snap.get("track", ""))
	var lines := PackedStringArray()
	if track == "shed_target":
		lines.append("Listed target · Seller marked available")
		return lines
	if track == "prospect":
		var group: Dictionary = snap.get("buyer_group", {})
		var block: Dictionary = snap.get("prospect", {})
		lines.append("Prospect target · POT %d (%+d vs league median %d)" % [
			int((snap.get("player", {}) as Dictionary).get("pot", 0)),
			int(block.get("pot_gap", 0)), int(group.get("league_median", 0))])
		lines.append("Scouting source: %s (%sx weight)" % [
			weight_source(str(block.get("weight_kind", "base"))),
			_num(float(block.get("weight", 1.0)))])
		return lines
	if track == "dev_loan":
		var loan: Dictionary = snap.get("loan", {})
		lines.append("Development loan · Non-EU quota relief" \
			if str(loan.get("why", "")) == "non_eu" \
			else "Development loan · Surplus U21 minutes")
		var feeder := "Linked feeder club" if bool(loan.get("linked_feeder", false)) \
			else "No feeder link"
		lines.append("Parent squad median %d · %s" % [int(loan.get("parent_median", 0)),
			feeder])
		return lines
	if track == "option_exercise":
		var loan: Dictionary = snap.get("loan", {})
		lines.append("Loan buy-out · Mandatory obligation" \
			if str(loan.get("kind", "")) == "obligation" \
			else "Loan buy-out · Option exercised")
		var trigger := _trigger_label(str(loan.get("trigger_kind", "")))
		if trigger != "":
			lines.append("Trigger: %s" % trigger)
		return lines
	lines.append(_compact_snap(snap))
	return lines


static func _player_lines(snap: Dictionary) -> Array:
	var player: Dictionary = snap.get("player", {})
	var parts := PackedStringArray([
		"%s (%s)" % [str(player.get("pos", "")), str(player.get("group", ""))],
		"Age %d" % int(player.get("age", 0)),
		"OVR %d" % int(player.get("ovr", 0)),
		"POT %d" % int(player.get("pot", 0)),
		"Val %s" % MarketCurrency.format(int(player.get("value", 0))),
	])
	if int(player.get("ask", 0)) > 0:
		parts.append("Seller Ask %s" % MarketCurrency.format(int(player.get("ask", 0))))
	if bool(player.get("listed", false)):
		parts.append("Listed by seller")
	return [" · ".join(parts)]


static func _group_lines(group: Dictionary) -> Array:
	var lines := PackedStringArray([
		"Depth %d/%d · Best %d · League Median %d · Need %s" % [
			int(group.get("depth", 0)), int(group.get("required", 0)),
			int(group.get("best_ovr", 0)), int(group.get("league_median", 0)),
			severity_band(float(group.get("severity", 0.0)))],
	])
	var incumbents: Array = group.get("incumbents", [])
	if incumbents.is_empty():
		lines.append("No senior incumbents on roster at bid time")
		return lines
	var names := PackedStringArray()
	for raw in incumbents:
		var row: Dictionary = raw
		names.append("%s (%s, %d, %d)" % [str(row.get("name", "")), str(row.get("pos", "")),
			int(row.get("age", 0)), int(row.get("ovr", 0))])
	lines.append("Incumbents: " + " · ".join(names))
	return lines


static func _finance_lines(snap: Dictionary, current_fee: int) -> Array:
	var finance: Dictionary = snap.get("finance", {})
	var fee := int(finance.get("fee", 0))
	var first := "Budget %s · Offer %s (%d%% of budget)" % [
		MarketCurrency.format(int(finance.get("budget_before", 0))),
		MarketCurrency.format(fee), int(finance.get("budget_share_pct", 0))]
	if current_fee > 0 and current_fee > fee:
		first += " · Current bid %s" % MarketCurrency.format(current_fee)
	var room := int(finance.get("wage_room_before", -1))
	var room_text := "Uncapped" if room < 0 \
		else "%s/wk" % MarketCurrency.format(int(round(float(room) / 52.0)))
	var second := "Wage room %s · Offered %s/wk" % [
		room_text, MarketCurrency.format(int(finance.get("weekly_wage", 0)))]
	return [first, second]


static func _trigger_label(kind: String) -> String:
	match kind:
		"appearances_n":
			return "Appearances"
		"club_promoted":
			return "Club promoted"
		"league_position":
			return "League position"
		"season_end":
			return "Season end"
	return ""


static func _num(value: float) -> String:
	var text := "%.2f" % value
	while text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	if text.ends_with("."):
		text = text.substr(0, text.length() - 1)
	return text


static func _capitalize(text: String) -> String:
	if text == "":
		return ""
	return text.substr(0, 1).to_upper() + text.substr(1)
