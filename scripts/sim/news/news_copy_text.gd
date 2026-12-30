class_name NewsCopyText
extends RefCounted


const FALLBACK_REASON := "the move did not clear the rules"
const FALLBACK_REGISTRATION := "registration rules blocked the move"
const MAX_HEADLINE := 72
const MAX_DECK := 160
const MIN_WORDS := 4
const MAX_WORDS := 14
const GENERIC_HEADLINE := "FOOTBALL UPDATE ON THE DAY"
const GENERIC_DECK := "The latest story from the football world brings the key facts and context."
const EMPTY_VALUES := ["", "<null>", "null", "None"]


static func clean(value: Variant) -> String:
	if value == null:
		return ""
	if value is float or value is int:
		return str(value)
	var text := str(value).strip_edges()
	if EMPTY_VALUES.has(text):
		return ""
	while text.find("  ") >= 0:
		text = text.replace("  ", " ")
	return text


static func tidy(text: String) -> String:
	var out := text
	while out.find("  ") >= 0:
		out = out.replace("  ", " ")
	out = out.replace(" ,", ",")
	out = out.replace(" .", ".")
	out = out.replace("..", ".")
	return out.strip_edges()


static func reason(code: String) -> String:
	var key := clean(code)
	if key == "":
		return FALLBACK_REASON
	var out := tidy(clean(LeagueInterestNewsCopy.short_reason(key)))
	if out == "" or out == key or out.find("_") >= 0:
		return FALLBACK_REASON
	return out


static func registration(code: String) -> String:
	var key := clean(code)
	if key == "":
		return FALLBACK_REGISTRATION
	var out := tidy(clean(LeagueInterestNewsCopy.humanize_registration(key)))
	if out == "" or out == key or out.find("_") >= 0:
		return FALLBACK_REGISTRATION
	return out


static func reason_for(facts: Dictionary, kind: String = "") -> String:
	if kind == "unregistered":
		return registration_for(facts)
	var text := clean(facts.get("reason_text", ""))
	if text != "":
		return reason(text) if text.find("_") >= 0 else tidy(text)
	var code := clean(facts.get("reason_code", ""))
	if code != "":
		return reason(code)
	var detail := clean(facts.get("detail_text", ""))
	if detail != "":
		return reason(detail) if detail.find("_") >= 0 else tidy(detail)
	var raw := clean(facts.get("detail", ""))
	if raw != "":
		return reason(raw) if raw.find("_") >= 0 else tidy(raw)
	return ""


static func registration_for(facts: Dictionary) -> String:
	var text := clean(facts.get("reason_text", ""))
	if text != "" and text.find("_") < 0:
		return tidy(text)
	var code := clean(facts.get("reason_code", ""))
	if code == "":
		code = clean(facts.get("detail", ""))
	if code == "":
		code = clean(facts.get("detail_text", ""))
	if code == "":
		return FALLBACK_REGISTRATION
	return registration(code)


static func detail_for(facts: Dictionary, kind: String = "") -> String:
	var raw := clean(facts.get("detail", ""))
	var text := clean(facts.get("detail_text", ""))
	if raw == "first_option" or text.to_lower() == "first option":
		return "first option"
	if text != "":
		if kind == "unregistered":
			return registration(text)
		return reason(text) if text.find("_") >= 0 else tidy(text)
	if raw != "":
		if kind == "unregistered":
			return registration(raw)
		return registration(raw) if kind == "ffp_embargo" else reason(raw)
	return ""


static func render(template: String, slots: Dictionary) -> String:
	var out := template
	var idx := out.find("{")
	while idx >= 0:
		var end := out.find("}", idx + 1)
		if end < 0:
			return ""
		var key := out.substr(idx + 1, end - idx - 1)
		var value := clean(slots.get(key, ""))
		if value == "":
			return ""
		out = out.substr(0, idx) + value + out.substr(end + 1)
		idx = out.find("{", idx + value.length())
	if out.find("}") >= 0:
		return ""
	return tidy(out)


static func choose(rng: RandomNumberGenerator, variants: Array, slots: Dictionary) -> String:
	if variants.is_empty():
		return ""
	var start := rng.randi_range(0, variants.size() - 1)
	for step in range(variants.size()):
		var text := render(str(variants[(start + step) % variants.size()]), slots)
		if text != "":
			return text
	return ""


static func headline_ok(text: String) -> bool:
	if text == "" or text.length() > MAX_HEADLINE:
		return false
	if text.ends_with("."):
		return false
	var words := text.split(" ", false)
	return words.size() >= MIN_WORDS and words.size() <= MAX_WORDS


static func choose_headline(rng: RandomNumberGenerator, variants: Array, slots: Dictionary) -> String:
	if variants.is_empty():
		return ""
	var start := rng.randi_range(0, variants.size() - 1)
	for step in range(variants.size()):
		var text := render(str(variants[(start + step) % variants.size()]), slots)
		if text == "":
			continue
		text = tidy(text.to_upper()).trim_suffix(".")
		if headline_ok(text):
			return text
	return GENERIC_HEADLINE


static func deck_ok(text: String) -> bool:
	return text != "" and text.length() <= MAX_DECK and text.ends_with(".")


static func choose_deck(rng: RandomNumberGenerator, variants: Array, slots: Dictionary) -> String:
	if variants.is_empty():
		return GENERIC_DECK
	var start := rng.randi_range(0, variants.size() - 1)
	for step in range(variants.size()):
		var text := render(str(variants[(start + step) % variants.size()]), slots)
		if text == "":
			continue
		if not text.ends_with("."):
			text += "."
		if deck_ok(text):
			return text
	return GENERIC_DECK


const STATUS := {
	"signed": "SIGNED", "forced": "SIGNED", "war_resolved": "SIGNED",
	"blocked": "DEAL BLOCKED", "war_blocked": "DEAL BLOCKED",
	"failed": "DEAL FAILED", "war_collapsed": "DEAL FAILED",
	"interest_open": "BID OPEN", "bid_raised": "BID RAISED",
	"bid_withdrawn": "BID WITHDRAWN", "rumour": "RUMOUR",
	"unregistered": "UNREGISTERED", "loan": "LOAN",
	"loan_converted": "LOAN CONVERTED", "loan_option": "LOAN OPTION",
	"loan_recall": "LOAN RECALL", "loan_expiry": "LOAN EXPIRED",
	"shed": "SHED", "relisted": "RELISTED", "released": "RELEASED",
	"ffp_embargo": "FFP EMBARGO", "ffp_lift": "FFP LIFT",
	"ffp_book": "FFP BOOK", "ffp_clear": "FFP CLEAR",
	"link_affiliation_formed": "AFFILIATION FORMED",
	"link_affiliation_ended": "AFFILIATION ENDED",
	"link_pact_formed": "PACT FORMED", "link_pact_ended": "PACT ENDED",
	"promoted": "PROMOTED",
}


static func status_label(kind: String, state: Variant = "") -> String:
	var key := clean(kind).to_lower()
	if STATUS.has(key):
		return str(STATUS[key])
	var fallback := clean(state)
	if fallback != "":
		return fallback.replace("_", " ").to_upper()
	if key == "":
		return "TRANSFER UPDATE"
	return key.replace("_", " ").to_upper()


static func score_text(facts: Dictionary) -> String:
	var out := "%d–%d" % [int(facts.get("home_goals", 0)), int(facts.get("away_goals", 0))]
	var ph := int(facts.get("pens_home", -1))
	var pa := int(facts.get("pens_away", -1))
	if ph >= 0 and pa >= 0:
		out += " (PENS %d–%d)" % [ph, pa]
	if int(facts.get("extra_time", 0)) != 0:
		out += " (AET)"
	return out


static func scorers_text(facts: Dictionary) -> String:
	var raw: Variant = facts.get("scorers", [])
	if not (raw is Array):
		return ""
	var parts: Array = []
	for item in raw:
		if not (item is Dictionary):
			continue
		var scorer: Dictionary = item
		var name := clean(scorer.get("player_name", ""))
		if name == "":
			continue
		var text := "%s %d'" % [name, int(scorer.get("minute", 0))]
		parts.append(text)
	return ", ".join(parts)


static func row_facts(row: Dictionary) -> Dictionary:
	var direct: Variant = row.get("facts", null)
	if direct is Dictionary:
		return direct
	var raw := str(row.get("facts_json", ""))
	if raw == "":
		return {}
	var json := JSON.new()
	if json.parse(raw) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


static func paragraph(rng: RandomNumberGenerator, full: Array, short: Array, generic: String,
		slots: Dictionary) -> String:
	var text := choose(rng, full, slots)
	if text == "":
		for raw in short:
			var fallback := render(str(raw), slots)
			if fallback != "":
				text = fallback
				break
	if text == "":
		text = render(generic, slots)
	if text == "":
		text = generic
	if not text.ends_with("."):
		text += "."
	return tidy(text)
