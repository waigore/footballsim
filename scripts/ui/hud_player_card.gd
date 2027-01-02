class_name HudPlayerCard
extends RefCounted


const W := HudPlayerCardGeometry.W
const W_TOUCH := HudPlayerCardGeometry.W_TOUCH
const H := HudPlayerCardGeometry.H

var panel_col := Color.BLACK
var gold := Color.WHITE
var ink := Color.WHITE
var dim := Color.GRAY
var touch := false
var mode := "SIMPLIFIED"
var stats_open := true
var chevrons_drawn := 0
var label_weight: Variant = &"caption"
var _sheets := {}
var _tokens: HudPlayerCardInk = null
var _strip: HudPlayerCardStrip = null
var _column: HudPlayerCardColumn = null

func _init(panel: Color, accent: Color, text_col: Color, muted: Color) -> void:
	panel_col = panel
	gold = accent
	ink = text_col
	dim = muted
	_tokens = HudPlayerCardInk.new(text_col, muted, accent)
	_strip = HudPlayerCardStrip.new(panel, Color(0.075, 0.105, 0.125, 0.98))
	_column = HudPlayerCardColumn.new(panel)

func player(engine, game):
	if game.focus_id < 0 or engine == null:
		return null
	return engine.by_id.get(game.focus_id, null)


func rect_for(vp: Vector2) -> Rect2:
	"""The card's own box: a strip on a phone, the stats column on a desktop."""
	return HudPlayerCardGeometry.rect_for(vp)


func stats_door(vp: Vector2) -> Rect2:
	return HudPlayerCardGeometry.stats_door(vp)


func profile_rect(vp: Vector2) -> Rect2:
	return HudPlayerCardGeometry.profile_rect(vp)


func attrs_rect(vp: Vector2) -> Rect2:
	"""The full-sheet door on a phone / the SIMPLE–FULL pair on a desktop card."""
	return HudPlayerCardGeometry.attrs_rect(vp)


func draw(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, engine, game) -> void:
	var p = player(engine, game)
	if p == null:
		return
	var box: Rect2 = rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	var attrs := _attrs(p)
	var sheet_cells := _sheet_cells(p)
	var stat_rows := _stat_rows(p)
	var team: Dictionary = engine.teams[p.team]["data"]
	if HudPlayerCardGeometry.uses_strip(vp):
		_strip.stats_open = stats_open
		_strip.label_weight = label_weight
		chevrons_drawn += _strip.paint(c, vp, box, _tokens, p, team, attrs,
			sheet_cells, stat_rows, f_bold, f_med)
		return
	_column.mode = mode
	_column.stats_open = stats_open
	_column.touch = touch
	chevrons_drawn += _column.paint(c, vp, _tokens, p, team, attrs, sheet_cells, stat_rows,
		f_bold, f_med)



func _subs(p: Object) -> Dictionary:
	var key := str(p.key)
	if key == "":
		return {}
	if not _sheets.has(key):
		_sheets[key] = WikiModel.repo().player(key)
	var row: Dictionary = _sheets[key]
	return row.get("subs", {})


func _sheet_cells(p: Object) -> Array:
	return AttrView.flat(str(p.role), _subs(p))


func _stat_rows(p: Object) -> Array:
	var st: Dictionary = p.stats
	return [
		["PASSES", "%d/%d" % [st["passes_ok"], st["passes"]]], ["SHOTS", str(st["shots"])],
		["TACKLES", str(st["tackles"])], ["INTS", str(st["interceptions"])],
		["DISP", str(st.get("dispossessions", 0))], ["TOUCHES", str(st["touches"])],
		["DIST", "%.1f km" % (st["distance"] / 1000.0)], ["RATING", "%.1f" % rating(p)],
	]


func _attrs(p) -> Array:
	if p.is_gk:
		return [["DIV", "div"], ["HAN", "han"], ["KIC", "kic"], ["REF", "ref"], ["SPD", "spd"]]
	return [["PAC", "pac"], ["SHO", "sho"], ["PAS", "pas"], ["DRI", "dri"], ["DEF", "def"],
		["PHY", "phy"]]

func rating(p: Object) -> float:
	return PLSimStats.rating(p.stats)
