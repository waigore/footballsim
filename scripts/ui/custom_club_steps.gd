class_name CustomClubSteps
extends RefCounted

static var _codes: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	var out := CustomWizardRows.frame(draft)
	out.append_array(_body(draft))
	return out


static func _body(draft: CustomClubDraft) -> Array:
	match draft.step:
		0:
			return CustomClubStepSections.identity(draft)
		1:
			return CustomClubStepSections.colours(draft)
		2:
			return CustomClubStepSections.stadium(draft)
		3:
			return CustomClubStepSections.stature(draft)
		4:
			return CustomClubSquadRows.rows(draft)
		5:
			return CustomClubStepSections.style(draft)
		6:
			return CustomClubStepSections.manager(draft)
		7:
			return CustomClubStepSections.academy(draft)
	return CustomClubStepSections.review(draft)


static func nation_codes() -> Array:
	if not _codes.is_empty():
		return _codes
	for row in MarketNationalities.rows():
		var code := str((row as Dictionary).get("code", ""))
		if CustomClubSchema.nation_ok(code):
			_codes.append(code)
	return _codes
