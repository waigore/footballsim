class_name StatsRecordRows
extends RefCounted


const RANK_SIZE := &"caption"
const NAME_SIZE := &"body"
const SCORE_SIZE := &"lead"
const META_SIZE := &"caption"
const PILL_SIZE := &"caption"
const STREAK_SIZE := &"lead"
const RANK_W := 22.0
const PILL_W := 46.0
const PILL_H := 22.0
const SCORE_W := 58.0
const FLAG_LEAD := 6.0
const CELL_AIR := 4.0
const GAP := 8.0
const PILL_RADIUS := 6


static func pill_h() -> float:
	return maxf(PILL_H, ChromeRhythm.box_h(UiTypography.font(PILL_SIZE), PILL_SIZE) + 6.0)


static func make_record(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "Record%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	var pill := Panel.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"gold").darkened(0.1), PILL_RADIUS,
			UiTheme.color(&"gold")))
	root.add_child(pill)
	var pill_text := WikiText.label(pill, "Text", PILL_SIZE, true, UiTheme.color(&"ink"))
	pill_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return {
		"root": root, "pill": pill,
		"rank": WikiText.label(root, "Rank", RANK_SIZE, false, UiTheme.color(&"dim")),
		"home": WikiText.label(root, "Home", NAME_SIZE, true, UiTheme.color(&"text")),
		"score": WikiText.label(root, "Score", SCORE_SIZE, true, UiTheme.color(&"text")),
		"away": WikiText.label(root, "Away", NAME_SIZE, true, UiTheme.color(&"text")),
		"meta": WikiText.label(root, "Meta", META_SIZE, false, UiTheme.color(&"dim")),
	}


static func make_streak(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "Streak%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	return {
		"root": root,
		"rank": WikiText.label(root, "Rank", RANK_SIZE, false, UiTheme.color(&"dim")),
		"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"value": WikiText.label(root, "Value", STREAK_SIZE, true, UiTheme.color(&"gold")),
	}


static func record_at(node: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = node["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var row: Dictionary = item["row"]
	var body_font: Font = UiTypography.font(NAME_SIZE)
	var pair := ChromeRhythm.stack_baselines(rect.size.y, CELL_AIR, body_font, NAME_SIZE,
		META_SIZE, 3.0)
	var line1 := float(pair[0])
	var line2 := float(pair[1])
	var pill: Panel = node["pill"] as Panel
	var plate_h := pill_h()
	pill.position = Vector2(maxf(rect.size.x - PILL_W, 0.0), line1 - plate_h + 5.0)
	pill.size = Vector2(PILL_W, plate_h)
	var pill_text := pill.get_node("Text") as Label
	pill_text.text = str(item.get("pill", ""))
	pill_text.position = Vector2.ZERO
	pill_text.size = pill.size
	WikiText.fill(node["rank"] as Label, str(int(row.get("rank", 0))),
		Vector2(0.0, line1), RANK_W)
	var cluster := maxf(rect.size.x - RANK_W - GAP - PILL_W - GAP, 60.0)
	var x := RANK_W + GAP
	var score_text := "%d - %d" % [int(row.get("home_goals", 0)),
		int(row.get("away_goals", 0))]
	var score_w: float = minf(SCORE_W, cluster * 0.34)
	WikiText.center(node["score"] as Label, score_text, x + cluster * 0.5, line1)
	var side_w := maxf((cluster - score_w) * 0.5 - GAP * 0.5, 24.0)
	_draw_side(root, node["home"] as Label, rect, x, side_w, line1,
		str(row.get("home_name", "")), str(row.get("home_club_id", "")), 0, true)
	_draw_side(root, node["away"] as Label, rect, x + cluster - side_w, side_w, line1,
		str(row.get("away_name", "")), str(row.get("away_club_id", "")), 1, false)
	var meta: Label = node["meta"] as Label
	WikiText.fill(meta, WikiText.fit(meta.get_theme_font("font"), str(row.get("meta", "")),
		META_SIZE, cluster), Vector2(x, line2), cluster)
	var used := 0
	if EntityLabel.club_flag(str(row.get("home_club_id", ""))) != null:
		used = 1
	if EntityLabel.club_flag(str(row.get("away_club_id", ""))) != null:
		used = 2
	EntityLabel.settle_flags(root, used)


static func _draw_side(root: Control, label: Label, rect: Rect2, x: float, w: float,
		base: float, name: String, club_id: String, flag_index: int, left: bool) -> void:
	var flag_h: float = clampf(float(UiTypography.size(META_SIZE)) + 1.0, 9.0, 14.0)
	var tex: Texture2D = EntityLabel.club_flag(club_id)
	if left:
		var cursor := x
		if tex != null:
			cursor += EntityLabel.flag_at(root, flag_index,
				Vector2(cursor, base - flag_h - 1.0), flag_h, tex) + FLAG_LEAD
		var room := maxf(x + w - cursor, 0.0)
		WikiText.fill(label, WikiText.fit(label.get_theme_font("font"), name, NAME_SIZE,
			room), Vector2(cursor, base), room)
	else:
		var right_x := x + w
		if tex != null:
			var flag_x := right_x - flag_h * 4.0 / 3.0
			EntityLabel.flag_at(root, flag_index,
				Vector2(flag_x, base - flag_h - 1.0), flag_h, tex)
			right_x = flag_x - FLAG_LEAD
		var room2 := maxf(right_x - x, 0.0)
		WikiText.right(label, WikiText.fit(label.get_theme_font("font"), name, NAME_SIZE,
			room2), right_x, base)


static func streak_at(node: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = node["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var row: Dictionary = item["row"]
	var font: Font = UiTypography.font(NAME_SIZE)
	var base := ChromeRhythm.row_baseline(rect.size.y, font, NAME_SIZE)
	var value_text := str(item.get("value", ""))
	var value_label: Label = node["value"] as Label
	WikiText.right(value_label, value_text, rect.size.x,
		ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(STREAK_SIZE),
			STREAK_SIZE))
	var value_w: float = WikiText.width(value_label.get_theme_font("font"), value_text,
		STREAK_SIZE)
	WikiText.fill(node["rank"] as Label, str(int(row.get("rank", 0))),
		Vector2(0.0, base), RANK_W)
	var cursor := RANK_W + GAP
	var flag_h: float = clampf(float(UiTypography.size(META_SIZE)) + 1.0, 9.0, 14.0)
	var tex: Texture2D = EntityLabel.club_flag(str(row.get("club_id", "")))
	if tex != null:
		cursor += EntityLabel.flag_at(root, 0, Vector2(cursor, base - flag_h - 1.0),
			flag_h, tex) + FLAG_LEAD
	EntityLabel.settle_flags(root, 1 if tex != null else 0)
	var room := maxf(rect.size.x - cursor - value_w - GAP, 24.0)
	var name_label: Label = node["name"] as Label
	WikiText.fill(name_label, WikiText.fit(name_label.get_theme_font("font"),
		str(row.get("name", "")), NAME_SIZE, room), Vector2(cursor, base), room)
	WikiText.fill_color(name_label, UiTheme.color(&"gold") if bool(row.get("starred", false)) \
		else UiTheme.color(&"text"))
