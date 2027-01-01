class_name CustomCompetitionSlots
extends RefCounted

const ACTION_AUTHORITY := {
	"add_existing": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"add_saved": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"claim": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"drop": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"export": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.write"], "god_coupled": false},
	"generate": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"reset_fin": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"slot": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func act(draft: CustomCompetitionDraft, verb: String, value: String) -> bool:
	match verb:
		"slot":
			draft.slot = -1 if draft.slot == int(value) else int(value)
		"drop":
			drop(draft, draft.slot)
		"claim":
			if draft.slot < 0 or draft.slot >= (draft.club["participants"] as Array).size():
				return false
			var slot: Dictionary = draft.club["participants"][draft.slot]
			slot["claim"] = not bool(slot.get("claim", false))
		"export":
			return save_club(draft, draft.slot)
		"reset_fin":
			if draft.slot < 0 or draft.slot >= (draft.club["participants"] as Array).size():
				return false
			var row: Dictionary = draft.club["participants"][draft.slot]
			if not ["custom_club", "inline_club"].has(str(row.get("kind", ""))):
				return false
			row.erase("finance_overrides")
			return true
		"add_saved":
			add(draft, {"kind": "custom_club", "custom_club_id": str(draft.ui["saved"])})
		"add_existing":
			add(draft, {"kind": "existing_club", "club_id": str(draft.ui["club"])})
			draft.ui["club"] = ""
		"generate":
			generate(draft)
		_:
			return false
	return true


static func add(draft: CustomCompetitionDraft, slot: Dictionary) -> void:
	var ref := CustomCompetitionParticipants.ref_of(slot)
	if ref == "":
		return
	for other in draft.club["participants"]:
		if CustomCompetitionParticipants.ref_of(other) == ref:
			return
	(draft.club["participants"] as Array).append(slot)
	if not draft.league():
		_enter(draft, ref)


static func drop(draft: CustomCompetitionDraft, index: int) -> void:
	var slots: Array = draft.club["participants"]
	if index < 0 or index >= slots.size():
		return
	var ref := CustomCompetitionParticipants.ref_of(slots[index])
	slots.remove_at(index)
	draft.slot = -1
	var sources: Array = draft.club.get("entrant_sources", [])
	for i in range(sources.size() - 1, -1, -1):
		var source: Dictionary = sources[i]
		if str(source.get("kind", "")) != "explicit_clubs":
			continue
		(source["clubs"] as Array).erase(ref)
		if (source["clubs"] as Array).is_empty():
			sources.remove_at(i)


static func _enter(draft: CustomCompetitionDraft, ref: String) -> void:
	var rounds: Array = draft.rules().get("rounds", [])
	if rounds.is_empty():
		return
	var first := str((rounds[0] as Dictionary).get("id", ""))
	for source in draft.club["entrant_sources"]:
		if str(source.get("kind", "")) == "explicit_clubs" and str(source.get("round", "")) \
				== first:
			(source["clubs"] as Array).append(ref)
			return
	(draft.club["entrant_sources"] as Array).append({"round": first, "kind": "explicit_clubs",
		"clubs": [ref]})


static func generate(draft: CustomCompetitionDraft) -> void:
	var slots: Array = draft.club["participants"]
	var need := CustomCompetitionLeagueRules.total(draft.rules()) - slots.size()
	var taken := {}
	for slot in slots:
		if str((slot as Dictionary).get("kind", "")) == "inline_club":
			taken[str((slot["club"]["identity"] as Dictionary).get("name", ""))] = true
	var nation := CustomCompetitionDefaults.nation_of(draft.text_of("identity/country"))
	var index := slots.size()
	while need > 0:
		index += 1
		var name := "%s Club %d" % [draft.text_of("identity/short"), index]
		if taken.has(name):
			continue
		slots.append({"kind": "inline_club", "club": CustomCompetitionDefaults.inline_club(
			str(draft.ui["stature"]), int(draft.ui["seed"]) + index, nation, name)})
		need -= 1


static func save_club(draft: CustomCompetitionDraft, index: int) -> bool:
	var slots: Array = draft.club["participants"]
	if index < 0 or index >= slots.size() or str(slots[index].get("kind", "")) != "inline_club":
		return false
	var club: Dictionary = slots[index]["club"]
	if not bool(CustomClubStore.write(club).get("ok", false)):
		return false
	var extra: Variant = slots[index].get("finance_overrides")
	var next := {"kind": "custom_club", "custom_club_id": str(club["id"])}
	if extra is Dictionary:
		next["finance_overrides"] = (extra as Dictionary).duplicate(true)
	slots[index] = next
	draft.reload()
	return true
