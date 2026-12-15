extends SceneTree

## Pass-volume calibration loop: play real headless matches against the
## combined-attempt envelope and gate the pooled percentiles plus the rare tail.
##
##   godot --headless --path . --script res://tools/sim/pass_volume.gd
##   godot --headless --path . --script res://tools/sim/pass_volume.gd -- 40 20000
##   godot --headless --path . --script res://tools/sim/pass_volume.gd -- 8 20000 ENG-MUN1 ENG-MCI1
##   godot --headless --path . --script res://tools/sim/pass_volume.gd -- 8 20000 '' '' 20
##
## Args: [matches] [seed0] [home] [away] [minutes] [index0]. With no home/away
## pair the ten-fixture Premier League round rotates across the sample; a
## non-zero minutes value plays only that opening stretch and projects the total
## for a quick calibration look. index0 offsets the rotation slot so a large
## sample can run as shards and pool to the same seed→fixture mapping; set
## PASS_VOLUME_OUT to write the rows as JSON lines for the pooled report. The
## default match count and seed are read from data/pl_pass_volume_envelope.json
## so the gate and this command agree. Exits 1 when a band or the tail gate
## fails, so a candidate retune can be checked in one command.

func _init() -> void:
	var envelope := PassVolumeCalibration.load_envelope()
	if envelope.is_empty():
		print("No envelope at %s — nothing to gate against."
			% PassVolumeCalibration.ENVELOPE_PATH)
		quit(1)
		return
	var gate: Dictionary = envelope.get("gate", {})
	var wanted := int(gate.get("seeds_count", 40))
	var seed0 := int(gate.get("seed", 20000))
	var home := ""
	var away := ""
	var minutes := 0.0
	var index0 := 0
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		wanted = int(args[0])
	if args.size() > 1:
		seed0 = int(args[1])
	if args.size() > 2:
		home = str(args[2])
	if args.size() > 3:
		away = str(args[3])
	if args.size() > 4:
		minutes = float(args[4])
	if args.size() > 5:
		index0 = int(args[5])
	var seeds: Array = []
	for i in range(wanted):
		seeds.append(seed0 + i)

	var started := Time.get_ticks_msec()
	print("\nPass volume — %d matches, seeds %d..%d, %s%s"
		% [wanted, seed0, seed0 + wanted - 1,
			"the PL round rotation" if home.is_empty() else "%s v %s" % [home, away],
			"" if minutes <= 0.0 else " (first %.0f minutes)" % minutes])
	var rows: Array = []
	for i in range(seeds.size()):
		var row := PassVolumeCalibration.play(int(seeds[i]), home, away, minutes, index0 + i)
		rows.append(row)
		print("  %s v %s  seed %d  combined %4d  (%d + %d)  shots %d  goals %d  %s"
			% [str(row["home_id"]), str(row["away_id"]), int(row["seed"]),
				int(row["combined"]), int(row["home"]), int(row["away"]),
				int(row["shots"]), int(row["goals"]),
				"" if bool(row["finished"]) else "at %.0f minutes" % float(row["minutes"])])
	var out := OS.get_environment("PASS_VOLUME_OUT").strip_edges()
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f != null:
			for row in rows:
				f.store_line(JSON.stringify(row))
			f.close()
	var elapsed := Time.get_ticks_msec() - started
	if minutes > 0.0:
		var projected := 0.0
		var clocked := 0.0
		for row in rows:
			projected += float(row["combined"]) * 95.0 / maxf(float(row["minutes"]), 1.0)
			clocked += float(row["minutes"])
		print("\nQuick sample — %d matches, %.0f minutes each in %.1fs"
			% [wanted, clocked / float(maxi(wanted, 1)), float(elapsed) / 1000.0])
		print("  projected combined over 95 minutes  %.0f" % (projected / float(maxi(wanted, 1))))
		quit(0)
		return
	var m := PassVolumeCalibration.metrics(rows, int(gate.get("tail_min", 1000)))
	print("\nSample — %d matches in %.1fs" % [int(m["matches"]), float(elapsed) / 1000.0])
	print("  combined attempts  min %.0f  p10 %.0f  p50 %.0f  p90 %.0f  max %.0f  mean %.0f"
		% [float(m["min"]), float(m["p10"]), float(m["p50"]), float(m["p90"]),
			float(m["max"]), float(m["mean"])])
	print("  tail %d+          %d of %d (%.1f%%, cap %d)"
		% [int(gate.get("tail_min", 1000)), int(m["tail_count"]), int(m["matches"]),
			100.0 * float(m["tail_share"]), int(gate.get("tail_max_count", 3))])
	print("  support           %.2f shots, %.2f goals a match"
		% [float(m["shots_per_match"]), float(m["goals_per_match"])])

	var failed := 0
	print("\nGate")
	for row in PassVolumeCalibration.checks(m, envelope):
		var fmt := str(row["format"])
		var mark := "PASS" if bool(row["pass"]) else "FAIL"
		if not bool(row["pass"]):
			failed += 1
		print("  %s %-34s %s in %s..%s" % [mark, str(row["name"]),
			fmt % float(row["value"]), fmt % float(row["lo"]), fmt % float(row["hi"])])
	if failed > 0:
		print("\n%d gate row(s) failed" % failed)
		quit(1)
		return
	print("\nAll pass-volume gates pass")
	quit(0)
