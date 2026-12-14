class_name MarketWarView
extends RefCounted


const AT_ASK := "AT ASK"


static func layout_for(state: String) -> String:
	return "open" if state == MarketWars.OPEN else "outcome"


static func outcome_kind(state: String) -> String:
	match state:
		MarketWars.SETTLED:
			return "sold"
		MarketWars.BLOCKED:
			return "blocked"
		MarketWars.EXPIRED:
			return "expired"
	return "collapsed"


static func status_line(state: String, war: Dictionary, closed_at: String) -> String:
	match state:
		MarketWars.OPEN:
			return "OPEN · CLOSES %s" % str(war.get("closes_on", ""))
		MarketWars.SETTLED:
			return "SOLD · %s" % closed_at
		MarketWars.COLLAPSED:
			return "COLLAPSED · %s" % closed_at
		MarketWars.BLOCKED:
			return "BLOCKED · %s" % closed_at
		MarketWars.EXPIRED:
			return "EXPIRED · %s" % closed_at
	var shown := state.to_upper()
	if shown == "":
		shown = "CLOSED"
	if closed_at == "":
		return shown
	return "%s · %s" % [shown, closed_at]


static func event_date(events: Array, kind: String) -> String:
	var found := ""
	for row in events:
		var event: Dictionary = row
		if str(event.get("kind", "")) == kind:
			found = str(event.get("date", ""))
	return found


static func last_event_date(events: Array) -> String:
	var found := ""
	for row in events:
		var when := str((row as Dictionary).get("date", ""))
		if when != "":
			found = when
	return found


static func closed_date(events: Array, war: Dictionary) -> String:
	var sold := event_date(events, "settle")
	if sold != "":
		return sold
	var last := last_event_date(events)
	if last != "":
		return last
	return str(war.get("closes_on", ""))


static func winner_of(war: Dictionary, bids: Array, events: Array) -> Dictionary:
	var target := str(war.get("winner_bid_id", ""))
	for row in bids:
		var bid: Dictionary = row
		if target != "" and str(bid.get("id", "")) == target:
			return buyer_of(bid)
	if target == "":
		for row in bids:
			var won: Dictionary = row
			if str(won.get("state", "")) == MarketWars.WON:
				return buyer_of(won)
	var bidder := str(event_bidder(events, "settle"))
	if bidder == "":
		return {}
	return {"id": bidder, "name": club_name(bidder), "country": club_country(bidder),
		"fee": 0}


static func buyer_of(bid: Dictionary) -> Dictionary:
	var buyer := str(bid.get("buyer_id", ""))
	return {"id": buyer, "name": str(bid.get("buyer_name", club_name(buyer))),
		"country": str(bid.get("buyer_country", club_country(buyer))),
		"fee": int(bid.get("fee", 0))}


static func event_bidder(events: Array, kind: String) -> String:
	var found := ""
	for row in events:
		var event: Dictionary = row
		if str(event.get("kind", "")) == kind:
			found = str(event.get("bidder_id", ""))
	return found


static func signed_money(amount: int) -> String:
	var sign := ""
	if amount > 0:
		sign = "+"
	elif amount < 0:
		sign = "−"
	var value := absf(MarketCurrency.shown(absi(amount)))
	if value >= 100000.0:
		return "%s%s%.1fM" % [sign, MarketCurrency.symbol(), value / 1000000.0]
	return sign + MarketCurrency.format(absi(amount))


static func ask_delta(fee: int, ask: int) -> String:
	if ask <= 0:
		return ""
	var delta := fee - ask
	if delta == 0:
		return AT_ASK
	var pct := int(round(float(delta) * 100.0 / float(ask)))
	return "%s (%s%d%%)" % [signed_money(delta), "+" if pct > 0 else "−", absi(pct)]


static func bid_note(bid: Dictionary, lead: bool, picked: String, ask: int) -> String:
	var parts := PackedStringArray()
	if lead:
		parts.append("LEAD")
	if ask > 0:
		var versus := ask_delta(int(bid.get("fee", 0)), ask)
		if versus != "":
			parts.append(versus)
	if picked != "" and str(bid.get("id", "")) == picked:
		parts.append("SELECTED")
	if not bool(bid.get("live", true)):
		var state := str(bid.get("state", "")).to_upper()
		if state != "":
			parts.append(state)
	return " · ".join(parts)


static func timeline(events: Array) -> Array:
	var out: Array = []
	for row in events:
		var event: Dictionary = row
		var kind := str(event.get("kind", ""))
		var bidder := str(event.get("bidder_id", ""))
		var detail := str(event.get("detail", ""))
		var label := kind.to_upper()
		var right := ""
		match kind:
			"open":
				label = "OPENED"
				right = club_name(bidder) if bidder != "" else ""
			"join":
				label = "JOINED"
				right = club_name(bidder)
			"raise":
				label = "RAISED"
				right = club_name(bidder)
			"withdraw":
				label = "WITHDREW"
				right = withdraw_note(bidder, detail)
			"settle":
				label = "SOLD"
				right = club_name(bidder)
			"collapse":
				label = "COLLAPSED"
				right = reason_label(detail)
			"block":
				label = "BLOCKED"
			_:
				right = reason_label(detail)
		out.append({"date": str(event.get("date", "")), "kind": kind, "label": label,
			"right": right, "reason": right, "detail": right})
	return out


static func withdraw_note(bidder: String, code: String) -> String:
	var who := club_name(bidder)
	var why := reason_label(code)
	if who == "" or why == "":
		return who if who != "" else why
	return "%s · %s" % [who, why]


static func reason_label(code: String) -> String:
	match code:
		"no_bids":
			return "No bids"
		"season_end":
			return "Window closed"
		"ai_withdraw":
			return "Withdrew"
		"no_valid_bid":
			return "No valid bid"
		"outbid":
			return "Outbid"
		"blocked":
			return "Window blocked"
		"failed":
			return "Deal failed"
		"":
			return ""
	if code.find("_") < 0:
		return code
	return ""


static func outcome_note(kind: String, events: Array, player: String) -> String:
	match kind:
		"collapsed":
			var reason := reason_label(collapse_reason(events))
			return reason if reason != "" else "Bidding collapsed."
		"blocked":
			return "No club may sign %s this window." % player
		"expired":
			return "This negotiation expired."
	return ""


static func collapse_reason(events: Array) -> String:
	var found := ""
	for row in events:
		var event: Dictionary = row
		if str(event.get("kind", "")) == "collapse":
			found = str(event.get("detail", ""))
	return found


static func club_name(club_id: String) -> String:
	if club_id == "":
		return ""
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id


static func club_country(club_id: String) -> String:
	return EntityLabel.club_country(club_id)
