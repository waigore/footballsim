class_name SeasonSettle
extends RefCounted


const LINKED_KEY := "linked_end"


static func apply(season: LeagueSeason) -> Dictionary:
	if not settled(season):
		return {}
	MarketWars.collapse_open(season.save.current_date())
	MarketFinanceFlows.season_end(season.save, season.save.season_index())
	var stored := stored_payload(season)
	if not stored.is_empty():
		BanScope.rescope_leagues_all()
		ConstraintOracles.after("settle", {})
		return stored
	var payload := build(season)
	if payload.is_empty():
		return {}
	write_reports(season, payload)
	_apply_moves(season, payload)
	_apply_drops(season, payload)
	BanScope.rescope_leagues_all()
	season.save.put_meta(LINKED_KEY, JSON.stringify(payload))
	ConstraintOracles.after("settle", {})
	return payload


static func _apply_moves(season: LeagueSeason, payload: Dictionary) -> void:
	if payload.has("pyramid"):
		LeaguePyramid.apply(season, payload["pyramid"])
	if payload.has("direct_swap"):
		LeagueDirectSwap.apply(season, payload["direct_swap"])
	if payload.has("promotion"):
		LeaguePromotion.apply(season, payload["promotion"])
	if payload.has("permanence"):
		_apply_permanence(season, payload["permanence"])


static func _apply_drops(season: LeagueSeason, payload: Dictionary) -> void:
	var dropped := LeagueSpainPyramid.auto_drop(season)
	if not dropped.is_empty():
		payload["auto_drop"] = dropped
	var ita_dropped := LeagueItalyPyramid.resolve_filials(season)
	if not ita_dropped.is_empty():
		payload["ita_drop"] = ita_dropped
	var por_drop := PortugalBTeams.resolve(season)
	if not por_drop.is_empty():
		payload["por_b_drop"] = por_drop
	var bel_drop := ReserveBTeams.resolve(season, BelgiumBTeams.SECOND,
		BelgiumBTeams.META, BelgiumBTeams.DROP_REASON)
	if not bel_drop.is_empty():
		payload["bel_b_drop"] = bel_drop
	ReserveFloor.resolve_all(season, payload)


static func _apply_permanence(season: LeagueSeason, permanence: Dictionary) -> void:
	for club_id in permanence.get("relegated", []):
		var club := str(club_id)
		if club == "":
			continue
		if LeaguePyramid.competition_of(club) != "LL4":
			continue
		var below := LeagueTiers.below("LL4")
		if below == "":
			continue
		LeaguePyramid.move_club(club, below)


static func apply_hemisphere(season: LeagueSeason, comps: Array) -> Dictionary:
	if season == null or season.save == null or season.record == null or comps.is_empty():
		return {}
	var key := "%s_%s" % [LINKED_KEY, SeasonHemisphere.of(str(comps[0]))]
	var stored: Variant = season.save.meta.get(key, "")
	if stored is String and str(stored) != "":
		var parsed: Variant = JSON.parse_string(str(stored))
		if parsed is Dictionary:
			return parsed
	var payload: Dictionary = SeasonHemisphere.scoped(season, comps, func() -> Dictionary:
		return build_hemisphere(season))
	season.save.put_meta(key, JSON.stringify(payload))
	return payload


static func build_hemisphere(season: LeagueSeason) -> Dictionary:
	var payload := build(season)
	if payload.is_empty():
		return payload
	write_reports(season, payload)
	_apply_moves(season, payload)
	_apply_drops(season, payload)
	return payload


static func settled(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.ensure_open():
		return false
	return season.record.fixtures.unplayed() == 0


static func stored_payload(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var stored: Variant = season.save.meta.get(LINKED_KEY, "")
	if stored is String and str(stored) != "":
		var parsed: Variant = JSON.parse_string(str(stored))
		if parsed is Dictionary:
			return parsed
	return {}


static func read(season: LeagueSeason) -> Dictionary:
	var stored := stored_payload(season)
	if not stored.is_empty():
		return stored
	return build(season)


static func write_reports(season: LeagueSeason, payload: Dictionary) -> void:
	TieReports.write(season, payload)


static func build(season: LeagueSeason) -> Dictionary:
	if not settled(season):
		return {}
	var payload := {}
	var brackets := LeaguePlayoffs.build_all(season)
	if not brackets.is_empty():
		payload["playoffs"] = brackets
		var pyramid := LeaguePyramid.movers(season, brackets)
		if not pyramid.is_empty():
			payload["pyramid"] = pyramid
	var spain := LeagueSpainPyramid.links(season, season.save.actives)
	if not spain.is_empty():
		_merge_links(payload, spain)
	var sc3_playouts := LeagueItalyLadder.playouts(season)
	if not sc3_playouts.is_empty():
		payload["serie_c_playouts"] = sc3_playouts
	var italy := LeagueItalyPyramid.links(season, season.save.actives, sc3_playouts)
	if not italy.is_empty():
		_merge_links(payload, italy)
	var permanence := {}
	if season.save.actives.has("LL4"):
		permanence = LeagueSpainLadder.permanence_build(season, "LL4",
			season.save.rules_for("LL4"))
	if not permanence.is_empty():
		payload["permanence"] = permanence
	var euro_playoff := _dutch_europe_playoff(season)
	if not euro_playoff.is_empty():
		payload["europe_playoff"] = euro_playoff
	var austrian := AustrianEuropePlayoff.settle(season)
	if not austrian.is_empty():
		payload[AustrianEuropePlayoff.KEY] = austrian
	var danish := DanishEuropePlayoff.settle(season)
	if not danish.is_empty():
		payload[DanishEuropePlayoff.KEY] = danish
	var playouts := LeagueSerieB.playouts(season)
	if not playouts.is_empty():
		payload["playout"] = playouts
	var direct := LeagueDirectSwap.build(season)
	if not direct.is_empty():
		payload["direct_swap"] = direct
	var tie := LeagueRelegation.build(season)
	if not tie.is_empty():
		payload["relegation"] = tie
		var movers := LeaguePromotion.movers(season, tie)
		if not movers.is_empty():
			payload["promotion"] = movers
	return payload


static func _merge_links(payload: Dictionary, links: Array) -> void:
	var merged: Variant = payload.get("pyramid", {})
	var out: Array = []
	if merged is Dictionary and not (merged as Dictionary).is_empty():
		out = ((merged as Dictionary).get("links", []) as Array).duplicate()
	out.append_array(links)
	payload["pyramid"] = {"links": out, "applied": false}


static func _dutch_europe_playoff(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null:
		return {}
	if not season.save.actives.has("ER"):
		return {}
	var rules := season.save.rules_for("ER")
	if int(rules.get("europe_playoff_places", 0)) <= 0:
		return {}
	var cup_winner := LeagueCupState.winner("KNVB")
	return DutchEuropeanPlayoff.build(season, "ER", rules, cup_winner)
