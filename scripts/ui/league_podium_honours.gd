class_name LeaguePodiumHonours
extends RefCounted


const CELL_MIN_H := 40.0
const CELL_DESIGN_H := 36.0
const CELL_INSET := 4.0
const CELL_AIR := 4.0
const ROW_GAP := 6.0
const NAME_SIZE := &"body"
const LINE_SIZE := &"caption"
const BADGE_SIZE := &"caption"
const FLAG_H := 11.0
const FLAG_GAP := 4.0
const ITEM_GAP := 6.0
const SCORE_GAP := 8.0

var _body: LeaguePodiumBody


func _init(body: LeaguePodiumBody) -> void:
	_body = body


func build(stack: VBoxContainer, cups: Array, continental: Array, width: float,
		touch: bool = false) -> void:
	_cups(stack, cups, width, touch)
	_continental(stack, continental, width, touch)


static func cell_height(touch: bool = false) -> float:
	var base := maxf(CELL_MIN_H, ChromeRhythm.stack_pitch(CELL_DESIGN_H, CELL_INSET,
		UiTypography.font(NAME_SIZE), NAME_SIZE, LINE_SIZE, CELL_AIR))
	return maxf(base, 44.0) if touch else base


static func _baselines(height: float) -> Array:
	return ChromeRhythm.stack_baselines(height, CELL_INSET, UiTypography.font(NAME_SIZE),
		NAME_SIZE, LINE_SIZE, CELL_AIR)


static func _row_node(stack: VBoxContainer, width: float, height: float) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(width, height)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(row)
	return row


static func _cell(row: Control, x: float, width: float, height: float) -> Control:
	var cell := Control.new()
	cell.position = Vector2(x, 0.0)
	cell.size = Vector2(width, height)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cell)
	return cell


static func _label(cell: Control, text: String, px: Variant, ink: Color, bold: bool,
		align: int, label_name: String) -> Label:
	var label := LeaguePodiumBody._label(text, px, ink, bold, align,
		VERTICAL_ALIGNMENT_CENTER, true)
	label.name = label_name
	cell.add_child(label)
	return label


static func _text_w(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	if font == null:
		return 0.0
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x


static func _flag(cell: Control, index: int, x: float, baseline: float, club_id: String) -> float:
	var tex: Texture2D = EntityLabel.club_flag(club_id)
	if tex == null:
		return 0.0
	var box := EntityLabel.flag_box(FLAG_H)
	var line_h := float(UiTypography.size(NAME_SIZE))
	var y := baseline - line_h * 0.5 - box.y * 0.5
	var w := EntityLabel.flag_at(cell, index, Vector2(x, y), FLAG_H, tex)
	return w + FLAG_GAP if w > 0.0 else 0.0


static func _grid(width: float) -> Dictionary:
	var cols := ResponsiveGrid.columns(width, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS,
		ResponsiveGrid.GUTTER)
	var cell_w := ResponsiveGrid.cell_width(width, cols, ResponsiveGrid.GUTTER)
	return {"cols": cols, "cell_w": cell_w}


static func heading_h(design_h: float) -> float:
	return ChromeRhythm.pitch(design_h, UiTypography.font(&"caption"), &"caption", 0.0)


func _cups(stack: VBoxContainer, cups: Array, width: float, touch: bool = false) -> void:
	if cups.is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(8.0))
	stack.add_child(_body.text_slot("DOMESTIC HONOURS", &"caption", UiChrome.C_DIM, true,
		heading_h(LeaguePodiumBody.ROW_H)))
	var grid := _grid(width)
	var cols := int(grid["cols"])
	var cell_w := float(grid["cell_w"])
	var height := cell_height(touch)
	for start in range(0, cups.size(), cols):
		if start > 0:
			stack.add_child(LeaguePodiumBody.slot(ROW_GAP))
		var row_node := _row_node(stack, width, height)
		for offset in range(cols):
			var index := start + offset
			if index >= cups.size():
				break
			var cell_x := ResponsiveGrid.cell_x(offset, cols, cell_w, ResponsiveGrid.GUTTER, 0.0)
			var cell := _cell(row_node, cell_x, cell_w, height)
			_cups_cell(cell, cups[index] as Dictionary, cell_w)
			var winner_id := str((cups[index] as Dictionary).get("winner_id", ""))
			_body.track(row_node, winner_id, cell_x, cell_w)


func _cups_cell(cell: Control, row: Dictionary, cell_w: float) -> void:
	var bases := _baselines(cell.size.y)
	var first: float = float(bases[0])
	var second: float = float(bases[1])
	var x := 0.0
	var badge_text := str(row.get("short", ""))
	if badge_text != "":
		var badge := _label(cell, badge_text, BADGE_SIZE, UiChrome.C_DIM, true,
			HORIZONTAL_ALIGNMENT_LEFT, "Badge")
		var badge_w := _text_w(badge)
		WikiText.place(badge, Vector2(x, first), badge_w + 1.0)
		x += badge_w + ITEM_GAP
	var winner_id := str(row.get("winner_id", ""))
	var flag_lead := _flag(cell, 0, x, first, winner_id)
	if flag_lead > 0.0:
		x += flag_lead
	var winner := str(row.get("winner", ""))
	var name_text := winner if winner != "" else str(row.get("line", ""))
	var name_w := maxf(cell_w - x, 1.0)
	var name := _label(cell, name_text, NAME_SIZE, UiChrome.C_TEXT, true,
		HORIZONTAL_ALIGNMENT_LEFT, "Name")
	var name_font: Font = name.get_theme_font("font")
	WikiText.fill(name, WikiText.fit(name_font, name_text, NAME_SIZE, name_w),
		Vector2(x, first), name_w)
	var score_text := str(row.get("score", ""))
	var score := _label(cell, score_text, LINE_SIZE, UiChrome.C_GOLD, true,
		HORIZONTAL_ALIGNMENT_RIGHT, "Score")
	var score_w := _text_w(score)
	WikiText.right(score, score_text, cell_w, second)
	var runner := str(row.get("runner", ""))
	if runner != "":
		var runner_x := 0.0
		var runner_id := str(row.get("runner_id", ""))
		var runner_lead := _flag(cell, 1, runner_x, second, runner_id)
		if runner_lead > 0.0:
			runner_x += runner_lead
		var beaten_room := maxf(cell_w - runner_x - score_w - SCORE_GAP, 1.0)
		var beaten_text := "beat " + runner
		var beaten := _label(cell, beaten_text, LINE_SIZE, UiChrome.C_SOFT, false,
			HORIZONTAL_ALIGNMENT_LEFT, "Runner")
		var beaten_font: Font = beaten.get_theme_font("font")
		WikiText.fill(beaten, WikiText.fit(beaten_font, beaten_text, LINE_SIZE, beaten_room),
			Vector2(runner_x, second), beaten_room)
	EntityLabel.settle_flags(cell, 2)


func _continental(stack: VBoxContainer, honours: Array, width: float,
		touch: bool = false) -> void:
	if honours.is_empty():
		return
	stack.add_child(LeaguePodiumBody.slot(10.0))
	stack.add_child(_body.text_slot("CONTINENTAL HONOURS", &"caption", UiChrome.C_DIM, true,
		heading_h(20.0)))
	stack.add_child(LeaguePodiumBody.rule())
	var grid := _grid(width)
	var cols := int(grid["cols"])
	var cell_w := float(grid["cell_w"])
	var height := cell_height(touch)
	for start in range(0, honours.size(), cols):
		if start > 0:
			stack.add_child(LeaguePodiumBody.slot(ROW_GAP))
		var row_node := _row_node(stack, width, height)
		for offset in range(cols):
			var index := start + offset
			if index >= honours.size():
				break
			var cell_x := ResponsiveGrid.cell_x(offset, cols, cell_w, ResponsiveGrid.GUTTER, 0.0)
			var cell := _cell(row_node, cell_x, cell_w, height)
			_continental_cell(cell, honours[index] as Dictionary, cell_w)
			var winner_id := str((honours[index] as Dictionary).get("winner_id",
				(honours[index] as Dictionary).get("winner", "")))
			_body.track(row_node, winner_id, cell_x, cell_w)


func _continental_cell(cell: Control, row: Dictionary, cell_w: float) -> void:
	var bases := _baselines(cell.size.y)
	var first: float = float(bases[0])
	var second: float = float(bases[1])
	var x := 0.0
	var badge_text := str(row.get("id", ""))
	if badge_text != "":
		var badge := _label(cell, badge_text, BADGE_SIZE, UiChrome.C_GOLD, true,
			HORIZONTAL_ALIGNMENT_LEFT, "Badge")
		var badge_w := _text_w(badge)
		WikiText.place(badge, Vector2(x, first), badge_w + 1.0)
		x += badge_w + ITEM_GAP
	var winner_id := str(row.get("winner_id", row.get("winner", "")))
	var flag_lead := _flag(cell, 0, x, first, winner_id)
	if flag_lead > 0.0:
		x += flag_lead
	var winner_text := str(row.get("winner_name", "")) + "  ↑"
	var winner_w := maxf(cell_w - x, 1.0)
	var winner := _label(cell, winner_text, NAME_SIZE, UiChrome.C_TEXT, true,
		HORIZONTAL_ALIGNMENT_LEFT, "Name")
	var winner_font: Font = winner.get_theme_font("font")
	WikiText.fill(winner, WikiText.fit(winner_font, winner_text, NAME_SIZE, winner_w),
		Vector2(x, first), winner_w)
	var score_text := LeagueEurope.score_line(row)
	var score := _label(cell, score_text, LINE_SIZE, UiChrome.C_SOFT, true,
		HORIZONTAL_ALIGNMENT_RIGHT, "Score")
	var score_w := _text_w(score)
	WikiText.right(score, score_text, cell_w, second)
	var runner_text := str(row.get("runner_up_name", ""))
	var runner_room := maxf(cell_w - score_w - SCORE_GAP, 1.0)
	var runner := _label(cell, runner_text, LINE_SIZE, UiChrome.C_SOFT, false,
		HORIZONTAL_ALIGNMENT_LEFT, "Runner")
	var runner_font: Font = runner.get_theme_font("font")
	WikiText.fill(runner, WikiText.fit(runner_font, runner_text, LINE_SIZE, runner_room),
		Vector2(0.0, second), runner_room)
