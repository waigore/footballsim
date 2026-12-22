class_name MatchKickoffSheet
extends RefCounted


static func open(engine: MatchEngine, kicking_team: int) -> void:
	engine.restart = {"type": "kickoff", "team": kicking_team, "pos": MatchEngine.CENTER,
		"timer": MatchRestartPace.wait_for("kickoff"), "taker": -1,
		"base_delay": MatchRestartPace.wait_for("kickoff"), "patience": 0.0}
	engine.restart_timer = MatchRestartPace.wait_for("kickoff")
