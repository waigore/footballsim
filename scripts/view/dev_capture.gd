class_name DevCapture
extends RefCounted


var shot_times: Array = []
var shot_index := 0
var goal_captured := false
var quit_after := -1.0
var hover_force := -1
var elapsed := 0.0


var ui_scale := 0.0


var open_menu := false
var open_settings := false
var open_confirm := false
var open_fixture := false


var want_wiki := ""

# gd-tools: no cover start
var out_demo := false
var out_demo_kind := "throw_in"
var out_demo_at := -1.0
var out_demo_next := 0.0
var out_shots := 0
# gd-tools: no cover end


func parse(game, args := OS.get_cmdline_user_args()) -> void:
	for a in args:
		if a.begins_with("--shots="):
			for p in a.substr(8).split(","):
				shot_times.append(float(p))
		elif a.begins_with("--quit="):
			quit_after = float(a.substr(7))
		elif a.begins_with("--focus="):
			game.focus_id = int(a.substr(8))
			game.actors.focus_id = game.focus_id
		elif a == "--follow":
			game.camera_follow = true
		elif a.begins_with("--clock="):
			game.engine.clock = float(a.substr(8))
			if game.engine.clock > 2700.0:
				game.engine.half = 2
				game.engine.teams[0]["dir"] = -1
				game.engine.teams[1]["dir"] = 1
				game.engine.setup_kickoff(1, false)
		elif a.begins_with("--hover="):
			hover_force = int(a.substr(8))
		elif a.begins_with("--ui-scale="):
			ui_scale = float(a.substr(11))
		elif a.begins_with("--wiki="):
			want_wiki = a.substr(7)
		elif a == "--paused":
			game.paused = true
		elif a == "--fakegoal":
			game.engine.score[0] = 2
			game.engine.score[1] = 1
			game.engine.phase = "goal"
			game.engine.goal_timer = 8.0
			game.engine.last_goal = {"team": 0, "conceded_by": 1, "scorer": "B. Šeško", "minute": 63, "own_goal": false}
		elif a.begins_with("--out-demo"):
			out_demo = true
			out_demo_kind = a.substr(11).trim_prefix("=") if a.length() > 11 else "throw_in"
			if out_demo_kind == "":
				out_demo_kind = "throw_in"
			out_demo_at = 1.5
		elif a == "--managers":
			game.engine.manager.demo()
		elif a == "--menu":
			open_menu = true
		elif a == "--settings":
			open_settings = true
		elif a == "--quit-confirm":
			open_confirm = true
		elif a == "--fixture-sheet":
			open_fixture = true
		elif a == "--full":
			game.mode = "full"
			game.fast_mode = false
			game.speed = 1.0


func tick(game, delta: float) -> void:
	elapsed += delta
	# gd-tools: no cover start
	if out_demo:
		_drive_out_demo(game)
	# gd-tools: no cover end
	if want_wiki != "":
		var bits: PackedStringArray = want_wiki.split(":")
		game.wiki_host.open_page(bits[0], bits[1] if bits.size() > 1 else "")
		want_wiki = ""
	if quit_after > 0.0 and elapsed >= quit_after:
		print("EXIT clock=", game.engine.display_clock(), " score=", game.engine.score, " hl=", game.in_highlight, " fast=", game.fast_mode, " events=", game.engine.events.size(), " focus=", game.focus_id)
		game.get_tree().quit()
		return
	shots(game)

func shots(game) -> void:
	if shot_times.is_empty():
		return
	if shot_index < shot_times.size() and elapsed >= float(shot_times[shot_index]):
		_save(game, "res://shots/shot_%02d.png" % shot_index)
		print("saved shot ", shot_index, " t=", snappedf(elapsed, 0.1), " clock=", game.engine.display_clock(), " score=", game.engine.score)
		shot_index += 1
	if not goal_captured and game.engine.phase == "goal":
		goal_captured = true
		_save(game, "res://shots/goal.png")
		print("saved goal banner at clock=", game.engine.display_clock())


# gd-tools: no cover start
func _drive_out_demo(game: Variant) -> void:
	var eng = game.engine
	if out_demo_at >= 0.0 and elapsed >= out_demo_at and eng.phase == "play":
		var p = null
		for q in eng.players:
			if q.team == 0 and not q.is_gk:
				p = q
				break
		eng.ball.owner_id = -1
		eng.ball.pos = Vector2(52.5, eng.W - 0.2)
		eng.ball.vel = Vector2(0.0, 10.0)
		eng.ball.z = 0.0
		eng.ball.vz = 0.0
		eng.ball.last_touch_team = 0
		eng.ball.last_touch_id = p.id if p != null else -1
		if out_demo_kind != "throw_in":
			eng.ball.pos = Vector2(eng.L - 0.2, 10.0)
			eng.ball.vel = Vector2(10.0, 0.0)
			eng.ball.last_touch_team = 1 if out_demo_kind == "corner" else 0
		out_demo_at = -1.0
		out_demo_next = elapsed
	if out_demo_at < 0.0 and out_shots < 60 and elapsed >= out_demo_next:
		_save(game, "res://shots/out_%02d.png" % out_shots)
		print("saved out shot ", out_shots, " clock=", eng.display_clock(),
			" phase=", eng.phase, " out=", eng.out_of_play)
		out_shots += 1
		out_demo_next = elapsed + 0.08
# gd-tools: no cover end


func _save(game, path: String) -> void:
	if not DisplayCaps.can_read_frame():
		return
	var tex: ViewportTexture = game.get_viewport().get_texture()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png(ProjectSettings.globalize_path(path))


func apply_hover(game) -> bool:
	if hover_force < 0:
		return false
	var hp = game.engine.by_id.get(hover_force, null)
	if hp == null:
		return false
	game.hover_id = hover_force
	game.actors.hover_id = hover_force
	var screen_pos: Vector2 = game.get_viewport().get_canvas_transform() * hp.pos
	game.hud.mouse = (screen_pos + Vector2(24, 10)) / maxf(game.hud_scale, 0.001)
	return true
