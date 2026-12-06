class_name MatchPlayer
extends RefCounted


var id := 0

var key := ""
var team := 0
var name := ""
var number := 0
var role := ""
var pos_label := ""
var shirt := 0
var attr := {}
var subs := {}
var gk := {}
var base := Vector2.ZERO
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := Vector2.RIGHT
var target := Vector2.ZERO
var speed_scale := 1.0
var stamina := 1.0
var z := 0.0
var state := "idle"
var action_t := 0.0
var cooldown := 0.0
var has_ball := false
var yellow := 0
var red := false
var sent_off := false
var injured := false
var is_gk := false
var dive := Vector2.ZERO
var dive_t := 0.0
var jump_t := 0.0
var celebrate := 0.0
var offside_flag := false
var mark_id := -1
var run_until := 0.0
var run_to := Vector2.ZERO
var run_kind := ""
var run_cooldown := 0.0
var hand_since := -1.0

var spd_max := 0.0
var acc := 0.0
var dri_speed := 0.0
var ctrl_radius := 0.0
var drain_phy := 0.0
var stamina_start := 1.0
var aerial := 0.0
var _sep_idx := 0

var stats := {
	"passes": 0, "passes_ok": 0, "shots": 0, "on_target": 0, "goals": 0,
	"assists": 0, "tackles": 0, "interceptions": 0, "dispossessions": 0,
	"fouls": 0, "saves": 0,
	"touches": 0, "distance": 0.0, "rating": 6.0, "offsides": 0,
}
var involvements := []
var trail := []
var trail_t := 0.0
var last_action := ""
var active := true
var _surname := ""


func surname_text() -> String:
	if _surname == "":
		var bits: PackedStringArray = String(name).split(" ")
		_surname = bits[bits.size() - 1].to_upper()
	return _surname
