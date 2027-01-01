class_name StatsOverviewCards
extends RefCounted


const CARD_PAD := LeagueStatsOverviewLayout.CARD_PAD
const CARD_RADIUS := LeagueStatsOverviewLayout.CARD_RADIUS
const EYEBROW_SIZE := &"caption"
const TITLE_SIZE := &"subhead"
const TAG_SIZE := &"label"
const NAME_SIZE := &"body"
const SUB_SIZE := &"caption"
const VALUE_SIZE := &"lead"
const SECONDARY_SIZE := &"caption"
const TAG_MIN_W := 26.0
const TAG_MAX_W := 64.0
const NAME_GAP := 8.0
const VALUE_GAP := 8.0
const RIGHT_PAD := 8.0
const SUB_AIR := 2.0
const RULE_GAP := 8.0
const VALUE_CAP := 0.45
const FLAG_LEAD := 6.0


static func make_card(parent: Node, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Card%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	parent.add_child(panel)
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = UiTheme.color(&"border")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rule)
	return {
		"panel": panel, "rule": rule,
		"eyebrow": WikiText.label(panel, "Eyebrow", EYEBROW_SIZE, true,
			UiTheme.color(&"dim")),
		"title": WikiText.label(panel, "Title", TITLE_SIZE, true, UiTheme.color(&"text")),
	}


static func card_at(card: Dictionary, rect: Rect2, model: Dictionary) -> void:
	var panel: Panel = card["panel"]
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), CARD_RADIUS, UiTheme.color(&"border")))
	var room := maxf(rect.size.x - CARD_PAD * 2.0, 0.0)
	var eyebrow_y := CARD_PAD + ChromeRhythm.box_h(UiTypography.font(EYEBROW_SIZE),
		EYEBROW_SIZE)
	var eyebrow: Label = card["eyebrow"]
	WikiText.fill(eyebrow, str(model.get("eyebrow", "")), Vector2(CARD_PAD, eyebrow_y),
		room)
	var title_y := eyebrow_y + 2.0 + ChromeRhythm.box_h(UiTypography.font(TITLE_SIZE),
		TITLE_SIZE)
	var title: Label = card["title"]
	WikiText.fill(title, str(model.get("title", "")), Vector2(CARD_PAD, title_y), room)
	var rule: ColorRect = card["rule"]
	rule.position = Vector2(CARD_PAD, title_y + RULE_GAP)
	rule.size = Vector2(room, 1.0)


static func make_row(parent: Node, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "CardRow%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	parent.add_child(root)
	return {
		"root": root,
		"tag": WikiText.label(root, "Tag", TAG_SIZE, true, UiTheme.color(&"dim")),
		"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"sub": WikiText.label(root, "Sub", SUB_SIZE, false, UiTheme.color(&"dim")),
		"value": WikiText.label(root, "Value", VALUE_SIZE, true, UiTheme.color(&"gold")),
		"secondary": WikiText.label(root, "Secondary", SECONDARY_SIZE, true,
			UiTheme.color(&"dim")),
	}


static func row_at(node: Dictionary, rect: Rect2, row: Dictionary) -> void:
	var root: Control = node["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var tag_text := str(row.get("tag", ""))
	var tag_font: Font = UiTypography.font(TAG_SIZE)
	var tag_w: float = clampf(UiChrome.text_width(tag_font, tag_text, TAG_SIZE) + 8.0,
		TAG_MIN_W, TAG_MAX_W)
	var value_text := str(row.get("value", ""))
	var secondary_text := str(row.get("secondary", ""))
	var value_font: Font = UiTypography.font(VALUE_SIZE)
	var value_w: float = UiChrome.text_width(value_font, value_text, VALUE_SIZE)
	var secondary_w: float = UiChrome.text_width(UiTypography.font(SECONDARY_SIZE),
		secondary_text, SECONDARY_SIZE) if secondary_text != "" else 0.0
	var block_w := value_w
	if secondary_text != "":
		block_w += FLAG_LEAD + secondary_w
	var value_x := maxf(rect.size.x - RIGHT_PAD - minf(block_w, rect.size.x * VALUE_CAP),
		tag_w + NAME_GAP + 48.0)
	var name_x := tag_w + NAME_GAP
	var name_w := maxf(value_x - name_x - VALUE_GAP, 24.0)
	var starred := bool(row.get("starred", false))
	var ink: Color = UiTheme.color(&"gold") if starred else UiTheme.color(&"text")
	var tag: Label = node["tag"]
	var name_label: Label = node["name"]
	var sub_label: Label = node["sub"]
	var value_label: Label = node["value"]
	var secondary_label: Label = node["secondary"]
	var text_font: Font = UiTypography.font(NAME_SIZE)
	var name_base := 0.0
	var sub_base := 0.0
	if int(row.get("lines", 1)) > 1:
		var pair := ChromeRhythm.stack_baselines(rect.size.y, 2.0, text_font, NAME_SIZE,
			SUB_SIZE, SUB_AIR)
		name_base = float(pair[0])
		sub_base = float(pair[1])
	else:
		name_base = ChromeRhythm.row_baseline(rect.size.y, text_font, NAME_SIZE)
	var tag_base := ChromeRhythm.row_baseline(rect.size.y, tag_font, TAG_SIZE)
	WikiText.fill(tag, tag_text, Vector2(0.0, tag_base), tag_w)
	var flag_tex: Texture2D = EntityLabel.club_flag(str(row.get("club_id", "")))
	var used_flags := 0
	if int(row.get("lines", 1)) > 1:
		WikiText.fill(name_label, str(row.get("name", "")), Vector2(name_x, name_base),
			name_w)
		WikiText.fill_color(name_label, ink)
		sub_label.visible = true
		var flag_h: float = clampf(rect.size.y * 0.24, 9.0, 12.0)
		var flag_w: float = 0.0
		if flag_tex != null:
			flag_w = EntityLabel.flag_at(root, 0, Vector2(name_x,
				sub_base - flag_h + 1.0), flag_h, flag_tex) + FLAG_LEAD
			used_flags = 1
		WikiText.fill(sub_label, str(row.get("sub", "")),
			Vector2(name_x + flag_w, sub_base), maxf(name_w - flag_w, 24.0))
	else:
		sub_label.visible = false
		if flag_tex != null:
			var lead: float = EntityLabel.flag_at(root, 0, Vector2(name_x,
				name_base - 9.0), 12.0, flag_tex) + FLAG_LEAD
			used_flags = 1
			name_x += lead
			name_w = maxf(name_w - lead, 24.0)
		WikiText.fill(name_label, str(row.get("name", "")), Vector2(name_x, name_base),
			name_w)
		WikiText.fill_color(name_label, ink)
	EntityLabel.settle_flags(root, used_flags)
	var value_base := ChromeRhythm.row_baseline(rect.size.y, value_font, VALUE_SIZE)
	value_label.visible = value_text != ""
	var secondary_room := rect.size.x - RIGHT_PAD
	if secondary_text != "":
		WikiText.right(secondary_label, secondary_text, rect.size.x - RIGHT_PAD,
			ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(SECONDARY_SIZE),
				SECONDARY_SIZE))
		secondary_room -= secondary_w + FLAG_LEAD
	else:
		secondary_label.visible = false
	if value_text != "":
		WikiText.right(value_label, value_text, secondary_room, value_base)
