class_name AvailabilityConstraintScopes
extends RefCounted


static func collect(scope: String, club_id: String) -> Array:
	match scope:
		"ban":
			return AvailabilityLedgerScopes.ban_breaches(club_id)
		"injury":
			return AvailabilityLedgerScopes.injury_breaches(club_id)
		"out":
			return AvailabilityLedgerScopes.out_breaches(club_id)
		"settle":
			return AvailabilityLedgerScopes.settle_breaches()
		"boundary":
			return AvailabilityMovementScopes.boundary_breaches()
		"heal":
			return AvailabilityMovementScopes.heal_breaches()
		"yellow":
			return AvailabilityYellow.breaches()
		"rehome":
			return AvailabilityMovementScopes.rehome_breaches()
		"injury_row":
			return AvailabilityLedgerScopes.injury_row_breaches()
	return []

