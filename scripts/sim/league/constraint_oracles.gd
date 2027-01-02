class_name ConstraintOracles
extends RefCounted


const TRACE_KEY := "rollover_trace"
const CAP := ConstraintBreaches.CAP

const REGISTRY := {
	"settle": ["lineup", "jobs"],
	"rollover": ["rollover", "fixtures", "market", "interest", "player-interest", "knockout",
		"availability", "jobs", "uefa-access", "development", "feeder-network"],
	"clip_draw": ["match_report"],
}

static var assert_on_breach := true
static var domain_filter: Array = []


static func after(commit: String, ctx: Dictionary = {}) -> Dictionary:
	var reports: Array = []
	var breached: Array = []
	for domain in REGISTRY.get(commit, []):
		if not domain_filter.is_empty() and not domain_filter.has(str(domain)):
			continue
		var report := _scan(str(domain), ctx, commit)
		if report.is_empty():
			continue
		reports.append({"domain": str(domain), "report": report})
		if not bool(report.get("ok", true)):
			breached.append(str(domain))
	return {"commit": commit, "ok": breached.is_empty(), "breached": breached,
		"reports": reports}


static func _scan(domain: String, ctx: Dictionary, commit: String = "") -> Dictionary:
	match domain:
		"lineup":
			var script: Script = load("res://scripts/sim/league/lineup_constraints.gd")
			return script.after_xi(ctx.get("team", {}), str(ctx.get("competition_id", "")),
				str(ctx.get("stage", "")), ctx.get("xi", []))
		"rollover":
			var script: Script = load("res://scripts/sim/league/rollover_constraints.gd")
			return script.scan("rollover", ctx)
		"fixtures":
			var script: Script = load("res://scripts/sim/league/fixtures_constraints.gd")
			return script.scan("fixtures", ctx)
		"market":
			var script: Script = load("res://scripts/sim/market/market_constraints.gd")
			return script.after_world()
		"interest":
			var script: Script = load("res://scripts/sim/league/interest_constraints.gd")
			return script.scan("interest", ctx)
		"player-interest":
			var player_script: Script = load(
				"res://scripts/sim/league/player_interest_constraints.gd")
			return player_script.scan("player_interest", ctx)
		"knockout":
			var script: Script = load("res://scripts/sim/league/knockout_constraints.gd")
			return script.scan("knockout", ctx)
		"match_report":
			var script: Script = load("res://scripts/sim/league/match_report_constraints.gd")
			return script.after_draw(ctx.get("pack", {}), ctx.get("request", {}))
		"availability":
			var script: Script = load("res://scripts/sim/league/availability_constraints.gd")
			if commit == "rollover":
				return script.after_boundary(ctx.get("competitions", []))
			return script.after_move()
		"jobs":
			var script: Script = load("res://scripts/sim/jobs/jobs_constraints.gd")
			return script.scan("world", ctx)
		"development":
			var script: Script = load("res://scripts/sim/development/development_constraints.gd")
			return script.scan("world", ctx)
		"uefa-access":
			var script: Script = load("res://scripts/sim/league/uefa_access_constraints.gd")
			return script.scan("access", ctx.get("uefa_access", {}))
		"feeder-network":
			var script: Script = load("res://scripts/sim/market/feeder_network_constraints.gd")
			return script.scan("network", ctx)
	return {}


static func record(domain: String, found: Array) -> void:
	ConstraintBreaches.record(domain, found)


static func breaches() -> Dictionary:
	return ConstraintBreaches.breaches()


static func breaches_for(domain: String) -> Array:
	return ConstraintBreaches.breaches_for(domain)


static func clear() -> void:
	ConstraintBreaches.clear()


static func clear_domain(domain: String) -> void:
	ConstraintBreaches.clear_domain(domain)
