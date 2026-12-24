class_name CustomCompetitionClubRows
extends RefCounted



static func rows(draft: CustomCompetitionDraft) -> Array:
	var slots: Array = draft.club.get("participants", [])
	var out: Array = [CustomClubSteps.info("Clubs", CustomCompetitionPreview.clubs_line(draft))]
	if not draft.league():
		for line in CustomCompetitionPreview.bracket(draft.rules()):
			out.append(CustomClubSteps.note(str(line)))
	for i in range(slots.size()):
		out.append({"kind": "player", "id": "act:slot=%d" % i, "label": label(draft, i),
			"chosen": draft.slot == i})
		if draft.slot == i:
			out.append_array(_quick(draft, i))
	out.append(CustomClubSteps.head("ADD CLUBS"))
	if not draft.saved_names.is_empty():
		out.append(CustomClubSteps.cycle(draft, "ui/saved", "Saved custom club", draft.saved_names.keys(),
			str(draft.saved_names.get(str(draft.ui["saved"]), "Choose a club"))))
		out.append(CustomClubSteps.action("act:add_saved", "ADD SAVED CLUB"))
	var leagues := CustomCompetitionEdits.leagues(draft).filter(
		func(ref): return CustomCompetitionSchema.custom_id(str(ref)) == "")
	out.append(CustomClubSteps.cycle(draft, "ui/league", "From league", leagues,
		CustomCompetitionEdits.label_of(draft, str(draft.ui["league"]))))
	var names: Dictionary = draft.ctx["catalogue"].get("names", {})
	if str(draft.ui["league"]) != "":
		out.append(CustomClubSteps.cycle(draft, "ui/club", "Existing club", open_clubs(draft),
			str(names.get(str(draft.ui["club"]), "Choose a club"))))
		out.append(CustomClubSteps.action("act:add_existing", "ADD EXISTING CLUB"))
	out.append(CustomClubSteps.head("GENERATE"))
	var statures := {}
	for id in CustomClubStature.ids():
		statures[id] = CustomClubStature.label(str(id))
	out.append(CustomClubSteps.picks(draft, "ui/stature", "Stature", CustomClubStature.ids(), statures))
	out.append(CustomClubSteps.text(draft, "ui/seed", "Seed"))
	if draft.league():
		out.append(CustomClubSteps.action("act:generate", "GENERATE REMAINING SLOTS (%d)"
			% maxi(CustomCompetitionLeagueRules.total(draft.rules()) - slots.size(), 0)))
	else:
		out.append(CustomClubSteps.action("act:autofill", "AUTO-FILL ENTRANTS"))
	return out


static func open_clubs(draft: CustomCompetitionDraft) -> Array:
	var taken := {}
	for slot in draft.club.get("participants", []):
		taken[CustomCompetitionParticipants.ref_of(slot)] = true
	var row: Variant = (draft.ctx["catalogue"]["competitions"] as Dictionary).get(
		str(draft.ui["league"]))
	var clubs: Array = (row as Dictionary).get("clubs", []) if row is Dictionary else []
	return clubs.filter(func(id): return not taken.has(str(id)))


static func label(draft: CustomCompetitionDraft, i: int) -> String:
	var slot: Dictionary = draft.club["participants"][i]
	var ref := CustomCompetitionParticipants.ref_of(slot)
	match str(slot.get("kind", "")):
		"inline_club":
			var club: Dictionary = slot.get("club", {})
			return "%d · %s · generated, %s" % [i + 1, str((club.get("identity", {})
				as Dictionary).get("name", "")), CustomClubStature.label(str(club.get("stature",
				"")))]
		"existing_club":
			var home := str((draft.ctx["catalogue"]["clubs"] as Dictionary).get(ref, ""))
			return "%d · %s · %s%s" % [i + 1, str((draft.ctx["catalogue"].get("names", {})
				as Dictionary).get(ref, ref)), home, " · claimed" if bool(slot.get("claim",
				false)) else ""]
	return "%d · %s · custom club" % [i + 1, str(draft.saved_names.get(ref, ref))]


static func _quick(draft: CustomCompetitionDraft, i: int) -> Array:
	var slot: Dictionary = draft.club["participants"][i]
	var out: Array = []
	match str(slot.get("kind", "")):
		"inline_club":
			out.append(CustomClubSteps.text(draft, "participants/%d/club/identity/name" % i, "Name"))
			out.append(CustomClubSteps.action("act:export", "SAVE TO CUSTOM CLUBS"))
		"existing_club":
			var mode := str((draft.club.get("link", {}) as Dictionary).get("mode", ""))
			if draft.league() and mode != "standalone":
				out.append(CustomClubSteps.toggle("act:claim", "Claim (leaves its shipped league)",
					bool(slot.get("claim", false))))
	out.append(CustomClubSteps.action("act:drop", "REMOVE FROM COMPETITION", true))
	return out
