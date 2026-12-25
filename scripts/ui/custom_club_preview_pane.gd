class_name CustomClubPreviewPane
extends Panel

const STRIP_H := 88.0
const STRIP_TALL_H := 104.0
const STRIP_WIDE := 540.0
const STATUS_H := 48.0

var crest: CustomClubCrest = null
var home: CustomClubKit = null
var keeper: CustomClubKit = null
var status: Label = null
var aways: Array = []
var away_caps: Array = []


func _init() -> void:
	name = "Preview"
	skin(self)
	status = _label("Status", 13)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func build() -> void:
	crest = CustomClubCrest.new()
	crest.name = "Crest"
	add_child(crest)
	home = CustomClubKit.new()
	home.name = "HomeKit"
	add_child(home)
	keeper = CustomClubKit.new()
	keeper.name = "KeeperKit"
	add_child(keeper)
	_caption("HomeCap", "HOME KIT")
	_caption("KeeperCap", "GK KIT")
	for i in range(CustomClubAwayKits.MAX):
		var away := CustomClubKit.new()
		away.name = "AwayKit%d" % (i + 1)
		away.visible = false
		add_child(away)
		aways.append(away)
		var cap := _caption("AwayCap%d" % (i + 1), "AWAY %d" % (i + 1))
		cap.visible = false
		away_caps.append(cap)


static func skin(panel: Panel) -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		panel.add_theme_stylebox_override("panel", box)


func _label(node_name: String, px: int) -> Label:
	return label_in(self, node_name, px)


static func label_in(parent: Node, node_name: String, px: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	return label


func _caption(node_name: String, text: String) -> Label:
	var caption := _label(node_name, 11)
	caption.text = text
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	return caption


static func strip_height(width: float, colours: Dictionary) -> float:
	if width >= STRIP_WIDE or CustomClubAwayKits.list(colours).is_empty():
		return STRIP_H
	return STRIP_TALL_H


func paint(club: Dictionary) -> void:
	crest.show_club(club)
	var colours: Dictionary = club.get("colours", {})
	var primary := Color.from_string(str(colours.get("primary", "")), Color("#c8102e"))
	var shorts := Color.from_string(str(colours.get("shorts", "")), Color.WHITE)
	var gk := Color.from_string(str(colours.get("gk", "")), Color("#1f7a4c"))
	home.show_kit(primary, shorts, str(colours.get("pattern", "solid")))
	keeper.show_kit(gk, Kits.ink(gk))
	var kits := CustomClubAwayKits.list(colours)
	for i in range(aways.size()):
		var node := aways[i] as CustomClubKit
		var cap := away_caps[i] as Label
		node.visible = i < kits.size()
		cap.visible = node.visible
		if not node.visible:
			continue
		var kit: Dictionary = kits[i]
		node.show_kit(Color.from_string(str(kit["shirt"]), primary),
			Color.from_string(str(kit["shorts"]), shorts), str(kit["pattern"]))


func lay(wide: bool, squad: bool, kits: Array) -> void:
	for node in [crest, home, keeper, status]:
		(node as Control).visible = not squad
	if squad:
		for node in [get_node("HomeCap"), get_node("KeeperCap")] + aways + away_caps:
			(node as Control).visible = false
		return
	if not wide:
		_lay_strip(kits)
		return
	var w := size.x
	(get_node("HomeCap") as Control).visible = true
	(get_node("KeeperCap") as Control).visible = true
	_place(crest, Vector2((w - 96.0) * 0.5, 12.0), Vector2(96.0, 108.0))
	_place(home, Vector2(50.0, 132.0), Vector2(88.0, 88.0))
	_place(keeper, Vector2(162.0, 132.0), Vector2(88.0, 88.0))
	_place(get_node("HomeCap") as Control, Vector2(50.0, 220.0), Vector2(88.0, 18.0))
	_place(get_node("KeeperCap") as Control, Vector2(162.0, 220.0), Vector2(88.0, 18.0))
	var total := 76.0 * kits.size() + 8.0 * maxf(kits.size() - 1, 0)
	var start_x := (w - total) * 0.5
	for i in range(CustomClubAwayKits.MAX):
		var kit := aways[i] as CustomClubKit
		var cap := away_caps[i] as Label
		kit.visible = i < kits.size()
		cap.visible = i < kits.size()
		if i >= kits.size():
			continue
		var x := start_x + float(i) * 84.0
		_place(kit, Vector2(x, 250.0), Vector2(76.0, 76.0))
		_place(cap, Vector2(x, 326.0), Vector2(76.0, 16.0))
	var status_y := 354.0 if kits.size() > 0 else 250.0
	status.visible = size.y >= status_y + STATUS_H
	if status.visible:
		_place(status, Vector2(12.0, status_y), Vector2(w - 24.0, STATUS_H))


func _lay_strip(kits: Array) -> void:
	(get_node("HomeCap") as Control).visible = false
	(get_node("KeeperCap") as Control).visible = false
	var w := size.x
	var h := size.y
	var items: Array = [crest, home, keeper]
	for i in range(CustomClubAwayKits.MAX):
		var kit := aways[i] as CustomClubKit
		kit.visible = i < kits.size()
		(away_caps[i] as Label).visible = false
		if kit.visible:
			items.append(kit)
	if w >= STRIP_WIDE or kits.is_empty():
		var status_w := minf(maxf(w * 0.3, 104.0), 176.0)
		var left_w := maxf(w - 36.0 - status_w, 1.0)
		var gap := 6.0 if items.size() > 3 else 8.0
		var item_w := minf(56.0, (left_w - gap * float(items.size() - 1)) / float(items.size()))
		var x := 12.0
		for raw in items:
			_place(raw as Control, Vector2(x, (h - 64.0) * 0.5), Vector2(item_w, 64.0))
			x += item_w + gap
		_place(status, Vector2(w - 12.0 - status_w, 12.0), Vector2(status_w, maxf(h - 24.0, 1.0)))
		return
	var gap := 4.0
	var item_w := minf(56.0, (w - 16.0 - gap * float(items.size() - 1)) / float(items.size()))
	var total := item_w * float(items.size()) + gap * float(items.size() - 1)
	var x := (w - total) * 0.5
	for raw in items:
		_place(raw as Control, Vector2(x, 8.0), Vector2(item_w, 58.0))
		x += item_w + gap
	_place(status, Vector2(12.0, 72.0), Vector2(w - 24.0, 24.0))


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent
