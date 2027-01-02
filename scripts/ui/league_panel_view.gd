class_name LeaguePanelView
extends Control

const ICON := 22.0
const BADGE_W := 28.0
const ACCENT := 3.0
const NAV_BAR_W := 14.0
const NAV_BAR_H := 2.0
const NAV_BAR_PITCH := 5.0
const NAV_BAR_LEFT := 10.0
const NAV_BAR_STACK := 12.0
const NAV_LABEL_GAP := 6.0
const NAV_LABEL_RIGHT := 8.0
const TAB_INSET := 3.0
const TOUCH_RULE_PITCH := 4.0
const TOUCH_RULE_GAP := 2.0
const EFFECT_ICON := "res://assets/ui/league/%s.png"
const EXTRA_ICON := "res://assets/icons/league/%s.png"

var _scrim: ColorRect = null
var _drawer: Panel = null
var _accent: ColorRect = null
var _league: Label = null
var _navigation: Label = null
var _rule: ColorRect = null
var _rows: Array = []

var _tab: Panel = null
var _tab_rules: Array = []
var _tab_label: Label = null

var _icons := {}


func _init() -> void:
	name = "Drawer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_build()


func _build() -> void:
	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)

	_drawer = Panel.new()
	_drawer.name = "Drawer"
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer.add_theme_stylebox_override(&"panel", BoardPool.plate(_drawer_fill(), 0,
		_with_alpha(UiTheme.color(&"gold"), 0.35), 1))
	add_child(_drawer)

	_accent = ColorRect.new()
	_accent.name = "Accent"
	_accent.color = UiTheme.color(&"gold")
	_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_accent)

	_league = _label("League", &"meta", UiTheme.color(&"gold"), true)
	_navigation = _label("Navigation", &"caption", UiTheme.color(&"dim"), false)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"border")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	_tab = Panel.new()
	_tab.name = "Tab"
	_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.add_theme_stylebox_override(&"panel", BoardPool.plate(UiTheme.color(&"panel_light"), 7,
		_with_alpha(UiTheme.color(&"gold"), 0.55), 1))
	add_child(_tab)
	for i in range(3):
		var rule := ColorRect.new()
		rule.name = "TabRule%d" % i
		rule.color = UiTheme.color(&"gold")
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tab.add_child(rule)
		_tab_rules.append(rule)
	_tab_label = Label.new()
	_tab_label.name = "TabLabel"
	_tab_label.text = "NAV"
	_tab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tab_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tab_label.clip_text = true
	_tab_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTypography.apply(_tab_label, &"label")
	_tab_label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	_tab.add_child(_tab_label)
	visible = false


func _label(node_name: String, px: Variant, ink: Color, bold: bool) -> Label:
	var label := WikiText.label(self, node_name, px, bold, ink)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func sync(vp: Vector2, panel: LeaguePanel, active_pose: String) -> void:
	if panel == null or active_pose == "":
		visible = false
		return
	visible = true
	position = Vector2.ZERO
	size = vp
	if panel.slide <= 0.01:
		_show_tab(vp, panel)
		return
	_show_drawer(vp, panel, active_pose)


func _show_tab(vp: Vector2, panel: LeaguePanel) -> void:
	if _tab_label.get_theme_font_size(&"font_size") != UiTypography.size(&"label"):
		UiTypography.apply(_tab_label, &"label")
	_scrim.visible = false
	_drawer.visible = false
	_accent.visible = false
	_league.visible = false
	_navigation.visible = false
	_rule.visible = false
	for row in _rows:
		(row["panel"] as Control).visible = false
	var rect: Rect2 = panel.tab_rect(vp)
	_tab.visible = true
	_tab.position = rect.position
	_tab.size = rect.size
	_tab.add_theme_stylebox_override(&"panel", BoardPool.plate(UiTheme.color(&"panel_light"),
		7, _with_alpha(UiTheme.color(&"gold"), 0.55), 1))
	if panel.touch:
		var label_h: float = _tab_label_h()
		var stack_h: float = float(_tab_rules.size() - 1) * TOUCH_RULE_PITCH + 2.0
		var content_h: float = stack_h + TOUCH_RULE_GAP + label_h
		var inner_h: float = rect.size.y - TAB_INSET * 2.0
		var top: float = TAB_INSET + maxf((inner_h - content_h) * 0.5, 0.0)
		for i in range(_tab_rules.size()):
			var rule: ColorRect = _tab_rules[i]
			rule.position = Vector2((rect.size.x - ICON) * 0.5,
				top + float(i) * TOUCH_RULE_PITCH)
			rule.size = Vector2(ICON, 2.0)
			rule.visible = true
		_tab_label.visible = true
		_tab_label.position = Vector2(0.0, top + stack_h + TOUCH_RULE_GAP)
		_tab_label.size = Vector2(rect.size.x, label_h)
		return
	var bar_y: float = (rect.size.y - NAV_BAR_STACK) * 0.5
	for i in range(_tab_rules.size()):
		var rule: ColorRect = _tab_rules[i]
		rule.position = Vector2(NAV_BAR_LEFT, bar_y + float(i) * NAV_BAR_PITCH)
		rule.size = Vector2(NAV_BAR_W, NAV_BAR_H)
		rule.visible = true
	var label_left: float = NAV_BAR_LEFT + NAV_BAR_W + NAV_LABEL_GAP
	_tab_label.visible = true
	_tab_label.position = Vector2(label_left, 0.0)
	_tab_label.size = Vector2(maxf(rect.size.x - label_left - NAV_LABEL_RIGHT, 0.0), rect.size.y)


func _tab_label_h() -> float:
	var font: Font = _tab_label.get_theme_font(&"font")
	var px: int = _tab_label.get_theme_font_size(&"font_size")
	if font == null or px <= 0:
		return 0.0
	return WikiText.ascent(_tab_label, px) + font.get_descent(px)


func _show_drawer(vp: Vector2, panel: LeaguePanel, active_pose: String) -> void:
	_tab.visible = false
	_scrim.visible = true
	_scrim.position = Vector2.ZERO
	_scrim.size = vp
	var scrim := UiTheme.color(&"scrim")
	scrim.a = 0.42 * LeaguePanel.eased(panel.slide)
	_scrim.color = scrim

	var rect: Rect2 = panel.panel_rect(vp)
	_drawer.visible = true
	_drawer.position = rect.position
	_drawer.size = rect.size
	_accent.visible = true
	_accent.position = Vector2(rect.end.x - ACCENT, 0.0)
	_accent.size = Vector2(ACCENT, vp.y)

	var head: float = float(panel.metrics(vp, panel.items().size())["head"])
	var meta_h: float = ChromeRhythm.box_h(UiTypography.font(&"meta"), &"meta") + 2.0
	var cap_h: float = ChromeRhythm.box_h(UiTypography.font(&"caption"), &"caption") + 2.0
	var rule_y: float = head - 18.0
	var nav_y: float = rule_y - 8.0 - cap_h
	var league_y: float = nav_y - 2.0 - meta_h
	_league.visible = true
	_league.position = Vector2(rect.position.x + 24.0, league_y)
	_league.size = Vector2(rect.size.x - 48.0, meta_h)
	_league.text = "LEAGUE"
	_navigation.visible = true
	_navigation.position = Vector2(rect.position.x + 24.0, nav_y)
	_navigation.size = Vector2(rect.size.x - 48.0, cap_h)
	_navigation.text = "NAVIGATION"
	_rule.visible = true
	_rule.position = Vector2(rect.position.x + 24.0, rule_y)
	_rule.size = Vector2(maxf(rect.size.x - 50.0, 0.0), 1.0)

	var list: Array = panel.items()
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	for i in range(list.size()):
		var row := _row(i)
		var item: Dictionary = list[i]
		var r: Rect2 = panel.item_rect(vp, i)
		if r.end.y > floor_y:
			r.size.y = maxf(floor_y - r.position.y, 0.0)
		var on := str(item["pose"]) == active_pose
		var panel_node: Control = row["panel"]
		panel_node.visible = true
		panel_node.position = r.position
		panel_node.size = r.size
		(panel_node as Panel).add_theme_stylebox_override(&"panel",
			BoardPool.plate(_with_alpha(UiTheme.color(&"gold"), 0.16) if on else Color(0, 0, 0, 0),
				6, _with_alpha(UiTheme.color(&"gold"), 0.55) if on else Color(0, 0, 0, 0), 1))
		var accent: ColorRect = row["accent"]
		accent.visible = on
		accent.position = Vector2(1.0, 8.0)
		accent.size = Vector2(3.0, maxf(r.size.y - 16.0, 0.0))
		var icon: TextureRect = row["icon"]
		icon.position = Vector2(16.0, (r.size.y - ICON) * 0.5)
		icon.size = Vector2(ICON, ICON)
		icon.texture = _icon(str(item["icon"]))
		icon.modulate = UiTheme.color(&"gold") if on else UiTheme.color(&"soft")
		var label: Label = row["label"]
		var badge_num: int = int(item.get("badge", 0))
		var badge: Label = row["badge"]
		badge.visible = badge_num > 0
		var inset: float = BADGE_W if badge.visible else 8.0
		label.position = Vector2(50.0, 0.0)
		label.size = Vector2(maxf(r.size.x - 50.0 - inset, 0.0), r.size.y)
		label.text = str(item["label"])
		label.add_theme_color_override("font_color",
			UiTheme.color(&"text") if on else UiTheme.color(&"soft"))
		badge.position = Vector2(maxf(r.size.x - BADGE_W - 2.0, 0.0), 0.0)
		badge.size = Vector2(BADGE_W - 8.0, r.size.y)
		badge.text = "99+" if badge_num >= 100 else str(badge_num)
	for i in range(list.size(), _rows.size()):
		(_rows[i]["panel"] as Control).visible = false


func _row(index: int) -> Dictionary:
	while _rows.size() <= index:
		var panel_node := Panel.new()
		panel_node.name = "Row%d" % _rows.size()
		panel_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var accent := ColorRect.new()
		accent.name = "Accent"
		accent.color = UiTheme.color(&"gold")
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel_node.add_child(accent)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel_node.add_child(icon)
		var label := Label.new()
		label.name = "Label"
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UiTheme.bold())
		label.add_theme_font_size_override("font_size", UiTypography.size(&"meta"))
		panel_node.add_child(label)
		var badge := Label.new()
		badge.name = "Badge"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.visible = false
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiTypography.apply(badge, &"label")
		badge.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		panel_node.add_child(badge)
		add_child(panel_node)
		_rows.append({"panel": panel_node, "accent": accent, "icon": icon, "label": label,
			"badge": badge})
	return _rows[index]


func _icon(name: String) -> Texture2D:
	var tex: Texture2D = _icons.get(name, null)
	if tex == null:
		var path := EFFECT_ICON % name
		if not ResourceLoader.exists(path):
			path = EXTRA_ICON % name
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		_icons[name] = tex
	return tex


func _drawer_fill() -> Color:
	return UiTheme.color(&"bg").lerp(Color(0.02, 0.03, 0.04), 0.5)


func _with_alpha(color: Color, alpha: float) -> Color:
	var out := color
	out.a = alpha
	return out
