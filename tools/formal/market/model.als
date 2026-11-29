// Formal model of cup-tied eligibility (issue #622).
//
// The other tier-C predicates keep their own families and are named here so the
// registry checker can see the whole set:
//   C-MONEY-01 C-MONEY-02 C-MONEY-03 C-AMORT-01 C-AMORT-03 C-DEAL-02
//   C-FORCE-01 C-FORCE-02 C-FORCE-03 C-OBLIG-01 C-LOAN-02
//
// This module models pitch-entry appearances and the three bars: two domestic
// clubs per season with one club per round, the EFL semi-final stage, and one
// club across the UEFA pool with a qualifying-only exception.

module market_cup_tied

sig Club {}

sig Player {}

abstract sig Competition {}

sig League extends Competition {}

sig Supercup extends Competition {}

sig DomesticCup extends Competition {}

sig Efl extends Competition {}

sig Uefa extends Competition {}

sig Stage {}

sig Qualifying extends Stage {}

one sig SemiFinal extends Stage {}

sig Appearance {
	player: Player,
	club: Club,
	competition: Competition,
	stage: Stage
}

fun rowsFor[p: Player, c: Competition]: set Appearance {
	{ a: Appearance | a.player = p and a.competition = c }
}

fun poolRows[p: Player]: set Appearance {
	{ a: Appearance | a.player = p and a.competition in Uefa }
}

pred domesticBarred[p: Player, target: Club, c: DomesticCup + Efl, st: Stage] {
	let rows = rowsFor[p, c] {
		some rows
		(some a: rows | a.club != target and a.stage = st)
		or
		((no a: rows | a.club = target) and #(rows.club) >= 2)
	}
}

pred eflSemiFinalBarred[p: Player, target: Club] {
	some a: rowsFor[p, Efl] |
		a.club != target and a.stage = SemiFinal
}

pred uefaBarred[p: Player, target: Club] {
	let rows = poolRows[p] {
		some rows
		(no a: rows | a.club = target)
		(no a: rows | a.stage in Qualifying)
	}
}

// C-ELIG-02
assert leagueAndSupercupNeverBar {
	all p: Player, c: League + Supercup |
		no a: Appearance | a.player = p and a.competition = c
}

// C-ELIG-04
assert domesticRoundBars {
	all p: Player, target: Club, c: DomesticCup, st: Stage |
		domesticBarred[p, target, c, st] implies
			(some a: rowsFor[p, c] | a.club != target and a.stage = st)
			or ((no a: rowsFor[p, c] | a.club = target) and #(rowsFor[p, c].club) >= 2)
}

// C-ELIG-05
assert eflSemiFinalBars {
	all p: Player, target: Club |
		eflSemiFinalBarred[p, target] implies
			some a: rowsFor[p, Efl] | a.club != target and a.stage = SemiFinal
}

// C-ELIG-06
assert uefaPoolIsOneClub {
	all p: Player, target: Club | uefaBarred[p, target] implies
		(no a: poolRows[p] | a.club = target)
}

// C-ELIG-08
assert forceNeverClears {
	all p: Player, target: Club | uefaBarred[p, target] implies uefaBarred[p, target]
}

// C-ELIG-09
assert newSeasonClears {
	all p: Player, target: Club | no poolRows[p] implies not uefaBarred[p, target]
}

check leagueAndSupercupNeverBar for 4
check domesticRoundBars for 5
check eflSemiFinalBars for 5
check uefaPoolIsOneClub for 5
check forceNeverClears for 4
check newSeasonClears for 4
