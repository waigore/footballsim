class_name LeaguePodiumSection
extends RefCounted


const ROW_H := 16.0

var _body: LeaguePodiumBody


func _init(body: LeaguePodiumBody) -> void:
	_body = body


func build(stack: VBoxContainer, section: Dictionary, summary: Dictionary) -> void:
	var view_rules: Dictionary = summary.get("rules", {})
	var rules: Dictionary = section.get("rules", view_rules)
	stack.add_child(_body.text_slot(str(section.get("name", section.get("short", ""))).to_upper(),
		&"meta", UiChrome.C_GOLD, true, 18.0))
	stack.add_child(LeaguePodiumBody.rule())
	stack.add_child(LeaguePodiumBody.slot(11.0))
	if section.has("groups"):
		_groups(stack, section, rules)
	else:
		_hero(stack, section)
		_premiers(stack, section)
		var series := section.has("finals")
		var runner_up: Dictionary = section.get("finalist", section.get("runner_up", {})) if series \
			else section.get("runner_up", {})
		var runner_slot := _body.touch_slot(24.0)
		stack.add_child(runner_slot)
		var runner_line := HBoxContainer.new()
		runner_line.add_theme_constant_override("separation", 7)
		LeaguePodiumBody.fill(runner_slot, runner_line)
		var runner_icon := _body.club_flag(str(runner_up.get("club_id", "")))
		if runner_icon != null:
			runner_line.add_child(runner_icon)
		var runner_copy := "RUNNER-UP · GRAND FINAL  %s" % str(runner_up.get("club", "")) if series \
			else "RUNNER-UP  %s · %d PTS" % [str(runner_up.get("club", "")),
				int(runner_up.get("points", 0))]
		var runner_text := LeaguePodiumBody._label(runner_copy, &"meta",
			UiChrome.C_SOFT, true, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false)
		runner_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		runner_line.add_child(runner_text)
		_body.track(runner_slot, str(runner_up.get("club_id", "")), 0.0, 300.0)
		_finals(stack, section)
		_ladder(stack, section, rules)
	var playoffs: Variant = summary.get("playoffs", {})
	var brackets: Dictionary = playoffs if playoffs is Dictionary else {}
	_round_note(stack, brackets, section, "PLAY-OFFS")
	if str(section.get("id", "")) == "SSL" and brackets.has("SCL"):
		_round_note(stack, {"SSL": brackets["SCL"]}, section, "BARRAGE")
	if str(section.get("id", "")) == "ASV" and not _has_section(summary, "SUP"):
		_sweden_skip(stack)
	_italy_playouts(stack, summary, section)
	_round_note(stack, summary.get("playout", {}), section, "PLAY-OUT")
	_periods(stack, section)
	_europe_playoff(stack, summary, section)
	_drop(stack, section, rules)
	stack.add_child(LeaguePodiumBody.slot(12.0))


func _groups(stack: VBoxContainer, section: Dictionary, rules: Dictionary) -> void:
	var groups: Array = section.get("groups", [])
	var italian := LeagueTiers.country_of(str(section.get("id", ""))) == "Italy"
	for raw in groups:
		var group: Dictionary = raw
		var gid := str(group.get("group", "")).replace("Group ", "").to_upper()
		var prefix: String = ("GIRONE " if italian else "GROUP ") + gid
		var champ: Dictionary = group.get("champion", {})
		var up: Dictionary = group.get("promoted", {})
		var line := "%s  CHAMPION %s" % [prefix, str(champ.get("club", "")).to_upper()]
		if not up.is_empty():
			var up_name := str(up.get("club", "")).to_upper()
			if up_name != "" and str(up.get("club_id", "")) != str(champ.get("club_id", "")):
				line += " · UP %s" % up_name
			else:
				line += " · UP"
		stack.add_child(_body.club_line(_body.fit_line(line, &"meta", true),
			str(champ.get("club_id", "")), &"meta", UiChrome.C_GOLD, true, 24.0))
	if int(rules.get("floor_places", 0)) > 0 \
			and int(rules.get("relegation_places", 0)) == 0:
		stack.add_child(_body.text_slot(
			"CLOSED FLOOR · BOTTOM TWO OF EACH GROUP READ RELEGATED AND STAY",
			&"caption", UiChrome.C_DIM, true, ROW_H))


func _italy_playouts(stack: VBoxContainer, summary: Dictionary, section: Dictionary) -> void:
	var ties: Variant = summary.get("serie_c_playouts", [])
	if not ties is Array or (ties as Array).is_empty():
		return
	if str(section.get("id", "")) != "SC3":
		return
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("PLAY-OUTS", &"caption", UiChrome.C_DIM, true, ROW_H))
	for raw in (ties as Array):
		var tie: Dictionary = raw
		var group := "GIRONE %s" % str(tie.get("group", "")).replace("Group ", "").to_upper()
		var line := "%s  %s %s %d–%d AGG %s %s · %s RELEGATED" % [
			group, LeagueEuropePicks.ordinal(int(tie.get("high_position", 0))),
			str(tie.get("high_club", "")), int(tie.get("high_goals", 0)),
			int(tie.get("low_goals", 0)),
			LeagueEuropePicks.ordinal(int(tie.get("low_position", 0))),
			str(tie.get("low_club", "")), str(tie.get("relegated_club", ""))]
		stack.add_child(_body.text_slot(_body.fit_line(line, &"caption"), &"caption",
			UiChrome.C_TEXT, false, ROW_H))


func _premiers(stack: VBoxContainer, section: Dictionary) -> void:
	if not section.has("finals"):
		return
	var premiers: Dictionary = section.get("premiers", {})
	stack.add_child(_body.club_line("PREMIERS · LADDER 1ST  %s · %d PTS" % [
		str(premiers.get("club", "")), int(premiers.get("points", 0))],
		str(premiers.get("club_id", "")), &"meta", UiChrome.C_GOLD, true, 24.0))


func _finals(stack: VBoxContainer, section: Dictionary) -> void:
	var rounds: Array = section.get("finals", [])
	if rounds.is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("FINALS SERIES", &"caption", UiChrome.C_DIM, true, ROW_H))
	for raw in rounds:
		var round: Dictionary = raw
		var ties: Array = round.get("ties", [])
		if ties.is_empty():
			stack.add_child(_body.text_slot("%s  TO BE DECIDED" % str(round.get("name", "")),
				&"caption", UiChrome.C_DIM, false, ROW_H))
		for tie in ties:
			stack.add_child(_body.text_slot("%s  %s" % [str(round.get("name", "")),
				tie_line(tie)], &"caption", UiChrome.C_TEXT, false, ROW_H))


static func tie_line(tie: Dictionary) -> String:
	if not bool(tie.get("played", false)):
		return "%s v %s" % [str(tie.get("home_name", "")), str(tie.get("away_name", ""))]
	var line := "%s %d-%d %s" % [str(tie.get("home_name", "")), int(tie.get("home_goals", 0)),
		int(tie.get("away_goals", 0)), str(tie.get("away_name", ""))]
	if int(tie.get("pens_home", 0)) + int(tie.get("pens_away", 0)) > 0:
		return line + " · %d-%d PENS" % [int(tie["pens_home"]), int(tie["pens_away"])]
	return line + " · AET" if bool(tie.get("extra_time", false)) else line


func _hero(stack: VBoxContainer, section: Dictionary) -> void:
	var series := section.has("finals")
	var champion: Dictionary = section.get("champions", {"club": "TO BE DECIDED"}) if series \
		else section.get("champion", {})
	var strip_h := maxf(LeaguePodiumBody.HERO_H,
		maxf(ROW_H, LeaguePodiumBody.text_need(&"caption"))
		+ maxf(_body.tap_h(36.0), LeaguePodiumBody.text_need(&"headline")))
	var strip_slot := LeaguePodiumBody.slot(strip_h)
	stack.add_child(strip_slot)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	LeaguePodiumBody.fill(strip_slot, strip)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	strip.add_child(left)
	left.add_child(_body.text_slot("CHAMPIONS · GRAND FINAL" if series else "CHAMPIONS", &"caption",
		UiChrome.C_DIM, true, ROW_H))
	left.add_child(_body.club_line(str(champion.get("club", "")),
		str(champion.get("club_id", "")), &"headline", UiChrome.C_GOLD, true, 36.0, true))
	_body.track(strip_slot, str(champion.get("club_id", "")), 0.0, 320.0)
	strip.add_child(gap_box())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	strip.add_child(right)
	if not series:
		right.add_child(LeaguePodiumBody.right_text("%d PTS" % int(champion.get("points", 0)),
			&"body", UiChrome.C_TEXT, true))
	var prize: int = int(section.get("prize", 0))
	if prize > 0:
		right.add_child(LeaguePodiumBody.right_text(MarketCurrency.format(prize), &"label",
			UiChrome.C_GOLD, true))


func _ladder(stack: VBoxContainer, section: Dictionary, rules: Dictionary) -> void:
	if section.has("asia"):
		stack.add_child(_body.text_slot("ASIAN PLACES · DISPLAY ONLY", &"caption", UiChrome.C_DIM, true,
			ROW_H))
		for row in section.get("asia", []):
			_body.zone_row(stack, row, "uel", UiChrome.C_TEXT)
		return
	if section.has("swiss_uefa"):
		_swiss_uefa(stack, section)
		return
	var promoted: int = LeaguePodiumModel.promoted_count(section)
	if (section.get("europe", []) as Array).is_empty() and promoted > 0:
		_promotion(stack, section, promoted)
	else:
		_europe(stack, section, rules)


func _swiss_uefa(stack: VBoxContainer, section: Dictionary) -> void:
	stack.add_child(_body.text_slot("UEFA", &"caption", UiChrome.C_DIM, true, ROW_H))
	var rows: Array = section.get("swiss_uefa", [])
	for raw in rows:
		var row: Dictionary = raw
		var line := "%s  %s" % [str(row.get("label", "")), str(row.get("club", ""))]
		var reason := str(row.get("reason", ""))
		if reason != "":
			line += "  ·  " + reason
		stack.add_child(_body.text_slot(_body.fit_line(line, &"caption"), &"caption", UiChrome.C_TEXT,
			false, ROW_H))


func _promotion(stack: VBoxContainer, section: Dictionary, promoted: int) -> void:
	stack.add_child(_body.text_slot("PROMOTION", &"caption", UiChrome.C_DIM, true, ROW_H))
	var ladder := LeaguePodiumModel.promotion_rows(section)
	var rows: Array = []
	for pair in [["promotion", ladder["automatic"]], ["playoff", ladder["playoff"]]]:
		for row_in in pair[1]:
			rows.append([pair[0], row_in])
	for i in range(promoted):
		if i >= rows.size():
			stack.add_child(LeaguePodiumBody.slot(ROW_H))
			continue
		_body.zone_row(stack, rows[i][1], str(rows[i][0]), UiChrome.C_TEXT, i + 1)


func _europe(stack: VBoxContainer, section: Dictionary, rules: Dictionary) -> void:
	stack.add_child(_body.text_slot("EUROPEAN PLACES", &"caption", UiChrome.C_DIM, true, ROW_H))
	var zones: Array = section.get("europe", [])
	for i in range(mini(zones.size(), 6)):
		var row: Dictionary = zones[i]
		_body.zone_row(stack, _europe_row(section, row),
			LeagueRules.zone(int(row.get("position", 0)), rules), UiChrome.C_TEXT)


func _europe_row(section: Dictionary, row: Dictionary) -> Dictionary:
	var out: Dictionary = row.duplicate()
	var club := LeaguePodiumModel.club_row(section, str(row.get("zone", "")))
	out["club"] = str(row.get("club", ""))
	out["points"] = str(club.get("points", ""))
	return out


func _round_note(stack: VBoxContainer, rounds: Dictionary, section: Dictionary,
		prefix: String) -> void:
	var note: Dictionary = rounds.get(str(section.get("id", "")), {})
	if note.is_empty():
		return
	if str(note.get("format", "")) == SwissBarrage.FORMAT:
		prefix = "BARRAGE"
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot(_body.fit_line("%s  %s" % [prefix, str(note.get("text", ""))],
		&"caption", true), &"caption", UiChrome.C_GOLD, true, ROW_H))
	for line in LeaguePodiumModel.playoff_lines(note, section.get("rules", {})):
		stack.add_child(_body.text_slot(_body.fit_line(str(line), &"caption"), &"caption",
			UiChrome.C_TEXT, false, ROW_H))


func _periods(stack: VBoxContainer, section: Dictionary) -> void:
	var periods: Variant = section.get("periods", [])
	if not (periods is Array) or (periods as Array).is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("PERIOD TITLES", &"caption", UiChrome.C_DIM, true, ROW_H))
	for entry in (periods as Array):
		var row: Dictionary = entry
		stack.add_child(_body.text_slot("P%d  %s" % [int(row.get("period", 0)),
			str(row.get("club", ""))], &"caption", UiChrome.C_TEXT, false, ROW_H))


func _europe_playoff(stack: VBoxContainer, summary: Dictionary, section: Dictionary) -> void:
	var row := EuropePlayoffs.for_league(summary, str(section.get("id", "")))
	if row.is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("%s  %s" % [str(row.get("name", "EUROPEAN PLAY-OFF")),
		str(row.get("text", ""))], &"caption", UiChrome.C_GOLD, true, ROW_H))


func _drop(stack: VBoxContainer, section: Dictionary, rules: Dictionary) -> void:
	var relegated: Array = section.get("relegated", [])
	if not (bool(rules.get("closed", false)) and relegated.is_empty()):
		stack.add_child(_body.text_slot("RELEGATED", &"caption", UiChrome.C_DIM, true, ROW_H))
	for row in relegated:
		_body.zone_row(stack, row, "relegation", UiChrome.C_DANGER)
	var scorers: Array = section.get("top_scorers", [])
	if not scorers.is_empty():
		var stars := LeagueInterestMark.set_of(section.get("player_interests", []))
		var ink: Color = UiChrome.C_GOLD if stars.has(str(scorers[0].get("player_id", ""))) \
			else UiChrome.C_SOFT
		_body.scorer_line(stack, str(scorers[0].get("player_id", "")),
			"TOP SCORER  %s (%d)" % [str(scorers[0].get("name", "")),
				int(scorers[0].get("goals", 0))], &"label", ink, true, 12.0)


static func gap_box() -> Control:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


static func _has_section(summary: Dictionary, competition_id: String) -> bool:
	for raw in summary.get("competitions", []):
		if str((raw as Dictionary).get("id", "")) == competition_id:
			return true
	return false


func _sweden_skip(stack: VBoxContainer) -> void:
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot(
		_body.fit_line("PLAY-OFFS  SUPERETTAN INACTIVE · PLAY-OFF SKIPPED", &"caption", true),
		&"caption", UiChrome.C_GOLD, true, ROW_H))
