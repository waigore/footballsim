class_name PreMatchHost
extends RefCounted


const LAYER := 40

var game = null
var port: HudPort = null
var layer: CanvasLayer = null
var screen: PreMatchScreen = null

var request: Dictionary = {}
var on_kick := Callable()
var on_back := Callable()
var on_skip := Callable()

var _pending := ""


static func mount(host) -> PreMatchHost:
	var out := PreMatchHost.new()
	out.attach(host)
	out.build()
	return out

func attach(host) -> void:
	game = host
	port = HudPort.new(host)

func build() -> void:
	if layer != null or game == null:
		return
	layer = CanvasLayer.new()
	layer.layer = LAYER
	game.add_child(layer)
	screen = PreMatchScreen.new()
	screen.name = "PreMatch"
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	screen.kick_off.connect(_on_kick)
	screen.cancelled.connect(_on_back)
	screen.skipped.connect(_on_skip)
	screen.browse.connect(_on_browse)
	layer.visible = false

func is_open() -> bool:
	return layer != null and layer.visible and screen != null and screen.is_open()


func ask(req: Dictionary, kick: Callable, back: Callable, skip := Callable()) -> void:
	var surface := "match:pre-match"
	QueryMeter.begin(surface)
	_ask(req, kick, back, skip)
	QueryMeter.end(surface)


func _ask(req: Dictionary, kick: Callable, back: Callable, skip: Callable) -> void:
	if req.is_empty():
		if kick.is_valid():
			kick.call()
		return
	if layer == null:
		build()
	request = req
	on_kick = kick
	on_back = back
	on_skip = skip
	port.set_paused(true)
	layer.visible = true
	screen.setup(req)
	screen.ui_scale = port.chrome_scale()
	screen.touch = port.touch()
	screen.visible = true
	screen.settle()

func close() -> void:
	if layer != null:
		layer.visible = false
	if screen != null:
		screen.visible = false
		screen.interest.close()
		screen.view = {}
		screen.buttons = []
	_pending = ""
	on_kick = Callable()
	on_back = Callable()
	on_skip = Callable()
	request = {}

func _on_browse(page: String, id: String) -> void:
	if game != null and game.wiki_host != null:
		game.wiki_host.open_page(page, id)


func _on_kick() -> void:
	var go := on_kick
	close()
	if go.is_valid():
		go.call()

func _on_back() -> void:
	var back := on_back
	close()
	if back.is_valid():
		back.call()


func _on_skip() -> void:
	var skip := on_skip
	close()
	if skip.is_valid():
		skip.call()

func sync(frame: Transform2D, scale: float, touch: bool) -> void:
	if layer == null or screen == null:
		return
	layer.transform = frame
	screen.ui_scale = scale
	screen.touch = touch
	screen.settle()


func handle_input(event: InputEvent, design_point: Vector2) -> bool:
	if not is_open():
		return false
	if event is InputEventMouseMotion:
		screen.mouse = design_point
		screen.interest.move(design_point)
		screen.set_mouse(design_point)
		if not screen.touch and not screen.interest.is_open():
			Input.set_default_cursor_shape(
				Input.CURSOR_POINTING_HAND if screen.button_at(design_point) != "" else Input.CURSOR_ARROW)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			screen.set_mouse(design_point)
			screen.interest.press_at(design_point)
			_pending = screen.button_at(design_point)
		else:
			var consumed: bool = screen.interest.release_at(design_point)
			var id := _pending
			_pending = ""
			if not consumed and id != "" and screen.button_at(design_point) == id:
				screen.click(id)
	elif event is InputEventKey and event.pressed and not event.echo:
		screen.key(event.keycode)
	return true
