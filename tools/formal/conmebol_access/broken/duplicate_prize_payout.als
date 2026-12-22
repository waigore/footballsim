module duplicate_prize_payout

open ../model

// Broken witness for C-CONM-09: two payouts share club, competition, and tag.
assert C_CONM_09_broken {
  all disj p1, p2: PrizePayout |
    not (p1.club = p2.club and p1.compet = p2.compet and p1.tag = p2.tag)
}

check C_CONM_09_broken for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
