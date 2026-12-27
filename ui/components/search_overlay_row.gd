class_name SearchOverlayRow
extends RefCounted


var skin: Panel = null
var edge: ColorRect = null
var tag: Panel = null
var tag_label: Label = null
var name: Label = null
var caption: Label = null
var shown := false


func build(parent: Node, node_name: String) -> void:
	skin = Panel.new()
	skin.name = node_name
	skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(skin)
	edge = WikiText.block(skin, "Edge", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(2.0, 1.0))
	tag = Panel.new()
	tag.name = "Tag"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skin.add_child(tag)
	tag_label = WikiText.label(tag, "Tag", 9, true, UiTheme.color(&"soft"))
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name = WikiText.label(skin, "Name", 12, true, UiTheme.color(&"text"))
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption = WikiText.label(skin, "Caption", 10, false, UiTheme.color(&"dim"))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func hide_all() -> void:
	shown = false
	skin.visible = false


func show(hit: Dictionary, rect: Rect2, marked: bool, hot: bool, gold: bool,
		accent: Color) -> void:
	shown = true
	skin.visible = true
	skin.position = rect.position
	skin.size = rect.size
	var fill: Color = Color(1, 1, 1, 0.10) if marked \
		else Color(1, 1, 1, 0.045 if hot else 0.022)
	skin.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(fill, 7,
		Color(accent, 0.32) if marked else Color(0, 0, 0, 0), 1 if marked else 0))
	edge.visible = marked
	edge.color = accent
	edge.position = Vector2(1.5, 7.0)
	edge.size = Vector2(2.0, maxf(rect.size.y - 14.0, 4.0))
	var kind := str(hit.get("type", ""))
	var ink: Color = SearchOverlaySkin.type_ink(kind)
	var tag_w := 26.0
	tag.visible = true
	tag.position = Vector2(10.0, (rect.size.y - 17.0) * 0.5)
	tag.size = Vector2(tag_w, 17.0)
	tag.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(
		Color(ink, 0.15), 5, Color(ink, 0.45), 1))
	tag_label.position = Vector2.ZERO
	tag_label.size = Vector2(tag_w, 17.0)
	tag_label.text = str(SearchOverlaySkin.TYPE_TAGS.get(kind, "?"))
	tag_label.add_theme_color_override("font_color", ink)
	var text_x: float = 10.0 + tag_w + 10.0
	var name_px: int = ChromeDensity.read_size(12)
	var cap_px: int = ChromeDensity.read_size(10)
	name.add_theme_font_size_override("font_size", name_px)
	caption.add_theme_font_size_override("font_size", cap_px)
	var cap_text := str(hit.get("caption", ""))
	var cap_w: float = minf(WikiText.width(caption.get_theme_font("font"), cap_text, 10),
		108.0)
	var name_room: float = maxf(rect.size.x - text_x - cap_w - 12.0, 30.0)
	name.visible = true
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name.position = Vector2(text_x, 0.0)
	name.size = Vector2(name_room, rect.size.y)
	name.text = WikiChrome.fit(name.get_theme_font("font"), str(hit.get("label", "")),
		12, name_room)
	name.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if gold else UiTheme.color(&"text"))
	caption.visible = cap_text != ""
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.position = Vector2(rect.size.x - 10.0 - cap_w, 0.0)
	caption.size = Vector2(cap_w, rect.size.y)
	caption.text = cap_text
