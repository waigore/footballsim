extends SceneTree

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var eng := MatchEngine.new(1000)
	var built := Time.get_ticks_msec() - t0
	var t1 := Time.get_ticks_msec()
	var ticks := 3600
	for i in range(ticks):
		eng.tick()
	var play := Time.get_ticks_msec() - t1
	print("boot_ms=", built, " ticks=", ticks, " ms=", play, " clock=", eng.clock, " phase=", eng.phase)
	quit()
