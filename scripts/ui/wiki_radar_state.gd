class_name WikiRadarState
extends RefCounted


const FACE := "FACE"
const GROUPS := "GROUPS"

var mode := FACE
var squad := false
var league := false
var compare_id := ""


func reset() -> void:
	mode = FACE
	squad = false
	league = false
	compare_id = ""


func mode_value() -> String:
	return GROUPS if mode == GROUPS else FACE
