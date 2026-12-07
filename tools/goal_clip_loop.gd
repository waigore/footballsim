extends SceneTree

var scene = null
var pack: Dictionary = {}
var loops := 0

func _initialize() -> void:
	DisplayServer.window_set_title("Goal clip loop")
	PLDatabase.reset()
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(4)
	if scene.menus != null:
		scene.menus.close()
	if scene.hud != null:
		scene.hud.set_hud_visible(true)
	scene.match_started = true
	scene.paused = false
	scene.fast_mode = false
	scene.speed = 1.0
	var home_xi: Array = LineupSelection.pick(TeamData.get_team("ENG-MUN1"))
	var away_xi: Array = LineupSelection.pick(TeamData.get_team("ENG-MCI1"))
	var sides := {"home": home_xi, "away": away_xi}
	var goal := {
		"fixture_id": "loop-clip",
		"goal_index": 0,
		"minute": 34,
		"home": "ENG-MUN1",
		"away": "ENG-MCI1",
		"club_id": "ENG-MUN1",
		"player_id": str(home_xi[9]["id"]),
		"player_name": str(home_xi[9]["name"]),
		"assist_id": str(home_xi[6]["id"]),
		"assist_name": str(home_xi[6]["name"]),
		"club_short": "MUN",
		"opp_short": "MCI",
		"score_after": [1, 0],
		"commentary": "%s — loop preview" % str(home_xi[9]["name"]),
	}
	print("LOOP building clip for ", goal["player_name"])
	pack = GoalHighlight.build(goal, sides, 42)
	pack["commentary"] = goal["commentary"]
	scene.home_id = "ENG-MUN1"
	scene.away_id = "ENG-MCI1"
	_play()

func _play() -> void:
	loops += 1
	print("LOOP play #", loops, " frames=", (pack.get("frames", []) as Array).size())
	scene.paused = false
	scene.speed = 1.0
	scene.play_goal_clip(pack, _on_done)
	if scene.replay == null:
		print("LOOP exit: replay did not open")
		quit()

func _on_done() -> void:
	call_deferred("_replay_soon")


func _replay_soon() -> void:
	await create_timer(0.35).timeout
	_play()

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame
