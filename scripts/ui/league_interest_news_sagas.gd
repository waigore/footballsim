class_name LeagueInterestNewsSagas
extends RefCounted


const BID_KINDS := ["interest_open", "bid_raised", "bid_withdrawn"]
const MAX_STAGES := 5


static func build(grouped: Dictionary, context: Dictionary) -> Array:
	var cards: Array = []
	for raw_key in grouped:
		var key := str(raw_key)
		var rows: Array = grouped[raw_key]
		if rows.is_empty():
			continue
		cards.append(_card(key, rows, context))
	return cards


static func _card(key: String, rows: Array, context: Dictionary) -> Dictionary:
	var cut := key.find("|")
	var kind := key.substr(0, cut) if cut > 0 else ""
	var ref_id := key.substr(cut + 1) if cut > 0 else key
	var names := _names(rows, context)
	var record := _record(kind, ref_id, rows, context)
	var seller_id := str(record.get("seller_id", ""))
	var buyer_id := str(record.get("buyer_id", ""))
	var player_id := str(record.get("player_id", ""))
	var seller_name := _club_display(seller_id, names, rows)
	var buyer_name := _club_display(buyer_id, names, rows)
	var player_name := _player_display(player_id, names, rows)
	var stages := _stages(rows, seller_id, buyer_id)
	var start := maxi(stages.size() - MAX_STAGES, 0)
	var visible: Array = []
	for index in range(start, stages.size()):
		var stage: Dictionary = stages[index]
		var stage_buyer_id := str(stage["actor"]) if str(stage["actor"]) != "" else buyer_id
		var stage_buyer := _club_display(stage_buyer_id, names, rows)
		visible.append({
			"date": str(stage["date"]),
			"date_label": LeagueInterestNewsCopy.day_label(str(stage["date"])),
			"text": LeagueInterestNewsCopy.stage_line(str(stage["kind"]), str(stage["detail"]),
				stage["payload"], stage_buyer, player_name),
			"kind": str(stage["kind"]),
			"new": bool(stage["new"]),
		})
	var latest: Dictionary = stages[stages.size() - 1]
	var outcome := LeagueInterestNewsCopy.outcome_line(str(latest["kind"]),
		str(latest["detail"]), latest["payload"], buyer_name)
	var fresh := false
	for stage in stages:
		if bool((stage as Dictionary).get("new", false)):
			fresh = true
			break
	var clubs: Array = []
	_push_club(clubs, seller_id)
	_push_club(clubs, buyer_id)
	for row in rows:
		_push_club(clubs, str((row as Dictionary).get("club_id", "")))
		_push_club(clubs, str((row as Dictionary).get("other_club_id", "")))
	var first: Dictionary = rows[0]
	var card_id := int(first.get("id", 0))
	var rationale_raw := ""
	var fee := 0
	var clause_met := false
	if kind == "war":
		var war: Dictionary = (context.get("wars", {}) as Dictionary).get(ref_id, {})
		rationale_raw = str(war.get("rationale", ""))
		fee = int(war.get("fee", 0))
		clause_met = int(war.get("clause_met", 0)) == 1
	elif kind == "deal":
		var deal: Dictionary = (context.get("deals", {}) as Dictionary).get(ref_id, {})
		rationale_raw = str(deal.get("rationale", ""))
		fee = int(deal.get("fee", 0))
		clause_met = int(deal.get("clause_met", 0)) == 1
	var rationale := MarketRationaleCopy.compact(rationale_raw, buyer_name, fee, clause_met)
	for row in rows:
		card_id = mini(card_id, int((row as Dictionary).get("id", 0)))
	var door := ""
	if kind == "war" and ref_id != "":
		door = "war:" + ref_id
	elif kind == "deal" and ref_id != "":
		door = "deal:" + ref_id
	return {
		"id": card_id, "kind": "transfer", "group": "transfers", "badge": "TRANSFER",
		"date": str(latest["date"]), "club_id": buyer_id if buyer_id != "" else seller_id,
		"club_name": buyer_name if buyer_name != "" else seller_name,
		"other_club_id": seller_id, "other_club_name": seller_name,
		"club_ids": clubs, "headline": player_name.to_upper(), "detail": outcome,
		"outcome": outcome, "rationale": rationale, "player_id": player_id,
		"player_name": player_name,
		"seller_id": seller_id, "seller_name": seller_name,
		"buyer_id": buyer_id, "buyer_name": buyer_name,
		"saga": true, "saga_key": key, "sort_key": key,
		"ref_kind": kind, "ref_id": ref_id,
		"stages": visible, "earlier": stages.size() - visible.size(),
		"stage_total": stages.size(), "new": fresh, "door": door,
	}


static func _record(kind: String, ref_id: String, rows: Array,
		context: Dictionary) -> Dictionary:
	var seller := ""
	var buyer := ""
	var player := ""
	if kind == "war":
		var war: Dictionary = (context.get("wars", {}) as Dictionary).get(ref_id, {})
		if not war.is_empty():
			seller = str(war.get("from_club_id", ""))
			buyer = str(war.get("buyer_id", ""))
			player = str(war.get("resolved_player_id", war.get("player_id", "")))
	elif kind == "deal":
		var deal: Dictionary = (context.get("deals", {}) as Dictionary).get(ref_id, {})
		if not deal.is_empty():
			seller = str(deal.get("from_club_id", ""))
			buyer = str(deal.get("to_club_id", ""))
			player = str(deal.get("player_id", ""))
	if seller == "" and buyer == "" and player == "":
		var row: Dictionary = rows[0]
		seller = str(row.get("club_id", ""))
		buyer = str(row.get("other_club_id", ""))
		player = str(row.get("player_id", ""))
	return {"seller_id": seller, "buyer_id": buyer, "player_id": player}


static func _stages(rows: Array, seller_id: String, _buyer_id: String) -> Array:
	var by_key := {}
	for raw in rows:
		var row: Dictionary = raw
		var subkind := str(row.get("subkind", ""))
		var date := str(row.get("date", ""))
		var payload := LeagueInterestNewsCopy.payload_dict(str(row.get("payload", "")))
		var detail := LeagueInterestNewsCopy.safe_text(payload.get("detail", ""))
		var actor := _actor(row, subkind, seller_id)
		var stage_key := "%s|%s|%s|%s" % [subkind, date, actor, detail]
		var row_id := int(row.get("id", 0))
		if not by_key.has(stage_key):
			by_key[stage_key] = {"kind": subkind, "date": date, "actor": actor,
				"detail": detail, "payload": payload, "new": false, "sort_id": row_id}
		var stage: Dictionary = by_key[stage_key]
		if int(row.get("viewed", 0)) == 0:
			stage["new"] = true
		if (stage["payload"] as Dictionary).is_empty() and not payload.is_empty():
			stage["payload"] = payload
		stage["sort_id"] = mini(int(stage["sort_id"]), row_id)
	var stages: Array = by_key.values()
	stages.sort_custom(func(left, right):
		var a: Dictionary = left
		var b: Dictionary = right
		if str(a["date"]) != str(b["date"]):
			return str(a["date"]) < str(b["date"])
		var rank_a := _rank(str(a["kind"]))
		var rank_b := _rank(str(b["kind"]))
		if rank_a != rank_b:
			return rank_a < rank_b
		return int(a["sort_id"]) < int(b["sort_id"]))
	return stages


static func _rank(kind: String) -> int:
	match kind:
		"rumour":
			return 5
		"interest_open":
			return 10
		"bid_raised":
			return 20
		"bid_withdrawn":
			return 30
		"war_resolved":
			return 40
		"failed", "blocked", "war_collapsed", "war_blocked":
			return 50
		"signed", "forced":
			return 60
		"unregistered":
			return 70
	return 45


static func _actor(row: Dictionary, subkind: String, seller_id: String) -> String:
	if not BID_KINDS.has(subkind):
		return ""
	var club := str(row.get("club_id", ""))
	var other := str(row.get("other_club_id", ""))
	if seller_id != "" and club == seller_id:
		return other
	if seller_id != "" and other == seller_id:
		return club
	return other if other != "" else club


static func _names(rows: Array, context: Dictionary) -> Dictionary:
	var clubs := {}
	var players := {}
	for raw in rows:
		var row: Dictionary = raw
		_put_name(clubs, str(row.get("club_id", "")), str(row.get("club_name", "")))
		_put_name(clubs, str(row.get("other_club_id", "")), str(row.get("other_name", "")))
		_put_name(players, str(row.get("player_id", "")), str(row.get("player_name", "")))
	var known_clubs: Dictionary = context.get("clubs", {})
	for id in known_clubs:
		_put_name(clubs, str(id), str(known_clubs[id]))
	var known_players: Dictionary = context.get("players", {})
	for id in known_players:
		_put_name(players, str(id), str(known_players[id]))
	return {"clubs": clubs, "players": players}


static func _put_name(target: Dictionary, id: String, value: String) -> void:
	if id == "":
		return
	var text := LeagueInterestNewsCopy.safe_text(value)
	if text != "":
		target[id] = text


static func _club_display(club_id: String, names: Dictionary, rows: Array) -> String:
	if club_id == "":
		return ""
	var clubs: Dictionary = names.get("clubs", {})
	if clubs.has(club_id) and str(clubs[club_id]) != "":
		return str(clubs[club_id])
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("club_id", "")) == club_id:
			var name := LeagueInterestNewsCopy.safe_text(row.get("club_name", ""))
			if name != "":
				return name
		if str(row.get("other_club_id", "")) == club_id:
			var other := LeagueInterestNewsCopy.safe_text(row.get("other_name", ""))
			if other != "":
				return other
	return club_id


static func _player_display(player_id: String, names: Dictionary, rows: Array) -> String:
	if player_id != "":
		for raw in rows:
			var row: Dictionary = raw
			if str(row.get("player_id", "")) == player_id:
				var name := LeagueInterestNewsCopy.safe_text(row.get("player_name", ""))
				if name != "":
					return name
		var players: Dictionary = names.get("players", {})
		if players.has(player_id) and str(players[player_id]) != "":
			return str(players[player_id])
	for raw in rows:
		var row: Dictionary = raw
		var name := LeagueInterestNewsCopy.safe_text(row.get("player_name", ""))
		if name != "":
			return name
		var pid := str(row.get("player_id", ""))
		if pid != "":
			return pid
	return ""


static func _push_club(ids: Array, value: String) -> void:
	if value != "" and not ids.has(value):
		ids.append(value)
