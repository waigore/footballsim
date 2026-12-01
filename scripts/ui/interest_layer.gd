class_name InterestLayer
extends Control


var hold: InterestHold = null

var screen = null

var card: InterestCard = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	card = InterestCard.new()
	card.name = "Card"
	add_child(card)


func _process(_delta: float) -> void:
	_settle()


func _settle() -> void:
	if hold == null or screen == null or not hold.is_open():
		if card != null:
			card.visible = false
		return
	hold.vp = screen.design_vp()
	hold.menu.mouse = screen.mouse if screen is Control else Vector2(-1000, -1000)


	var device = screen.get("touch")
	hold.menu.touch = device != null and bool(device)
	card.show_menu(hold.menu, hold.vp)
