class_name NewsCopySaga
extends RefCounted


const MAX_STAGES := 100
const FALLBACK_TEXT := "A transfer update was recorded."


static func build(article: Dictionary, stages: Array) -> Array:
	if NewsCopyText.clean(article.get("category", "")) != "transfers":
		return []
	var saga_key := NewsCopyText.clean(article.get("saga_key", ""))
	if saga_key == "":
		return []
	var rows := _merged(article, stages)
	if rows.size() < 2:
		return []
	var current_id := int(article.get("id", 0))
	var out: Array = []
	for row in rows:
		var facts := NewsCopyText.row_facts(row)
		var date := NewsCopyText.clean(row.get("date", ""))
		var label := FixtureCalendar.day_label(date)
		if label == "":
			label = date if date != "" else "UNDATED"
		out.append({
			"date": date,
			"date_label": label,
			"kind": NewsCopyText.clean(row.get("kind", "")),
			"text": stage_text(NewsCopyText.clean(row.get("kind", "")), facts),
			"current": int(row.get("id", 0)) == current_id,
		})
	return out


static func _merged(article: Dictionary, stages: Array) -> Array:
	var by_id := {}
	var order: Array = []
	var all: Array = [article]
	for raw in stages:
		if raw is Dictionary:
			all.append(raw)
	for raw in all:
		var row: Dictionary = raw
		var key := int(row.get("id", 0))
		if key <= 0:
			key = -order.size() - 1
		if by_id.has(key):
			continue
		by_id[key] = row
		order.append(row)
	order.sort_custom(_before)
	if order.size() > MAX_STAGES:
		order = order.slice(0, MAX_STAGES)
	return order


static func _before(a: Dictionary, b: Dictionary) -> bool:
	var da := str(a.get("date", ""))
	var db := str(b.get("date", ""))
	if da != db:
		return da < db
	return int(a.get("id", 0)) < int(b.get("id", 0))


static func stage_text(kind: String, facts: Dictionary) -> String:
	var player := NewsCopyText.clean(facts.get("player_name", ""))
	var buyer := NewsCopyFacts.buyer(facts)
	var seller := NewsCopyText.clean(facts.get("from_club_name", ""))
	var club := NewsCopyText.clean(facts.get("club_name", ""))
	var fee := int(facts.get("fee", 0))
	var reason := NewsCopyText.reason_for(facts, kind)
	match kind:
		"signed", "forced", "war_resolved":
			return _joined(player, buyer, seller, fee, "")
		"loan":
			return _joined(player, buyer, seller, fee, "on loan ")
		"loan_converted":
			return _joined(player, buyer, seller, fee, "")
		"interest_open":
			return _sentence(_actor_target(buyer, "opened the bidding for", player))
		"bid_raised":
			if _first_option(facts):
				return _sentence(_actor_target(buyer, "matched the leading offer for", player))
			return _sentence(_actor_target(buyer, "raised their bid for", player))
		"bid_withdrawn":
			return _sentence(_actor_target(buyer, "withdrew from the race for", player))
		"failed", "blocked", "war_blocked", "war_collapsed":
			return _failed(seller, buyer, reason)
		"unregistered":
			return _unregistered(player, buyer, NewsCopyText.registration_for(facts))
		"ffp_embargo":
			return _club_action(club, "was placed under an FFP embargo")
		"ffp_book":
			return _club_action(club, "was charged under FFP rules")
		"ffp_lift":
			return _club_action(club, "had its FFP embargo lifted")
		"ffp_clear":
			return _club_action(club, "cleared its FFP obligations")
		"shed", "relisted", "released":
			return _listing(kind, club, player)
		"link_affiliation_formed":
			return _clubs_join(seller, buyer, "formed a club affiliation")
		"link_affiliation_ended":
			return _clubs_join(seller, buyer, "ended their club affiliation")
		"link_pact_formed":
			return _clubs_join(seller, buyer, "formed a scouting pact")
		"link_pact_ended":
			return _clubs_join(seller, buyer, "ended their scouting pact")
		"loan_option":
			return _sentence(_actor_target(buyer, "agreed an option to sign", player))
		"loan_recall":
			return _loan_recall(player, seller, buyer)
		"loan_expiry":
			if player != "" and buyer != "":
				return "%s ended their loan at %s." % [player, buyer]
			if player != "":
				return "%s saw their loan come to an end." % player
			return "A loan spell came to an end."
		"rumour":
			return _sentence(_actor_target(buyer, "were linked with", player))
		"promoted":
			return _promoted(player, club)
	return _fallback(kind, player, buyer, club, seller)


static func _first_option(facts: Dictionary) -> bool:
	var raw := NewsCopyText.clean(facts.get("detail", ""))
	var text := NewsCopyText.clean(facts.get("detail_text", "")).to_lower()
	return raw == "first_option" or text == "first option"


static func _joined(player: String, buyer: String, seller: String, fee: int,
		loan: String) -> String:
	var parts: Array = []
	if player != "" and buyer != "":
		parts.append("%s joined %s" % [player, buyer])
	elif player != "":
		parts.append("%s completed a move" % player)
	elif buyer != "":
		parts.append("%s completed a signing" % buyer)
	else:
		parts.append("A transfer was completed")
	if loan != "":
		parts.append("on loan" if seller == "" else "on loan from %s" % seller)
	elif seller != "":
		parts.append("from %s" % seller)
	if fee > 0:
		parts.append("for %s" % MarketCurrency.format(fee))
	return " ".join(parts) + "."


static func _actor_target(actor: String, verb: String, target: String) -> String:
	if actor != "" and target != "":
		return "%s %s %s" % [actor, verb, target]
	if actor != "":
		return "%s %s" % [actor, verb.replace(" for", "").replace(" with", "")]
	if target != "":
		return "%s %s" % [verb.capitalize(), target]
	return "A transfer update was recorded"


static func _failed(seller: String, buyer: String, reason: String) -> String:
	var why := reason if reason != "" else NewsCopyText.FALLBACK_REASON
	if seller != "" and buyer != "":
		return "The move from %s to %s did not go through: %s." % [seller, buyer, why]
	if buyer != "":
		return "The move to %s did not go through: %s." % [buyer, why]
	if seller != "":
		return "The move from %s did not go through: %s." % [seller, why]
	return "The transfer did not go through: %s." % why


static func _unregistered(player: String, buyer: String, why: String) -> String:
	if player != "" and buyer != "":
		return "%s signed for %s but registration was blocked: %s." % [player, buyer, why]
	if buyer != "":
		return "The signing by %s was blocked at registration: %s." % [buyer, why]
	if player != "":
		return "%s signed but registration was blocked: %s." % [player, why]
	return "The signing was blocked at registration: %s." % why


static func _club_action(club: String, action: String) -> String:
	if club != "":
		return "%s %s." % [club, action]
	return "A club %s." % action


static func _listing(kind: String, club: String, player: String) -> String:
	var verb := "shed"
	if kind == "relisted":
		verb = "relisted"
	elif kind == "released":
		verb = "released"
	if club != "" and player != "":
		return "%s %s %s." % [club, verb, player]
	if club != "":
		return "%s %s a squad player." % [club, verb] if kind != "shed" \
			else "%s made a squad list change." % club
	if player != "":
		return "A club %s %s." % [verb, player]
	return "A squad list update was recorded."


static func _clubs_join(seller: String, buyer: String, action: String) -> String:
	if seller != "" and buyer != "":
		return "%s and %s %s." % [seller, buyer, action]
	if seller != "":
		return "%s %s." % [seller, action]
	if buyer != "":
		return "%s %s." % [buyer, action]
	return "A club link update was recorded."


static func _loan_recall(player: String, seller: String, buyer: String) -> String:
	if seller != "" and player != "" and buyer != "":
		return "%s recalled %s from %s." % [seller, player, buyer]
	if player != "" and buyer != "":
		return "%s was recalled from their loan at %s." % [player, buyer]
	if player != "":
		return "%s was recalled from loan." % player
	return "A loan recall was recorded."


static func _promoted(player: String, club: String) -> String:
	if player != "" and club != "":
		return "%s was promoted by %s." % [player, club]
	if player != "":
		return "%s was promoted." % player
	if club != "":
		return "%s made a youth promotion." % club
	return "A youth promotion was recorded."


static func _fallback(kind: String, player: String, buyer: String, club: String,
		seller: String) -> String:
	if player != "" and buyer != "":
		return "%s and %s were involved in a transfer update." % [player, buyer]
	if player != "":
		return "A transfer update involving %s was recorded." % player
	if club != "":
		return "A transfer update involving %s was recorded." % club
	if buyer != "":
		return "A transfer update involving %s was recorded." % buyer
	if seller != "":
		return "A transfer update involving %s was recorded." % seller
	var label := kind.replace("_", " ") if kind != "" else "transfer"
	return "A %s update was recorded." % label


static func _sentence(text: String) -> String:
	var out := NewsCopyText.tidy(text)
	if out == "":
		return FALLBACK_TEXT
	if not out.ends_with("."):
		out += "."
	return out
