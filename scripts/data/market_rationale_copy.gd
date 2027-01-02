class_name MarketRationaleCopy
extends RefCounted


const TRACKS := ["prospect", "squad_depth", "quality_upgrade", "first_option", "shed_target",
	"dev_loan", "option_exercise", "free_agent_topup"]
const WEIGHT_SOURCES := {
	"multi_club": "Multi-club feeder", "affiliation": "Affiliated feeder",
	"scouting_pact": "Scouting pact", "corridor": "Transfer corridor", "base": "General scouting",
}
const GROUP_LABELS := {
	"GK": "goalkeepers", "DEF": "defenders", "MID": "midfielders", "ATT": "attackers",
}
const GROUP_SINGULAR := {
	"GK": "goalkeeper", "DEF": "defender", "MID": "midfielder", "ATT": "attacker",
}
const PRICING_FACTORS := ["homegrown_prospect", "prized_prospect", "key_star",
	"wealthy_seller", "domestic_rival"]
const PRICING_LABELS := {
	"homegrown_prospect": "Prized homegrown prospect", "prized_prospect": "Prized young prospect",
	"key_star": "Key first-XI player", "wealthy_seller": "Wealthy seller — no pressure to sell",
	"domestic_rival": "Direct domestic rival premium",
}


static func parse(raw: Variant) -> Dictionary:
	var snap := _snap(raw)
	if snap.is_empty():
		return {}
	var version: Variant = snap.get("v", 0)
	if not (version is int or version is float) or float(version) != 1.0:
		return {}
	if not TRACKS.has(str(snap.get("track", ""))):
		return {}
	if not (snap.get("player") is Dictionary and snap.get("buyer_group") is Dictionary \
			and snap.get("finance") is Dictionary):
		return {}
	return snap


static func valid(raw: Variant) -> bool:
	return not parse(raw).is_empty()


static func compact(raw: Variant, club_name: String = "", current_fee: int = 0,
		clause_met: bool = false) -> String:
	var snap := parse(raw)
	if snap.is_empty():
		return ""
	var line := _compact_snap(snap, club_name)
	if line == "":
		return ""
	var suffix := _clause_suffix(snap, current_fee, clause_met)
	return line + (" · " + suffix if suffix != "" else "")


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


static func sections(raw: Variant, current_fee: int = 0, club_name: String = "") -> Array:
	var snap := parse(raw)
	if snap.is_empty():
		return []
	var out: Array = []
	var why := _why_lines(snap)
	if not why.is_empty():
		out.append({"heading": "WHY", "lines": why})
	var player := _player_lines(snap)
	if not player.is_empty():
		out.append({"heading": "PLAYER", "lines": player})
	var group: Dictionary = snap.get("buyer_group", {})
	var buyer := _group_lines(group, club_name)
	if not buyer.is_empty():
		out.append({"heading": "BUYER %s" % group_label(str(group.get("group", ""))).to_upper(),
			"lines": buyer})
	var finance := _finance_lines(snap, current_fee)
	if not finance.is_empty():
		out.append({"heading": "FINANCES", "lines": finance})
	return out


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


static func pricing_factor_label(code: String) -> String:
	return str(PRICING_LABELS.get(code, ""))


static func pricing_reasons(raw: Variant, include_rival: bool = true) -> PackedStringArray:
	var out := PackedStringArray()
	var snap := parse(raw)
	if snap.is_empty():
		return out
	var block: Variant = snap.get("pricing", null)
	if not (block is Dictionary):
		return out
	var factors: Variant = (block as Dictionary).get("factors", [])
	if not (factors is Array):
		return out
	var found := {}
	for item in factors:
		if not (item is String):
			continue
		var code := str(item)
		if PRICING_FACTORS.has(code) and (include_rival or code != "domestic_rival"):
			found[code] = true
	if found.has("homegrown_prospect"):
		found.erase("prized_prospect")
	for code in PRICING_FACTORS:
		if found.has(code):
			out.append(pricing_factor_label(str(code)))
	return out


static func pricing_reason_line(raw: Variant, include_rival: bool = true) -> String:
	return " · ".join(pricing_reasons(raw, include_rival))


static func war_seller_reasons(bid_raws: Array) -> String:
	var found := {}
	for raw in bid_raws:
		for raw_label in pricing_reasons(raw, false):
			for code in PRICING_FACTORS:
				if pricing_factor_label(str(code)) == str(raw_label):
					found[code] = true
					break
	if found.has("homegrown_prospect"):
		found.erase("prized_prospect")
	var out := PackedStringArray()
	for code in PRICING_FACTORS:
		if found.has(code):
			out.append(pricing_factor_label(str(code)))
	return " · ".join(out)


static func potential_premium_clause(raw: Variant) -> String:
	var snap := parse(raw)
	if snap.is_empty():
		return ""
	var block: Variant = snap.get("pricing", null)
	var player: Variant = snap.get("player", null)
	if not (block is Dictionary) or not (player is Dictionary):
		return ""
	var pricing: Dictionary = block
	var person: Dictionary = player
	var mult: Variant = pricing.get("potential_mult", 1.0)
	var base: Variant = pricing.get("base_value", 0)
	var value: Variant = person.get("value", 0)
	var mult_f := float(mult) if (mult is int or mult is float) else 1.0
	var base_i := int(base) if (base is int or base is float) else 0
	var value_i := int(value) if (value is int or value is float) else 0
	if mult_f > 1.0 and base_i > 0 and base_i < value_i:
		return "(includes youth potential; base %s)" % MarketCurrency.format(base_i)
	return ""


static func player_value_note(breakdown: Dictionary) -> String:
	if not bool(breakdown.get("has_potential_premium", false)):
		return ""
	var base: Variant = breakdown.get("base_value", 0)
	var value: Variant = breakdown.get("value", 0)
	var base_i := int(base) if (base is int or base is float) else 0
	var value_i := int(value) if (value is int or value is float) else 0
	if base_i <= 0 or value_i <= base_i:
		return ""
	return "Includes high-potential youth premium (base value %s) · wage ask reflects current rating." \
		% MarketCurrency.format(base_i)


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


static func _compact_snap(snap: Dictionary, club_name: String) -> String:
	var track := str(snap.get("track", ""))
	var group: Dictionary = snap.get("buyer_group", {})
	var owner := club_name if club_name != "" else "Buyer"
	match track:
		"prospect":
			return _prospect_line(snap)
		"squad_depth":
			return "Squad depth needed · %s has %d of %d %s (best %d OVR)" % [
				owner, int(group.get("depth", 0)), int(group.get("required", 0)),
				group_label(str(group.get("group", ""))), int(group.get("best_ovr", 0))]
		"quality_upgrade":
			var code := str(group.get("group", ""))
			return "Quality upgrade · Best %s %d OVR vs league median %d OVR" % [
				str(GROUP_SINGULAR.get(code, "player")), int(group.get("best_ovr", 0)),
				int(group.get("league_median", 0))]
		"first_option":
			return "First-option match · Parent club's right to match"
		"shed_target":
			return _shed_target_line(group, owner)
		"dev_loan":
			var why := str((snap.get("loan", {}) as Dictionary).get("why", ""))
			return "Development loan · %s" \
				% ("Non-EU quota relief" if why == "non_eu" else "Surplus U21 minutes")
		"option_exercise":
			var kind := str((snap.get("loan", {}) as Dictionary).get("kind", ""))
			return "Loan buy-out · %s" \
				% ("Mandatory obligation" if kind == "obligation" else "Option exercised")
		"free_agent_topup":
			return "Free-agent cover · Matchday squad floor"
	return ""


static func _prospect_line(snap: Dictionary) -> String:
	var pot := int((snap.get("player", {}) as Dictionary).get("pot", 0))
	var median := int((snap.get("buyer_group", {}) as Dictionary).get("league_median", 0))
	var gap := int((snap.get("prospect", {}) as Dictionary).get("pot_gap", pot - median))
	var gap_text := "+%d above league median %d" % [gap, median] if gap >= 0 \
		else "%d below league median %d" % [absi(gap), median]
	return "Prospect target · POT %d (%s)" % [pot, gap_text]


static func _shed_target_line(group: Dictionary, owner: String) -> String:
	var line := "Listed target · Seller marked the player available"
	var required := int(group.get("required", 0))
	if required <= 0:
		return line
	return "%s · %s has %d of %d %s (best %d OVR)" % [line, owner, int(group.get("depth", 0)),
		required, group_label(str(group.get("group", ""))), int(group.get("best_ovr", 0))]


static func _why_lines(snap: Dictionary) -> Array:
	var track := str(snap.get("track", ""))
	var lines: Array = []
	if track == "prospect":
		var block: Dictionary = snap.get("prospect", {})
		lines.append("Scouting source: %s (%sx weight)" % [
			weight_source(str(block.get("weight_kind", "base"))),
			_num(float(block.get("weight", 1.0)))])
	elif track == "dev_loan":
		var loan: Dictionary = snap.get("loan", {})
		var feeder := "Linked feeder club" \
			if bool((snap.get("loan", {}) as Dictionary).get("linked_feeder", false)) \
			else "No feeder link"
		lines.append("Parent squad median %d OVR · %s" % [
			int(loan.get("parent_median", 0)), feeder])
	elif track == "option_exercise":
		var trigger := _trigger_label(str(
			(snap.get("loan", {}) as Dictionary).get("trigger_kind", "")))
		if trigger != "":
			lines.append("Trigger: %s" % trigger)
	return lines


static func _player_lines(snap: Dictionary) -> Array:
	var player: Dictionary = snap.get("player", {})
	var premium := potential_premium_clause(snap)
	var value_line := "Player value %s" % MarketCurrency.format(int(player.get("value", 0)))
	value_line += " " + premium if premium != "" else ""
	var parts := PackedStringArray([value_line])
	var ask := int(player.get("ask", 0))
	if ask > 0:
		parts.append("Asking price %s" % MarketCurrency.format(ask))
	var clause_block: Variant = snap.get("release_clause", null)
	var amount := int((clause_block as Dictionary).get("amount", 0)) \
		if clause_block is Dictionary else 0
	if amount > 0:
		parts.append("Release clause %s" % MarketCurrency.format(amount))
	if bool(player.get("listed", false)):
		parts.append("Listed by seller")
	var lines: Array = [" · ".join(parts)]
	var reasons := pricing_reason_line(snap, true)
	return lines + (["Seller asking-price reasons: %s" % reasons] if reasons != "" else [])


static func _group_lines(group: Dictionary, club_name: String) -> Array:
	var code := str(group.get("group", ""))
	var owner := club_name if club_name != "" else "The buyer"
	var singular := str(GROUP_SINGULAR.get(code, "player"))
	var lines := PackedStringArray([
		"%s has %d of %d %s · Best %s %d OVR · League median %d OVR · Need: %s" % [
			owner, int(group.get("depth", 0)), int(group.get("required", 0)),
			group_label(code), singular, int(group.get("best_ovr", 0)),
			int(group.get("league_median", 0)), severity_band(float(group.get("severity", 0.0)))]])
	var incumbents: Array = group.get("incumbents", [])
	if incumbents.is_empty():
		lines.append("No senior incumbents in this position when the bid was made")
		return lines
	var names := PackedStringArray()
	for raw in incumbents:
		var row: Dictionary = raw
		names.append("%s (%s, age %d, %d OVR)" % [str(row.get("name", "")),
			str(row.get("pos", "")), int(row.get("age", 0)), int(row.get("ovr", 0))])
	lines.append("Incumbents: " + " · ".join(names))
	return lines


static func _finance_lines(snap: Dictionary, current_fee: int) -> Array:
	var finance: Dictionary = snap.get("finance", {})
	var fee := int(finance.get("fee", 0))
	var first := "Available transfer budget %s · Offer %s (%d%% of budget)" % [
		MarketCurrency.format(int(finance.get("budget_before", 0))),
		MarketCurrency.format(fee), int(finance.get("budget_share_pct", 0))]
	if current_fee > 0 and current_fee > fee:
		first += " · Current fee %s" % MarketCurrency.format(current_fee)
	var room := int(finance.get("wage_room_before", -1))
	var room_text := "Uncapped" if room < 0 \
		else "%s/wk" % MarketCurrency.format(int(round(float(room) / 52.0)))
	var second := "Weekly wage room %s · Offered wage %s/wk" % [
		room_text, MarketCurrency.format(int(finance.get("weekly_wage", 0)))]
	var lines: Array = [first, second]
	var clause_block: Variant = snap.get("release_clause", null)
	if clause_block is Dictionary and int((clause_block as Dictionary).get("amount", 0)) > 0:
		var clause: Dictionary = clause_block
		var amount := int(clause.get("amount", 0))
		var effective := current_fee if current_fee > 0 else fee
		if bool(clause.get("capped", false)) and effective <= amount:
			lines.append("Fee was capped at the release clause")
		elif effective >= amount:
			lines.append("Fee meets the release clause")
		else:
			lines.append("Fee is %s below the release clause" \
				% MarketCurrency.format(absi(amount - effective)))
	return lines


static func _clause_suffix(snap: Dictionary, current_fee: int, clause_met: bool) -> String:
	var clause_block: Variant = snap.get("release_clause", null)
	var found := clause_block is Dictionary \
		and int((clause_block as Dictionary).get("amount", 0)) > 0
	if not found:
		return "Release clause met" if clause_met else ""
	var clause: Dictionary = clause_block
	var amount := int(clause.get("amount", 0))
	var finance: Dictionary = snap.get("finance", {})
	var fee := current_fee if current_fee > 0 else int(finance.get("fee", 0))
	if bool(clause.get("capped", false)) and fee <= amount:
		return "Capped at %s release clause" % MarketCurrency.format(amount)
	if fee >= amount:
		return "Release clause met (%s)" % MarketCurrency.format(amount)
	return ""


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
