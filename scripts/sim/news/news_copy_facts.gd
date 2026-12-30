class_name NewsCopyFacts
extends RefCounted


const MOVE_KINDS := ["signed", "forced", "war_resolved", "interest_open", "bid_raised",
	"bid_withdrawn", "rumour", "failed", "blocked", "war_blocked", "war_collapsed",
	"unregistered", "loan", "loan_converted", "loan_option", "loan_recall", "loan_expiry"]


static func build(category: String, kind: String, facts: Dictionary,
		stage_count: int = 0) -> Array:
	match category:
		"transfers":
			return _transfers(kind, facts, stage_count)
		"competitions":
			return _competitions(kind, facts)
		"managers":
			return _managers(kind, facts)
		"players":
			return _players(kind, facts)
	return []


static func _transfers(kind: String, facts: Dictionary, stage_count: int) -> Array:
	var rows: Array = []
	_add(rows, "PLAYER", NewsCopyText.clean(facts.get("player_name", "")))
	var seller := NewsCopyText.clean(facts.get("from_club_name", ""))
	if seller == "" and MOVE_KINDS.has(kind):
		seller = "FREE AGENT"
	_add(rows, "FROM", seller)
	_add(rows, "TO", buyer(facts))
	var fee := int(facts.get("fee", 0))
	if fee > 0:
		_add(rows, "FEE", MarketCurrency.format(fee))
	var ask := int(facts.get("ask", 0))
	if ask > 0:
		_add(rows, "ASK", MarketCurrency.format(ask))
	_add(rows, "STATUS", NewsCopyText.status_label(kind, facts.get("state", "")))
	_add(rows, "REASON", NewsCopyText.reason_for(facts, kind))
	if stage_count > 1:
		_add(rows, "SAGA", "%d STAGES" % stage_count)
	return rows


static func _competitions(_kind: String, facts: Dictionary) -> Array:
	var rows: Array = []
	var comp := NewsCopyText.clean(facts.get("competition_name", ""))
	if comp == "":
		comp = NewsCopyText.clean(facts.get("competition_short", ""))
	_add(rows, "COMPETITION", comp)
	_add(rows, "STAGE", NewsCopyText.clean(facts.get("stage_name", "")))
	if NewsCopyText.clean(facts.get("fixture_id", "")) != "":
		_add(rows, "SCORE", NewsCopyText.score_text(facts))
		_add(rows, "SCORERS", NewsCopyText.scorers_text(facts))
		var detail := "FAST SIM" if bool(facts.get("summary_only", false)) else "FULL SIM"
		_add(rows, "DETAIL", detail)
	return rows


static func _managers(kind: String, facts: Dictionary) -> Array:
	var rows: Array = []
	_add(rows, "MANAGER", NewsCopyText.clean(facts.get("manager_name", "")))
	var club := NewsCopyText.clean(facts.get("club_name", ""))
	if club == "":
		club = NewsCopyText.clean(facts.get("other_club_name", ""))
	_add(rows, "CLUB", club)
	_add(rows, "FROM", NewsCopyText.clean(facts.get("from_club_name", "")))
	_add(rows, "REASON", NewsCopyText.reason_for(facts, kind))
	return rows


static func _players(kind: String, facts: Dictionary) -> Array:
	var rows: Array = []
	_add(rows, "PLAYER", NewsCopyText.clean(facts.get("player_name", "")))
	_add(rows, "CLUB", NewsCopyText.clean(facts.get("club_name", "")))
	_add(rows, "EVENT", event_label(kind, facts))
	_add(rows, "RETURN", NewsCopyText.clean(
		FixtureCalendar.day_label(NewsCopyText.clean(facts.get("due_on", "")))))
	var matches := int(facts.get("matches", 0))
	if matches > 0:
		_add(rows, "MATCHES", "%d MATCHES" % matches)
	var value := int(facts.get("milestone_value", 0))
	if value > 0:
		_add(rows, "VALUE", str(value))
	return rows


static func buyer(facts: Dictionary) -> String:
	var name := NewsCopyText.clean(facts.get("to_club_name", ""))
	if name == "":
		name = NewsCopyText.clean(facts.get("other_club_name", ""))
	return name


static func event_label(kind: String, facts: Dictionary) -> String:
	var key := NewsCopyText.clean(kind).to_lower()
	if key == "injury":
		var grade := NewsCopyText.clean(facts.get("grade", "")).to_upper()
		return "INJURY" if grade == "" else "INJURY · " + grade
	if key == "suspension":
		var reason := NewsCopyText.reason_for(facts, key).to_upper()
		return "SUSPENSION" if reason == "" else "SUSPENSION · " + reason
	var label := NewsCopyText.clean(facts.get("milestone_label", "")).to_upper()
	if label != "":
		return label
	if key == "":
		return "UPDATE"
	return key.replace("_", " ").to_upper()


static func _add(rows: Array, label: String, value: Variant) -> void:
	var text := NewsCopyText.clean(value)
	if text == "":
		return
	rows.append({"label": label, "value": text})
