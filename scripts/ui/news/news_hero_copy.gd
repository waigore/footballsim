class_name NewsHeroCopy
extends RefCounted


static func build(article: Dictionary, facts: Dictionary, card_copy: Dictionary, kind: String,
		currency: String = "") -> Dictionary:
	var article_kind := str(article.get("kind", facts.get("kind", "")))
	var category := str(article.get("category", card_copy.get("category", "")))
	var cat_label := NewsCopyText.clean(card_copy.get("category_label", "")).to_upper()
	if cat_label == "":
		cat_label = NewsCopy.category_label(category).to_upper()
	if cat_label == "":
		cat_label = "NEWS"
	var date_src := str(article.get("date", card_copy.get("date", "")))
	var out := {"category": cat_label, "date": FixtureCalendar.day_label(date_src).to_upper(),
		"left": "", "right": "", "center": "", "fee": "", "info": "", "stats": "",
		"status": "", "flag_l": "", "flag_r": "", "arrow": "→", "prefix": ""}
	match kind:
		"transfer_route":
			var seller := "from_club_" if str(facts.get("from_club_id", "")) != "" else ""
			var buyer := "to_club_" if str(facts.get("to_club_id", "")) != "" \
				else ("other_club_" if str(facts.get("other_club_id", "")) != "" else "")
			out["left"] = _abbr(facts, seller, "FREE")
			out["right"] = _abbr(facts, buyer, "IN")
			out["flag_l"] = str(facts.get(seller + "country", "")) if seller != "" else ""
			out["flag_r"] = str(facts.get(buyer + "country", "")) if buyer != "" else ""
			var fee := NewsProceduralTex.number(facts, "fee", 0.0)
			var bid := NewsProceduralTex.number(facts, "bid", 0.0)
			if bid <= 0.0:
				bid = NewsProceduralTex.number(facts, "lead_bid", 0.0)
			var amount := fee if fee > 0.0 else bid
			var ask := NewsProceduralTex.number(facts, "ask", 0.0)
			var code := currency if currency != "" else MarketCurrency.default_code()
			var parts: Array = []
			if amount > 0.0:
				parts.append(MarketCurrency.format(int(round(amount)), code))
			if ask > 0.0:
				parts.append(MarketCurrency.format(int(round(ask)), code))
			out["fee"] = " / ".join(parts)
			out["status"] = NewsCopyText.status_label(article_kind, facts.get("state", ""))
		"match_shotmap", "match_banner":
			var match_texts := _match_texts(facts)
			for key in match_texts.keys():
				out[key] = match_texts[key]
			out["left"] = _abbr(facts, "home_club_", "HOME")
			out["right"] = _abbr(facts, "away_club_", "AWAY")
			out["flag_l"] = str(facts.get("home_club_country", ""))
			out["flag_r"] = str(facts.get("away_club_country", ""))
		_:
			var prefix := _club_prefix(facts)
			out["prefix"] = prefix
			var fallback := str(facts.get("competition_short", "")).strip_edges()
			if fallback == "":
				fallback = "NEWS"
			out["left"] = _abbr(facts, prefix, fallback).substr(0, 24) if prefix != "" \
				else fallback.to_upper().substr(0, 24)
			out["flag_l"] = str(facts.get(prefix + "country", "")) if prefix != "" else ""
			var info := str(facts.get(prefix + "name", "")).strip_edges() if prefix != "" \
				else str(facts.get("competition_name", "")).strip_edges()
			out["info"] = info.to_upper()
			out["status"] = _status_for(article_kind, facts)
	return out


static func _match_texts(facts: Dictionary) -> Dictionary:
	var hg := int(round(NewsProceduralTex.number(facts, "home_goals", 0.0)))
	var ag := int(round(NewsProceduralTex.number(facts, "away_goals", 0.0)))
	var score := "%d – %d" % [hg, ag]
	var ph := int(round(NewsProceduralTex.number(facts, "pens_home", -1.0)))
	var pa := int(round(NewsProceduralTex.number(facts, "pens_away", -1.0)))
	if ph >= 0 and pa >= 0:
		score += " (PENS %d–%d)" % [ph, pa]
	elif int(round(NewsProceduralTex.number(facts, "extra_time", 0.0))) != 0:
		score += " (AET)"
	var comp := str(facts.get("competition_name", "")).strip_edges()
	if comp == "":
		comp = str(facts.get("competition_short", "")).strip_edges()
	var stage := str(facts.get("stage_name", "")).strip_edges()
	var matchday := int(round(NewsProceduralTex.number(facts, "matchday", 0.0)))
	var info_parts: Array = []
	if comp != "":
		info_parts.append(comp.to_upper())
	if stage != "":
		info_parts.append(stage.to_upper())
	elif matchday > 0:
		info_parts.append("MD %d" % matchday)
	var stats_parts: Array = []
	if not NewsProceduralTex.truthy(facts.get("summary_only", false)):
		var shots_h := int(round(NewsProceduralTex.number(facts, "shots_home", 0.0)))
		var shots_a := int(round(NewsProceduralTex.number(facts, "shots_away", 0.0)))
		if shots_h > 0 or shots_a > 0:
			stats_parts.append("SHOTS %d – %d" % [shots_h, shots_a])
		var xg_h := NewsProceduralTex.number(facts, "xg_home", 0.0)
		var xg_a := NewsProceduralTex.number(facts, "xg_away", 0.0)
		if xg_h > 0.0 or xg_a > 0.0:
			stats_parts.append("xG %.2f – %.2f" % [xg_h, xg_a])
		var pos_h := int(round(NewsProceduralTex.number(facts, "possession_home", 0.0)))
		var pos_a := int(round(NewsProceduralTex.number(facts, "possession_away", 0.0)))
		if pos_h > 0 or pos_a > 0:
			stats_parts.append("POSS %d%% – %d%%" % [pos_h, pos_a])
	return {"center": score, "info": " · ".join(info_parts), "stats": " · ".join(stats_parts)}


static func _status_for(article_kind: String, facts: Dictionary) -> String:
	if article_kind == "injury":
		var days := NewsProceduralTex.number(facts, "days", 0.0)
		if days > 0.0:
			var weeks := ceili(days / 7.0)
			return "OUT %d WK%s" % [weeks, "" if weeks == 1 else "S"]
	if article_kind == "suspension":
		var matches := int(round(NewsProceduralTex.number(facts, "matches", 0.0)))
		if matches > 0:
			return "%d MATCH BAN" % matches
	var label := NewsCopyText.clean(facts.get("milestone_label", "")).to_upper()
	if label != "":
		return label
	return NewsCopyText.status_label(article_kind, facts.get("state", ""))


static func _club_prefix(facts: Dictionary) -> String:
	for prefix in NewsProceduralTex.CLUB_PREFIXES:
		if str(facts.get(prefix + "id", "")) != "":
			return prefix
	return ""


static func _abbr(facts: Dictionary, prefix: String, fallback: String) -> String:
	if prefix != "":
		var abbr := str(facts.get(prefix + "abbr", "")).strip_edges()
		if abbr == "":
			var club_name := str(facts.get(prefix + "name", "")).strip_edges()
			if club_name != "":
				abbr = club_name.substr(0, 3)
		if abbr != "":
			return abbr.to_upper()
	return fallback.to_upper()
