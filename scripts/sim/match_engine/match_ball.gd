class_name MatchBall
extends RefCounted


var pos := Vector2(52.5, 34.0)
var vel := Vector2.ZERO
var alpha := 1.0
var z := 0.0
var vz := 0.0
var spin := 0.0
var owner_id := -1
var last_touch_id := -1
var last_touch_team := -1
var last_touch_fair := true
var fair_touch_id := -1
var fair_touch_team := -1
var last_touch_by_team := [-1, -1]
var last_touch_time_by_team := [-10.0, -10.0]
var last_kick_id := -1
var assist_id := -1
var assist_time := -10.0
var shot_team := -1
var shot_time := -10.0
var shot_xg := 0.0
var shot_save_p := -1.0
var shot_branch := ""
var last_touch_time := -10.0
var shot_saved := false
var planned_goal := false
var loose_t := 0.0
var last_play_id := -1
var last_play_team := -1
var last_play_kind := ""
var last_play_time := -10.0
