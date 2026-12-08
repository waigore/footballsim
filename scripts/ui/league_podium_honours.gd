class_name LeaguePodiumHonours
extends RefCounted


var _body: LeaguePodiumBody


func _init(body: LeaguePodiumBody) -> void:
	_body = body


func build(stack: VBoxContainer, cups: Array, continental: Array, width: float) -> void:
	_cups(stack, cups, width)
	_continental(stack, continental)


func _cups(stack: VBoxContainer, cups: Array, width: float) -> void:
	if cups.is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(8.0))
	stack.add_child(_body.text_slot("DOMESTIC HONOURS", 10, UiChrome.C_DIM, true,
		LeaguePodiumBody.ROW_H))
	for item in cups:
		var row: Dictionary = item
		var line := _line(stack)
		var winner := str(row.get("winner", ""))
		var runner := str(row.get("runner", ""))
		if str(row.get("short", "")) != "":
			line.add_child(LeaguePodiumBody._label(str(row.get("short", "")), 9,
				UiChrome.C_DIM, true, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER,
				false))
		var winner_icon := _body.club_flag(str(row.get("winner_id", "")))
		if winner_icon != null:
			line.add_child(winner_icon)
		var fit := LeaguePodiumBody._label(
			LeagueColumns.fit_name(winner if winner != "" else str(row.get("line", "")),
				UiTheme.bold(), 11, maxf(width - 120.0, 80.0)), 11, UiChrome.C_TEXT, true,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER)
		fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(fit)
		if winner != "":
			_body.track(line.get_parent() as Control, str(row.get("winner_id", "")), 0.0,
				maxf(width * 0.42, 60.0))
		if runner != "":
			var runner_icon := _body.club_flag(str(row.get("runner_id", "")))
			if runner_icon != null:
				line.add_child(runner_icon)
			var beaten := LeaguePodiumBody._label("beat " + runner, 10, UiChrome.C_SOFT,
				false, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false)
			beaten.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(beaten)
		line.add_child(LeaguePodiumBody.right_label(str(row.get("score", "")), 10,
			UiChrome.C_GOLD, true))


func _continental(stack: VBoxContainer, honours: Array) -> void:
	if honours.is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(10.0))
	stack.add_child(_body.text_slot("CONTINENTAL HONOURS", 10, UiChrome.C_DIM, true, 20.0))
	stack.add_child(LeaguePodiumBody.rule())
	for item in honours:
		var row: Dictionary = item
		var line := _line(stack)
		var badge := LeaguePodiumBody._label(str(row.get("id", "")), 9, UiChrome.C_GOLD, true,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false)
		badge.custom_minimum_size.x = 60.0
		line.add_child(badge)
		line.add_child(LeaguePodiumBody._label(str(row.get("winner_name", "")) + "  ↑", 11,
			UiChrome.C_TEXT, true, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false))
		line.add_child(LeaguePodiumBody._label(str(row.get("runner_up_name", "")), 10,
			UiChrome.C_SOFT, false, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false))
		line.add_child(LeaguePodiumBody.gap())
		line.add_child(LeaguePodiumBody._label(LeagueEurope.score_line(row), 10, UiChrome.C_SOFT,
			true, HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_CENTER, false))


static func _line(stack: VBoxContainer) -> HBoxContainer:
	var line_out := LeaguePodiumBody.slot(LeaguePodiumBody.CUP_ROW_H)
	stack.add_child(line_out)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	LeaguePodiumBody.fill(line_out, line)
	return line
