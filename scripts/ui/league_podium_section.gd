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
		12, UiChrome.C_GOLD, true, 18.0))
	stack.add_child(LeaguePodiumBody.rule())
	stack.add_child(LeaguePodiumBody.slot(11.0))
	_hero(stack, section)
	var runner_up: Dictionary = section.get("runner_up", {})
	var runner_slot := _body.slot(24.0)
	stack.add_child(runner_slot)
	var runner_line := HBoxContainer.new()
	runner_line.add_theme_constant_override("separation", 7)
	LeaguePodiumBody.fill(runner_slot, runner_line)
	var runner_icon := _body.club_flag(str(runner_up.get("club_id", "")))
	if runner_icon != null:
		runner_line.add_child(runner_icon)
	var runner_text := LeaguePodiumBody._label("RUNNER-UP  %s · %d PTS" % [
		str(runner_up.get("club", "")), int(runner_up.get("points", 0))], 12,
		UiChrome.C_SOFT, true, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false)
	runner_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	runner_line.add_child(runner_text)
	_body.track(runner_slot, str(runner_up.get("club_id", "")), 0.0, 300.0)
	_ladder(stack, section, rules)
	_round_note(stack, summary.get("playoffs", {}), section, "PLAY-OFFS")
	_round_note(stack, summary.get("playout", {}), section, "PLAY-OUT")
	_periods(stack, section)
	_europe_playoff(stack, summary, section)
	_drop(stack, section)
	stack.add_child(LeaguePodiumBody.slot(12.0))


func _hero(stack: VBoxContainer, section: Dictionary) -> void:
	var champion: Dictionary = section.get("champion", {})
	var strip_slot := LeaguePodiumBody.slot(LeaguePodiumBody.HERO_H)
	stack.add_child(strip_slot)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	LeaguePodiumBody.fill(strip_slot, strip)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	strip.add_child(left)
	left.add_child(_body.text_slot("CHAMPIONS", 10, UiChrome.C_DIM, true, ROW_H))
	left.add_child(_body.club_line(str(champion.get("club", "")),
		str(champion.get("club_id", "")), 30, UiChrome.C_GOLD, true, 36.0))
	_body.track(strip_slot, str(champion.get("club_id", "")), 0.0, 320.0)
	strip.add_child(gap_box())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	strip.add_child(right)
	right.add_child(LeaguePodiumBody.right_text("%d PTS" % int(champion.get("points", 0)), 14,
		UiChrome.C_TEXT, true))
	var prize: int = int(section.get("prize", 0))
	if prize > 0:
		right.add_child(LeaguePodiumBody.right_text(MarketCurrency.format(prize), 11,
			UiChrome.C_GOLD, true))


func _ladder(stack: VBoxContainer, section: Dictionary, rules: Dictionary) -> void:
	var promoted: int = LeaguePodiumModel.promoted_count(section)
	if (section.get("europe", []) as Array).is_empty() and promoted > 0:
		_promotion(stack, section, promoted)
	else:
		_europe(stack, section, rules)


func _promotion(stack: VBoxContainer, section: Dictionary, promoted: int) -> void:
	stack.add_child(_body.text_slot("PROMOTION", 10, UiChrome.C_DIM, true, ROW_H))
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
	stack.add_child(_body.text_slot("EUROPEAN PLACES", 10, UiChrome.C_DIM, true, ROW_H))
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
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("%s  %s" % [prefix, str(note.get("text", ""))], 10,
		UiChrome.C_GOLD, true, ROW_H))


func _periods(stack: VBoxContainer, section: Dictionary) -> void:
	var periods: Variant = section.get("periods", [])
	if not (periods is Array) or (periods as Array).is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("PERIOD TITLES", 10, UiChrome.C_DIM, true, ROW_H))
	for entry in (periods as Array):
		var row: Dictionary = entry
		stack.add_child(_body.text_slot("P%d  %s" % [int(row.get("period", 0)),
			str(row.get("club", ""))], 10, UiChrome.C_TEXT, false, ROW_H))


func _europe_playoff(stack: VBoxContainer, summary: Dictionary, section: Dictionary) -> void:
	var playoff: Variant = summary.get("europe_playoff", {})
	if not (playoff is Dictionary) or (playoff as Dictionary).is_empty():
		return
	var row: Dictionary = playoff
	if str(row.get("competition", "")) != str(section.get("id", "")):
		return
	stack.add_child(LeaguePodiumBody.slot(6.0))
	stack.add_child(_body.text_slot("EUROPEAN PLAY-OFF  %s" % str(row.get("text", "")), 10,
		UiChrome.C_GOLD, true, ROW_H))


func _drop(stack: VBoxContainer, section: Dictionary) -> void:
	stack.add_child(_body.text_slot("RELEGATED", 10, UiChrome.C_DIM, true, ROW_H))
	for row in section.get("relegated", []):
		_body.zone_row(stack, row, "relegation", UiChrome.C_DANGER)
	var scorers: Array = section.get("top_scorers", [])
	if not scorers.is_empty():
		var stars := LeagueInterestMark.set_of(section.get("player_interests", []))
		var ink: Color = UiChrome.C_GOLD if stars.has(str(scorers[0].get("player_id", ""))) \
			else UiChrome.C_SOFT
		_body.scorer_line(stack, str(scorers[0].get("player_id", "")),
			"TOP SCORER  %s (%d)" % [str(scorers[0].get("name", "")),
				int(scorers[0].get("goals", 0))], 11, ink, true, 12.0)


static func gap_box() -> Control:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap
