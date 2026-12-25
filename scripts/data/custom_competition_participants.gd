class_name CustomCompetitionParticipants
extends RefCounted


const KINDS := ["custom_club", "existing_club", "inline_club"]


static func ref_of(slot: Variant) -> String:
	if not slot is Dictionary:
		return ""
	var row: Dictionary = slot
	match str(row.get("kind", "")):
		"custom_club":
			return str(row.get("custom_club_id", ""))
		"existing_club":
			return str(row.get("club_id", ""))
		"inline_club":
			var club: Variant = row.get("club")
			return str((club as Dictionary).get("id", "")) if club is Dictionary else ""
	return ""


static func validate(comp: Dictionary, ctx: Dictionary) -> Dictionary:
	var out := {"errors": [], "warnings": []}
	var raw: Variant = comp.get("participants", [])
	if not raw is Array:
		out["errors"].append("participants: must be a list")
		return out
	var slots: Array = raw
	var league := str(comp.get("kind", "")) == "league"
	var rules: Dictionary = comp.get("rules", {}) if comp.get("rules") is Dictionary else {}
	var needed := CustomCompetitionLeagueRules.total(rules)
	if league and slots.size() != needed:
		out["errors"].append("participants: the league needs %d clubs (found %d)"
			% [needed, slots.size()])
	var seen := {}
	var players := {}
	var entered := _entered(comp) if not league else {}
	for i in range(slots.size()):
		var label := "participants[%d]" % i
		var checked := _slot(slots[i], label, comp, ctx, players)
		out["errors"].append_array(checked["errors"])
		out["warnings"].append_array(checked["warnings"])
		var ref := ref_of(slots[i])
		if ref == "":
			continue
		if seen.has(ref):
			out["errors"].append("%s: %s is already %s" % [label, ref, seen[ref]])
		seen[ref] = label
		if not league and not entered.has(ref):
			out["errors"].append("%s: no entrant source enters %s" % [label, ref])
	return out


static func _entered(comp: Dictionary) -> Dictionary:
	var out := {}
	var sources: Variant = comp.get("entrant_sources", [])
	for source in (sources if sources is Array else []):
		if source is Dictionary and str((source as Dictionary).get("kind", "")) == "explicit_clubs":
			var clubs: Variant = (source as Dictionary).get("clubs", [])
			for club in (clubs if clubs is Array else []):
				out[str(club)] = true
	return out


static func _slot(raw: Variant, label: String, comp: Dictionary, ctx: Dictionary,
		players: Dictionary) -> Dictionary:
	var out := {"errors": [], "warnings": []}
	if not raw is Dictionary:
		out["errors"].append("%s: must be an object" % label)
		return out
	var slot: Dictionary = raw
	var kind := str(slot.get("kind", ""))
	if kind != "existing_club" and slot.has("claim"):
		out["errors"].append("%s.claim: only an existing club can be claimed" % label)
	match kind:
		"custom_club":
			var id := str(slot.get("custom_club_id", ""))
			if not (ctx.get("custom_clubs", {}) as Dictionary).has(id):
				out["errors"].append("%s.custom_club_id: no saved custom club has id %s" % [label, id])
			out["errors"].append_array(CustomClubSchema.finance_problems(
				slot.get("finance_overrides"), label + ".finance_overrides"))
		"existing_club":
			var existing := _existing(slot, label, comp, ctx)
			if slot.has("finance_overrides"):
				existing["errors"].append("%s.finance_overrides: only custom or inline clubs "
					% label + "can have finance overrides")
			return existing
		"inline_club":
			out["errors"].append_array(_inline(slot.get("club"), label, players))
			out["errors"].append_array(CustomClubSchema.finance_problems(
				slot.get("finance_overrides"), label + ".finance_overrides"))
		_:
			out["errors"].append("%s.kind: must be one of %s" % [label, ", ".join(KINDS)])
	return out


static func _inline(raw: Variant, label: String, players: Dictionary) -> Array:
	var checked := CustomClubSchema.validate(raw, "")
	var errors: Array = (checked["errors"] as Array).map(
		func(e): return "%s.club.%s" % [label, str(e)])
	if not errors.is_empty():
		return errors
	for player in (checked["club"] as Dictionary).get("players", []):
		var pid := str((player as Dictionary).get("id", ""))
		if players.has(pid):
			errors.append("%s.club: player id %s is also used by %s" % [label, pid, players[pid]])
		players[pid] = label
	return errors


static func _existing(slot: Dictionary, label: String, comp: Dictionary,
		ctx: Dictionary) -> Dictionary:
	var out := {"errors": [], "warnings": []}
	var id := str(slot.get("club_id", ""))
	var home := str((ctx["catalogue"]["clubs"] as Dictionary).get(id, ""))
	if home == "":
		out["errors"].append("%s.club_id: %s is not a shipped club" % [label, id])
		return out
	var claim: Variant = slot.get("claim", false)
	if not claim is bool:
		out["errors"].append("%s.claim: must be true or false" % label)
		return out
	var link: Dictionary = comp.get("link", {}) if comp.get("link") is Dictionary else {}
	var mode := str(link.get("mode", ""))
	if not claim:
		if str(comp.get("kind", "")) == "league" and home != str(link.get("replaces", "")):
			out["warnings"].append("%s: %s also keeps its place in %s, so its fixtures may "
				% [label, id, home] + "pile up")
		return out
	if str(comp.get("kind", "")) != "league" or mode == "standalone":
		out["errors"].append("%s.claim: only an attach_below or replace_tier league claims "
			% label + "clubs; a standalone league includes them without claiming")
		return out
	var anchor := CustomCompetitionLinks.anchor(comp, ctx)
	var country := CustomCompetitionCatalogue.country_of_tier(ctx["catalogue"], anchor)
	var chain: Array = (ctx["catalogue"]["chains"] as Dictionary).get(country, [])
	if chain.has(home) and home != str(link.get("replaces", "")):
		out["errors"].append("%s.claim: %s still plays in %s, which stays active in this pyramid"
			% [label, id, home])
	return out
